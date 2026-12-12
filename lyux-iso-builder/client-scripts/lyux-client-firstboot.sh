#!/usr/bin/env bash
# Firstboot client : profil KDE/SDDM, AZERTY, DNS lab, SSSD seulement avec config.
# Idempotent. N'écrit pas de fstab NFS.
set -euo pipefail

if [[ "${EUID}" -ne 0 ]]; then
    echo "ERREUR : root requis (sudo $0)." >&2
    exit 1
fi

if [[ -f /usr/local/lib/lyux/lyux-shlib.sh ]]; then
    # shellcheck disable=SC1091
    source /usr/local/lib/lyux/lyux-shlib.sh
else
    lyux_die() { echo "ERREUR : $*" >&2; exit 1; }
    lyux_ok() { echo "OK — $*"; }
    lyux_load_secrets() { return 1; }
fi

LAB_IP="${LYUX_LAB_IP:-192.168.10.1}"
LDAP_URI="ldaps://${LAB_IP}"
CA_DIR="/usr/local/share/ca-certificates/lyux"
CA_FILE="${CA_DIR}/lyux-ca.crt"
SSSD_CONF="/etc/sssd/sssd.conf"
PROFILE="/opt/lyux/desktop-profile/install-desktop-profile.sh"

mkdir -p /var/lib/lyux "${CA_DIR}" /etc/sssd

# 1. Clavier AZERTY FR (console + X11)
if command -v localectl >/dev/null 2>&1; then
    localectl set-keymap fr || localectl set-keymap fr-latin9 || true
    localectl set-x11-keymap fr || true
fi
if [[ -f /etc/default/keyboard ]]; then
    sed -i 's/^XKBLAYOUT=.*/XKBLAYOUT="fr"/' /etc/default/keyboard
    grep -q '^XKBLAYOUT=' /etc/default/keyboard || echo 'XKBLAYOUT="fr"' >> /etc/default/keyboard
fi
lyux_ok "clavier FR"
echo "Critère : localectl status | grep -qi 'Keymap: fr' && echo OK || echo KO"

# 2. DNS vers Samba AD (ne pas rester sur le DNS NAT VirtualBox)
if [[ -L /etc/resolv.conf ]] && [[ "$(readlink -f /etc/resolv.conf || true)" == *systemd* ]]; then
    rm -f /etc/resolv.conf
fi
cat > /etc/resolv.conf << EOF
search lyux.lan
nameserver ${LAB_IP}
EOF
chmod 644 /etc/resolv.conf
if command -v nmcli >/dev/null 2>&1; then
    while read -r con; do
        [[ -z "${con}" ]] && continue
        nmcli connection modify "${con}" ipv4.ignore-auto-dns yes ipv4.dns "${LAB_IP}" 2>/dev/null || true
    done < <(nmcli -t -f NAME connection show 2>/dev/null || true)
fi
echo "Critère : grep -q '${LAB_IP}' /etc/resolv.conf && echo OK || echo KO"

# 3. Profil graphique (après reboot, pas pendant d-i)
if [[ -x "${PROFILE}" ]]; then
    bash "${PROFILE}"
    lyux_ok "profil desktop / thème lyux-sddm"
fi
echo "Critère : test -d /usr/share/sddm/themes/lyux-sddm && echo OK || echo KO"

# 4. Attendre LDAPS (max ~2 min)
echo "⏳ Attente ${LDAP_URI} ..."
ok_ldap=0
for _ in $(seq 1 60); do
    if echo | openssl s_client -connect "${LAB_IP}:636" -brief >/dev/null 2>&1; then
        ok_ldap=1
        break
    fi
    sleep 2
done
if [[ "${ok_ldap}" -ne 1 ]]; then
    lyux_die "LDAPS ${LAB_IP}:636 injoignable — SSSD n'est PAS activé (pas de config fantôme)."
fi
lyux_ok "LDAPS ${LAB_IP}:636"
echo "Critère : echo | openssl s_client -connect ${LAB_IP}:636 -brief && echo OK || echo KO"

# 5. CA + compte bind (HTTP lab 8091, pas de secret dans l'ISO)
curl -fsS --connect-timeout 5 "http://${LAB_IP}:8091/ca.crt" -o "${CA_FILE}" \
    || openssl s_client -connect "${LAB_IP}:636" -showcerts </dev/null 2>/dev/null \
        | awk '/BEGIN CERTIFICATE/,/END CERTIFICATE/{print}' > "${CA_FILE}"
