#!/usr/bin/env bash
set -euo pipefail

MARKER="/var/lib/lyux/admin-created.done"
if [ -f "$MARKER" ]; then
    exit 0
fi

mkdir -p /var/lib/lyux

# Attendre brièvement qu'une IP réseau soit attribuée (max 15s)
for _ in $(seq 1 15); do
    IP_CHECK="$(ip -4 -o addr show scope global 2>/dev/null | awk '{print $4}' | cut -d/ -f1 | head -n1 || true)"
    if [ -n "$IP_CHECK" ]; then
        break
    fi
    sleep 1
done

clear >/dev/tty1 2>/dev/null || true
echo "========================================================================"
echo "  Bienvenue sur LyuX Server — Configuration initiale du système"
echo "========================================================================"
echo ""
echo "  Aucun compte administrateur système n'est configuré par défaut."
echo "  Veuillez créer votre compte administrateur local (accès console/sudo)."
echo ""

while true; do
    read -r -p "Nom d'utilisateur administrateur : " ADMIN_USER
    if [[ "$ADMIN_USER" =~ ^[a-z_][a-z0-9_-]{0,31}$ ]] && [ "$ADMIN_USER" != "root" ]; then
        break
    fi
    echo "Nom invalide (minuscules, chiffres, _ ou -, sans espace, différent de root)."
done

while true; do
    read -r -s -p "Mot de passe : " PASS1
    echo ""
    read -r -s -p "Confirmer le mot de passe : " PASS2
    echo ""
    if [ -z "$PASS1" ]; then
        echo "Le mot de passe ne peut pas être vide."
    elif [ "$PASS1" != "$PASS2" ]; then
        echo "Les mots de passe ne correspondent pas."
    else
        break
    fi
done

if ! id "$ADMIN_USER" >/dev/null 2>&1; then
    useradd -m -s /bin/bash -G sudo,docker "$ADMIN_USER"
else
    usermod -aG sudo,docker "$ADMIN_USER"
fi

echo "${ADMIN_USER}:${PASS1}" | chpasswd
passwd -u "$ADMIN_USER" >/dev/null 2>&1 || true

touch "$MARKER"
/usr/local/bin/lyux-update-issue.sh || true

echo ""
echo "✅ Compte '${ADMIN_USER}' créé avec succès."
echo "   Vous pouvez maintenant vous connecter sur la console ou ouvrir l'Admin UI."
sleep 2
