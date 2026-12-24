#!/usr/bin/env bash
set -euo pipefail

PLACEHOLDER="#Global Variables"
DRY_RUN=false
BACKUP=false

usage() {
    cat <<EOF
Usage: $(basename "$0") [OPTIONS] [FILE1] [FILE2]

Counts lines after '$PLACEHOLDER' in FILE1 and replaces the lines after
'$PLACEHOLDER' in FILE2.

Options:
  -d, --dry-run   Show a unified diff preview without modifying FILE2
  -b, --backup    Save timestamped backups of both files in the current directory
  -h, --help      Show this help message and exit

Defaults:
  FILE1           file1.txt
  FILE2           file2.txt
EOF
}

# Parse command-line flags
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
        -h|--help)
            usage
            exit 0
            ;;
        --)
            shift
            break
            ;;
        -*)
            echo "Error: Unknown option '$1'" >&2
            usage >&2
            exit 1
            ;;
        *)
            break
            ;;
    esac
done

FILE1="${1:-file1.txt}"
FILE2="${2:-file2.txt}"

# Verify both files exist
if [[ ! -f "$FILE1" || ! -f "$FILE2" ]]; then
    echo "Error: Both '$FILE1' and '$FILE2' must exist." >&2
    exit 1
fi

# Verify the placeholder exists in both files
if ! grep -Fxq "$PLACEHOLDER" "$FILE1" || ! grep -Fxq "$PLACEHOLDER" "$FILE2"; then
    echo "Error: Placeholder '$PLACEHOLDER' not found in both files." >&2
    exit 1
fi

# 1. Extract lines after the placeholder in file1 and count them
extracted_lines=$(awk -v marker="$PLACEHOLDER" 'found { print } $0 == marker { found=1 }' "$FILE1")

if [[ -z "$extracted_lines" ]]; then
    line_count=0
else
    line_count=$(printf "%s\n" "$extracted_lines" | wc -l)
fi

echo "Lines found after '$PLACEHOLDER' in '$FILE1': $line_count"

# 2. Build the updated content in a temporary file
tmp_file=$(mktemp)
trap 'rm -f "$tmp_file"' EXIT

awk -v marker="$PLACEHOLDER" '
    { print }
    $0 == marker { exit }
' "$FILE2" > "$tmp_file"

if [[ "$line_count" -gt 0 ]]; then
    printf "%s\n" "$extracted_lines" >> "$tmp_file"
fi

# 3. Exit early if FILE2 already matches the proposed content
if diff -q "$FILE2" "$tmp_file" >/dev/null; then
    echo "No changes detected: '$FILE2' is already up to date. Skipping backup and write."
    exit 0
fi

# 4. Handle dry-run preview with unified diff
if [[ "$DRY_RUN" == true ]]; then
    echo "--- [DRY RUN] Diff preview for '$FILE2' ---"
    diff -u --label "$FILE2 (current)" --label "$FILE2 (proposed)" "$FILE2" "$tmp_file" || true
    echo "--- [DRY RUN] End of preview (no files modified) ---"
    exit 0
fi

# 5. Create backups in the current working directory if requested
if [[ "$BACKUP" == true ]]; then
    timestamp=$(date +"%Y%m%d_%H%M%S")
    backup1="./$(basename "$FILE1").${timestamp}.bak"
    backup2="./$(basename "$FILE2").${timestamp}.bak"

    cp -p "$FILE1" "$backup1"
    cp -p "$FILE2" "$backup2"
    echo "Created backups: '$backup1' and '$backup2'"
fi

# 6. Apply changes to file2 while preserving permissions
cat "$tmp_file" > "$FILE2"
echo "Updated '$FILE2' with $line_count line(s) from '$FILE1'."

