#!/usr/bin/env bash

# Check if exactly 2 arguments were provided
if [[ $# -ne 2 ]]; then
    echo "Usage: $(basename "$0") <SCR_NAME> <SCR_OUT>" >&2
    exit 1
fi

SCR_NAME="$1"
SCR_OUT="$2"

# Example verification
echo "Script Name: $SCR_NAME"
echo "Script Out:  $SCR_OUT"

# Configuration
SCRIPT_PATH="/home/tjm/scripts/${SCR_NAME}.sh"
HOSTS=("z440" "ras5" "pisrv" "pidev" "rtr" "ras5dev")
# Leave SSH_USER empty ("") to use your current local username or ~/.ssh/config settings
SSH_USER="tjm"
DOC_PATH="/home/tjm/scripts/sysdoc"

# Verify the local script exists before starting
if [[ ! -f "$SCRIPT_PATH" ]]; then
    echo "Error: Local script '$SCRIPT_PATH' not found."
    exit 1
fi

for host in "${HOSTS[@]}"; do
    # Build target string (user@host or just host)
    target="${SSH_USER:+${SSH_USER}@}${host}"
    DOC_NAME="${DOC_PATH}/${host}_${SCR_OUT}.txt"
    echo "========================================"
    echo "Running on: $host"
    echo "========================================"
    echo "Sending output to: ${DOC_NAME}"
    
    # -n: Prevents ssh from reading stdin (critical inside loops, though here we pipe the script)
    # -o BatchMode=yes: Fails immediately if passwordless key auth isn't working
    # -o ConnectTimeout=5: Avoids hanging if a host is offline
    if ssh -o BatchMode=yes -o ConnectTimeout=5 "$target" 'bash -s' < "$SCRIPT_PATH" > "$DOC_NAME"; then
        echo "[OK] Completed on $host"
    else
        echo "[FAIL] Error or unreachable on $host"
    fi
    echo ""
done

