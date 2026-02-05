#!/bin/bash
# Wrapper simple pour exécuter un backup via podman (non persistant)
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

with open('$TOML_FILE', 'rb') as f:
    data = tomllib.load(f)

backup_name = data['general']['BACKUP_NAME']
log_dir = data['general'].get('LOG_DIR', '')
backup_tmp = data['general'].get('BACKUP_TMP', '')
duplicati_config = data['duplicati']['DUPLICATI_CONFIG']
source_dir = data['duplicati']['SOURCE_DIR']
backup_dir = data['duplicati']['BACKUP_DIR']
podman_secret = data['duplicati']['PODMAN_SECRET'].replace('\${BACKUP_NAME}', backup_name)
extra_args = data['duplicati'].get('EXTRA_ARGS', [])
if isinstance(extra_args, list):
    extra_args = ' '.join(extra_args)
else:
    extra_args = str(extra_args)

print(f"DUPLICATI_CONFIG={duplicati_config}")
print(f"BACKUP_NAME={backup_name}")
print(f"SOURCE_DIR={source_dir}")
print(f"BACKUP_DIR={backup_dir}")
print(f"PODMAN_SECRET={podman_secret}")
print(f"EXTRA_ARGS={extra_args}")
print(f"LOG_DIR={log_dir}")
print(f"BACKUP_TMP={backup_tmp}")
EOF
)

# Extract variables
DUPLICATI_CONFIG=$(echo "$PARSED_DATA" | grep '^DUPLICATI_CONFIG=' | cut -d'=' -f2-)
BACKUP_NAME=$(echo "$PARSED_DATA" | grep '^BACKUP_NAME=' | cut -d'=' -f2-)
SOURCE_DIR=$(echo "$PARSED_DATA" | grep '^SOURCE_DIR=' | cut -d'=' -f2-)
BACKUP_DIR=$(echo "$PARSED_DATA" | grep '^BACKUP_DIR=' | cut -d'=' -f2-)
PODMAN_SECRET=$(echo "$PARSED_DATA" | grep '^PODMAN_SECRET=' | cut -d'=' -f2-)
EXTRA_ARGS=$(echo "$PARSED_DATA" | grep '^EXTRA_ARGS=' | cut -d'=' -f2-)
LOG_DIR=$(echo "$PARSED_DATA" | grep '^LOG_DIR=' | cut -d'=' -f2-)
BACKUP_TMP=$(echo "$PARSED_DATA" | grep '^BACKUP_TMP=' | cut -d'=' -f2-)
# Additional options from TOML or env
EXTRA_ARGS="${EXTRA_ARGS} ${DUPLICATI_OPTS:-}"
IMAGE="${IMAGE:-local/duplicati:latest}"

# Tester l'existence du secret podman
if ! podman secret inspect "$PODMAN_SECRET" >/dev/null 2>&1; then
  echo "Erreur: Le secret podman '${PODMAN_SECRET}' n'existe pas. Veuillez le créer avec 'create_podman_secret.sh'."
  exit 1
fi

# Préparer le fichier de logs si LOG_DIR est défini
if [ -n "$LOG_DIR" ]; then
    mkdir -p "$LOG_DIR"
    LOG_FILE="$LOG_DIR/backup_${BACKUP_NAME}_$(date +'%Y%m%d_%H%M%S').log"
    echo "Les logs seront enregistrés dans: $LOG_FILE"
    # Rediriger stdout et stderr vers le fichier de log et vers la console
    exec > >(tee -a "$LOG_FILE")
    exec 2>&1
fi

echo "=== Démarrage du backup via podman ==="
echo "Backup Name: $BACKUP_NAME"
# Exécuter configuration: monter passphrase via fichier local (/run/secrets ou similar)
# Forward any extra Duplicati CLI options
mkdir -p $BACKUP_DIR
mkdir -p $DUPLICATI_CONFIG/$BACKUP_NAME
podman run --rm \
  -v "${SOURCE_DIR}:/source:ro" \
  -v "${BACKUP_DIR}:/duplicati/data" \
  -v "${DUPLICATI_CONFIG}/${BACKUP_NAME}:/duplicati/config:U" \
  --secret "${PODMAN_SECRET},type=mount,target=/run/secrets/${PODMAN_SECRET}" \
  --env PODMAN_SECRET="${PODMAN_SECRET}" \
  --userns=keep-id \
  -v "${BACKUP_TMP}:/tmp" \
  "${IMAGE}" \
  backup "file:///duplicati/data/${BACKUP_NAME}" /source --encryption-module=aes ${EXTRA_ARGS}

#TODO: 
# - passer la passphrase via variable d’environnement ; à voir comment avec un podman secret (idéalement)
# - ajouter readonly au conteneur pour le rendre immuable et monter explicitement les répertoires en écriture
# - ajouter security-opt pour empêcher l’escalade de privilèges
# - ajouter un label pour identifier le backup
# - ajouter pull=never ou pull=missing
# never : Podman n’essaie jamais de tirer l’image depuis un registre && Si l’image n’existe pas localement, la commande échoue immédiatement
# missing : Podman essaie de tirer l’image uniquement si elle n’existe pas localement
#podman run --rm \
#  --pull=never \
#  --read-only \
#  --security-opt=no-new-privileges \
#  -v "${SOURCE_DIR}:/source:ro" \
#  -v "${BACKUP_DIR}:/duplicati/data:U,rw" \
#  -v "${DUPLICATI_CONFIG}/${BACKUP_NAME}:/duplicati/config:U,rw" \
#  --userns=keep-id \
#  --tmpfs /tmp:rw,size=64M \
#  --env DUPLICATI_PASSPHRASE="$(cat ${PASSPHRASE_FILE})" \
#  --label "duplicati.backup=${BACKUP_NAME}" \
#  "${IMAGE}" \
#  backup "file:///duplicati/data/${BACKUP_NAME}" /source \
#  --encryption-module=aes \
#  --passphrase="${DUPLICATI_PASSPHRASE}" \
#  ${EXTRA_ARGS}

#TODO: rediriger les logs
#  > "${LOG_DIR}/${BACKUP_NAME}/backup_$(date +'%Y%m%d_%H%M%S').log" 2>&1