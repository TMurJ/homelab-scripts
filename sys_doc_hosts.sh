#!/usr/bin/env bash
set -euo pipefail

# ==============================================================================
# CONFIGURATION & DEFAULTS
# ==============================================================================
SCRIPT_NAME="sys_doc_hosts.sh"
DEFAULT_HOSTS="pidev pisrv ras5dev ras5 rtr z440"
RAW_HOSTS="${ALLHOSTS:-$DEFAULT_HOSTS}"
read -ra TARGET_HOSTS <<< "$(tr ',|' '  ' <<< "$RAW_HOSTS")"

LOGBASEDIR="${LOGBASEDIR:-/home/tjm/scripts/sysdoc}"

FILTER=false
ALL_HOSTS=false
CSV_MODE=false
LOG_ALL=false
AUDIT_TASK="mounts"

# ==============================================================================
# HELP / USAGE
# ==============================================================================
usage() {
  cat <<EOF
Usage: $SCRIPT_NAME [OPTIONS]

Modular Home Lab Audit Tool (runs locally or across fleet via SSH).

Audit Modules (pick one):
  --mounts      Audit Docker container mounts (default)
  --containers  Audit all Docker containers, tags, networks, and ports
  --volumes     Audit all docker volumes
  --images      Audit all docker images
  --disks       Audit physical disks, partitions, RAID (mdadm), LVM, and ZFS
  --network     Audit IP addresses, routes, and DNS settings
  --system      Audit hardware model, CPU, RAM, OS, uptime, and pending updates
  --all         Run all audit modules (mounts, disks, network, system)

Output & Execution Options:
  --csv         Output details as a comma-delimited CSV (default: human-readable table)
  --filter      (Mounts only) Exclude paths starting with /mnt/ or /data/, as well as
                docker.sock, /etc/hosts, /etc/localtime, and /etc/timezone
  --allhost     Run the selected audit across all hosts in ALLHOSTS via SSH
  --logall      Save output to \$LOGBASEDIR/hosts_<task>_details.txt (or .csv with --csv)
                Default LOGBASEDIR: /home/tjm/scripts/sysdoc
  -h, --help    Show this help message and exit

Environment Variables:
  ALLHOSTS      Space- or comma-separated list of target hosts for --allhost
                (Default: "$DEFAULT_HOSTS")
  LOGBASEDIR    Override log output directory (Default: "/home/tjm/scripts/sysdoc")
EOF
  exit 0
}

# ==============================================================================
# AUDIT MODULE 1: Docker Mounts
# ==============================================================================
audit_docker_mounts() {
  local host du_bin
  host=$(hostname)
  du_bin=$(command -v du)

  if [[ "$CSV_MODE" == true ]]; then
    echo "Host,Container,Type,Source,Destination,Size,SizeBytes"
  else
    echo "================================================================================"
    echo "DOCKER MOUNTS AUDIT — Host: $host"
    echo "================================================================================"
    printf "%-22s %-8s %-10s %-36s %s\n" "CONTAINER" "TYPE" "SIZE" "SOURCE" "DESTINATION"
    echo "--------------------------------------------------------------------------------"
  fi

  for cid in $(docker ps -aq); do
    local name
    name=$(docker inspect -f '{{.Name}}' "$cid" | sed 's|^/||')

    docker inspect -f '{{range .Mounts}}{{.Type}}|{{.Source}}|{{.Destination}}{{"\n"}}{{end}}' "$cid" \
      | sed '/^$/d' \
      | while IFS='|' read -r mtype src dst; do
          if [[ "$FILTER" == true ]]; then
            if [[ "$src" =~ ^(/mnt/|/data/|/var/run/docker\.sock$|/etc/hosts$|/etc/localtime$|/etc/timezone$) ]]; then
              continue
            fi
          fi

          local size_bytes size_human
          if size_bytes=$(sudo -n "$du_bin" -sb "$src" 2>/dev/null | awk '{print $1}'); then
            size_human=$(numfmt --to=iec-i --suffix=B "$size_bytes")
          elif [[ -e "$src" ]]; then
            if size_bytes=$(du -sb "$src" 2>/dev/null | awk '{print $1}'); then
              size_human=$(numfmt --to=iec-i --suffix=B "$size_bytes")
            else
              size_bytes="0"
              size_human="perm_denied"
            fi
          else
            size_bytes="0"
            size_human="missing"
          fi

          if [[ "$CSV_MODE" == true ]]; then
            echo "$host,$name,$mtype,$src,$dst,$size_human,$size_bytes"
          else
            printf "%-22s %-8s %-10s %-36s %s\n" "$name" "$mtype" "$size_human" "$src" "$dst"
          fi
        done
  done

  if [[ "$CSV_MODE" == false ]]; then
    echo ""
  fi
}

