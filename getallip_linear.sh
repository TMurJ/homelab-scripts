#!/bin/bash
set -euo pipefail

output_file="/tmp/ip_up.txt"

cleanup() {
  echo -e "\nCtrl+C pressed, stopping background scans..."
  # Temporarily ignore SIGTERM so kill 0 doesn't re-trigger the trap, then kill all child jobs
  trap - SIGINT SIGTERM
  kill 0 2>/dev/null || true
  exit 130
}

trap cleanup SIGINT

usage() {
  cat <<EOF
Usage: $(basename "$0") [-help]	base_ip start_ip stop_ip 
List all ip addresses in the range.
Arguments:
	base_ip    base ip address, defaults to 192.168.1
	start_ip   starting ip address, defaults to 1
	stop_ip    stopping ip address, defaults to 254
Options:
	-help                   Display this help message and exit
EOF
}

#check for command line arguments
if [[ "${1:-}" == "-help" || "${1:-}" == "-h" || "${1:-}" == "--help" ]]; then
		usage
		exit 0
fi

# script to ping all ip addresses
base_ip=${1:-192.168.1}
start_ip=${2:-1}
#stop_ip=${3:-254}
stop_ip=${3:-26}

# Clear/create the output file before starting the loop
: > "$output_file"

for ((n=start_ip; n<=stop_ip; n++));
do
  ip="${base_ip}.${n}"
  #need to hide the output of ping command, so redirecting to /dev/null
	#ping -c 1 "${base_ip}.${n}" > /dev/null 2>&1 && echo "${base_ip}.${n} is up" | tee >/tmp/ip_up.txt
	# -W 1 sets a 1-second timeout; 'if' prevents set -e from exiting on failed pings
  if ping -c 1 -W 1 "$ip" > /dev/null 2>&1; then
    echo "$ip is up" | tee -a "$output_file"
    #reverse lookup to get the hostname of the ip address
	  # '|| true' prevents nslookup returning non-zero (NXDOMAIN) from crashing the script
    hostname=$(nslookup "$ip" 2>/dev/null | awk -F'= ' '/name =/ {print $2}' | sed 's/\.$//' || true)
  
    if [[ -n "$hostname" ]]; then
      echo "$ip hostname: $hostname" | tee -a "$output_file"
		else
			echo "$ip is up: unknown hostname" | tee -a "$output_file"
		fi
  
fi
	#ping -c 1 "${base_ip}.${n}" && echo "${base_ip}.${n} is up"
done

