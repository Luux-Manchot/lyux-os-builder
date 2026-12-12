#!/usr/bin/env bash
set -euo pipefail

if [[ "${EUID}" -ne 0 ]]; then
    echo "ERREUR : root requis." >&2
    exit 1
fi

if [[ -f /usr/local/lib/lyux/lyux-shlib.sh ]]; then
    # shellcheck disable=SC1091
    source /usr/local/lib/lyux/lyux-shlib.sh
else
    lyux_die() { echo "ERREUR : $*" >&2; exit 1; }
    lyux_ok() { echo "OK — $*"; }
    lyux_load_secrets() { return 1; }
    lyux_ensure_secrets_file() {
        local file="${LYUX_SECRETS_FILE:-/etc/lyux/secrets.env}"
        mkdir -p "$(dirname "${file}")"
        umask 077
        touch "${file}"
        chmod 600 "${file}"
        printf '%s\n' "${file}"
    }
    lyux_secrets_set() {
        local key="$1" value="$2" file
        file="$(lyux_ensure_secrets_file)"
        sed -i "/^${key}=/d" "${file}"
        printf '%s=%s\n' "${key}" "${value}" >> "${file}"
    }
fi

INFRA_DIR="/opt/lyux/lyux-server-infra"
mkdir -p /var/lib/lyux /etc/lyux /usr/local/lib/lyux /var/lib/lyux/provision

trap '/usr/local/bin/lyux-update-issue.sh || true' EXIT

# --- réseau + DNS amont pour apt (NAT) avant de figer resolv.conf ---
for _ in $(seq 1 30); do
    if [[ -n "$(ip -4 -o addr show scope global 2>/dev/null | head -n1 || true)" ]]; then
        break
    fi
    sleep 1
done

if [[ -x /usr/local/bin/lyux-lab-net.sh ]]; then
    /usr/local/bin/lyux-lab-net.sh
fi

lyux_load_secrets || true
lyux_ensure_secrets_file >/dev/null 2>&1 || true

systemctl reset-failed docker.service docker.socket >/dev/null 2>&1 || true
if ! docker info >/dev/null 2>&1; then
    systemctl start docker.service >/dev/null 2>&1 || true
fi
for _ in $(seq 1 30); do
    if docker info >/dev/null 2>&1; then
        break
    fi
    sleep 1
done

if [[ ! -f "${INFRA_DIR}/.env" ]]; then
    if [[ -f "${INFRA_DIR}/.env.example" ]]; then
        cp "${INFRA_DIR}/.env.example" "${INFRA_DIR}/.env"
    else
        touch "${INFRA_DIR}/.env"
    fi
fi
sed -i 's/\r$//' "${INFRA_DIR}/.env"
chmod 600 "${INFRA_DIR}/.env"

sed -i '/^LYUX_FRESH_INSTALL=/d' "${INFRA_DIR}/.env"
echo "LYUX_FRESH_INSTALL=true" >> "${INFRA_DIR}/.env"

if ! grep -q '^LYUX_AUTH_SECRET=.\+' "${INFRA_DIR}/.env"; then
    SECRET="$(openssl rand -hex 32)"
    sed -i '/^LYUX_AUTH_SECRET=/d' "${INFRA_DIR}/.env"
    echo "LYUX_AUTH_SECRET=${SECRET}" >> "${INFRA_DIR}/.env"
    lyux_secrets_set LYUX_AUTH_SECRET "${SECRET}" || true
fi

for var in GLPI_DB_ROOT_PASSWORD GLPI_DB_PASSWORD LDAP_ADMIN_PASSWORD LAM_ADMIN_PASSWORD GLPI_USER_TOKEN; do
    if ! grep -q "^${var}=.\+" "${INFRA_DIR}/.env"; then
        GEN_PASS="$(openssl rand -hex 16)"
        sed -i "/^${var}=/d" "${INFRA_DIR}/.env"
        echo "${var}=${GEN_PASS}" >> "${INFRA_DIR}/.env"
    fi
done

LYUX_UPDATE_BIN="/usr/local/bin/lyux-update"
LYUX_UPDATE_SRC="/opt/lyux/server-scripts/lyux-update.sh"
if [[ ! -f "${LYUX_UPDATE_BIN}" && -f "${LYUX_UPDATE_SRC}" ]]; then
    cp "${LYUX_UPDATE_SRC}" "${LYUX_UPDATE_BIN}"
    chmod +x "${LYUX_UPDATE_BIN}"
