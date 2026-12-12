#!/usr/bin/env bash
# Vérifie une installation serveur LyuX (à exécuter DANS la VM).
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

echo "=== verify-server ==="

command -v samba-tool >/dev/null 2>&1 || lyux_die "samba-tool absent"
systemctl is-active --quiet samba-ad-dc || lyux_die "samba-ad-dc inactif"
lyux_ok "systemctl is-active samba-ad-dc"

if ! samba-tool domain info lyux.lan >/dev/null 2>&1; then
    samba-tool domain info 127.0.0.1 >/dev/null 2>&1 || lyux_die "samba-tool domain info lyux.lan"
    echo "ℹ️ domain info via 127.0.0.1 (lyux.lan DNS pas encore résolu ici)"
fi
lyux_ok "samba-tool domain info"

ss -ltn | grep -q ':53 ' || lyux_die "rien n'écoute sur :53 (DNS AD)"
lyux_ok "DNS :53"

if systemctl is-active --quiet dnsmasq; then
    grep -q '^port=0' /etc/dnsmasq.d/lyux-lab.conf || lyux_die "dnsmasq ne doit pas prendre le port 53 (attendu port=0)"
    lyux_ok "dnsmasq DHCP seul (port=0)"
fi

ip -4 addr show | grep -qF "${LAB_IP}/" || lyux_die "IP ${LAB_IP} absente"
lyux_ok "IP ${LAB_IP}"

curl -fsS -m 8 "http://${LAB_IP}:8087/health" >/dev/null || lyux_die "curl -f http://${LAB_IP}:8087/health"
lyux_ok "curl -f http://${LAB_IP}:8087/health"

lyux_shadow_fields_ok /etc/shadow || lyux_die "/etc/shadow : une ligne n'a pas 9 champs"
lyux_ok "/etc/shadow toutes les lignes = 9 champs"
echo "Critère : awk -F: 'NF && \$1 !~ /^#/ && NF != 9 { exit 1 }' /etc/shadow && echo OK"

if samba-tool user show "${TEST_USER}" >/dev/null 2>&1; then
    lyux_ok "compte AD ${TEST_USER}"
else
    lyux_die "compte de test ${TEST_USER} absent"
fi

systemctl is-enabled --quiet samba-ad-dc || lyux_die "samba-ad-dc non enabled"
systemctl is-enabled --quiet lyux-stack.service 2>/dev/null || echo "ℹ️ lyux-stack.service non enabled (docker compose restart=unless-stopped peut suffire)"

echo "=== verify-server : OK ==="
echo "Critère unique : sudo /usr/local/bin/verify-server.sh && echo OK || echo KO"
