#!/usr/bin/env bash
set -euo pipefail

MARKER="/var/lib/lyux/server-firstboot.done"
INFRA_DIR="/opt/lyux/lyux-server-infra"

if [ -f "$MARKER" ]; then
    exit 0
fi

mkdir -p /var/lib/lyux

# Génère un .env vierge sécurisé si absent
if [ ! -f "$INFRA_DIR/.env" ]; then
    if [ -f "$INFRA_DIR/.env.example" ]; then
        cp "$INFRA_DIR/.env.example" "$INFRA_DIR/.env"
    else
        touch "$INFRA_DIR/.env"
    fi
fi

if ! grep -q '^LYUX_FRESH_INSTALL=' "$INFRA_DIR/.env"; then
    echo "LYUX_FRESH_INSTALL=true" >> "$INFRA_DIR/.env"
fi

if ! grep -q '^LYUX_AUTH_SECRET=' "$INFRA_DIR/.env" || grep -q '^LYUX_AUTH_SECRET=$' "$INFRA_DIR/.env"; then
    SECRET="$(openssl rand -hex 32 2>/dev/null || cat /proc/sys/kernel/random/uuid)"
    sed -i '/^LYUX_AUTH_SECRET=/d' "$INFRA_DIR/.env"
    echo "LYUX_AUTH_SECRET=${SECRET}" >> "$INFRA_DIR/.env"
fi

# Génère automatiquement les mots de passe/tokens techniques internes si vides dans .env
for var in GLPI_DB_ROOT_PASSWORD GLPI_DB_PASSWORD BOR_DB_PASSWORD LDAP_ADMIN_PASSWORD LAM_ADMIN_PASSWORD GLPI_USER_TOKEN; do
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

cd "$INFRA_DIR"
if docker compose version >/dev/null 2>&1; then
    if [ -f "docker-compose.ghcr.yml" ]; then
        docker compose -f docker-compose.yml -f docker-compose.ghcr.yml pull || true
        docker compose -f docker-compose.yml -f docker-compose.ghcr.yml up -d
    else
        docker compose up -d --build
    fi
elif command -v docker-compose >/dev/null 2>&1; then
    if [ -f "docker-compose.ghcr.yml" ]; then
        docker-compose -f docker-compose.yml -f docker-compose.ghcr.yml pull || true
        docker-compose -f docker-compose.yml -f docker-compose.ghcr.yml up -d
    else
        docker-compose up -d --build
    fi
fi

/usr/local/bin/lyux-update-issue.sh || true
touch "$MARKER"
