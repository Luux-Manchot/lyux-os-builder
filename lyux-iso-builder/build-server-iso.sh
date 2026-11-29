#!/usr/bin/env bash
# ==============================================================================
# Script de génération de l'ISO Serveur Appliance LyuX (Debian 13 Headless)
# ==============================================================================
set -euo pipefail

for tool in xorriso curl; do
    if ! command -v "$tool" >/dev/null 2>&1; then
        echo "ERREUR : $tool est requis pour générer l'ISO (apt install xorriso curl)." >&2
        exit 1
    fi
done

echo "======================================================="
echo "💿 Compilation de l'ISO Serveur Appliance LyuX"
echo "======================================================="

mkdir -p /var/tmp
WORK_DIR="/var/tmp/lyux-server-iso-build"
REPO_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
OUTPUT_DIR="$REPO_ROOT/lyux-server/build"
ISO_NAME="lyux-server-appliance-latest.iso"

mkdir -p "$WORK_DIR" "$OUTPUT_DIR"
rm -f "$OUTPUT_DIR/$ISO_NAME"

PRESEED_SOURCE="$REPO_ROOT/os-builder/lyux-iso-builder/preseed/server-preseed.cfg"
for preseed_token in 'netcfg/enable boolean true' 'netcfg/choose_interface select auto' 'apt-setup/use_mirror boolean true' 'pkgsel/upgrade select none'; do
    grep -qF "$preseed_token" "$PRESEED_SOURCE" || {
        echo "ERREUR : server-preseed.cfg incomplet : $preseed_token" >&2
        exit 1
    }
done

# 1. Image source Debian 13 Trixie Netinst
DEBIAN_ISO_URL="https://cdimage.debian.org/debian-cd/current/amd64/iso-cd/debian-13.8.0-amd64-netinst.iso"
ORIG_ISO="${LYUX_DEBIAN_ISO:-/var/tmp/debian-netinst-13.8.0.iso}"
if [ ! -f "$ORIG_ISO" ]; then
    echo "⬇️ 1. Téléchargement de $DEBIAN_ISO_URL ..."
    curl -fL -o "$ORIG_ISO" "$DEBIAN_ISO_URL"
fi

# 2. Extraction du contenu de l'ISO
echo "📦 2. Extraction de l'ISO..."
rm -rf "$WORK_DIR/iso_root"
mkdir -p "$WORK_DIR/iso_root"
if command -v 7z >/dev/null 2>&1; then
    7z x "$ORIG_ISO" -o"$WORK_DIR/iso_root" -y >/dev/null
else
    xorriso -osirrox on -indev "$ORIG_ISO" -extract / "$WORK_DIR/iso_root" >/dev/null
fi

# 3. Injection du Preseed Serveur (autonome, sans variables VirtualBox)
echo "⚙️ 3. Injection du preseed serveur..."
cp "$PRESEED_SOURCE" "$WORK_DIR/iso_root/preseed.cfg"
sed -i 's/\r$//' "$WORK_DIR/iso_root/preseed.cfg"