# ==============================================================================
# AUDIT MODULE 4: Docker Containers (State, Images, Networks, Ports)
# ==============================================================================
audit_docker_containers() {
  local host
  host=$(hostname)

  if ! command -v docker &>/dev/null; then
    if [[ "$CSV_MODE" == true ]]; then
      echo "Host,Container,State,Status,RestartPolicy,Image,Tag,Networks,Ports"
    else
      echo "================================================================================"
      echo "DOCKER CONTAINERS AUDIT — Host: $host (Docker not installed)"
      echo "================================================================================"
      echo ""
    fi
    return 0
  fi

  local total_count running_count stopped_count
  total_count=$(docker ps -aq | wc -l | xargs)
  running_count=$(docker ps -q | wc -l | xargs)
  stopped_count=$((total_count - running_count))

  if [[ "$CSV_MODE" == true ]]; then
    echo "Host,Container,State,Status,RestartPolicy,Image,Tag,Networks,Ports"
  else
    echo "================================================================================"
    echo "DOCKER CONTAINERS AUDIT — Host: $host"
    echo "Total: $total_count | Running: $running_count | Stopped: $stopped_count"
    echo "================================================================================"
    printf "%-22s %-10s %-28s %-20s %s\n" "CONTAINER" "STATE" "IMAGE:TAG" "NETWORKS" "PORTS"
    echo "--------------------------------------------------------------------------------"
  fi

  # Query all containers sorted alphabetically by name
  while IFS='|' read -r cname cstate cstatus cimage cports; do
    [[ -z "$cname" ]] && continue

    # Split Image and Tag cleanly (defaults to 'latest' if omitted)
    local img_repo img_tag
    if [[ "$cimage" == *":"* ]]; then
      img_repo="${cimage%:*}"
      img_tag="${cimage##*:}"
    else
      img_repo="$cimage"
      img_tag="latest"
    fi

    # Fetch Restart Policy and attached Docker Networks via inspect
    local restart_pol cnets
    restart_pol=$(docker inspect -f '{{.HostConfig.RestartPolicy.Name}}' "$cname" 2>/dev/null || echo "unknown")
    cnets=$(docker inspect -f '{{range $k, $v := .NetworkSettings.Networks}}{{$k}};{{end}}' "$cname" 2>/dev/null | sed 's/;$//' || echo "none")
    [[ -z "$cnets" ]] && cnets="none"

    # Normalize ports (replace commas with semicolons so CSV columns never break)
    local clean_ports
    clean_ports=$(echo "${cports:-none}" | sed 's/, /;/g')
    [[ -z "$clean_ports" ]] && clean_ports="none"

    if [[ "$CSV_MODE" == true ]]; then
      echo "$host,$cname,$cstate,\"$cstatus\",$restart_pol,$img_repo,$img_tag,\"$cnets\",\"$clean_ports\""
    else
      local short_img="${img_repo##*/}:$img_tag"
      printf "%-22s %-10s %-28s %-20s %s\n" \
        "${cname:0:21}" "$cstate" "${short_img:0:27}" "${cnets:0:19}" "$clean_ports"
    fi
  done < <(docker ps -a --format '{{.Names}}|{{.State}}|{{.Status}}|{{.Image}}|{{.Ports}}' | sort)

  if [[ "$CSV_MODE" == false ]]; then
    echo ""
  fi
}

