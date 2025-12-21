#!/bin/bash
set -eu

# Script pour lancer le restore d'un contexte spécifique
# Usage: ./restore-context.sh CONTEXT_NAME [PODMAN_OPTIONS]

SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
CONTAINER_DIR="$(dirname "$SCRIPT_DIR")"
IMAGE_NAME="local/duplicati:2.2.0.1_stable_2025-11-09"

if [ $# -eq 0 ]; then
    echo "Usage: $0 CONTEXT_NAME [PODMAN_OPTIONS]"
    echo ""
    echo "CONTEXT_NAME: Nom du contexte à restaurer (ex: source1_dir11)"
    echo "PODMAN_OPTIONS: Options Podman supplémentaires (ex: -v /path:/mount)"
    echo ""
    echo "Examples:"
    echo "  $0 source1_dir11"
    echo "  $0 toto -v /my/secrets:/home/duplicati/secrets:ro -v /restore:/restore"
    echo ""
    echo "Note: Pour le restore, vous devez généralement monter:"
    echo "  - Les secrets: -v /path/to/secrets:/home/duplicati/secrets:ro"
    echo "  - Le répertoire de destination: -v /path/to/restore:/restore"
    exit 1
fi

CONTEXT_NAME="$1"
shift

echo "=== Lancement du restore pour le contexte: $CONTEXT_NAME ==="

# Vérifier si l'image existe
if ! podman image inspect "$IMAGE_NAME" >/dev/null 2>&1; then
    echo "ERREUR: Image Podman '$IMAGE_NAME' introuvable."
    echo "Construisez d'abord l'image avec:"
    echo "  podman build -t $IMAGE_NAME $CONTAINER_DIR"
    exit 1
fi

# Construire la commande Podman
PODMAN_CMD="podman run --rm"

# Ajouter les options Podman supplémentaires passées en paramètre
if [ $# -gt 0 ]; then
    PODMAN_CMD="$PODMAN_CMD $*"
fi

# Ajouter l'image et la commande
PODMAN_CMD="$PODMAN_CMD $IMAGE_NAME restore $CONTEXT_NAME"

echo "Commande: $PODMAN_CMD"
echo ""

# Exécuter le restore
exec $PODMAN_CMD
