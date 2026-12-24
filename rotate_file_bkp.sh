#!/bin/bash
set -euo pipefail

usage() {
    cat <<EOF
Usage: $(basename "$0") <filename_to_backup> [-help]

Rotates backups of the filename provided. It will keep up to 9 file iterations labeled bkp0-9.

Arguments:
  file_name    filename of path to be backed up.

Options:
  -help                   Display this help message and exit
EOF
}

# Show help if requested or if no argument is provided
if [[ "$1" == "-help" || "$1" == "-h" || "$1" == "--help" ]]; then
    usage
    exit 0
fi

if [[ -z "$1" ]]; then
    echo "Error: file  name is required." >&2
    usage >&2
    exit 1
fi

########
# actual script work starts here
#######
if [[ $# -ne 1 ]]; then
  echo "Usage: $0 <path-to-file>" >&2
  exit 1
fi

target="$1"
max_index=9

if [[ ! -e "$target" ]]; then
  echo "Error: Target file '$target' does not exist." >&2
  exit 1
fi

# Remove the oldest slot (.bkp9) if present so it is discarded
if [[ -e "${target}.bkp${max_index}" ]]; then
  rm -f -- "${target}.bkp${max_index}"
fi

# Shift existing backups up by 1 (from 8 down to 0)
for (( i = max_index - 1; i >= 0; i-- )); do
  src="${target}.bkp${i}"
  dst="${target}.bkp$((i + 1))"
  if [[ -e "$src" ]]; then
    mv -f -- "$src" "$dst"
  fi
done

# Copy the current file as the newest backup (.bkp0)
cp -p -- "$target" "${target}.bkp0"
