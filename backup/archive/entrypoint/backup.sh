#!/bin/sh
set -eu

# Script de sauvegarde Duplicati simplifié
# Appelé depuis run_backup.sh qui parse le TOML et passe les paramètres nécessaires
# Usage: backup.sh DEST_URL SOURCE_DIR [EXTRA_ARGS...]

DUPLICATI_CLI="/opt/duplicati/duplicati-cli"

if [ ! -f "${DUPLICATI_CLI}" ]; then
    echo "ERROR: Duplicati CLI not found at ${DUPLICATI_CLI}"
    exit 2
fi

# Afficher l'aide si aucun argument ou --help
if [ $# -eq 0 ] || [ "$1" = "--help" ] || [ "$1" = "-h" ]; then
    cat << 'EOF'
Usage: backup.sh DEST_URL SOURCE_DIR [EXTRA_ARGS...]

ARGUMENTS:
  DEST_URL        URL de destination (ex: file:///duplicati/data/backup_name)
  SOURCE_DIR      Répertoire source à sauvegarder (ex: /source)
  EXTRA_ARGS      Arguments supplémentaires pour Duplicati CLI (optionnel)

ENVIRONMENT VARIABLES:
  DUPLICATI_PASSPHRASE  Phrase de passe pour le chiffrement (recommandé)

EXAMPLES:
  # Sauvegarde avec passphrase via variable d'env
  export DUPLICATI_PASSPHRASE="mypassword"
  backup.sh file:///duplicati/data/mybackup /source --encryption-module=aes

  # Sauvegarde avec arguments supplémentaires
  backup.sh file:///duplicati/data/mybackup /source \
    --encryption-module=aes \
    --dblock-size=50MB \
    --zip-compression-level=6

NOTE:
  Ce script est conçu pour être appelé depuis run_backup.sh qui parse
  le fichier TOML et configure tous les montages et variables nécessaires.
EOF
    exit 0
fi

# Vérifier les arguments obligatoires
if [ $# -lt 2 ]; then
    echo "ERREUR: DEST_URL et SOURCE_DIR sont obligatoires" >&2
    echo "Utilisez --help pour voir l'aide" >&2
    exit 1
fi

DEST_URL="$1"
SOURCE_DIR="$2"
PODMAN_SECRET="$3"
shift 3
EXTRA_ARGS="$@"

# Vérifier que le répertoire source existe
if [ ! -d "$SOURCE_DIR" ]; then
    echo "ERREUR: Le répertoire source '$SOURCE_DIR' n'existe pas" >&2
    exit 1
fi

# Construction de la commande Duplicati
# La passphrase est gérée via DUPLICATI_PASSPHRASE ou passée dans EXTRA_ARGS
echo "Démarrage du backup: $DEST_URL <- $SOURCE_DIR"

exec "$DUPLICATI_CLI" backup "$DEST_URL" "$SOURCE_DIR" --passphrase=$(cat /run/secrets/${PODMAN_SECRET}) $EXTRA_ARGS
