#!/usr/bin/env bash
set -euo pipefail

MARKER="/var/lib/lyux/server-firstboot.done"
INFRA_DIR="/opt/lyux/lyux-server-infra"

if [ -f "$MARKER" ]; then
    exit 0
fi

mkdir -p /var/lib/lyux

# Toujours mettre à jour la bannière /etc/issue en sortie (même en cas d'erreur)
trap '/usr/local/bin/lyux-update-issue.sh || true' EXIT

# Attendre qu'une IP réseau globale et le DNS soient prêts (max 30s)
for _ in $(seq 1 30); do
    if [ -n "$(ip -4 -o addr show scope global 2>/dev/null | head -n1 || true)" ] && getent hosts deb.debian.org >/dev/null 2>&1; then
        break
    fi
    sleep 1
done

# Démarrer Docker proprement s'il ne répond pas (ou le réinitialiser sans tuer ce service)
systemctl reset-failed docker.service docker.socket >/dev/null 2>&1 || true
if ! docker info >/dev/null 2>&1; then
    systemctl start docker.service >/dev/null 2>&1 || true
fi

# Attendre que le démon Docker réponde (max 30s)
for _ in $(seq 1 30); do
    if docker info >/dev/null 2>&1; then
        break
    fi
    sleep 1
done

# Génère un .env vierge sécurisé si absent
if [ ! -f "$INFRA_DIR/.env" ]; then
    if [ -f "$INFRA_DIR/.env.example" ]; then
        cp "$INFRA_DIR/.env.example" "$INFRA_DIR/.env"
    else
        touch "$INFRA_DIR/.env"
    fi
fi
sed -i 's/\r$//' "$INFRA_DIR/.env"

sed -i '/^LYUX_FRESH_INSTALL=/d' "$INFRA_DIR/.env"
echo "LYUX_FRESH_INSTALL=true" >> "$INFRA_DIR/.env"

if ! grep -q '^LYUX_AUTH_SECRET=' "$INFRA_DIR/.env" || grep -q '^LYUX_AUTH_SECRET=$' "$INFRA_DIR/.env"; then
    SECRET="$(openssl rand -hex 32 2>/dev/null || cat /proc/sys/kernel/random/uuid)"
    sed -i '/^LYUX_AUTH_SECRET=/d' "$INFRA_DIR/.env"
    echo "LYUX_AUTH_SECRET=${SECRET}" >> "$INFRA_DIR/.env"
fi

# Génère automatiquement les mots de passe/tokens techniques internes si vides dans .env
for var in GLPI_DB_ROOT_PASSWORD GLPI_DB_PASSWORD LDAP_ADMIN_PASSWORD LAM_ADMIN_PASSWORD GLPI_USER_TOKEN; do
    if ! grep -q "^${var}=" "$INFRA_DIR/.env" || grep -q "^${var}=$" "$INFRA_DIR/.env"; then
        GEN_PASS="$(openssl rand -hex 16 2>/dev/null || cat /proc/sys/kernel/random/uuid | tr -d '-')"
        sed -i "/^${var}=/d" "$INFRA_DIR/.env"
        echo "${var}=${GEN_PASS}" >> "$INFRA_DIR/.env"
    fi
done

# Installe lyux-update dans PATH si absent
LYUX_UPDATE_BIN="/usr/local/bin/lyux-update"
LYUX_UPDATE_SRC="/opt/lyux/server-scripts/lyux-update.sh"
if [ ! -f "$LYUX_UPDATE_BIN" ] && [ -f "$LYUX_UPDATE_SRC" ]; then
    cp "$LYUX_UPDATE_SRC" "$LYUX_UPDATE_BIN"
    chmod +x "$LYUX_UPDATE_BIN"
fi

# Filet de sécurité : paquets Samba-AD requis pour le provisioning.
# L'ISO les installe via le preseed ; cette étape couvre une ISO plus
# ancienne ou un pkgsel incomplet, au lieu de laisser init-server.sh
# sauter silencieusement le provisioning AD (il est appelé avec --no-apt).
SAMBA_PACKAGES="samba samba-ad-dc samba-common-bin winbind krb5-user smbclient acl attr"
MISSING_PACKAGES=""
for pkg in ${SAMBA_PACKAGES}; do
    if ! dpkg-query -W -f='${Status}' "${pkg}" 2>/dev/null | grep -q 'install ok installed'; then
        MISSING_PACKAGES="${MISSING_PACKAGES} ${pkg}"
    fi
done

if [ -n "${MISSING_PACKAGES}" ]; then
    echo "📦 Installation des paquets Samba-AD manquants :${MISSING_PACKAGES}"
    export DEBIAN_FRONTEND=noninteractive
    echo "krb5-config krb5-config/default_realm string LYUX.LAN" | debconf-set-selections || true
    echo "krb5-config krb5-config/kerberos_servers string lyux.lan" | debconf-set-selections || true
    echo "krb5-config krb5-config/admin_server string lyux.lan" | debconf-set-selections || true
    apt-get update
    # shellcheck disable=SC2086
    apt-get install -y ${MISSING_PACKAGES}
fi

if ! command -v samba-tool >/dev/null 2>&1; then
    echo "❌ samba-tool reste absent : impossible de provisionner le domaine Samba-AD." >&2
    echo "   Installez samba-ad-dc puis relancez ce script (le marqueur n'est pas posé)." >&2
    exit 1
fi

# Délègue l'initialisation système + Docker Compose à init-server.sh (sans réinstaller via apt)
if [ -x "$INFRA_DIR/scripts/init-server.sh" ] || [ -f "$INFRA_DIR/scripts/init-server.sh" ]; then
    bash "$INFRA_DIR/scripts/init-server.sh" --no-apt
else
    cd "$INFRA_DIR"
    if docker compose version >/dev/null 2>&1; then
        if [ -f "docker-compose.ghcr.yml" ]; then
            docker compose -f docker-compose.yml -f docker-compose.ghcr.yml pull || true
            docker compose -f docker-compose.yml -f docker-compose.ghcr.yml up -d --remove-orphans
        else
            docker compose up -d --build --remove-orphans
        fi
    fi
fi

/usr/local/bin/lyux-update-issue.sh || true
touch "$MARKER"
