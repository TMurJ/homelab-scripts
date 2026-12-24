#!/usr/bin/env bash

# Default columns to display (without OPTIONS)
COLS="TARGET,SOURCE,FSTYPE"

# Default base mount points to exclude
EXCLUDES=("/sys" "/dev" "/run" "/proc" "/tmp" "/snap")

# Function to display usage instructions
usage() {
    cat <<EOF
Usage: $(basename "$0") [-o] [-e PATH] [-help]

Display mounted filesystems while excluding /sys, /dev, /run, /proc, and /tmp.

Options:
  -o         Include the filesystem mount OPTIONS column
  -e PATH    Exclude an additional base mount point (can be used multiple times
             or passed as a comma-separated list, e.g., -e /mnt,/media)
  -help      Display this help message and exit
EOF
}

# Parse command-line arguments
while [[ $# -gt 0 ]]; do
    case "$1" in
        -o)
            COLS="TARGET,SOURCE,FSTYPE,OPTIONS"
            shift
            ;;
        -e)
            if [[ -z "$2" || "$2" == -* ]]; then
                echo "Error: Option -e requires a mount point path." >&2
                usage >&2
                exit 1
            fi
            # Split comma-separated values into individual paths
            IFS=',' read -ra NEW_EXCLUDES <<< "$2"
            for path in "${NEW_EXCLUDES[@]}"; do
                # Strip any trailing slash (unless it is root "/")
                [[ "$path" != "/" ]] && path="${path%/}"
                EXCLUDES+=("$path")
            done
            shift 2
            ;;
        -h|-help|--help)
            usage
            exit 0
            ;;
        *)
            echo "Error: Unknown option '$1'" >&2
            usage >&2
            exit 1
            ;;
    esac
done

# Build a pipe-separated list of excluded paths for awk (e.g., "/sys|/dev|...")
EXCLUDE_LIST=$(IFS='|'; echo "${EXCLUDES[*]}")

# Display mounted filesystems, excluding default and user-specified mount points
findmnt -l -o "$COLS" | awk -v list="$EXCLUDE_LIST" '
BEGIN {
    split(list, raw_paths, "|")
    for (i in raw_paths) {
        if (raw_paths[i] != "") {
            excluded[raw_paths[i]] = 1
        }
    }
}
NR == 1 {
    print $0
    next
}
{
    for (base in excluded) {
        if ($1 == base || (base == "/" && $1 == "/") || (base != "/" && index($1, base "/") == 1)) {
            next
        }
    }
    print $0
}'

