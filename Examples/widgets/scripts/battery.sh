#!/bin/sh
# Battery level and charging state, from `pmset`.
out=$(pmset -g batt)
line=$(echo "$out" | grep -i 'InternalBattery')

if [ -z "$line" ]; then
  echo '{"has_battery": false}'
  exit 0
fi

percent=$(echo "$line" | grep -o '[0-9]*%' | head -1 | tr -d '%')
state=$(echo "$line" | sed -n 's/.*%; *\([^;]*\);.*/\1/p')
remaining=$(echo "$line" | grep -o '[0-9]*:[0-9][0-9] remaining' | cut -d' ' -f1)
plugged=false
echo "$out" | grep -q "AC Power" && plugged=true
charging=false
case "$state" in
  charging|"finishing charge") charging=true ;;
esac

echo "{\"has_battery\": true, \"percent\": ${percent:-0}, \"charging\": $charging, \"plugged\": $plugged, \"state\": \"$state\", \"remaining\": \"$remaining\"}"
