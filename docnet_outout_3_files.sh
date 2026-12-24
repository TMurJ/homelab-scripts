#!/bin/bash

NETDOC=/home/tjm/scripts/netdoc
NETDOCF=${NETDOC}/$(hostname)

IPDOC=${NETDOCF}_ip_doc.txt
ROUTEDOC=${NETDOCF}_route_doc_$(hostname).txt
RESOLVEDOC=${NETDOCF}_resolve_doc.txt

#list all ip address
echo "Listing all ip address..."
ip -br a >${IPDOC}

#list all routes
echo "Listing all routes..."
ip route >${ROUTEDOC}

# list all resolve files
echo "Listing all resolve details..."

# Create a fresh empty file (overwrites if it already exists)
: > "${RESOLVEDOC}"

ARCH=$(uname -m)

# Load OS details from /etc/os-release
if [ -r /etc/os-release ]; then
    . /etc/os-release >>${RESOLVEDOC}
else
    echo "Cannot determine OS (/etc/os-release missing) on architecture: $ARCH" >>${RESOLVEDOC}
    exit 1
fi

# Check for Raspberry Pi (via device-tree model or Debian/Raspbian ID) and architecture
if [ -f /proc/device-tree/model ] && grep -qi "Raspberry Pi" /proc/device-tree/model && [[ "$ARCH" == aarch64 || "$ARCH" == arm* ]]; then
    echo "Detected Raspberry Pi ($PRETTY_NAME) on $ARCH"
    echo "Arch: ${ARCH} on Raspberry pi named $(hostname) using nmcli to get dev details" >>${RESOLVEDOC}
    #nmcli dev show | grep -E "GENERAL.DEVICE|IP4.DNS|IP6.DNS" >>${RESOLVEDOC}
    nmcli dev show | grep -E "DEVICE|DNS" >>${RESOLVEDOC}
    # add etc/resolve.conf to file also
    echo " "
    echo "Contents of /etc/resolve.conf file:" >>${RESOLVEDOC}
    cat /etc/resolv.conf >>${RESOLVEDOC}

elif [ "$ID" = "ubuntu" ]; then
    echo "Detected Ubuntu ($PRETTY_NAME) on $ARCH"
    echo "Using resolvctl on ${ARCH} on $(hostname) to list resolve details" >>${RESOLVEDOC}
    resolvectl status >>${RESOLVEDOC}

else
    echo "Unsupported OS: ${PRETTY_NAME:-Unknown} (ID: ${ID:-unknown}) | Architecture: $ARCH"
fi

#list current files
ls -lsa ${NETDOC}
