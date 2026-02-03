#!/bin/bash
# Wrapper simple pour restaurer un backup complet via podman (non persistant)
set -eu

if [ "$#" -ne 2 ]; then
  echo "Usage: $0 <backup-directory> <restore-destination>"
  echo ""
  echo "Arguments:"
  echo "  <backup-directory>      Répertoire contenant les fichiers de backup Duplicati"
  echo "  <restore-destination>   Répertoire de destination pour les fichiers restaurés"
  echo ""
  echo "Example: $0 /path/to/backup/source1_dir11 /path/to/restore/destination"
  echo ""
  echo "Note: La passphrase sera demandée de manière interactive."
  exit 2
fi

BACKUP_DIR="$1"
RESTORE_DEST="$2"

# Variables d'environnement optionnelles
IMAGE="${IMAGE:-local/duplicati_ubi10:2.2.0.1_stable_2025-11-09}"
EXTRA_ARGS="${DUPLICATI_OPTS:-}"

# Vérifier que le répertoire de backup existe
if [ ! -d "$BACKUP_DIR" ]; then
  echo "Erreur: Le répertoire de backup '$BACKUP_DIR' n'existe pas"
  exit 1
fi

# Vérifier qu'il y a des fichiers de backup
if [ -z "$(ls -A "$BACKUP_DIR")" ]; then
  echo "Erreur: Le répertoire de backup '$BACKUP_DIR' est vide"
  exit 1
fi

# Créer le répertoire de destination s'il n'existe pas
mkdir -p "$RESTORE_DEST"

echo "=== Restauration complète depuis le backup ==="
echo "Source: $BACKUP_DIR"
echo "Destination: $RESTORE_DEST"
echo ""

# Demander la passphrase de manière sécurisée
echo -n "Entrez la passphrase de chiffrement: "
read -s PASSPHRASE
echo ""

if [ -z "$PASSPHRASE" ]; then
  echo "Erreur: La passphrase ne peut pas être vide"
  exit 1
fi

echo ""
echo "Démarrage de la restauration..."
echo ""

mkdir -p "${RESTORE_DEST}/files"
mkdir -p "${RESTORE_DEST}/config"

# Créer un fichier temporaire sécurisé pour la passphrase
PASSPHRASE_FILE=$(mktemp)
chmod 600 "$PASSPHRASE_FILE"
echo "$PASSPHRASE" > "$PASSPHRASE_FILE"

# Fonction de nettoyage
cleanup() {
  if [ -f "$PASSPHRASE_FILE" ]; then
    rm -f "$PASSPHRASE_FILE"
  fi
}
trap cleanup EXIT INT TERM

# Exécuter la restauration complète
# Utiliser sh -c pour lire le fichier de passphrase et l'injecter dans la commande
# Important: spécifier "*" pour restaurer tous les fichiers
# --restore-path=/ pour ignorer le préfixe du chemin source et restaurer directement
podman run --rm \
  -v "${BACKUP_DIR}:/duplicati/data:ro" \
  -v "${RESTORE_DEST}/files:/restore:U" \
  -v "${PASSPHRASE_FILE}:/run/secrets/passphrase:ro" \
  -v "${RESTORE_DEST}/config:/duplicati/config:U" \
  --userns=keep-id \
  --tmpfs /tmp:rw,size=64M \
  --entrypoint /bin/sh \
  "${IMAGE}" \
  -c '/opt/duplicati/duplicati-cli restore "file:///duplicati/data" /restore "*" --encryption-module=aes --passphrase="$(cat /run/secrets/passphrase)" --overwrite=true --dbpath=/duplicati/config --restore-path=/restore '"${EXTRA_ARGS}"

echo ""
echo "=== Restauration terminée ==="
echo "Les fichiers ont été restaurés dans: ${RESTORE_DEST}"
echo ""
echo "Pour vérifier:"
echo "  ls -la '${RESTORE_DEST}/files'"

# Nettoyer la variable contenant la passphrase
unset PASSPHRASE

#TODO: rediriger les logs
#  > "${LOG_DIR}/restore_$(date +'%Y%m%d_%H%M%S').log" 2>&1
