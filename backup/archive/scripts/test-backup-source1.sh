#!/bin/bash
set -eu

# Script de test pour le backup source1_dir11
# Lance le backup avec les montages de test appropriés

SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
CONTAINER_DIR="$(dirname "$SCRIPT_DIR")"
BACKUP_DIR="$(dirname "$CONTAINER_DIR")"
IMAGE_NAME="local/duplicati:2.2.0.1_stable_2025-11-09"

echo "=== Test de backup pour source1_dir11 ==="

# Vérifier si l'image existe
if ! podman image inspect "$IMAGE_NAME" >/dev/null 2>&1; then
    echo "ERREUR: Image Podman '$IMAGE_NAME' introuvable."
    echo "Construisez d'abord l'image avec:"
    echo "  podman build -t $IMAGE_NAME $CONTAINER_DIR"
    exit 1
fi

# Créer les répertoires de test si nécessaire
TEST_DATA_DIR="$BACKUP_DIR/tests/source1/dir11"
TEST_BACKUP_DIR="$BACKUP_DIR/tests/backup"
TEST_SECRETS_DIR="$BACKUP_DIR/tests/secrets"

mkdir -p "$TEST_DATA_DIR"
mkdir -p "$TEST_BACKUP_DIR" 
mkdir -p "$TEST_SECRETS_DIR"

# Créer des données de test si le répertoire est vide
if [ ! "$(ls -A "$TEST_DATA_DIR")" ]; then
    echo "Création de données de test dans $TEST_DATA_DIR"
    echo "Fichier de test créé le $(date)" > "$TEST_DATA_DIR/file1.txt"
    echo "Contenu de test pour la sauvegarde" > "$TEST_DATA_DIR/test_data.txt"
fi

# Créer un fichier secret de test si il n'existe pas
if [ ! -f "$TEST_SECRETS_DIR/source1_passphrase" ]; then
    echo "Création du fichier secret de test"
    echo "MaPassphraseTrèsSecrète_Source1_Test" > "$TEST_SECRETS_DIR/source1_passphrase"
    chmod 600 "$TEST_SECRETS_DIR/source1_passphrase"
fi

echo "Répertoires de test:"
echo "  - Données source: $TEST_DATA_DIR"
echo "  - Sauvegarde: $TEST_BACKUP_DIR"
echo "  - Secrets: $TEST_SECRETS_DIR"
echo ""

# Construire et exécuter la commande Podman
PODMAN_CMD="podman run --rm \\
    -v '$TEST_DATA_DIR:/duplicati/tests/source1/dir11:ro' \\
    -v '$TEST_BACKUP_DIR:/duplicati/backup' \\
    -v '$TEST_SECRETS_DIR:/home/duplicati/secrets:ro' \\
    $IMAGE_NAME backup source1_dir11"

echo "Commande Podman:"
echo "$PODMAN_CMD"
echo ""

# Exécuter le test
echo "=== Démarrage du backup de test ==="
podman run --rm \\
    -v "$TEST_DATA_DIR:/duplicati/tests/source1/dir11:ro" \\
    -v "$TEST_BACKUP_DIR:/duplicati/backup" \\
    -v "$TEST_SECRETS_DIR:/home/duplicati/secrets:ro" \\
    "$IMAGE_NAME" backup source1_dir11

echo ""
echo "=== Test terminé ==="
echo "Vérifiez les résultats dans: $TEST_BACKUP_DIR"