# ==============================================================================
# AUDIT MODULE 2: Disk Inventory (Physical, RAID, LVM, ZFS)
# ==============================================================================
audit_disks() {
  local host os arch date_utc
  host=$(hostname)
  os=$(. /etc/os-release && echo "$PRETTY_NAME")
  arch=$(uname -m)
  date_utc=$(date -u +"%Y-%m-%d %H:%M:%S UTC")

  if [[ "$CSV_MODE" == true ]]; then
    echo "Host,DiskType,Brand,Model,Serial,Device,FSType,Size,Used,Avail,UsePercent,MountpointOrRole"
  else
    echo "================================================================================"
    echo "DISK INVENTORY REPORT"
    echo "Host: $host | OS: $os | Arch: $arch"
    echo "Date: $date_utc"
    echo "================================================================================"
    echo ""
  fi

  # 1. Physical Drives
  lsblk -dn -o NAME,TYPE | awk '$2=="disk" && $1 !~ /^(loop|ram|zram)/ {print $1}' | while read -r dev; do
    local dev_path="/dev/$dev"
    local model serial size pttype tran rota dtype vendor

    model=$(lsblk -dn -o MODEL "$dev_path" | xargs || echo "N/A")
    serial=$(lsblk -dn -o SERIAL "$dev_path" | xargs || echo "N/A")
    size=$(lsblk -dn -o SIZE "$dev_path" | xargs || echo "N/A")
    pttype=$(lsblk -dn -o PTTYPE "$dev_path" | xargs || echo "none")
    tran=$(lsblk -dn -o TRAN "$dev_path" | xargs || echo "")
    rota=$(lsblk -dn -o ROTA "$dev_path" | xargs || echo "")

    if [[ "$dev" == mmcblk* ]]; then
      dtype="Flash (SD / SD Card)"
      vendor=$(cat "/sys/block/$dev/device/manfid" 2>/dev/null || echo "N/A")
      [[ "$vendor" != "N/A" ]] && vendor="ManfID: $vendor"
    elif [[ "$tran" == "nvme" ]]; then
      dtype="NVMe SSD"
      vendor="N/A"
    elif [[ "$tran" == "usb" ]]; then
      [[ "$rota" == "1" ]] && dtype="USB (HDD)" || dtype="USB (SSD)"
      vendor=$(lsblk -dn -o VENDOR "$dev_path" | xargs || echo "N/A")
    elif [[ "$tran" == "sata" ]]; then
      [[ "$rota" == "1" ]] && dtype="SATA (HDD)" || dtype="SATA (SSD)"
      vendor=$(lsblk -dn -o VENDOR "$dev_path" | xargs || echo "N/A")
    else
      dtype="${tran:-Unknown}"
      vendor=$(lsblk -dn -o VENDOR "$dev_path" | xargs || echo "N/A")
    fi

    model="${model:-N/A}"
    serial="${serial:-N/A}"
    vendor="${vendor:-N/A}"
    pttype="${pttype:-none}"

    if [[ "$CSV_MODE" == false ]]; then
      echo "DRIVE: $dev_path"
      echo "  Type      : $dtype"
      echo "  Brand     : $vendor"
      echo "  Model     : $model"
      echo "  Serial    : $serial"
      echo "  Capacity  : $size (Partition Table: $pttype)"
      echo "  Partitions & Usage:"
      printf "    %-18s %-17s %-8s %-10s %-10s %-8s %s\n" "DEVICE" "FSTYPE" "SIZE" "USED" "AVAIL" "USE%" "MOUNTPOINT / ROLE"
    fi

    lsblk -ln -o NAME,TYPE,FSTYPE,SIZE,MOUNTPOINT "$dev_path" \
      | awk '$2=="part" || ($2=="disk" && $3!="") || ($2=="disk" && $3=="")' \
      | while read -r pname ptype pfstype psize pmount; do
          if [[ "$ptype" == "disk" ]] && lsblk -ln -o TYPE "$dev_path" | grep -q "part"; then
            continue
          fi

          local ppath="/dev/$pname"
          local pused="-" pavail="-" pusep="-" role_display=""

          if [[ "$pfstype" == "linux_raid_member" ]]; then
            role_display="(RAID member)"
          elif [[ -n "$pmount" ]]; then
            read -r _ _ pused pavail pusep _ < <(df -h "$pmount" | awk 'NR==2')
            role_display="$pmount"
          else
            role_display="(unmounted)"
          fi

          if [[ "$CSV_MODE" == true ]]; then
            echo "$host,\"$dtype\",\"$vendor\",\"$model\",\"$serial\",$ppath,${pfstype:-none},$psize,$pused,$pavail,$pusep,\"$role_display\""
          else
            printf "    %-18s %-17s %-8s %-10s %-10s %-8s %s\n" \
              "$ppath" "${pfstype:-none}" "$psize" "$pused" "$pavail" "$pusep" "$role_display"
          fi
        done

    if [[ "$CSV_MODE" == false ]]; then echo ""; fi
  done

  # 2. RAID (mdadm) & LVM Volumes
  local virtual_devs
  virtual_devs=$(lsblk -ln -o NAME,TYPE,FSTYPE,SIZE,MOUNTPOINT | awk '$2 ~ /^(raid|lvm)/' || true)

  if [[ -n "$virtual_devs" ]]; then
    if [[ "$CSV_MODE" == false ]]; then
      echo "--------------------------------------------------------------------------------"
      echo "LOGICAL & RAID VOLUMES (mdadm / LVM)"
      echo "--------------------------------------------------------------------------------"
      printf "    %-18s %-17s %-8s %-10s %-10s %-8s %s\n" "DEVICE" "FSTYPE" "SIZE" "USED" "AVAIL" "USE%" "MOUNTPOINT / DETAILS"
    fi

    echo "$virtual_devs" | while read -r vname vtype vfstype vsize vmount; do
      local vpath="/dev/$vname"
      [[ "$vtype" == "lvm" && -e "/dev/mapper/$vname" ]] && vpath="/dev/mapper/$vname"

      local extra=""
      if [[ "$vtype" == raid* ]] && command -v mdadm &>/dev/null; then
        local raid_info
        raid_info=$(sudo -n mdadm --detail "$vpath" 2>/dev/null | awk -F': ' '/Raid Level|State :/ {gsub(/^[ \t]+/, "", $2); printf "%s ", $2}' || true)
        [[ -n "$raid_info" ]] && extra="[${raid_info% }]"
      fi

      local vused="-" vavail="-" vusep="-" mnt_display=""
      if [[ -n "$vmount" ]]; then
        read -r _ _ vused vavail vusep _ < <(df -h "$vmount" | awk 'NR==2')
        mnt_display="$vmount ${extra}"
      else
        mnt_display="(unmounted) ${extra}"
      fi
      mnt_display=$(echo "$mnt_display" | xargs)

      if [[ "$CSV_MODE" == true ]]; then
        echo "$host,\"Virtual ($vtype)\",\"N/A\",\"$vtype\",\"N/A\",$vpath,${vfstype:-none},$vsize,$vused,$vavail,$vusep,\"$mnt_display\""
      else
        printf "    %-18s %-17s %-8s %-10s %-10s %-8s %s\n" \
          "$vpath" "${vfstype:-none}" "$vsize" "$vused" "$vavail" "$vusep" "$mnt_display"
      fi
    done

    if [[ "$CSV_MODE" == false ]]; then echo ""; fi
  fi

  # 3. ZFS Pools & Datasets
  if command -v zpool &>/dev/null; then
    local pools
    pools=$(zpool list -H -o name 2>/dev/null || true)
    if [[ -n "$pools" ]]; then
      if [[ "$CSV_MODE" == false ]]; then
        echo "--------------------------------------------------------------------------------"
        echo "ZFS POOLS & DATASETS"
        echo "--------------------------------------------------------------------------------"
        printf "    %-22s %-10s %-10s %-10s %-10s %s\n" "DATASET / POOL" "SIZE" "USED" "AVAIL" "HEALTH" "MOUNTPOINT"
      fi

      zpool list -H -o name,size,alloc,free,health | while read -r zname zsize zalloc zfree zhealth; do
        if [[ "$CSV_MODE" == true ]]; then
          echo "$host,\"ZFS Pool\",\"N/A\",\"ZFS\",\"N/A\",$zname,zfs,$zsize,$zalloc,$zfree,-,\"Health: $zhealth\""
        else
          printf "    %-22s %-10s %-10s %-10s %-10s %s\n" "$zname (pool)" "$zsize" "$zalloc" "$zfree" "$zhealth" "-"
        fi
      done

      zfs list -H -o name,used,avail,mountpoint 2>/dev/null | while read -r dname dused davail dmount; do
        if [[ "$CSV_MODE" == true ]]; then
          echo "$host,\"ZFS Dataset\",\"N/A\",\"ZFS\",\"N/A\",$dname,zfs,-,$dused,$davail,-,\"$dmount\""
        else
          printf "    %-22s %-10s %-10s %-10s %-10s %s\n" "  └─ $dname" "-" "$dused" "$davail" "-" "$dmount"
        fi
      done

      if [[ "$CSV_MODE" == false ]]; then echo ""; fi
    fi
  fi
}

