#TODO : à revoir, version de copilot !!!!
#!/usr/bin/env bash
set -euo pipefail

CONFIG_FILE="/config/config.toml"
APP_DIR="/opt/app"

echo "TODO : à revoir, version de copilot !!!!"
exit 1
# ------------------------------------------------------------------------------
# 1. Chargement de la configuration TOML
# ------------------------------------------------------------------------------
if [[ ! -f "$CONFIG_FILE" ]]; then
    echo "[ERROR] Fichier de configuration TOML introuvable : $CONFIG_FILE" >&2
    exit 1
fi

# parse_config.sh doit définir :
#   CLOUD_NAME
#   REMOTE_PATH
#   LOCAL_PATH
#   TRANSFERS
#   CHECKERS
#   TPSLIMIT
#   EXTRA_FLAGS
source "$APP_DIR/parse_config.sh" "$CONFIG_FILE" "sync"

# ------------------------------------------------------------------------------
# 2. Validation stricte
# ------------------------------------------------------------------------------
for var in CLOUD_NAME REMOTE_PATH LOCAL_PATH; do
    if [[ -z "${!var:-}" ]]; then
        echo "[ERROR] Variable manquante : $var" >&2
        exit 1
    fi
done

echo "[INFO] Synchronisation depuis le cloud : $CLOUD_NAME"
echo "[INFO] Source distante : $REMOTE_PATH"
echo "[INFO] Destination locale : $LOCAL_PATH"

# ------------------------------------------------------------------------------
# 3. Construction de la commande rclone
# ------------------------------------------------------------------------------
CMD=(
    rclone sync "$REMOTE_PATH" "$LOCAL_PATH"
    --transfers "${TRANSFERS:-4}"
    --checkers "${CHECKERS:-8}"
    --tpslimit "${TPSLIMIT:-10}"
)

if [[ -n "${EXTRA_FLAGS:-}" ]]; then
    # shellcheck disable=SC2206
    CMD+=($EXTRA_FLAGS)
fi

echo "[INFO] Commande rclone :"
printf '  %q' "${CMD[@]}"
echo

# ------------------------------------------------------------------------------
# 4. Exécution
# ------------------------------------------------------------------------------
"${CMD[@]}"

echo "[INFO] Synchronisation terminée avec succès."
