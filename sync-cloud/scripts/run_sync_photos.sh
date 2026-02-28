#!/bin/bash
# Script de synchronisation cloud -> local et tri photos/vidéos
# Utilise un fichier de contexte pour les paramètres
set -x

set -e

if [ $# -ne 1 ]; then
    echo "Usage: $0 <context_file>"
    exit 1
fi

CONFIG_FILE="$1"
if [ ! -f "$CONFIG_FILE" ]; then
    echo "Fichier de contexte introuvable: $CONFIG_FILE"
    exit 2
fi

IMAGE="${IMAGE:-local/rclone:latest}"
RCLONE_CONFIG="$HOME/.config/rclone/rclone.conf"


# Lecture des paramètres du fichier de contexte (format clé=valeur)
CLOUD_NAME="$(grep '^cloud_name=' "$CONFIG_FILE" | cut -d'=' -f2-)"
CLOUD_SRC="$(grep '^cloud_src=' "$CONFIG_FILE" | cut -d'=' -f2-)"
LOCAL_SYNC="$(grep '^local_sync=' "$CONFIG_FILE" | cut -d'=' -f2-)"
PHOTOS_DIR="$(grep '^photos_dir=' "$CONFIG_FILE" | cut -d'=' -f2-)"
VIDEOS_DIR="$(grep '^videos_dir=' "$CONFIG_FILE" | cut -d'=' -f2-)"
CONTEXTE="$(grep '^contexte=' "$CONFIG_FILE" | cut -d'=' -f2-)"


if [ -z "$CLOUD_NAME" ] || [ -z "$CLOUD_SRC" ] || [ -z "$LOCAL_SYNC" ] || [ -z "$PHOTOS_DIR" ] || [ -z "$VIDEOS_DIR" ] || [ -z "$CONTEXTE" ]; then
    echo "Paramètre manquant dans le fichier de contexte."
    exit 3
fi

# Détermination du répertoire logs (au même niveau que scripts)
SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
LOGS_DIR="$(dirname "$SCRIPT_DIR")/logs"
TIMESTAMP="$(date '+%Y%m%d_%H%M%S')"
LOGFILE="$LOGS_DIR/rclone_sync_${CONTEXTE}_$TIMESTAMP.log"

# Recherche des nouveaux fichiers ajoutés lors de la synchro
# (on suppose que la synchro vient d'être faite, donc on prend les fichiers modifiés récemment)
# Vous pouvez ajuster le critère -mtime selon le besoin

# Ajout du contexte et du timestamp en tête de log
echo "Contexte: $CONTEXTE" > "$LOGFILE"
echo "Timestamp: $TIMESTAMP" >> "$LOGFILE"
echo "--- Rclone BEGIN ---" >> "$LOGFILE"

podman run --rm \
    -v "${RCLONE_CONFIG}:/rclone/config/rclone.conf:ro" \
    -v "$LOCAL_SYNC:$LOCAL_SYNC" \
    -v "$LOGS_DIR:$LOGS_DIR" \
     --userns=keep-id \
     "${IMAGE}" \
     sync "$CLOUD_NAME:$CLOUD_SRC" "$LOCAL_SYNC" \
     --log-file "$LOGFILE.tmp" --log-level INFO

# Ajout de la log rclone après l'entête
cat "$LOGFILE.tmp" >> "$LOGFILE"
rm -f "$LOGFILE.tmp"

echo "--- Rclone END ---" >> "$LOGFILE"

# Extraction des fichiers copiés depuis la log rclone
echo "--- Copy files BEGIN ---" >> "$LOGFILE"
grep 'Copied (new)' "$LOGFILE" | sed -E 's/^.*INFO  : (.*): Copied \(new\)$/\1/' | while read -r relfile; do
    file="$LOCAL_SYNC/$relfile"
    basefile="$(basename "$relfile")"
    ext="${basefile##*.}"
    case "${ext,,}" in
        jpg|jpeg|png|heic|gif|bmp|tiff)
            target="$PHOTOS_DIR/$basefile"
            if [ -e "$target" ]; then
                echo "[PHOTO] $file -> $target [DUPLICATE: non copié]" >> "$LOGFILE"
            else
                cp -u "$file" "$target"
                status=$?
                if [ $status -eq 0 ]; then
                    echo "[PHOTO] $file -> $target [OK]" >> "$LOGFILE"
                else
                    echo "[PHOTO] $file -> $target [FAIL: $status]" >> "$LOGFILE"
                fi
            fi
            ;;
        mp4|mov|avi|mkv|webm|wmv|flv|mpeg|mpg)
            target="$VIDEOS_DIR/$basefile"
            if [ -e "$target" ]; then
                echo "[VIDEO] $file -> $target [DUPLICATE: non copié]" >> "$LOGFILE"
            else
                cp -u "$file" "$target"
                status=$?
                if [ $status -eq 0 ]; then
                    echo "[VIDEO] $file -> $target [OK]" >> "$LOGFILE"
                else
                    echo "[VIDEO] $file -> $target [FAIL: $status]" >> "$LOGFILE"
                fi
            fi
            ;;
        *)
            echo "[UNRECOGNIZED] $file (extension: $ext) -- non copié" >> "$LOGFILE"
            ;;
    esac
done

echo "--- Copy files END ---" >> "$LOGFILE"
