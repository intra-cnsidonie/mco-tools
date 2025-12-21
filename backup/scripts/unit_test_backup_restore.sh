#!/bin/bash
# Test unitaire pour le cycle complet backup/restore
set -eu

# Couleurs pour l'affichage
RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
NC='\033[0m' # No Color

# Compteurs
TESTS_PASSED=0
TESTS_FAILED=0

# Options
NO_CLEANUP=false

# Chemins du projet
PROJECT_ROOT="$(cd "$(dirname "$0")/.." && pwd)"
SCRIPTS_DIR="${PROJECT_ROOT}/scripts"
TESTS_DIR="${PROJECT_ROOT}/tests"

# Chemins de test
SOURCE_DIR="${TESTS_DIR}/source1/dir11"
BACKUP_BASE_DIR="${TESTS_DIR}/duplicati/backup/source1_dir11"
CONFIG_BASE_DIR="${TESTS_DIR}/duplicati/config/source1_dir11"
RESTORE_BASE_DIR="${TESTS_DIR}/duplicati/restore"
ENV_FILE="${TESTS_DIR}/duplicati/env/source1_dir11-env.toml"

# Nom du secret podman pour les tests
SECRET_NAME="secret_source1_dir11"

# Mot de passe de test (NE PAS UTILISER EN PRODUCTION!)
TEST_PASSWORD="test_passphrase_123"

# Fonction pour afficher les messages
log_info() {
    echo -e "${YELLOW}[INFO]${NC} $1"
}

log_success() {
    echo -e "${GREEN}[SUCCESS]${NC} $1"
    TESTS_PASSED=$((TESTS_PASSED + 1))
}

log_error() {
    echo -e "${RED}[ERROR]${NC} $1"
    TESTS_FAILED=$((TESTS_FAILED + 1))
}

# Fonction de nettoyage
cleanup() {
    log_info "Nettoyage des ressources de test..."
    
    # Supprimer le répertoire de backup
    if [ -d "$BACKUP_BASE_DIR" ]; then
        rm -rf "$BACKUP_BASE_DIR"
        log_info "Répertoire de backup nettoyé: $BACKUP_BASE_DIR"
    fi
    
    # Supprimer le répertoire de config
    if [ -d "$CONFIG_BASE_DIR" ]; then
        rm -rf "$CONFIG_BASE_DIR"
        log_info "Répertoire de config nettoyé: $CONFIG_BASE_DIR"
    fi
    
    # Supprimer le répertoire de restore
    if [ -d "$RESTORE_BASE_DIR" ]; then
        rm -rf "$RESTORE_BASE_DIR/config" "$RESTORE_BASE_DIR/files"
        log_info "Répertoire de restore nettoyé: $RESTORE_BASE_DIR"
    fi
    
    # Supprimer le secret podman s'il existe
    if podman secret inspect "$SECRET_NAME" >/dev/null 2>&1; then
        podman secret rm "$SECRET_NAME" >/dev/null 2>&1
        log_info "Secret podman supprimé: $SECRET_NAME"
    fi
}

# Fonction pour créer le secret podman de test
create_test_secret() {
    log_info "Création du secret podman de test..."
    
    if podman secret inspect "$SECRET_NAME" >/dev/null 2>&1; then
        log_info "Le secret existe déjà, suppression..."
        podman secret rm "$SECRET_NAME" >/dev/null 2>&1
    fi
    
    echo -n "$TEST_PASSWORD" | podman secret create "$SECRET_NAME" - >/dev/null 2>&1
    
    if podman secret inspect "$SECRET_NAME" >/dev/null 2>&1; then
        log_success "Secret podman créé avec succès: $SECRET_NAME"
    else
        log_error "Échec de la création du secret podman"
        exit 1
    fi
}

