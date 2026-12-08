#!/usr/bin/env bash
# ==============================================================================
# Point d'entrée unifié pour la construction et vérification des ISO LyuX.
# Usage : ./build-all.sh <commande> [args...]
# Commandes :
#   iso             Compile l'ISO installateur de base (build-iso.sh)
#   client          Compile l'ISO Client Debian 13 + KDE + Enrôlement (build-client-iso.sh)
#   server          Compile l'ISO Serveur Appliance Debian 13 (build-server-iso.sh)
#   autonomous      Compile l'ISO autonome directe (build-autonomous-iso.sh)
#   overlay         Recompile l'overlay live de l'ISO autonome (create-overlay-iso.sh)
#   capture-master  Capture l'image système Master depuis un poste (capture-master.sh)
#   verify-client   Vérifie l'ISO client générée (verify-client-iso.sh [iso])
#   all             Compile client + server + verify-client
# ==============================================================================
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
CMD="${1:-help}"
shift || true

case "$CMD" in
    iso)
        exec bash "$SCRIPT_DIR/build-iso.sh" "$@"
        ;;
    client)
        exec bash "$SCRIPT_DIR/build-client-iso.sh" "$@"
        ;;
    server)
        exec bash "$SCRIPT_DIR/build-server-iso.sh" "$@"
        ;;
    autonomous)
        exec bash "$SCRIPT_DIR/build-autonomous-iso.sh" "$@"
        ;;
    overlay)
        exec bash "$SCRIPT_DIR/create-overlay-iso.sh" "$@"
        ;;
    capture-master)
        exec bash "$SCRIPT_DIR/capture-master.sh" "$@"
        ;;
    verify-client)
        exec bash "$SCRIPT_DIR/verify-client-iso.sh" "$@"
        ;;
    all)
        bash "$SCRIPT_DIR/build-client-iso.sh" "$@"
        bash "$SCRIPT_DIR/build-server-iso.sh" "$@"
        bash "$SCRIPT_DIR/verify-client-iso.sh"
        ;;
    help|-h|--help|*)
        sed -n '2,16p' "$0" | sed 's/^# \?//'
        exit 0
        ;;
esac
