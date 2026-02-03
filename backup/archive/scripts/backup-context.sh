#!/bin/bash
set -eu

# Script pour lancer le backup d'un contexte avec fichier de configuration
# Usage: ./backup-context.sh ENV_FILE_PATH [ADDITIONAL_PODMAN_OPTIONS]

SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
CONTAINER_DIR="$(dirname "$SCRIPT_DIR")"
IMAGE_NAME="local/duplicati:2.2.0.1_stable_2025-11-09"

# Fonction de parsing TOML simple
parse_toml() {
    local file="$1"
    local section="$2"
    local key="$3"
    
    awk -v section="[$section]" -v key="$key" '
    BEGIN { in_section = 0 }
    $0 ~ "^\\[.*\\]$" { 
        in_section = ($0 == section) 
        next
    }
    in_section && $0 ~ "^" key "[ ]*=" {
        sub("^" key "[ ]*=[ ]*", "")
        gsub(/^"|"$/, "")
        print
        exit
    }
    ' "$file"
}

if [ $# -eq 0 ]; then
    echo "Usage: $0 ENV_FILE_PATH [ADDITIONAL_PODMAN_OPTIONS]"
    echo ""
    echo "ENV_FILE_PATH: Chemin vers le fichier de configuration TOML"
    echo "ADDITIONAL_PODMAN_OPTIONS: Options Podman supplémentaires"
    echo ""
    echo "Le fichier TOML doit contenir les sections:"
    echo "  [duplicati]   - Configuration Duplicati (chemins conteneur)"
    echo "  [host_paths]  - Chemins hôte pour les montages"
    echo ""
    echo "Examples:"
    echo "  $0 /path/to/source1_dir11-env.toml"
    echo "  $0 /path/to/toto-env.toml --interactive"
    exit 1
fi

ENV_FILE="$1"
shift

if [ ! -f "$ENV_FILE" ]; then
    echo "ERREUR: Fichier de configuration '$ENV_FILE' introuvable."
    exit 1
fi

echo "=== Chargement de la configuration depuis $ENV_FILE ==="

# Lire les chemins hôtes depuis le fichier TOML
HOST_PASSPHRASE_FILE=$(parse_toml "$ENV_FILE" "host_paths" "passphrase_file")
HOST_SOURCE_DIR=$(parse_toml "$ENV_FILE" "host_paths" "source_dir")
HOST_BACKUP_DIR=$(parse_toml "$ENV_FILE" "host_paths" "backup_dir")
HOST_CONFIG_DIR=$(parse_toml "$ENV_FILE" "host_paths" "config_dir")

# Vérifier les paramètres obligatoires
if [ -z "$HOST_SOURCE_DIR" ] || [ -z "$HOST_BACKUP_DIR" ]; then
    echo "ERREUR: host_paths.source_dir et host_paths.backup_dir sont obligatoires"
    exit 1
fi

echo "Chemins hôte:"
echo "  - Source: $HOST_SOURCE_DIR"
echo "  - Backup: $HOST_BACKUP_DIR"
echo "  - Config: $HOST_CONFIG_DIR"
echo "  - Passphrase: $HOST_PASSPHRASE_FILE"

# Vérifier si l'image existe
if ! podman image inspect "$IMAGE_NAME" >/dev/null 2>&1; then
    echo "ERREUR: Image Podman '$IMAGE_NAME' introuvable."
    echo "Construisez d'abord l'image avec:"
    echo "  podman build -t $IMAGE_NAME $CONTAINER_DIR"
    exit 1
fi

# Vérifier que les répertoires hôtes existent
if [ ! -d "$HOST_SOURCE_DIR" ]; then
    echo "ERREUR: Répertoire source '$HOST_SOURCE_DIR' introuvable"
    exit 1
fi

# Créer les répertoires de destination s'ils n'existent pas
mkdir -p "$HOST_BACKUP_DIR"
if [ -n "$HOST_CONFIG_DIR" ]; then
    mkdir -p "$HOST_CONFIG_DIR"
fi

# Vérifier le fichier de passphrase
if [ -n "$HOST_PASSPHRASE_FILE" ] && [ ! -f "$HOST_PASSPHRASE_FILE" ]; then
    echo "ATTENTION: Fichier de passphrase '$HOST_PASSPHRASE_FILE' introuvable"
    echo "Le backup continuera sans chiffrement"
fi

echo ""
echo "=== Lancement du backup avec montages de volumes ==="

# Construire la commande Podman avec montages
PODMAN_CMD="podman run --rm"

# Montages obligatoires
PODMAN_CMD="$PODMAN_CMD -v '$HOST_SOURCE_DIR:/duplicati/tests/source1/dir11:ro'"
PODMAN_CMD="$PODMAN_CMD -v '$HOST_BACKUP_DIR:/duplicati/backup'"

# Montages optionnels
if [ -n "$HOST_CONFIG_DIR" ]; then
    PODMAN_CMD="$PODMAN_CMD -v '$HOST_CONFIG_DIR:/duplicati/config'"
fi

if [ -n "$HOST_PASSPHRASE_FILE" ] && [ -f "$HOST_PASSPHRASE_FILE" ]; then
    PODMAN_CMD="$PODMAN_CMD -v '$HOST_PASSPHRASE_FILE:/home/duplicati/secrets/source1_passphrase:ro'"
fi

# Montage du fichier de configuration
PODMAN_CMD="$PODMAN_CMD -v '$ENV_FILE:/tmp/env.toml:ro'"

# Ajouter les options Podman supplémentaires
if [ $# -gt 0 ]; then
    PODMAN_CMD="$PODMAN_CMD $*"
fi

# Ajouter l'image et la commande
PODMAN_CMD="$PODMAN_CMD $IMAGE_NAME backup-context.sh /tmp/env.toml"

echo "Commande: $PODMAN_CMD"
echo ""

# Exécuter le backup
eval exec $PODMAN_CMD

#TODO: ajouter un timestamp par ligne
#ts() { awk '{ print strftime("[%Y-%m-%d %H:%M:%S]"), $0 }'; }
#exec "$DUPLICATI_CLI" "$@" 2>&1 | ts