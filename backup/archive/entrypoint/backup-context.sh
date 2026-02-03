#!/bin/sh
set -eu

# Script de backup contextuel pour Duplicati avec montages de volumes
# Usage: backup-context.sh ENV_FILE_PATH

DUPLICATI_CLI="/opt/duplicati/duplicati-cli"

if [ ! -f "${DUPLICATI_CLI}" ]; then
    echo "ERROR: Duplicati CLI not found at ${DUPLICATI_CLI}"
    exit 2
fi

# Fonction de parsing TOML simple (pour les valeurs basiques)
parse_toml() {
    local file="$1"
    local section="$2"
    local key="$3"
    
    # Chercher la section puis la clé
    awk -v section="[$section]" -v key="$key" '
    BEGIN { in_section = 0 }
    $0 ~ "^\\[.*\\]$" { 
        in_section = ($0 == section) 
        next
    }
    in_section && $0 ~ "^" key "[ ]*=" {
        sub("^" key "[ ]*=[ ]*", "")
        # Supprimer les guillemets
        gsub(/^"|"$/, "")
        print
        exit
    }
    ' "$file"
}

# Fonction pour parser les tableaux TOML (pour excludes/includes)
parse_toml_array() {
    local file="$1"
    local section="$2" 
    local key="$3"
    
    awk -v section="[$section]" -v key="$key" '
    BEGIN { in_section = 0; in_array = 0 }
    $0 ~ "^\\[.*\\]$" { 
        in_section = ($0 == section)
        in_array = 0
        next
    }
    in_section && $0 ~ "^" key "[ ]*=[ ]*\\[" {
        in_array = 1
        # Si tout est sur une ligne
        if ($0 ~ "\\]") {
            gsub("^" key "[ ]*=[ ]*\\[[ ]*", "")
            gsub("[ ]*\\].*", "")
            gsub(/[ ]*,[ ]*/, "\n")
            gsub(/^"|"$/, "")
            gsub(/"[ ]*\n[ ]*"/, "\n")
            if (length($0) > 0) print
            in_array = 0
        }
        next
    }
    in_array && $0 ~ "\\]" {
        in_array = 0
        next
    }
    in_array {
        gsub(/^[ ]*"/, "")
        gsub(/"[ ]*,?[ ]*$/, "")
        if (length($0) > 0) print
    }
    ' "$file"
}

# Afficher l'aide
if [ $# -eq 0 ] || [ "$1" = "--help" ] || [ "$1" = "-h" ]; then
    cat << 'EOF'
Usage: backup-context.sh ENV_FILE_PATH

ENV_FILE_PATH : Chemin vers le fichier de configuration TOML

Le fichier TOML doit contenir les sections :
  [duplicati]     - Configuration Duplicati (chemins dans le conteneur)
  [host_paths]    - Chemins sur l'hôte pour les montages
  [options]       - Options de backup
  [metadata]      - Informations descriptives

Les chemins hôtes attendus dans [host_paths] :
  - passphrase_file : Fichier de passphrase sur l'hôte
  - source_dir     : Répertoire source sur l'hôte
  - backup_dir     : Répertoire de sauvegarde sur l'hôte
  - config_dir     : Répertoire de config Duplicati sur l'hôte

EXAMPLES:
  backup-context.sh /path/to/source1_dir11-env.toml

EOF
    exit 0
fi

ENV_FILE="$1"

# Vérifier que le fichier de configuration existe
if [ ! -f "$ENV_FILE" ]; then
    echo "ERROR: Fichier de configuration non trouvé: $ENV_FILE" >&2
    exit 1
fi

echo "=== Chargement de la configuration depuis $ENV_FILE ==="

# Lire les variables de configuration Duplicati (chemins dans le conteneur)
SOURCE_DIR=$(parse_toml "$ENV_FILE" "duplicati" "source_dir")
DEST_URL=$(parse_toml "$ENV_FILE" "duplicati" "dest_url")
BACKUP_NAME=$(parse_toml "$ENV_FILE" "duplicati" "backup_name")
PASSPHRASE_FILE=$(parse_toml "$ENV_FILE" "duplicati" "passphrase_file")
RETENTION_POLICY=$(parse_toml "$ENV_FILE" "duplicati" "retention_policy")

# Lire les chemins hôtes (pour les montages de volumes)
HOST_PASSPHRASE_FILE=$(parse_toml "$ENV_FILE" "host_paths" "passphrase_file")
HOST_SOURCE_DIR=$(parse_toml "$ENV_FILE" "host_paths" "source_dir")
HOST_BACKUP_DIR=$(parse_toml "$ENV_FILE" "host_paths" "backup_dir")
HOST_CONFIG_DIR=$(parse_toml "$ENV_FILE" "host_paths" "config_dir")

VERBOSE=$(parse_toml "$ENV_FILE" "options" "verbose")
DRY_RUN=$(parse_toml "$ENV_FILE" "options" "dry_run")
COMPRESSION=$(parse_toml "$ENV_FILE" "options" "compression")
BLOCKSIZE=$(parse_toml "$ENV_FILE" "options" "blocksize")

# Vérifier les paramètres obligatoires
if [ -z "$SOURCE_DIR" ] || [ -z "$DEST_URL" ]; then
    echo "ERROR: source_dir et dest_url sont obligatoires dans la section [duplicati]" >&2
    exit 1
fi

if [ -z "$HOST_SOURCE_DIR" ] || [ -z "$HOST_BACKUP_DIR" ]; then
    echo "ERROR: source_dir et backup_dir sont obligatoires dans la section [host_paths]" >&2
    exit 1
fi

echo "=== Configuration des chemins ==="
echo "Conteneur:"
echo "  - Source: $SOURCE_DIR"
echo "  - Destination: $DEST_URL"
echo "  - Passphrase: $PASSPHRASE_FILE"
echo "Hôte:"
echo "  - Source: $HOST_SOURCE_DIR"
echo "  - Backup: $HOST_BACKUP_DIR"
echo "  - Config: $HOST_CONFIG_DIR"
echo "  - Passphrase: $HOST_PASSPHRASE_FILE"

# Vérifier que les répertoires hôtes existent
if [ ! -d "$HOST_SOURCE_DIR" ]; then
    echo "ERROR: Le répertoire source hôte '$HOST_SOURCE_DIR' n'existe pas" >&2
    exit 1
fi

# Créer les répertoires de destination s'ils n'existent pas
mkdir -p "$HOST_BACKUP_DIR"
if [ -n "$HOST_CONFIG_DIR" ]; then
    mkdir -p "$HOST_CONFIG_DIR"
fi

echo "=== Montages de volumes préparés ==="
echo "Note: Ce script s'exécute DANS le conteneur."
echo "Les montages doivent être configurés au niveau du 'podman run'/"
echo ""

# Construction de la commande Duplicati
DUPLICATI_ARGS="backup \"$DEST_URL\" \"$SOURCE_DIR\""

if [ -n "$BACKUP_NAME" ]; then
    DUPLICATI_ARGS="$DUPLICATI_ARGS --backup-name=\"$BACKUP_NAME\""
fi

# Gestion de la passphrase via fichier secret
if [ -n "$PASSPHRASE_FILE" ]; then
    if [ -f "$PASSPHRASE_FILE" ]; then
        DUPLICATI_ARGS="$DUPLICATI_ARGS --passphrase=\$(cat \"$PASSPHRASE_FILE\")"
        echo "Passphrase: *** (lue depuis $PASSPHRASE_FILE)"
    else
        echo "WARNING: Fichier de passphrase '$PASSPHRASE_FILE' introuvable" >&2
        echo "La sauvegarde continuera sans chiffrement" >&2
    fi
fi

if [ -n "$RETENTION_POLICY" ]; then
    DUPLICATI_ARGS="$DUPLICATI_ARGS --retention-policy=\"$RETENTION_POLICY\""
    echo "Rétention: $RETENTION_POLICY"
fi

if [ -n "$COMPRESSION" ]; then
    DUPLICATI_ARGS="$DUPLICATI_ARGS --compression-module=\"$COMPRESSION\""
    echo "Compression: $COMPRESSION"
fi

if [ -n "$BLOCKSIZE" ]; then
    DUPLICATI_ARGS="$DUPLICATI_ARGS --blocksize=\"$BLOCKSIZE\""
    echo "Taille bloc: $BLOCKSIZE"
fi

# Gestion des exclusions
EXCLUDES=$(parse_toml_array "$ENV_FILE" "options" "excludes")
if [ -n "$EXCLUDES" ]; then
    echo "Exclusions:"
    echo "$EXCLUDES" | while IFS= read -r exclude; do
        if [ -n "$exclude" ]; then
            DUPLICATI_ARGS="$DUPLICATI_ARGS --exclude=\"$exclude\""
            echo "  - $exclude"
        fi
    done
fi

# Gestion des inclusions  
INCLUDES=$(parse_toml_array "$ENV_FILE" "options" "includes")
if [ -n "$INCLUDES" ]; then
    echo "Inclusions:"
    echo "$INCLUDES" | while IFS= read -r include; do
        if [ -n "$include" ]; then
            DUPLICATI_ARGS="$DUPLICATI_ARGS --include=\"$include\""
            echo "  - $include"
        fi
    done
fi

if [ "$VERBOSE" = "true" ]; then
    DUPLICATI_ARGS="$DUPLICATI_ARGS --verbose"
    echo "Mode verbeux: activé"
fi

if [ "$DRY_RUN" = "true" ]; then
    DUPLICATI_ARGS="$DUPLICATI_ARGS --dry-run"
    echo "Mode simulation: activé"
fi

echo "=== Démarrage de la sauvegarde ==="

# Reconstruire la commande avec les exclusions/inclusions
FINAL_ARGS="backup \"$DEST_URL\" \"$SOURCE_DIR\""

if [ -n "$BACKUP_NAME" ]; then
    FINAL_ARGS="$FINAL_ARGS --backup-name=\"$BACKUP_NAME\""
fi

# Gestion de la passphrase via fichier secret
if [ -n "$PASSPHRASE_FILE" ]; then
    if [ -f "$PASSPHRASE_FILE" ]; then
        FINAL_ARGS="$FINAL_ARGS --passphrase=\$(cat \"$PASSPHRASE_FILE\")"
    else
        echo "WARNING: Fichier de passphrase '$PASSPHRASE_FILE' introuvable, sauvegarde sans chiffrement" >&2
    fi
fi

if [ -n "$RETENTION_POLICY" ]; then
    FINAL_ARGS="$FINAL_ARGS --retention-policy=\"$RETENTION_POLICY\""
fi

if [ -n "$COMPRESSION" ]; then
    FINAL_ARGS="$FINAL_ARGS --compression-module=\"$COMPRESSION\""
fi

if [ -n "$BLOCKSIZE" ]; then
    FINAL_ARGS="$FINAL_ARGS --blocksize=\"$BLOCKSIZE\""
fi

# Ajouter les exclusions
if [ -n "$EXCLUDES" ]; then
    echo "$EXCLUDES" | while IFS= read -r exclude; do
        if [ -n "$exclude" ]; then
            FINAL_ARGS="$FINAL_ARGS --exclude=\"$exclude\""
        fi
    done
fi

# Ajouter les inclusions
if [ -n "$INCLUDES" ]; then
    echo "$INCLUDES" | while IFS= read -r include; do
        if [ -n "$include" ]; then
            FINAL_ARGS="$FINAL_ARGS --include=\"$include\""
        fi
    done
fi

if [ "$VERBOSE" = "true" ]; then
    FINAL_ARGS="$FINAL_ARGS --verbose"
fi

if [ "$DRY_RUN" = "true" ]; then
    FINAL_ARGS="$FINAL_ARGS --dry-run"
fi

# Exécuter le backup (version simple pour commencer)
echo "Commande: $DUPLICATI_CLI $FINAL_ARGS"
eval exec "$DUPLICATI_CLI $FINAL_ARGS"
