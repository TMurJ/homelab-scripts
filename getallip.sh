#!/bin/bash
set -euo pipefail

# Set default values
output_file="/tmp/ip_up.txt"

# script to ping all ip addresses
base_ip="192.168.1"
start_ip=1
stop_ip=254
dns_server=""
quiet=false
#stop_ip=26

cleanup() {
  if [[ "$quiet" == false ]]; then
    echo -e "\nCtrl+C pressed, stopping background scans..."
  fi
  # Temporarily ignore SIGTERM so kill 0 doesn't re-trigger the trap, then kill all child jobs
  trap - SIGINT SIGTERM
  kill 0 2>/dev/null || true
  exit 130
}

trap cleanup SIGINT

usage() {
  cat <<EOF
Usage: $(basename "$0") [-b base_ip] [-s start_ip] [-e stop_ip] [-d dns_server] [-h]
Scan an IP range in parallel and resolve hostnames for active hosts.

Options:
  -b <base_ip>     Base IP address (default: 192.168.1)
  -s <start_ip>    Starting host octet (default: 1)
  -e <stop_ip>     Ending host octet (default: 254)
  -d <dns_server>  Optional DNS server IP (e.g., Pi-hole or router)
  -o <output_file>  Output file path (default: /tmp/ip_up.txt)
  -h, --help       Display this help message and exit

Examples:
  $(basename "$0") -d 192.168.1.1
  $(basename "$0") -o ~/active_hosts.txt
  $(basename "$0") -b 10.0.0 -s 10 -e 50 -d 10.0.0.2
EOF
}

# Handle --help before getopts (since getopts only parses single-character flags)
for arg in "$@"; do
  if [[ "$arg" == "--help" || "$arg" == "-help" ]]; then
    usage
    exit 0
  fi
done

while getopts ":b:s:e:d:h" opt; do
  case "$opt" in
    b) base_ip="$OPTARG" ;;
    s) start_ip="$OPTARG" ;;
    e) stop_ip="$OPTARG" ;;
    d) dns_server="$OPTARG" ;;
    o) output_file="$OPTARG" ;;
    h)
      usage
      exit 0
      ;;
    :)
      echo "Error: Option -${OPTARG} requires an argument." >&2
      usage
      exit 1
      ;;
    \?)
      echo "Error: Invalid option -${OPTARG}." >&2
      usage
      exit 1
      ;;
  esac
done

# Ensure the parent directory exists before creating/truncating the output file
mkdir -p "$(dirname "$output_file")"
# Clear/create the output file before starting the loop
: > "$output_file"

# Function to resolve hostname
resolve_hostname() {
  local ip="$1"
  local server="$2"
  local name=""

  # 1. Standard DNS reverse lookup
  name=$(nslookup "$ip" ${server:+"$server"} 2>/dev/null | awk -F'= ' '/name =/ {sub(/\.$/, "", $2); print $2; exit}' || true)

  # 2. Fallback to mDNS (.local devices like Apple/Linux/IoT) if installed
  if [[ -z "$name" ]] && command -v avahi-resolve-address >/dev/null 2>&1; then
    name=$(avahi-resolve-address "$ip" 2>/dev/null | awk '{sub(/\.$/, "", $2); print $2; exit}' || true)
  fi

  # 3. Fallback to NetBIOS (Windows/Samba devices) if installed
  if [[ -z "$name" ]] && command -v nmblookup >/dev/null 2>&1; then
    name=$(nmblookup -A "$ip" 2>/dev/null | awk '/<00>/ && !/<GROUP>/ {print $1; exit}' || true)
  fi
  
  # set to unknown_hostname if no name was found
  echo "${name:-unknown_hostname}"
}

# Function to check IP - allows spawning multiple inatances to run in parallel
check_ip() {
  local ip="$1"
  local server="$2"

  # Only perform reverse DNS lookup if the IP responds to ping
  #  uses -c for count of 1 packet and -W for timeout of 1 second
  if ping -c 1 -W 1 "$ip" > /dev/null 2>&1; then
    local hostname
    # look up the hostname for the IP address using nslookup, suppressing errors
    #hostname=$(nslookup "$ip" ${server:+"$server"} 2>/dev/null | awk -F'= ' '/name =/ {print $2}' | sed 's/\.$//' || true)
    #only retrun the first hostname found, and remove the trailing dot if present
    #hostname=$(nslookup "$ip" ${server:+"$server"} 2>/dev/null | awk -F'= ' '/name =/ {sub(/\.$/, "", $2); print $2; exit}' || true)
    hostname=$(resolve_hostname "$ip" "$server")

    printf "%s is up (hostname: %s)\n" "$ip" "$hostname" >> "$output_file"
  fi
}

# Main Script - uses a for/do loop to check all ip addresses in the range
if [[ "$quiet" == false ]]; then
  echo "Scanning ${base_ip}.${start_ip} through ${base_ip}.${stop_ip}..."
  if [[ -n "$dns_server" ]]; then
    echo "Using DNS server: ${dns_server}"
  fi
  echo "Saving results to: ${output_file}"
fi

# step thru each IP address and spawn a child process to check that IP
for ((n=start_ip; n<=stop_ip; n++)); do
  check_ip "${base_ip}.${n}" "$dns_server" &
done

# wait for all child processes to finish
wait

# sort the outfile since the child processes add output at randon times
sort -V -o "$output_file" "$output_file"

# if not quite, list the output to the terminal
if [[ "$quiet" == false ]]; then
  cat "$output_file"
fi