# Fonction pour vérifier l'existence des fichiers sources
verify_source_files() {
    log_info "Vérification des fichiers sources..."
    
    if [ ! -d "$SOURCE_DIR" ]; then
        log_error "Le répertoire source n'existe pas: $SOURCE_DIR"
        exit 1
    fi
    
    local file_count=$(find "$SOURCE_DIR" -type f | wc -l)
    if [ "$file_count" -eq 0 ]; then
        log_error "Aucun fichier trouvé dans le répertoire source"
        exit 1
    fi
    
    log_success "Fichiers sources trouvés: $file_count fichier(s)"
}

# Fonction pour exécuter le backup
run_backup() {
    log_info "Exécution du backup..."
    
    if [ ! -f "$ENV_FILE" ]; then
        log_error "Fichier de configuration TOML introuvable: $ENV_FILE"
        exit 1
    fi
    
    if ! "$SCRIPTS_DIR/run_backup.sh" "$ENV_FILE"; then
        log_error "Échec de l'exécution du backup"
        exit 1
    fi
    
    log_success "Backup exécuté avec succès"
}

# Fonction pour vérifier les fichiers de backup
verify_backup_files() {
    log_info "Vérification des fichiers de backup..."
    
    if [ ! -d "$BACKUP_BASE_DIR" ]; then
        log_error "Le répertoire de backup n'existe pas: $BACKUP_BASE_DIR"
        return 1
    fi
    
    # Vérifier la présence d'au moins un fichier .dlist
    local dlist_count=$(find "$BACKUP_BASE_DIR" -name "*.dlist.zip.aes" | wc -l)
    if [ "$dlist_count" -eq 0 ]; then
        log_error "Aucun fichier .dlist trouvé dans le backup"
        return 1
    fi
    log_success "Fichier(s) .dlist trouvé(s): $dlist_count"
    
    # Vérifier la présence d'au moins un fichier .dblock
    local dblock_count=$(find "$BACKUP_BASE_DIR" -name "*.dblock.zip.aes" | wc -l)
    if [ "$dblock_count" -eq 0 ]; then
        log_error "Aucun fichier .dblock trouvé dans le backup"
        return 1
    fi
    log_success "Fichier(s) .dblock trouvé(s): $dblock_count"
    
    # Vérifier la présence d'au moins un fichier .dindex
    local dindex_count=$(find "$BACKUP_BASE_DIR" -name "*.dindex.zip.aes" | wc -l)
    if [ "$dindex_count" -eq 0 ]; then
        log_error "Aucun fichier .dindex trouvé dans le backup"
        return 1
    fi
    log_success "Fichier(s) .dindex trouvé(s): $dindex_count"
    
    return 0
}

# Fonction pour exécuter la restauration
run_restore() {
    log_info "Exécution de la restauration complète..."
    
    mkdir -p "$RESTORE_BASE_DIR"
    
    # Utiliser un heredoc pour passer la passphrase au script
    if ! echo "$TEST_PASSWORD" | "$SCRIPTS_DIR/run_restore_full.sh" "$BACKUP_BASE_DIR" "$RESTORE_BASE_DIR"; then
        log_error "Échec de l'exécution de la restauration"
        exit 1
    fi
    
    log_success "Restauration exécutée avec succès"
}

