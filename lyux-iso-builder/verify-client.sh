#!/usr/bin/env bash
# Vérifie un poste élève LyuX (à exécuter DANS la VM).
# exit 0 = OK. Relançable.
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
    lyux_shadow_fields_ok() { awk -F: 'NF && $1 !~ /^#/ && NF != 9 { exit 1 }' /etc/shadow; }
fi

LAB_IP="${LYUX_LAB_IP:-192.168.10.1}"
TEST_USER="${LYUX_TEST_USER:-lyux-test}"

echo "=== verify-client ==="

lyux_shadow_fields_ok /etc/shadow || lyux_die "/etc/shadow : une ligne n'a pas 9 champs"
lyux_ok "/etc/shadow local = 9 champs"

[[ -f /etc/sssd/sssd.conf ]] || lyux_die "sssd.conf absent — sssd ne doit pas être actif sans config"
mode="$(stat -c '%a' /etc/sssd/sssd.conf)"
[[ "${mode}" == "600" ]] || lyux_die "sssd.conf mode ${mode} (attendu 600)"
grep -q "ldaps://${LAB_IP}" /etc/sssd/sssd.conf || lyux_die "sssd.conf sans ldap_uri ldaps://${LAB_IP}"
lyux_ok "sssd.conf 600 → ldaps://${LAB_IP}"

systemctl is-active --quiet sssd || lyux_die "sssd inactif"
lyux_ok "systemctl is-active sssd"

if systemctl list-unit-files sddm.service >/dev/null 2>&1; then
    systemctl is-active --quiet sddm || lyux_die "sddm inactif"
    lyux_ok "systemctl is-active sddm"
fi
[[ -d /usr/share/sddm/themes/lyux-sddm ]] || lyux_die "thème lyux-sddm absent"
grep -q 'Current=lyux-sddm' /etc/sddm.conf.d/*.conf 2>/dev/null || lyux_die "SDDM n'utilise pas lyux-sddm"
lyux_ok "thème lyux-sddm"

if command -v localectl >/dev/null 2>&1; then
    localectl status | grep -qiE 'Keymap: *fr|VC Keymap: *fr|X11 Layout: *fr' \
        || lyux_die "clavier non FR (localectl)"
    lyux_ok "clavier AZERTY FR"
fi

if grep -E '^[^#]+[[:space:]]nfs[[:space:]]' /etc/fstab | grep -q lyux; then
    lyux_die "fstab NFS lyux présent (partages = Samba/CIFS, pas NFS)"
fi
lyux_ok "pas de fstab NFS lyux"

curl -fsS -m 8 "http://${LAB_IP}:8087/health" >/dev/null || lyux_die "curl -f http://${LAB_IP}:8087/health"
lyux_ok "curl -f http://${LAB_IP}:8087/health"

shadow_line="$(getent shadow "${TEST_USER}" || true)"
[[ -n "${shadow_line}" ]] || lyux_die "getent shadow ${TEST_USER} vide (SSSD/AD)"
fields="$(printf '%s\n' "${shadow_line}" | awk -F: '{ print NF }')"
[[ "${fields}" -eq 9 ]] || lyux_die "getent shadow ${TEST_USER} : ${fields} champs (attendu 9) → ${shadow_line}"
lyux_ok "getent shadow ${TEST_USER} = 9 champs"
echo "Critère : getent shadow ${TEST_USER} | awk -F: '{print NF}'  # attendu 9"

echo "=== verify-client : OK ==="
echo "Critère unique : sudo /usr/local/bin/verify-client.sh && echo OK || echo KO"