if [ -z "${LYUX_SERVER_ADMIN_PASSWORD:-}" ]; then
    LYUX_SERVER_ADMIN_PASSWORD=""
    password_chars='A-Za-z0-9!@#'
    password_len=${#password_chars}
    for ((i = 0; i < 16; i++)); do
        random_byte="$(od -An -N1 -tu1 /dev/urandom | tr -d '[:space:]')"
        LYUX_SERVER_ADMIN_PASSWORD+="${password_chars:random_byte % password_len:1}"
    done
fi
sed -i "s|@@LYUX_SERVER_ADMIN_PASSWORD@@|$LYUX_SERVER_ADMIN_PASSWORD|g" "$WORK_DIR/iso_root/preseed.cfg"
echo "⚠️  Mot de passe système SSH/Console (lyux-admin) : $LYUX_SERVER_ADMIN_PASSWORD"

LYUX_APT_PROXY="${LYUX_APT_PROXY:-}"
sed -i "s|@@LYUX_APT_PROXY@@|$LYUX_APT_PROXY|g" "$WORK_DIR/iso_root/preseed.cfg"

# 4. Embarquement du payload serveur vierge (aucun data/*.json de dev)
echo "🐧 4. Embarquement du socle serveur LyuX (API vierge, Admin UI, Infra)..."
PAYLOAD_DIR="$WORK_DIR/iso_root/lyux-server-payload"
mkdir -p "$PAYLOAD_DIR/lyux-server-infra" "$PAYLOAD_DIR/lyux-server-api" "$PAYLOAD_DIR/apps/admin-ui" "$PAYLOAD_DIR/apps/hub" "$PAYLOAD_DIR/server-scripts"

cp -r "$REPO_ROOT/lyux-server/lyux-server-infra/." "$PAYLOAD_DIR/lyux-server-infra/"
rm -f "$PAYLOAD_DIR/lyux-server-infra/.env"

cp -r "$REPO_ROOT/lyux-server/lyux-server-api/." "$PAYLOAD_DIR/lyux-server-api/"
rm -f "$PAYLOAD_DIR/lyux-server-api/data/admin_state.json" \
      "$PAYLOAD_DIR/lyux-server-api/data/users_state.json" \
      "$PAYLOAD_DIR/lyux-server-api/data/releases_registry.json"
find "$PAYLOAD_DIR/lyux-server-api" -type d \( -name '__pycache__' -o -name '.pytest_cache' \) -exec rm -rf {} +

cp -r "$REPO_ROOT/lyux-server/apps/admin-ui/." "$PAYLOAD_DIR/apps/admin-ui/"
rm -rf "$PAYLOAD_DIR/apps/admin-ui/node_modules" "$PAYLOAD_DIR/apps/admin-ui/dist"
cp -r "$REPO_ROOT/lyux-server/apps/hub/." "$PAYLOAD_DIR/apps/hub/"
cp -r "$REPO_ROOT/os-builder/lyux-iso-builder/server-scripts/." "$PAYLOAD_DIR/server-scripts/"

# Inclure le compose GHCR et le script de mise à jour dans le payload
if [ -f "$REPO_ROOT/lyux-server/lyux-server-infra/docker-compose.ghcr.yml" ]; then
    cp "$REPO_ROOT/lyux-server/lyux-server-infra/docker-compose.ghcr.yml" "$PAYLOAD_DIR/lyux-server-infra/"
fi
if [ -f "$REPO_ROOT/lyux-server/lyux-server-infra/scripts/lyux-update.sh" ]; then
    mkdir -p "$PAYLOAD_DIR/lyux-server-infra/scripts"
    cp "$REPO_ROOT/lyux-server/lyux-server-infra/scripts/lyux-update.sh" "$PAYLOAD_DIR/lyux-server-infra/scripts/"
    chmod +x "$PAYLOAD_DIR/lyux-server-infra/scripts/lyux-update.sh"
    # Lien symbolique dans server-scripts pour l'installation PATH
    cp "$REPO_ROOT/lyux-server/lyux-server-infra/scripts/lyux-update.sh" "$PAYLOAD_DIR/server-scripts/lyux-update.sh"
    chmod +x "$PAYLOAD_DIR/server-scripts/lyux-update.sh"
fi

find "$PAYLOAD_DIR" -type f \( -name '*.sh' -o -name '*.service' \) -exec sed -i 's/\r$//' {} +
find "$PAYLOAD_DIR" -type f -name '*.sh' -exec chmod +x {} +

# 5. Configuration Isolinux (BIOS) & GRUB (UEFI) pour boot automatique
echo "🚀 5. Configuration du démarrage automatique (BIOS & UEFI)..."
if [ -d "$WORK_DIR/iso_root/isolinux" ]; then
    cat << 'EOF' > "$WORK_DIR/iso_root/isolinux/isolinux.cfg"
# LyuX Server Installer
default install
prompt 0
timeout 10

label install
    menu label ^Installer LyuX Server (Appliance Vierge)
    kernel /install.amd/vmlinuz
    append vga=788 initrd=/install.amd/initrd.gz auto=true priority=critical file=/cdrom/preseed.cfg debian-installer/locale=fr_FR.UTF-8 console-setup/layoutcode=fr keyboard-configuration/xkb-keymap=fr --- quiet
EOF
fi

if [ -f "$WORK_DIR/iso_root/boot/grub/grub.cfg" ]; then
    cat << 'EOF' > "$WORK_DIR/iso_root/boot/grub/grub.cfg"
set default="0"
set timeout=1

menuentry 'Installer LyuX Server (Automatique)' {
    set background_color=black
    linux    /install.amd/vmlinuz vga=788 auto=true priority=critical file=/cdrom/preseed.cfg debian-installer/locale=fr_FR.UTF-8 console-setup/layoutcode=fr keyboard-configuration/xkb-keymap=fr --- quiet
    initrd   /install.amd/initrd.gz
}
EOF
fi

# 6. Recompilation de l'ISO Hybride UEFI/BIOS
echo "📀 6. Recompilation de l'image ISO bootable finale..."
xorriso -as mkisofs \
    -r -V "LYUX_SERVER" \
    -J -l -b isolinux/isolinux.bin \
    -c isolinux/boot.cat \
    -no-emul-boot -boot-load-size 4 -boot-info-table \
    -eltorito-alt-boot \
    -e boot/grub/efi.img \
    -no-emul-boot -isohybrid-gpt-basdat \
    -o "$OUTPUT_DIR/$ISO_NAME" \
    "$WORK_DIR/iso_root"
echo "✅ ISO Serveur générée avec succès : $OUTPUT_DIR/$ISO_NAME"