[[ -s "${CA_FILE}" ]] || lyux_die "CA LDAPS introuvable"
chmod 644 "${CA_FILE}"
update-ca-certificates >/dev/null 2>&1 || true

JOIN_TMP="$(mktemp)"
chmod 600 "${JOIN_TMP}"
if curl -fsS --connect-timeout 5 "http://${LAB_IP}:8091/join.env" -o "${JOIN_TMP}"; then
    set -a
    # shellcheck disable=SC1090
    source "${JOIN_TMP}"
    set +a
fi
rm -f "${JOIN_TMP}"
lyux_load_secrets || true

BIND_DN="${LYUX_SSSD_BIND_DN:-${LYUX_SSSD_BIND_USER:-lyux-sssd}@lyux.lan}"
BIND_PW="${LYUX_SSSD_BIND_PASSWORD:-}"
[[ -n "${BIND_PW}" ]] || lyux_die "LYUX_SSSD_BIND_PASSWORD absent (join.env ou secrets.env)"

# 6. sssd.conf (0600) puis seulement activer le service
umask 077
cat > "${SSSD_CONF}" << EOF
[sssd]
config_file_version = 2
services = nss, pam
domains = lyux.lan

[domain/lyux.lan]
id_provider = ldap
auth_provider = ldap
access_provider = permit
ldap_uri = ${LDAP_URI}
ldap_search_base = dc=lyux,dc=lan
ldap_schema = ad
ldap_referrals = false
ldap_id_mapping = true
ldap_user_object_class = user
ldap_user_name = sAMAccountName
ldap_group_object_class = group
ldap_group_name = sAMAccountName
ldap_default_bind_dn = ${BIND_DN}
ldap_default_authtok_type = password
ldap_default_authtok = ${BIND_PW}
ldap_tls_reqcert = demand
ldap_tls_cacert = ${CA_FILE}
krb5_realm = LYUX.LAN
cache_credentials = true
enumerate = false
fallback_homedir = /home/%u
default_shell = /bin/bash
EOF
chmod 600 "${SSSD_CONF}"
lyux_ok "sssd.conf 600"
echo "Critère : test \$(stat -c %a /etc/sssd/sssd.conf) = 600 && echo OK || echo KO"

# 7. NSS + PAM
if [[ -f /etc/nsswitch.conf ]]; then
    for db in passwd group shadow; do
        if grep -q "^${db}:" /etc/nsswitch.conf; then
            sed -i "s|^${db}:.*|${db}:         files sss systemd|" /etc/nsswitch.conf
        fi
    done
fi
if command -v pam-auth-update >/dev/null 2>&1; then
    pam-auth-update --package --enable mkhomedir || true
fi

systemctl unmask sssd 2>/dev/null || true
systemctl enable sssd
systemctl restart sssd
sleep 2
systemctl is-active --quiet sssd || lyux_die "sssd inactif après configuration"
lyux_ok "sssd actif"
echo "Critère : systemctl is-active sssd && echo OK || echo KO"

# 8. SDDM
systemctl enable sddm 2>/dev/null || true
systemctl restart sddm 2>/dev/null || true
if systemctl is-system-running >/dev/null 2>&1; then
    systemctl is-active --quiet sddm || echo "ℹ️ sddm pas encore actif (session graphique)."
fi
echo "Critère : systemctl is-active sddm && echo OK || echo KO"

# 9. Interdit : fstab NFS lab fantôme
if grep -E '^[^#].*\snfs\s' /etc/fstab | grep -vqE 'nofail'; then
    echo "⚠️ entrée NFS dans /etc/fstab — suppression des lignes # lyux-nas"
fi
if [[ -f /etc/fstab ]]; then
    tmp="$(mktemp)"
    grep -v '# lyux-nas' /etc/fstab | grep -v '/mnt/lyux-nas/homes' > "${tmp}" || true
    mv "${tmp}" /etc/fstab
    chmod 644 /etc/fstab
fi
echo "Critère : ! grep -q 'lyux-nas' /etc/fstab && echo OK || echo KO"

touch /var/lib/lyux/client-firstboot.done
lyux_ok "firstboot client terminé"
