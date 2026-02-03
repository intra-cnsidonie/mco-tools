#!/bin/sh
set -eu

# Entrypoint pour rclone sync
# Appelle rclone directement

RCLONE_CMD="/opt/rclone/rclone"

if [ ! -f "${RCLONE_CMD}" ]; then
    echo "ERROR: rclone not found at ${RCLONE_CMD}."
    exit 2
fi

# Fonction d'aide globale
show_help() {
    cat << 'EOF'
Rclone Sync Container - Entrypoint

USAGE:
    podman run <image> [COMMAND] [ARGS...]

MODES D'UTILISATION:

1. Appel direct rclone:
   podman run <image> sync /source remote:path [OPTIONS...]
   podman run <image> copy /source remote:path [OPTIONS...]
   podman run <image> ls remote:path

2. Aide:
   podman run <image> help
   podman run <image> --help
   podman run <image> version

EXAMPLES:
    # Sync direct
    podman run -v /path/to/source:/rclone/data:ro \
               -v ~/.config/rclone/rclone.conf:/rclone/config/rclone.conf:ro \
               <image> sync /rclone/data remote:backup

VARIABLES D'ENVIRONNEMENT:
    RCLONE_CONFIG    - Chemin vers le fichier de configuration rclone
                       (défaut: /rclone/config/rclone.conf)

NOTE:
    Le fichier de configuration rclone doit être monté dans /rclone/config/
    Les données source doivent être montées dans /rclone/data/ ou autre répertoire de votre choix
EOF
}

# Traitement des commandes
if [ $# -eq 0 ]; then
    show_help
    exit 0
fi

case "$1" in
    help|--help|-h)
        show_help
        exit 0
        ;;
    version|--version|-v)
        exec "$RCLONE_CMD" version
        ;;
    *)
        # Toutes les commandes sont passées directement à rclone
        exec "$RCLONE_CMD" "$@"
        ;;
esac
