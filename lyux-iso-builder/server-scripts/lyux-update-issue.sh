#!/usr/bin/env bash
set -euo pipefail

# Détecte l'adresse IPv4 principale non-loopback du serveur (attend jusqu'à 10s si DHCP en cours)
SERVER_IP=""
for _ in $(seq 1 10); do
    SERVER_IP="$(ip -4 -o addr show scope global 2>/dev/null | awk '{print $4}' | cut -d/ -f1 | head -n1 || true)"
    if [ -n "$SERVER_IP" ]; then
        break
    fi
    sleep 1
done
if [ -z "$SERVER_IP" ]; then
    SERVER_IP="$(hostname -I 2>/dev/null | awk '{print $1}' || true)"
fi
SERVER_IP="${SERVER_IP:-127.0.0.1}"

HOSTNAME_STR="$(hostname 2>/dev/null || echo 'lyux-server')"
DEBIAN_VER="$(cat /etc/debian_version 2>/dev/null || echo '13')"
LYUX_VER="inconnue"
for vf in /opt/lyux/VERSION /opt/lyux/lyux-server-infra/VERSION /opt/lyux/lyux-server/VERSION; do
    if [ -f "$vf" ]; then
        LYUX_VER="$(tr -d '[:space:]' < "$vf")"
        break
    fi
done

# Vérifie l'état des services Docker / LyuX
if docker info >/dev/null 2>&1; then
    RUNNING_COUNT="$(docker ps -q 2>/dev/null | wc -l | tr -d '[:space:]')"
    if [ "${RUNNING_COUNT:-0}" -gt 0 ]; then
        SERVICES_STATUS="OK (${RUNNING_COUNT} conteneurs actifs)"
    else
        SERVICES_STATUS="ERREUR (aucun conteneur actif - voir: journalctl -u lyux-server-firstboot)"
    fi
else
    SERVICES_STATUS="ERREUR (Docker non demarre)"
fi

cat << EOF > /etc/issue
========================================================================
  LyuX Server v${LYUX_VER} — ${HOSTNAME_STR} (Debian ${DEBIAN_VER})
========================================================================

  Adresse IP du serveur   : ${SERVER_IP}
  Interface Admin UI      : http://${SERVER_IP}:8087
  API LyuX                : http://${SERVER_IP}:8000/docs
  Supervision (Kuma)      : http://${SERVER_IP}:3001
  Etat des services       : ${SERVICES_STATUS}

========================================================================

EOF
