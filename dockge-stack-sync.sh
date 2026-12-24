#!/usr/bin/env bash
set -euo pipefail

STACKS_DIR="/mnt/data/stacks"
SHARED_DIR_NAME="_shared"
MASTER_ENV="${STACKS_DIR}/${SHARED_DIR_NAME}/master.env"
SYNC_SCRIPT="/usr/local/bin/sync_globals.sh" # Update to the full path of your sync_globals.sh

LOG_LEVEL="${LOG_LEVEL:-INFO}"
DRY_RUN=false
BACKUP=false
WATCH_MODE=true

printline() {
    local level="${1^^}"
    shift
    local message="$*"

    local -A levels=(
        [DEBUG]=0
        [INFO]=1
        [WARN]=2
        [ERROR]=3
    )

    local current_priority="${levels[${LOG_LEVEL^^}]:-1}"
    local msg_priority="${levels[$level]:-1}"

    if (( msg_priority >= current_priority )); then
        local timestamp
        timestamp=$(date +"%Y-%m-%d %H:%M:%S")

        if (( msg_priority >= 2 )); then
            printf "[%s] [%-5s] %s\n" "$timestamp" "$level" "$message" >&2
        else
            printf "[%s] [%-5s] %s\n" "$timestamp" "$level" "$message"
        fi
    fi
}

usage() {
    cat <<EOF
Usage: $(basename "$0") [OPTIONS]

Syncs global variables from '${MASTER_ENV}' into each stack's '.env' file
under '${STACKS_DIR}' using '${SYNC_SCRIPT}'.

Options:
  -d, --dry-run          Pass --dry-run to sync_globals.sh (preview diffs only)
  -b, --backup           Pass --backup to sync_globals.sh before modifying files
  -1, --once             Run once across all existing stacks and exit (no inotifywait)
  -l, --log-level LEVEL  Set logging verbosity: DEBUG, INFO, WARN, ERROR (default: INFO)
  -h, --help             Show this help message and exit
EOF
}

while [[ $# -gt 0 ]]; do
    case "$1" in
        -d|--dry-run)
            DRY_RUN=true
            shift
            ;;
        -b|--backup)
            BACKUP=true
            shift
            ;;
        -1|--once)
            WATCH_MODE=false
            shift
            ;;
        -l|--log-level)
            if [[ -z "${2:-}" ]]; then
                printline error "Option '$1' requires an argument (DEBUG, INFO, WARN, ERROR)."
                exit 1
            fi
            LOG_LEVEL="${2^^}"
            shift 2
            ;;
        -h|--help)
            usage
            exit 0
            ;;
        *)
            printline error "Unknown option '$1'"
            usage >&2
            exit 1
            ;;
    esac
done

# Pre-flight checks
if [[ ! -x "$SYNC_SCRIPT" ]]; then
    printline error "Sync script not found or not executable: '$SYNC_SCRIPT'"
    exit 1
fi

if [[ ! -f "$MASTER_ENV" ]]; then
    printline error "Master env file not found: '$MASTER_ENV'"
    exit 1
fi

# Function to sync a single stack's .env file
sync_stack_env() {
    local stack_path="$1"
    local stack_name
    stack_name="$(basename "$stack_path")"

    # Ignore hidden directories, _shared, dockge, and _template
    if [[ "$stack_name" == .* || "$stack_name" == "$SHARED_DIR_NAME" || "$stack_name" == "dockge" || "$stack_name" == "_template" ]]; then
        printline debug "Skipping excluded directory: ${stack_name}"
        return
    fi

    local target_env="${stack_path}/.env"

    # Ensure target .env is a regular file (skip symlinks so master.env isn't overwritten)
    if [[ -L "$target_env" ]]; then
        printline warn "Skipping '${stack_name}/.env' because it is a symlink to master.env"
        return
    fi

    if [[ ! -f "$target_env" ]]; then
        printline warn "No .env file found in '${stack_name}', skipping."
        return
    fi

    # Build flags to forward to sync_globals.sh
    local sync_args=("--log-level" "$LOG_LEVEL")
    [[ "$DRY_RUN" == true ]] && sync_args+=("--dry-run")
    [[ "$BACKUP" == true ]] && sync_args+=("--backup")

    printline debug "Syncing '${target_env}' from '${MASTER_ENV}'..."
    if ! "$SYNC_SCRIPT" "${sync_args[@]}" "$MASTER_ENV" "$target_env"; then
        printline error "Failed to sync '${target_env}'"
        printline debug  "."
    fi
}

# 1. Sync all existing stack folders on startup
printline info "Scanning existing stacks in '${STACKS_DIR}'..."
for dir in "${STACKS_DIR}"/*/; do
    [[ -d "$dir" ]] && sync_stack_env "${dir%/}"
done

if [[ "$WATCH_MODE" == false ]]; then
    printline info "Single-run sync complete."
    exit 0
fi

# 2. Watch for changes to master.env or new/updated .env files in stack folders
printline info "Watching '${STACKS_DIR}' and '${MASTER_ENV}' for changes..."
inotifywait -m -r -e close_write -e moved_to --format '%w%f' "$STACKS_DIR" | while read -r changed_path; do
    # If master.env itself was updated, re-sync all stacks
    if [[ "$changed_path" == "$MASTER_ENV" ]]; then
        printline info "Detected update to '${MASTER_ENV}'. Re-syncing all stacks..."
        for dir in "${STACKS_DIR}"/*/; do
            [[ -d "$dir" ]] && sync_stack_env "${dir%/}"
        done
    # If a stack's .env file was created or edited directly, sync that stack
    elif [[ "$(basename "$changed_path")" == ".env" ]]; then
        sleep 0.2
        sync_stack_env "$(dirname "$changed_path")"
    fi
done