fi

SAMBA_PACKAGES=(samba samba-ad-dc samba-common-bin winbind krb5-user smbclient acl attr)
MISSING_PACKAGES=()
for pkg in "${SAMBA_PACKAGES[@]}"; do
    if ! dpkg-query -W -f='${Status}' "${pkg}" 2>/dev/null | grep -q 'install ok installed'; then
        MISSING_PACKAGES+=("${pkg}")
    fi
done
if [[ "${#MISSING_PACKAGES[@]}" -gt 0 ]]; then
    echo "📦 Installation Samba-AD : ${MISSING_PACKAGES[*]}"
    export DEBIAN_FRONTEND=noninteractive
    echo "krb5-config krb5-config/default_realm string LYUX.LAN" | debconf-set-selections || true
    echo "krb5-config krb5-config/kerberos_servers string lyux.lan" | debconf-set-selections || true
    echo "krb5-config krb5-config/admin_server string lyux.lan" | debconf-set-selections || true
    apt-get update
    apt-get install -y "${MISSING_PACKAGES[@]}"
fi
command -v samba-tool >/dev/null 2>&1 || lyux_die "samba-tool absent après apt"

if [[ -f "${INFRA_DIR}/scripts/init-server.sh" ]]; then
    bash "${INFRA_DIR}/scripts/init-server.sh" --no-apt
else
    lyux_die "init-server.sh introuvable dans ${INFRA_DIR}/scripts"
fi

# Overlay lab : LDAP API + volume CA si les fichiers existent
LAB_OVERRIDE="/opt/lyux/server-scripts/docker-compose.lab.yml"
COMPOSE_ARGS=(-f docker-compose.yml)
if [[ -f "${INFRA_DIR}/docker-compose.ghcr.yml" ]]; then
    COMPOSE_ARGS+=(-f docker-compose.ghcr.yml)
fi
if [[ -f "${LAB_OVERRIDE}" ]]; then
    cp "${LAB_OVERRIDE}" "${INFRA_DIR}/docker-compose.lab.yml"
    COMPOSE_ARGS+=(-f docker-compose.lab.yml)
fi

# Brancher l'API sur LDAPS une fois le CA exporté
if [[ -f /var/lib/lyux/provision/join.env ]]; then
    set -a
    # shellcheck disable=SC1091
    source /var/lib/lyux/provision/join.env
    set +a
    for kv in \
        "LYUX_LDAP_URI=${LYUX_LDAP_URI:-ldaps://192.168.10.1}" \
        "LYUX_LDAP_BASE=${LYUX_LDAP_BASE:-dc=lyux,dc=lan}" \
        "LYUX_LDAP_BIND_DN=${LYUX_SSSD_BIND_DN:-}" \
        "LYUX_LDAP_BIND_PASSWORD=${LYUX_SSSD_BIND_PASSWORD:-}" \
        "LYUX_LDAP_CA_CERT=/usr/local/share/ca-certificates/lyux/lyux-ca.crt"; do
        key="${kv%%=*}"
        sed -i "/^${key}=/d" "${INFRA_DIR}/.env"
        echo "${kv}" >> "${INFRA_DIR}/.env"
    done
fi

systemctl enable lyux-stack.service lyux-provision-http.service 2>/dev/null || true
systemctl restart lyux-provision-http.service 2>/dev/null || true
if docker info >/dev/null 2>&1; then
    (
        cd "${INFRA_DIR}"
        docker compose "${COMPOSE_ARGS[@]}" up -d --remove-orphans
    )
    systemctl start lyux-stack.service 2>/dev/null || true
fi

for _ in $(seq 1 60); do
    if curl -fsS -m 3 "http://127.0.0.1:8087/health" >/dev/null 2>&1; then
        lyux_ok "http://127.0.0.1:8087/health"
        break
    fi
    sleep 2
done

/usr/local/bin/lyux-update-issue.sh || true
touch /var/lib/lyux/server-firstboot.done
echo "Critère : systemctl is-active samba-ad-dc && curl -f http://192.168.10.1:8087/health && echo OK"
