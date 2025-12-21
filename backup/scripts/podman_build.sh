#!/bin/bash
# Wrapper simple pour construire l'image Duplicati via podman
set -eu

# Vérifier les paramètres
if [ "$#" -ne 1 ]; then
  echo "Usage: $0 <image-version>"
  echo "Example: $0 2.2.0.1_stable_2025-11-09"
  exit 2
fi

# Variables de configuration
IMAGE_TAG="local/duplicati:$1"
DOCKERFILE_DIR="${DOCKERFILE_DIR:-/home/nicolas/Workspace/code/github/intra-cnsidonie/mco-tools/backup/.cicd/docker}"

# Vérifier que le répertoire du Dockerfile existe
if [ ! -d "$DOCKERFILE_DIR" ]; then
  echo "Erreur: Le répertoire du Dockerfile n'existe pas: $DOCKERFILE_DIR"
  exit 1
fi

# Construire l'image
echo "Construction de l'image $IMAGE_TAG depuis $DOCKERFILE_DIR..."
echo "Version Duplicati: $1"
podman build -t "$IMAGE_TAG" --build-arg "DUPLICATI_VERSION=$1" "$DOCKERFILE_DIR"

echo "Image $IMAGE_TAG construite avec succès."

# Proposer de tagger en latest
echo ""
read -p "Voulez-vous tagger cette image en latest ? (o/N) " -n 1 -r
echo ""
if [[ $REPLY =~ ^[Oo]$ ]]; then
    LATEST_TAG="local/duplicati:latest"
    
    # Vérifier si latest existe déjà
    if podman image exists "$LATEST_TAG" 2>/dev/null; then
        echo "Avertissement: L'image $LATEST_TAG existe déjà."
        read -p "Voulez-vous l'écraser ? (o/N) " -n 1 -r
        echo ""
        if [[ $REPLY =~ ^[Oo]$ ]]; then
            podman tag "$IMAGE_TAG" "$LATEST_TAG"
            echo "✓ Image taguée en $LATEST_TAG (écrasement de l'ancienne version)"
        else
            echo "Tag latest annulé."
        fi
    else
        podman tag "$IMAGE_TAG" "$LATEST_TAG"
        echo "✓ Image taguée en $LATEST_TAG"
    fi
else
    echo "Tag latest ignoré."
fi