#!/bin/sh
set -eu

# Script de restauration Duplicati
# Usage: restore.sh [options] SOURCE_URL DEST_DIR [FILE_SELECTION]

DUPLICATI_CLI="/opt/duplicati/duplicati-cli"

if [ ! -f "${DUPLICATI_CLI}" ]; then
    echo "ERROR: Duplicati CLI not found at ${DUPLICATI_CLI}"
    exit 2
fi

# Afficher l'aide si aucun argument ou --help
if [ $# -eq 0 ] || [ "$1" = "--help" ] || [ "$1" = "-h" ]; then
    cat << 'EOF'
Usage: restore.sh [OPTIONS] SOURCE_URL DEST_DIR [FILE_SELECTION]

ARGUMENTS:
  SOURCE_URL      URL source de la sauvegarde (ex: file:///backup, s3://bucket/path)
  DEST_DIR        Répertoire de destination pour la restauration
  FILE_SELECTION  Filtres de fichiers à restaurer (optionnel)

OPTIONS:
  --passphrase PASS    Phrase de passe pour le déchiffrement
  --time DATETIME      Date/heure de la version à restaurer (ex: "2024-01-15 10:30:00")
  --version NUMBER     Numéro de version à restaurer (0 = la plus récente)
  --overwrite          Écraser les fichiers existants
  --restore-path PATH  Chemin spécifique dans la sauvegarde à restaurer
  --exclude PATTERN    Motifs d'exclusion (peut être répété)
  --include PATTERN    Motifs d'inclusion (peut être répété)
  --verbose            Mode verbeux
  --dry-run            Simulation (ne fait aucune modification)

EXAMPLES:
  # Restauration simple de la dernière sauvegarde
  restore.sh file:///backup/user /home/user

  # Restauration avec phrase de passe
  restore.sh --passphrase mypass s3://bucket/backup /home/user

  # Restauration d'une version spécifique
  restore.sh --version 2 file:///backup /home/user

  # Restauration à une date donnée
  restore.sh --time "2024-01-15 10:30:00" file:///backup /home/user

  # Restauration de fichiers spécifiques
  restore.sh --include "*.txt" file:///backup /home/user
EOF
    exit 0
fi

# Analyse des options
PASSPHRASE=""
TIME=""
VERSION=""
OVERWRITE=""
RESTORE_PATH=""
EXCLUDES=""
INCLUDES=""
VERBOSE=""
DRY_RUN=""

while [ $# -gt 0 ]; do
    case "$1" in
        --passphrase)
            shift
            PASSPHRASE="$1"
            ;;
        --time)
            shift
            TIME="$1"
            ;;
        --version)
            shift
            VERSION="$1"
            ;;
        --overwrite)
            OVERWRITE="--overwrite"
            ;;
        --restore-path)
            shift
            RESTORE_PATH="$1"
            ;;
        --exclude)
            shift
            EXCLUDES="$EXCLUDES --exclude=\"$1\""
            ;;
        --include)
            shift
            INCLUDES="$INCLUDES --include=\"$1\""
            ;;
        --verbose)
            VERBOSE="--verbose"
            ;;
        --dry-run)
            DRY_RUN="--dry-run"
            ;;
        --*)
            echo "Option inconnue: $1" >&2
            exit 1
            ;;
        *)
            break
            ;;
    esac
    shift
done

# Vérifier les arguments obligatoires
if [ $# -lt 2 ]; then
    echo "ERREUR: SOURCE_URL et DEST_DIR sont obligatoires" >&2
    echo "Utilisez --help pour voir l'aide" >&2
    exit 1
fi

SOURCE_URL="$1"
DEST_DIR="$2"
FILE_SELECTION="${3:-}"

# Créer le répertoire de destination s'il n'existe pas
if [ ! -d "$DEST_DIR" ]; then
    echo "Création du répertoire de destination: $DEST_DIR"
    mkdir -p "$DEST_DIR"
fi

# Construction de la commande Duplicati
DUPLICATI_ARGS="restore \"$SOURCE_URL\" \"$DEST_DIR\""

if [ -n "$FILE_SELECTION" ]; then
    DUPLICATI_ARGS="$DUPLICATI_ARGS \"$FILE_SELECTION\""
fi

if [ -n "$PASSPHRASE" ]; then
    DUPLICATI_ARGS="$DUPLICATI_ARGS --passphrase=\"$PASSPHRASE\""
fi

if [ -n "$TIME" ]; then
    DUPLICATI_ARGS="$DUPLICATI_ARGS --time=\"$TIME\""
fi

if [ -n "$VERSION" ]; then
    DUPLICATI_ARGS="$DUPLICATI_ARGS --version=$VERSION"
fi

if [ -n "$OVERWRITE" ]; then
    DUPLICATI_ARGS="$DUPLICATI_ARGS $OVERWRITE"
fi

if [ -n "$RESTORE_PATH" ]; then
    DUPLICATI_ARGS="$DUPLICATI_ARGS --restore-path=\"$RESTORE_PATH\""
fi

if [ -n "$EXCLUDES" ]; then
    DUPLICATI_ARGS="$DUPLICATI_ARGS $EXCLUDES"
fi

if [ -n "$INCLUDES" ]; then
    DUPLICATI_ARGS="$DUPLICATI_ARGS $INCLUDES"
fi

if [ -n "$VERBOSE" ]; then
    DUPLICATI_ARGS="$DUPLICATI_ARGS $VERBOSE"
fi

if [ -n "$DRY_RUN" ]; then
    DUPLICATI_ARGS="$DUPLICATI_ARGS $DRY_RUN"
fi

# Afficher la commande si en mode verbeux
if [ -n "$VERBOSE" ]; then
    echo "Exécution: $DUPLICATI_CLI $DUPLICATI_ARGS"
fi

# Exécuter la restauration
eval exec "$DUPLICATI_CLI $DUPLICATI_ARGS"