# ==============================================================================
# AUDIT MODULE 3: Network & DNS Resolution (with Docker Bridge Mapping)
# ==============================================================================
audit_network() {
  local host os arch
  host=$(hostname)
  os=$(. /etc/os-release && echo "$PRETTY_NAME")
  arch=$(uname -m)

  # Build lookup map of Linux interface -> Docker network name
  declare -A docker_nets
  if command -v docker &>/dev/null; then
    while IFS='|' read -r nid nname ndriver; do
      if [[ "$nname" == "bridge" && "$ndriver" == "bridge" ]]; then
        docker_nets["docker0"]="$nname"
      elif [[ "$ndriver" == "bridge" ]]; then
        docker_nets["br-${nid:0:12}"]="$nname"
      fi
    done < <(docker network ls --format '{{.ID}}|{{.Name}}|{{.Driver}}' 2>/dev/null || true)
  fi

  # Detect DNS servers & search domains (supports nmcli and resolvctl)
  local dns_servers="" search_domains="" resolver_tool=""
  if command -v nmcli &>/dev/null && systemctl is-active --quiet NetworkManager 2>/dev/null; then
    resolver_tool="nmcli"
    dns_servers=$(nmcli -t -f IP4.DNS,IP6.DNS dev show 2>/dev/null | awk -F: '$2!="" {print $2}' | awk '!seen[$0]++' | paste -sd ';' - || true)
    search_domains=$(nmcli -t -f IP4.DOMAIN dev show 2>/dev/null | awk -F: '$2!="" {print $2}' | awk '!seen[$0]++' | paste -sd ';' - || true)
  elif command -v resolvctl &>/dev/null; then
    resolver_tool="resolvctl"
    dns_servers=$(resolvctl status 2>/dev/null | awk '/DNS Servers:/ {for(i=3;i<=NF;i++) print $i}' | awk '!seen[$0]++' | paste -sd ';' - || true)
    search_domains=$(resolvctl domain 2>/dev/null | awk '{for(i=4;i<=NF;i++) print $i}' | awk '!seen[$0]++' | paste -sd ';' - || true)
  else
    resolver_tool="resolv.conf"
    dns_servers=$(awk '/^nameserver/ {print $2}' /etc/resolv.conf 2>/dev/null | paste -sd ';' - || true)
    search_domains=$(awk '/^search/ {for(i=2;i<=NF;i++) print $i}' /etc/resolv.conf 2>/dev/null | paste -sd ';' - || true)
  fi

  local default_gw
  default_gw=$(ip -4 route show default 2>/dev/null | awk '{print $3 " (" $5 ")"}' | paste -sd ';' - || echo "none")

  if [[ "$CSV_MODE" == true ]]; then
    echo "Host,OS,Arch,Interface,DockerNetwork,State,IPv4,IPv6,DefaultGateway,DNSServers,SearchDomains"
    ip -br a | awk '$1 !~ /^(lo|veth)/' | while read -r iface state addrs; do
      local ipv4 ipv6 dnet
      ipv4=$(echo "$addrs" | tr ' ' '\n' | grep -E '^[0-9]+\.' | paste -sd ';' - || true)
      ipv6=$(echo "$addrs" | tr ' ' '\n' | grep -E ':' | grep -v '^fe80:' | paste -sd ';' - || true)
      dnet="${docker_nets[$iface]:-none}"
      echo "$host,\"$os\",$arch,$iface,\"$dnet\",$state,\"${ipv4:-none}\",\"${ipv6:-none}\",\"${default_gw:-none}\",\"${dns_servers:-none}\",\"${search_domains:-none}\""
    done
    return 0
  fi

  # Human-Readable Report
  echo "================================================================================"
  echo "NETWORK & DNS AUDIT — Host: $host ($os | $arch)"
  echo "================================================================================"
  echo "Listing active/physical & Docker bridge IP addresses (excluding lo & veth*)..."
  printf "  %-18s %-26s %-10s %s\n" "INTERFACE" "DOCKER NETWORK" "STATE" "IP ADDRESSES"
  ip -br a | awk '$1 !~ /^(lo|veth)/' | while read -r iface state addrs; do
    local dnet="${docker_nets[$iface]:--}"
    printf "  %-18s %-26s %-10s %s\n" "$iface" "$dnet" "$state" "${addrs:-none}"
  done
  echo ""

  echo "Listing all routes..."
  ip route
  echo ""

  echo "Listing DNS & resolve details (via $resolver_tool)..."
  if [[ "$resolver_tool" == "nmcli" ]]; then
    nmcli -f GENERAL.DEVICE,IP4.DNS,IP6.DNS,IP4.DOMAIN dev show 2>/dev/null | awk 'NF' || true
  elif [[ "$resolver_tool" == "resolvctl" ]]; then
    resolvctl status 2>/dev/null | sed '/Current Scopes: none/,+1d' || true
  fi

  echo ""
  echo "Contents of /etc/resolv.conf:"
  cat /etc/resolv.conf 2>/dev/null || echo "(not found)"
  echo ""
}

