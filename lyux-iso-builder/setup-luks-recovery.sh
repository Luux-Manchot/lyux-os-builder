#!/usr/bin/env bash
# Génère une clé de récupération LUKS unique par poste et la transmet via HTTPS au serveur d'escrow.
# Aucune clé n'est jamais écrite en clair sur le disque local ni journalisée.
set -euo pipefail

LUKS_DEV="${1:-}"
SERVER_URL="${LYUX_SERVER_URL:-https://api.lyux.lan}"
CA_CERT="${LYUX_CA_CERT_PATH:-/usr/local/share/ca-certificates/lyux/lyux-ca.crt}"

if [ -z "$LUKS_DEV" ]; then
    echo "Usage: $0 <luks_device>" >&2
    exit 1
fi
if ! cryptsetup isLuks "$LUKS_DEV" 2>/dev/null; then
    echo "❌ $LUKS_DEV n'est pas un volume LUKS chiffré." >&2
    exit 1
fi

RECOVERY_KEY="$(openssl rand -base64 32 | tr -d '\n')"
# Ajout au slot LUKS via stdin sans stockage disque
printf '%s' "$RECOVERY_KEY" | cryptsetup luksAddKey --batch-mode "$LUKS_DEV" -

if [[ "$SERVER_URL" != https://* ]]; then
    echo "❌ Escrow refusé : URL HTTPS obligatoire ($SERVER_URL)." >&2
    exit 1
fi

CURL_ARGS=(--fail --silent --show-error)
if [ -f "$CA_CERT" ]; then
    CURL_ARGS+=(--cacert "$CA_CERT")
fi

curl "${CURL_ARGS[@]}" -X POST "${SERVER_URL%/}/api/v1/enroll/luks-recovery" \
    -H "Content-Type: application/json" \
    -d "{\"hostname\":\"$(hostname)\",\"luks_device\":\"$LUKS_DEV\",\"recovery_key\":\"$RECOVERY_KEY\"}" >/dev/null

unset RECOVERY_KEY
echo "✅ Slot de récupération LUKS configuré et escrowé."
