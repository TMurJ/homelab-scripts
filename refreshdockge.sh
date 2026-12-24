#!/bin/bash

cd /mnt/data/dockge

if [ -f ./compose.yaml ]; then
    echo "Confirmed YAML file exists..."
    docker compose up -d --force-recreate
fi