# ==============================================================================
# AUDIT MODULE 5: System Hardware, OS, RAM & Pending Updates
# ==============================================================================
audit_system() {
  local host os kernel arch hw_model cpu_model cpu_cores load_avg
  host=$(hostname)
  os=$(. /etc/os-release && echo "$PRETTY_NAME")
  kernel=$(uname -r)
  arch=$(uname -m)

  # Detect Hardware Model (Raspberry Pi device-tree vs. x86 DMI vs. fallback)
  if [[ -r /proc/device-tree/model ]]; then
    hw_model=$(tr -d '\0' < /proc/device-tree/model | xargs)
  elif [[ -r /sys/devices/virtual/dmi/id/product_name ]]; then
    local sys_vendor sys_prod
    sys_vendor=$(cat /sys/devices/virtual/dmi/id/sys_vendor 2>/dev/null | xargs || true)
    sys_prod=$(cat /sys/devices/virtual/dmi/id/product_name 2>/dev/null | xargs || true)
    hw_model=$(echo "$sys_vendor $sys_prod" | xargs)
  else
    hw_model="Unknown ($arch)"
  fi
  [[ -z "$hw_model" ]] && hw_model="Unknown ($arch)"

  # Detect CPU Model & Core Count
  cpu_cores=$(nproc 2>/dev/null || echo "1")
  cpu_model=$(awk -F': ' '/model name|Model/ {print $2; exit}' /proc/cpuinfo 2>/dev/null | xargs || true)
  [[ -z "$cpu_model" ]] && cpu_model="$arch ($cpu_cores cores)"

  # Load Average & Uptime
  load_avg=$(awk '{print $1 ", " $2 ", " $3}' /proc/loadavg 2>/dev/null || echo "N/A")
  local uptime_pretty
  uptime_pretty=$(uptime -p 2>/dev/null | sed 's/^up //' || uptime | awk -F'( |,|:)+' '{print $6 "d " $8 "h " $9 "m"}')

  # Memory & Swap (Human-readable via free -h)
  local mem_total mem_used mem_avail swap_total swap_used
  read -r _ mem_total mem_used _ _ _ mem_avail < <(free -h | awk '/^Mem:/')
  read -r _ swap_total swap_used _ < <(free -h | awk '/^Swap:/')

  # Pending APT Updates & Reboot Required Check
  local pending_updates="N/A" security_updates="N/A" reboot_req="No"
  if command -v apt-get &>/dev/null; then
    # Simulate upgrade without requiring sudo or modifying packages
    local sim_out
    sim_out=$(apt-get -s upgrade 2>/dev/null | grep '^Inst ' || true)
    if [[ -n "$sim_out" ]]; then
      pending_updates=$(echo "$sim_out" | wc -l | xargs)
      security_updates=$(echo "$sim_out" | grep -ic 'security' || true)
    else
      pending_updates="0"
      security_updates="0"
    fi
  fi
  [[ -f /var/run/reboot-required ]] && reboot_req="Yes"

  if [[ "$CSV_MODE" == true ]]; then
    echo "Host,HardwareModel,Arch,CPU,Cores,OS,Kernel,Uptime,LoadAvg,RAMTotal,RAMUsed,RAMAvail,SwapTotal,SwapUsed,PendingUpdates,SecurityUpdates,RebootRequired"
    echo "$host,\"$hw_model\",$arch,\"$cpu_model\",$cpu_cores,\"$os\",$kernel,\"$uptime_pretty\",\"$load_avg\",$mem_total,$mem_used,$mem_avail,$swap_total,$swap_used,$pending_updates,$security_updates,$reboot_req"
    return 0
  fi

  # Human-Readable Report
  echo "================================================================================"
  echo "SYSTEM HARDWARE & OS AUDIT — Host: $host"
  echo "================================================================================"
  printf "  %-18s : %s\n" "Hardware Model" "$hw_model"
  printf "  %-18s : %s (%s cores)\n" "CPU / Arch" "$cpu_model" "$cpu_cores"
  printf "  %-18s : %s (Kernel: %s)\n" "OS Version" "$os" "$kernel"
  printf "  %-18s : %s (Load: %s)\n" "Uptime" "$uptime_pretty" "$load_avg"
  printf "  %-18s : %s used / %s total (%s available)\n" "Memory (RAM)" "$mem_used" "$mem_total" "$mem_avail"
  printf "  %-18s : %s used / %s total\n" "Swap" "$swap_used" "$swap_total"
  printf "  %-18s : %s total (%s security) | Reboot Required: %s\n" "Pending Updates" "$pending_updates" "$security_updates" "$reboot_req"
  echo ""
}

