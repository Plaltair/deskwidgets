#!/bin/sh
# The 5 processes using the most CPU, from `ps`. Prints {"processes": [{"name": "...", "cpu": 12.3}, ...]}.
# LC_ALL=C keeps the decimal separator a dot (valid JSON).
export LC_ALL=C
COUNT=5

list=$(ps -Arcwwo %cpu=,comm= | head -n "$COUNT" | awk '
  {
    cpu = $1; $1 = ""; sub(/^ +/, "", $0)
    gsub(/\\/, "\\\\", $0); gsub(/"/, "\\\"", $0)
    printf "%s{\"name\": \"%s\", \"cpu\": %s}", (n++ ? ", " : ""), $0, cpu
  }')
echo "{\"processes\": [$list]}"
