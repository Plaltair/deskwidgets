#!/bin/sh
# Download and upload speed of the main network interface, and free disk space. All from tools that ship with macOS.
# Speed is the change in the interface counters since the previous run, which is kept in a small file in $TMPDIR
# (so the first reading shows 0). LC_ALL=C keeps the decimal separator a dot (valid JSON).
export LC_ALL=C
STATE="${TMPDIR:-/tmp}/deskwidgets-network"

iface=$(route -n get default 2>/dev/null | awk '/interface:/ { print $2; exit }')
if [ -z "$iface" ]; then
  echo '{"error": "no network connection"}'
  exit 0
fi

# Counters are read from the end of the line, because the Address column is empty on some interfaces.
counters=$(netstat -ib -I "$iface" 2>/dev/null | awk '$3 ~ /^<Link/ { print $(NF-4), $(NF-1); exit }')
set -- $counters
rx=${1:-0}; tx=${2:-0}
now=$(date +%s)

down=0; up=0
if [ -f "$STATE" ]; then
  read -r then_ts then_iface then_rx then_tx < "$STATE"
  dt=$((now - then_ts))
  if [ "$then_iface" = "$iface" ] && [ "$dt" -gt 0 ] && [ "$rx" -ge "$then_rx" ] && [ "$tx" -ge "$then_tx" ]; then
    down=$(( (rx - then_rx) / dt )); up=$(( (tx - then_tx) / dt ))
  fi
fi
echo "$now $iface $rx $tx" > "$STATE"

human() {
  awk -v b="$1" 'BEGIN {
    if (b >= 1048576)      printf "%.1f MB/s", b / 1048576
    else if (b >= 1024)    printf "%.0f KB/s", b / 1024
    else                   printf "%d B/s", b
  }'
}

disk=$(df -k /System/Volumes/Data 2>/dev/null | awk 'NR == 2 { printf "%.0f %.1f", $3 / ($3 + $4) * 100, $4 / 1048576 }')
[ -z "$disk" ] && disk=$(df -k / | awk 'NR == 2 { printf "%.0f %.1f", $3 / ($3 + $4) * 100, $4 / 1048576 }')
set -- $disk

printf '{"interface": "%s", "down": "%s", "up": "%s", "down_bytes": %d, "up_bytes": %d, "disk": {"percent": %s, "free_gb": %s}}\n' \
  "$iface" "$(human "$down")" "$(human "$up")" "$down" "$up" "${1:-0}" "${2:-0}"