# ==============================================================================
# DISPATCHER: Executes the selected audit task locally
# ==============================================================================
run_local_audit() {
  case "$AUDIT_TASK" in
    mounts)  audit_docker_mounts ;;
    containers) audit_docker_containers ;;
    images)  audit_docker_images ;;
    volumes) audit_docker_volumes ;;  
    disks)   audit_disks ;;
    network) audit_network ;;
    system)  audit_system ;;
    *)
      echo "Unknown audit task: $AUDIT_TASK" >&2
      exit 1
      ;;
  esac
}

# ==============================================================================
# EXECUTION ENGINE: Handles local vs. multi-host SSH collection
# ==============================================================================
execute_collection() {
  if [[ "$ALL_HOSTS" == false ]]; then
    run_local_audit
    return 0
  fi

  local remote_args=("--${AUDIT_TASK}")
  [[ "$FILTER" == true ]] && remote_args+=("--filter")
  [[ "$CSV_MODE" == true ]] && remote_args+=("--csv")

  local first_host=true
  for target in "${TARGET_HOSTS[@]}"; do
    echo "Querying $target ($AUDIT_TASK)..." >&2

    local output
    if output=$(ssh -o ConnectTimeout=5 "$target" "bash -s -- ${remote_args[*]}" < "$0"); then
      if [[ "$CSV_MODE" == true ]]; then
        if [[ "$first_host" == true ]]; then
          printf '%s\n' "$output"
          first_host=false
        else
          printf '%s\n' "$output" | tail -n +2
        fi
      else
        printf '%s\n' "$output"
      fi
    else
      echo "Warning: Failed to collect data from $target" >&2
    fi
  done
}

