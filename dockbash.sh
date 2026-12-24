#!/bin/bash

usage() {
    cat <<EOF
Usage: $(basename "$0") <container_name_or_id> [-help]

Open an interactive bash shell inside a running Docker container.

Arguments:
  container_name_or_id    Name or ID of the running Docker container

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
    echo "Error: Container name or ID is required." >&2
    usage >&2
    exit 1
fi

docker exec -it "$1" bash

