#!/usr/bin/env bash
set -euo pipefail

STACKS_DIR="/mnt/data/stacks"
SHARED_DIR_NAME="_shared"
MASTER_ENV_REL="../${SHARED_DIR_NAME}/master.env"
TEMPLATE_FILE="${STACKS_DIR}/${SHARED_DIR_NAME}/template.yaml"

BASE_MNT="/mnt"
SUBDIRS=("data" "config" "security")

OWNER_UID=1000
OWNER_GID=1000

# Function to initialize a single stack directory
init_stack() {
    local stack_path="$1"
    local stack_name
    stack_name="$(basename "$stack_path")"

    # Ignore hidden directories, the _shared directory, and Dockge itself
    if [[ "$stack_name" == .* || "$stack_name" == "$SHARED_DIR_NAME" || "$stack_name" == "dockge" || "$stack_name" == "_template" ]]; then
        return
    fi

    # 1. Create or repair relative .env symlink
    local env_link="${stack_path}/.env"
    if [[ -L "$env_link" && ! -e "$env_link" ]]; then
        rm -f "$env_link"
        ln -s "$MASTER_ENV_REL" "$env_link"
        echo "[$(date '+%Y-%m-%d %H:%M:%S')] Repaired broken .env symlink in ${stack_name}"
    elif [[ ! -e "$env_link" && ! -L "$env_link" ]]; then
        ln -s "$MASTER_ENV_REL" "$env_link"
        echo "[$(date '+%Y-%m-%d %H:%M:%S')] Linked .env in ${stack_name}"
    fi

    # 2. Copy starter compose.yaml if neither compose.yaml nor docker-compose.yaml exists
    local compose_file="${stack_path}/compose.yaml"
    local alt_compose_file="${stack_path}/docker-compose.yaml"
    if [[ ! -f "$compose_file" && ! -f "$alt_compose_file" && -f "$TEMPLATE_FILE" ]]; then
        cp "$TEMPLATE_FILE" "$compose_file"
        chown "${OWNER_UID}:${OWNER_GID}" "$compose_file"
        echo "[$(date '+%Y-%m-%d %H:%M:%S')] Copied starter compose.yaml into ${stack_name}"
    fi

    # 3. Pre-create standardized /mnt directories with proper ownership
    for sub in "${SUBDIRS[@]}"; do
        local target_dir="${BASE_MNT}/${sub}/${stack_name}"
        if [[ ! -d "$target_dir" ]]; then
            mkdir -p "$target_dir"
            chown "${OWNER_UID}:${OWNER_GID}" "$target_dir"
            echo "[$(date '+%Y-%m-%d %H:%M:%S')] Created ${target_dir} (${OWNER_UID}:${OWNER_GID})"
        fi
    done
}

# Sync any existing stack folders on startup
for dir in "${STACKS_DIR}"/*/; do
    [[ -d "$dir" ]] && init_stack "${dir%/}"
done

echo "[$(date '+%Y-%m-%d %H:%M:%S')] Watching ${STACKS_DIR} for new stacks..."

# Watch for newly created or renamed directories in /opt/stacks
inotifywait -m -e create -e moved_to --format '%w%f' "$STACKS_DIR" | while read -r new_path; do
    if [[ -d "$new_path" ]]; then
        # Brief pause to let Dockge finish writing initial files
        sleep 0.5
        init_stack "$new_path"
    fi
done