# ==============================================================================
# MAIN WRAPPER: Handles logging destination (--logall vs stdout) and --all runs
# ==============================================================================
main_wrapper() {
  local tasks=()
  if [[ "$AUDIT_TASK" == "all" ]]; then
    #tasks=("mounts" "containers" "images" "volumes" "disks" "network")
    tasks=("mounts" "containers" "disks" "network" "system")
  else
    tasks=("$AUDIT_TASK")
  fi

  for task in "${tasks[@]}"; do
    AUDIT_TASK="$task"

    if [[ "$LOG_ALL" == true ]]; then
      mkdir -p "$LOGBASEDIR"

      local base_name
      case "$AUDIT_TASK" in
        mounts)  base_name="hosts_docker_mounts" ;;
        disks)   base_name="hosts_disk_details" ;;
        network) base_name="hosts_network_details" ;;
        containers) base_name="hosts_docker_containers" ;;  
        volumes) base_name="hosts_docker_volumes" ;;
        images) base_name="hosts_docker_volumes" ;;
        *)       base_name="hosts_${AUDIT_TASK}_details" ;;
      esac

      local ext="txt"
      [[ "$CSV_MODE" == true ]] && ext="csv"

      local outfile="${LOGBASEDIR}/${base_name}.${ext}"
      execute_collection > "$outfile"
      echo "Audit saved to: $outfile" >&2
    else
      execute_collection
    fi
  done
}


# ==============================================================================
# ARGUMENT PARSING & ENTRYPOINT
# ==============================================================================
while [[ $# -gt 0 ]]; do
  case "$1" in
    --mounts)
      AUDIT_TASK="mounts"
      shift
      ;;
    --containers)
      AUDIT_TASK="containers"
      shift
      ;;
    --disks)
      AUDIT_TASK="disks"
      shift
      ;;
    --network)
      AUDIT_TASK="network"
      shift
      ;;
    --all)
      AUDIT_TASK="all"
      shift
      ;;
    --system)
      AUDIT_TASK="system"
      shift
      ;;
    --filter)
      FILTER=true
      shift
      ;;
    --csv)
      CSV_MODE=true
      shift
      ;;
    --allhost)
      ALL_HOSTS=true
      shift
      ;;
    --logall)
      LOG_ALL=true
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

main_wrapper

