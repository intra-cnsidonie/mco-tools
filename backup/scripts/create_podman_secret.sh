#!/bin/bash
# Script pour créer ou supprimer un secret podman à partir d'un mot de passe interactif
set -eu

# Options
DELETE_MODE=false

# Parser les options
while [[ $# -gt 0 ]]; do
  case $1 in
    -d|--delete)
      DELETE_MODE=true
      shift
      ;;
    -h|--help)
      echo "Usage: $0 [OPTIONS] <secret-name>"
      echo ""
      echo "Options:"
      echo "  -d, --delete    Supprimer le secret au lieu de le créer"
      echo "  -h, --help      Afficher cette aide"
      echo ""
      echo "Arguments:"
      echo "  <secret-name>   Nom du secret à créer ou supprimer dans podman"
      echo ""
      echo "Examples:"
      echo "  $0 my-passphrase              # Créer un secret"
      echo "  $0 --delete my-passphrase     # Supprimer un secret"
      echo ""
      echo "Note: Le mot de passe sera demandé de manière interactive et sécurisée."
      exit 0
      ;;
    -*)
      echo "Option inconnue: $1"
      exit 2
      ;;
    *)
      SECRET_NAME="$1"
      shift
      ;;
  esac
done

# Vérifier qu'un nom de secret a été fourni
if [ -z "${SECRET_NAME:-}" ]; then
  echo "Erreur: Vous devez spécifier un nom de secret"
  echo "Usage: $0 [OPTIONS] <secret-name>"
  echo "Utilisez --help pour plus d'informations"
  exit 2
fi

# Mode suppression
if [ "$DELETE_MODE" = true ]; then
  echo "=== Suppression du secret podman ==="
  echo "Nom du secret: $SECRET_NAME"
  echo ""
  
  # Vérifier si le secret existe
  if podman secret inspect "$SECRET_NAME" &>/dev/null; then
    # Demander confirmation
    echo -n "Êtes-vous sûr de vouloir supprimer le secret '$SECRET_NAME' ? (oui/non): "
    read CONFIRMATION
    
    if [ "$CONFIRMATION" = "oui" ] || [ "$CONFIRMATION" = "o" ]; then
      podman secret rm "$SECRET_NAME"
      echo "Secret '$SECRET_NAME' supprimé avec succès"
    else
      echo "Suppression annulée"
      exit 0
    fi
  else
    echo "Le secret '$SECRET_NAME' n'existe pas (déjà supprimé ou jamais créé)"
  fi
  exit 0
fi

# Mode création
# Vérifier si le secret existe déjà
if podman secret inspect "$SECRET_NAME" &>/dev/null; then
  echo "Erreur: Le secret '$SECRET_NAME' existe déjà"
  echo "Pour le supprimer: $0 --delete '$SECRET_NAME'"
  exit 1
fi

echo "=== Création du secret podman ==="
echo "Nom du secret: $SECRET_NAME"
echo ""

# Demander le mot de passe de manière sécurisée (première fois)
echo -n "Entrez le mot de passe: "
read -s PASSWORD
echo ""

# Vérifier que le mot de passe n'est pas vide
if [ -z "$PASSWORD" ]; then
  echo "Erreur: Le mot de passe ne peut pas être vide"
  exit 1
fi

# Demander confirmation du mot de passe
echo -n "Confirmez le mot de passe: "
read -s PASSWORD_CONFIRM
echo ""

# Vérifier que les deux mots de passe correspondent
if [ "$PASSWORD" != "$PASSWORD_CONFIRM" ]; then
  echo "Erreur: Les mots de passe ne correspondent pas"
  # Nettoyer les variables
  unset PASSWORD
  unset PASSWORD_CONFIRM
  exit 1
fi

# Nettoyer la variable de confirmation
unset PASSWORD_CONFIRM

echo ""
echo "Création du secret..."

# Créer le secret podman directement depuis stdin
echo -n "$PASSWORD" | podman secret create "$SECRET_NAME" -

echo ""
echo "=== Secret créé avec succès ==="
echo "Nom: $SECRET_NAME"
echo ""
echo "Pour utiliser ce secret dans un conteneur:"
echo "  podman run --secret $SECRET_NAME,type=mount,target=/run/secrets/$SECRET_NAME ..."
echo ""
echo "Pour lire le secret dans un conteneur:"
echo "  cat /run/secrets/$SECRET_NAME"
echo ""
echo "Pour supprimer le secret:"
echo "  podman secret rm $SECRET_NAME"

# Nettoyer la variable contenant le mot de passe
unset PASSWORD
