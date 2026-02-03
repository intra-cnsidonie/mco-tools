#!/bin/sh
set -eu

# Entrypoint simplifié pour Duplicati
# L'entrypoint délègue au script approprié ou appelle Duplicati CLI directement

DUPLICATI_CLI="/opt/duplicati/duplicati-cli"
SCRIPTS_DIR="/usr/local/scripts"

if [ ! -f "${DUPLICATI_CLI}" ]; then
    echo "ERROR: Duplicati CLI not found at ${DUPLICATI_CLI}."
    echo "Set DUPLICATI_ASSET_URL build-arg to a valid release archive if needed."
    exit 2
fi

# Vérifier la présence de la variable PODMAN_SECRET
if [ -z "${PODMAN_SECRET:-}" ]; then
    OPTION_PASSPHRASE=""
else
    OPTION_PASSPHRASE="--passphrase=$(cat /run/secrets/${PODMAN_SECRET})"
fi

# Fonction d'aide globale
show_help() {
    cat << 'EOF'
Duplicati Container - Entrypoint simplifié

USAGE:
    podman run <image> [COMMAND] [ARGS...]

MODES D'UTILISATION:

1. Appel direct Duplicati CLI:
   podman run <image> backup "file:///backup" "/source" [OPTIONS...]
   podman run <image> restore "file:///backup" "/dest" [OPTIONS...]
   
2. Via script helper (si disponible):
   podman run <image> backup.sh DEST_URL SOURCE_DIR [EXTRA_ARGS...]
   podman run <image> restore.sh SOURCE_URL DEST_DIR [EXTRA_ARGS...]

3. Aide:
   podman run <image> help
   podman run <image> --help

EXAMPLES:
    # Backup direct
    podman run <image> backup "file:///backup/mydata" "/source" \
      --encryption-module=aes --passphrase="secret"
    
    # Via script simplifié
    podman run <image> backup.sh "file:///backup/mydata" "/source" \
      --encryption-module=aes --passphrase="secret"

NOTE:
    L'usage recommandé est d'utiliser run_backup.sh qui parse le fichier TOML
    et configure tous les montages et variables d'environnement nécessaires.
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
    backup.sh|restore.sh)
        # Appel à un script helper spécifique
        SCRIPT_NAME="$1"
        shift
        if [ -f "${SCRIPTS_DIR}/${SCRIPT_NAME}" ]; then
            exec "${SCRIPTS_DIR}/${SCRIPT_NAME}" "$@"
        else
            echo "ERROR: Script ${SCRIPT_NAME} not found in ${SCRIPTS_DIR}" >&2
            exit 1
        fi
        ;;
    *)
        # Toutes les autres commandes sont passées directement à Duplicati CLI
        # De plus, on passe la passphrase via le secret --> il n'est pas possible autrement
        # d'utiliser l'option passphrase-file avec cette cli duplicati
        exec "$DUPLICATI_CLI" "$@" "--passphrase=$(cat /run/secrets/${PODMAN_SECRET})"
        ;;
esac
