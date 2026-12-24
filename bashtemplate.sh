#!/bin/bash
set -euo pipefail

usage() {
    cat <<EOF
Usage: $(basename "$0") <docker_container_name> [-help]

Rotates backups of the filename provided. It will keep up to 9 file iterations labeled bkp0-9.

Arguments:
  docker_container_name    name of the docker container to be backed up.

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
    echo "Error: docker container name is required." >&2
    usage >&2
    exit 1
fi

# actual script work starts here
docker exec -it "$1" bashhead 

