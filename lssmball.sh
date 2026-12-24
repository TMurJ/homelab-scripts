#!/bin/bash
# lssmball.sh - List all SMB shares on a target host
# Usage: lssmball.sh <target_host>  [<username> <password>]
# Example: lssmball.sh  

# Example with credentials: lssmball.sh 


# Example with domain: lssmball.sh <target_host> <username> <password> <domain>
# Example: lssmball.sh <target_host> <username> <password> <domain>

# Check if at least one argument is provided
if [ "$#" -lt 1 ]; then
    echo "Usage: $0 <target_host> [<username> <password> [<domain>]]"
    exit 1
fi  
TARGET_HOST=$1
USERNAME=$2
PASSWORD=$3
DOMAIN=$4
SMBCLIENT_CMD="smbclient -L //$TARGET_HOST -N -g"
if [ -n "$USERNAME" ] && [ -n "$PASSWORD" ]; then
    SMBCLIENT_CMD="smbclient -L //$TARGET_HOST -U $USERNAME%$PASSWORD -g"
    if [ -n "$DOMAIN" ]; then
        SMBCLIENT_CMD="smbclient -L //$TARGET_HOST -U $DOMAIN\\$USERNAME%$PASSWORD -g"
    fi
fi  
# Execute the smbclient command and filter the output
$SMBCLIENT_CMD 2>/dev/null | grep '^\s*Disk' | awk -F '|' '{print $2}'      | sed 's/^\s*//;s/\s*$//'





