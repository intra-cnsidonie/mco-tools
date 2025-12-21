#!/bin/bash
# Script pour synchroniser des fichiers vers le cloud via rclone (multicloud)
set -eu

if [ "$#" -ne 1 ]; then
  echo "Usage: $0 <toml-file>"
  echo "Example: $0 /path/to/source1_dir11-env.toml"
  exit 2
fi

TOML_FILE="$1"

# Parse TOML file using Python
PARSED_DATA=$(python3 <<EOF
import tomllib
import os
import json

with open('$TOML_FILE', 'rb') as f:
    data = tomllib.load(f)

# Vérifier la présence de la configuration rclone
if 'rclone' not in data:
    print("ERROR: No rclone configuration found in TOML file")
    exit(1)

backup_name = data['general']['BACKUP_NAME']
log_dir = data['general'].get('LOG_DIR', '')
rclone_config = data['rclone']

# Variables générales rclone
source_dir = rclone_config.get('SOURCE_DIR', '').replace('\${BACKUP_NAME}', backup_name)
opt_transfers = rclone_config.get('OPT_TRANSFERS', 4)
opt_checkers = rclone_config.get('OPT_CHECKERS', 8)
opt_tpslimit = rclone_config.get('OPT_TPSLIMIT', 10)
extra_flags = rclone_config.get('EXTRA_FLAGS', '')
clouds = rclone_config.get('CLOUDS', [])

# Afficher les variables générales
print(f"BACKUP_NAME={backup_name}")
print(f"SOURCE_DIR={source_dir}")
print(f"OPT_TRANSFERS={opt_transfers}")
print(f"OPT_CHECKERS={opt_checkers}")
print(f"OPT_TPSLIMIT={opt_tpslimit}")
print(f"EXTRA_FLAGS={extra_flags}")
print(f"CLOUDS={','.join(clouds)}")
print(f"LOG_DIR={log_dir}")

# Extraire les configurations par cloud
for cloud in clouds:
    if cloud in rclone_config:
        cloud_config = rclone_config[cloud]
        remote_path = cloud_config.get('REMOTE_PATH', '').replace('\${BACKUP_NAME}', backup_name)
        print(f"CLOUD_{cloud.upper()}_REMOTE={remote_path}")
EOF
)

# Vérifier les erreurs
if echo "$PARSED_DATA" | grep -q '^ERROR:'; then
    echo "$PARSED_DATA"
    exit 1
fi

# Extraire les variables
BACKUP_NAME=$(echo "$PARSED_DATA" | grep '^BACKUP_NAME=' | cut -d'=' -f2-)
SOURCE_DIR=$(echo "$PARSED_DATA" | grep '^SOURCE_DIR=' | cut -d'=' -f2-)
TRANSFERS=$(echo "$PARSED_DATA" | grep '^OPT_TRANSFERS=' | cut -d'=' -f2-)
CHECKERS=$(echo "$PARSED_DATA" | grep '^OPT_CHECKERS=' | cut -d'=' -f2-)
TPSLIMIT=$(echo "$PARSED_DATA" | grep '^OPT_TPSLIMIT=' | cut -d'=' -f2-)
EXTRA_FLAGS=$(echo "$PARSED_DATA" | grep '^EXTRA_FLAGS=' | cut -d'=' -f2-)
CLOUDS=$(echo "$PARSED_DATA" | grep '^CLOUDS=' | cut -d'=' -f2-)
LOG_DIR=$(echo "$PARSED_DATA" | grep '^LOG_DIR=' | cut -d'=' -f2-)

# Vérifier que le répertoire source existe
if [ ! -d "$SOURCE_DIR" ]; then
    echo "Erreur: Le répertoire source '$SOURCE_DIR' n'existe pas."
    exit 1
fi

# Vérifier la présence du fichier de configuration rclone
RCLONE_CONFIG="${HOME}/.config/rclone/rclone.conf"
if [ ! -f "$RCLONE_CONFIG" ]; then
    echo "Erreur: Le fichier de configuration rclone '$RCLONE_CONFIG' n'existe pas."
    echo "Veuillez configurer rclone avec 'rclone config'."
    exit 1
fi

# Configuration podman
IMAGE="${IMAGE:-local/rclone:latest}"

# Préparer le fichier de logs si LOG_DIR est défini
if [ -n "$LOG_DIR" ]; then
    mkdir -p "$LOG_DIR"
    LOG_FILE="$LOG_DIR/sync-cloud_${BACKUP_NAME}_$(date +'%Y%m%d_%H%M%S').log"
    echo "Les logs seront enregistrés dans: $LOG_FILE"
    # Rediriger stdout et stderr vers le fichier de log et vers la console
    exec > >(tee -a "$LOG_FILE")
    exec 2>&1
fi

echo "=== Démarrage de la synchronisation rclone ==="
echo "Backup Name: $BACKUP_NAME"
echo "Source Directory: $SOURCE_DIR"
echo "Clouds: $CLOUDS"
echo "Transfers: $TRANSFERS"
echo "Checkers: $CHECKERS"
echo "TPS Limit: $TPSLIMIT"
echo ""

# Parcourir chaque cloud configuré
IFS=',' read -ra CLOUD_ARRAY <<< "$CLOUDS"
for cloud in "${CLOUD_ARRAY[@]}"; do
    cloud_upper=$(echo "$cloud" | tr '[:lower:]' '[:upper:]')
    REMOTE_PATH=$(echo "$PARSED_DATA" | grep "^CLOUD_${cloud_upper}_REMOTE=" | cut -d'=' -f2-)
    BACKUP_DIR="${REMOTE_PATH}_deleted/$(date +%F)"
    
    if [ -z "$REMOTE_PATH" ]; then
        echo "Avertissement: Pas de REMOTE_PATH configuré pour le cloud '$cloud', ignoré."
        continue
    fi
    
    echo "--- Synchronisation vers $cloud ---"
    echo "Remote Path: $REMOTE_PATH"
    
    # Exécuter la commande rclone sync via podman
    if podman run --rm \
        -v "${SOURCE_DIR}:/rclone/data:ro" \
        -v "${RCLONE_CONFIG}:/rclone/config/rclone.conf:ro" \
        "${IMAGE}" \
        sync /rclone/data "$REMOTE_PATH" \
        --size-only \
        --backup-dir "$BACKUP_DIR" \
        --transfers "${TRANSFERS:-4}" \
        --checkers "${CHECKERS:-8}" \
        --tpslimit "${TPSLIMIT:-10}" \
        ${EXTRA_FLAGS}; then
        echo "✓ Synchronisation vers $cloud réussie"
    else
        echo "✗ Erreur lors de la synchronisation vers $cloud"
        exit 1
    fi
    echo ""
done

echo "=== Synchronisation terminée avec succès ==="
