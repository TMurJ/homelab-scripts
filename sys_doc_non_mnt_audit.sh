#!/usr/bin/env bash
set -euo pipefail

NO_FILTER=false

usage() {
  cat <<EOF
Usage: sudo $0 [OPTIONS]

Audits Docker container mounts and calculates disk usage for paths outside /mnt/ and /data/.

Options:
  --nofilter    Show all container mounts without filtering out /mnt/, /data/, docker.sock, or /etc/hosts
  -h, --help    Show this help message and exit
EOF
  exit 0
}

while [[ $# -gt 0 ]]; do
  case "$1" in
    --nofilter)
      NO_FILTER=true
      shift
      ;;
    -h|--help)
      usage
      ;;
    *)
      echo "Unknown option: $1" >&2
      usage
      ;;
  esac
done

if [[ $EUID -ne 0 ]]; then
  echo "Please run with sudo so 'du' can read /var/lib/docker/volumes." >&2
  exit 1
fi

HOST=$(hostname)
COUNT=0
TOTAL_BYTES=0
declare -A SEEN_PATHS

if [[ "$NO_FILTER" == true ]]; then
  MODE_LABEL="ALL MOUNTS (--nofilter)"
  COL_HEADER="MOUNT SIZE"
  PATH_HEADER="ALL CONTAINER MOUNT PATHS"
  SUMMARY_LABEL="Containers with mounts           "
  SPACE_LABEL="Unique mount space used          "
else
  MODE_LABEL="NON-/mnt & NON-/data"
  COL_HEADER="FILTERED"
  PATH_HEADER="PATHS OUTSIDE /mnt & /data"
  SUMMARY_LABEL="Containers using non-/mnt|/data  "
  SPACE_LABEL="Unique non-/mnt|/data space used "
fi

echo "================================================================================"
echo "DOCKER STORAGE AUDIT ($MODE_LABEL) — Host: $HOST"
echo "================================================================================"
printf "%-25s %-12s %-12s %s\n" "CONTAINER" "RW LAYER" "$COL_HEADER" "$PATH_HEADER"
echo "--------------------------------------------------------------------------------"

for cid in $(docker ps -aq); do
  name=$(docker inspect -f '{{.Name}}' "$cid" | sed 's|^/||')
  
  # 1. Get container writable layer size
  rw_size=$(docker ps -a --filter "id=$cid" --format '{{.Size}}' | awk '{print $1}')
  
  # 2. Extract mount sources and filter strictly from the start of the path (^)
  raw_sources=$(docker inspect -f '{{range .Mounts}}{{.Source}}{{"\n"}}{{end}}' "$cid" | sed '/^$/d' || true)
  
  if [[ "$NO_FILTER" == true ]]; then
    sources="$raw_sources"
  else
    # Anchored with ^ so /mnt/ and /data/ only match at the very beginning of the path
    sources=$(echo "$raw_sources" | grep -vE '^(/mnt/|/data/|/var/run/docker\.sock$|/etc/hosts$)' || true)
    sources=$(echo "$raw_sources" | grep -vE '^(/mnt/|/data/|/var/run/docker\.sock$|/etc/hosts$|/etc/localtime$|/etc/timezone$)' || true)
  fi
  
  if [[ -n "$sources" ]]; then
    COUNT=$((COUNT + 1))
    container_bytes=0
    path_list=""
    
    while IFS= read -r src; do
      if [[ -e "$src" ]]; then
        bytes=$(du -sb "$src" 2>/dev/null | awk '{print $1}' || echo 0)
        container_bytes=$((container_bytes + bytes))
        human=$(numfmt --to=iec-i --suffix=B "$bytes")
        path_list+="$src ($human); "
        
        # Add to host total only once if multiple containers share a directory
        if [[ -z "${SEEN_PATHS[$src]:-}" ]]; then
          SEEN_PATHS["$src"]=1
          TOTAL_BYTES=$((TOTAL_BYTES + bytes))
        fi
      else
        path_list+="$src (missing); "
      fi
    done <<< "$sources"
    
    total_human=$(numfmt --to=iec-i --suffix=B "$container_bytes")
    printf "%-25s %-12s %-12s %s\n" "$name" "$rw_size" "$total_human" "${path_list%; }"
  fi
done

echo "--------------------------------------------------------------------------------"
echo "$SUMMARY_LABEL: $COUNT"
echo "$SPACE_LABEL: $(numfmt --to=iec-i --suffix=B "$TOTAL_BYTES")"
echo "Total /var/lib/docker footprint  : $(du -sh /var/lib/docker 2>/dev/null | awk '{print $1}')"
echo "================================================================================"