# Fonction pour comparer les fichiers restaurés avec les sources
verify_restored_files() {
    log_info "Vérification des fichiers restaurés..."
    
    local restore_files_dir="${RESTORE_BASE_DIR}/files"
    
    if [ ! -d "$restore_files_dir" ]; then
        log_error "Le répertoire des fichiers restaurés n'existe pas: $restore_files_dir"
        return 1
    fi
    
    # Compter les fichiers sources et restaurés
    local source_count=$(find "$SOURCE_DIR" -type f | wc -l)
    local restore_count=$(find "$restore_files_dir" -type f | wc -l)
    
    if [ "$source_count" -ne "$restore_count" ]; then
        log_error "Nombre de fichiers différent: source=$source_count, restore=$restore_count"
        return 1
    fi
    log_success "Nombre de fichiers identique: $source_count fichier(s)"
    
    # Comparer le contenu de chaque fichier via hachage (supporte binaires et texte)
    local all_match=true
    for source_file in $(find "$SOURCE_DIR" -type f); do
        local relative_path="${source_file#$SOURCE_DIR/}"
        local restore_file="${restore_files_dir}/${relative_path}"
        
        if [ ! -f "$restore_file" ]; then
            log_error "Fichier manquant après restauration: $relative_path"
            all_match=false
            continue
        fi
        
        # Calculer les hachages SHA256
        local source_hash=$(sha256sum "$source_file" | cut -d' ' -f1)
        local restore_hash=$(sha256sum "$restore_file" | cut -d' ' -f1)
        
        if [ "$source_hash" != "$restore_hash" ]; then
            log_error "Hachage différent pour: $relative_path"
            log_error "  Source:  $source_hash"
            log_error "  Restore: $restore_hash"
            all_match=false
        else
            log_info "✓ Fichier identique (SHA256): $relative_path"
        fi
    done
    
    if [ "$all_match" = true ]; then
        log_success "Tous les fichiers restaurés sont identiques aux sources"
        return 0
    else
        log_error "Certains fichiers ne correspondent pas"
        return 1
    fi
}

# Fonction pour afficher l'aide
show_help() {
    cat << EOF
Usage: $0 [OPTIONS]

Options:
  --no-cleanup    Ne pas nettoyer les fichiers de backup/restore après les tests
  -h, --help      Afficher cette aide

Exemples:
  $0                    # Exécuter les tests avec nettoyage
  $0 --no-cleanup       # Exécuter les tests et conserver les fichiers

EOF
    exit 0
}

# Parser les arguments
while [[ $# -gt 0 ]]; do
    case $1 in
        --no-cleanup)
            NO_CLEANUP=true
            shift
            ;;
        -h|--help)
            show_help
            ;;
        *)
            echo "Option inconnue: $1"
            echo "Utilisez --help pour plus d'informations"
            exit 2
            ;;
    esac
done

# Fonction principale de test
main() {
    echo "========================================"
    echo "  Test unitaire: Backup & Restore"
    echo "========================================"
    echo ""
    
    # Phase 1: Nettoyage initial
    log_info "Phase 1: Nettoyage initial"
    cleanup
    echo ""
    
    # Phase 2: Préparation
    log_info "Phase 2: Préparation"
    create_test_secret
    verify_source_files
    echo ""
    
    # Phase 3: Backup
    log_info "Phase 3: Exécution du backup"
    run_backup
    verify_backup_files
    echo ""
    
    # Phase 4: Restauration
    log_info "Phase 4: Exécution de la restauration"
    run_restore
    verify_restored_files
    echo ""
    
    # Phase 5: Nettoyage final
    if [ "$NO_CLEANUP" = false ]; then
        log_info "Phase 5: Nettoyage final"
        cleanup
        echo ""
    else
        log_info "Phase 5: Nettoyage ignoré (--no-cleanup)"
        log_info "Fichiers conservés:"
        log_info "  - Backup: $BACKUP_BASE_DIR"
        log_info "  - Config: $CONFIG_BASE_DIR"
        log_info "  - Restore: $RESTORE_BASE_DIR"
        log_info "  - Secret: $SECRET_NAME"
        echo ""
    fi
    
    # Résumé
    echo "========================================"
    echo "  Résumé des tests"
    echo "========================================"
    echo -e "${GREEN}Tests réussis: ${TESTS_PASSED}${NC}"
    echo -e "${RED}Tests échoués: ${TESTS_FAILED}${NC}"
    echo ""
    
    if [ "$TESTS_FAILED" -eq 0 ]; then
        echo -e "${GREEN}✓ Tous les tests sont passés avec succès!${NC}"
        exit 0
    else
        echo -e "${RED}✗ Certains tests ont échoué${NC}"
        exit 1
    fi
}

# Gestion de l'interruption
trap cleanup INT TERM

# Exécuter les tests
main
