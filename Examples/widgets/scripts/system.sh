#!/bin/sh
# CPU and memory use, from tools that ship with macOS.
# LC_ALL=C keeps the decimal separator a dot (valid JSON), whatever your language is.
export LC_ALL=C

ncpu=$(sysctl -n hw.logicalcpu)
cpu=$(ps -A -o %cpu= | awk -v n="$ncpu" '{ s += $1 } END { p = s / n; if (p > 100) p = 100; printf "%.1f", p }')

pagesize=$(sysctl -n hw.pagesize)
total=$(sysctl -n hw.memsize)
mem=$(vm_stat | awk -v ps="$pagesize" -v total="$total" '
  /^Pages active/                { a = $3 + 0 }
  /^Pages wired down/            { w = $4 + 0 }
  /^Pages occupied by compressor/ { c = $5 + 0 }
  END {
    used = (a + w + c) * ps
    printf "%.1f %.2f %.1f", used / total * 100, used / 1073741824, total / 1073741824
  }')
set -- $mem

echo "{\"cpu\": {\"percent\": $cpu}, \"mem\": {\"percent\": $1, \"used_gb\": $2, \"total_gb\": $3}}"
