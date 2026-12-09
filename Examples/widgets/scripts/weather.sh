#!/bin/sh
# Current weather from wttr.in, a free service.
#
# >>> Change LOCATION to your city. <<<
# Privacy: every refresh sends this location (and your IP address) to wttr.in.
# DeskWidgets itself makes no network requests: this script does. Delete the widget if you do not want that.
#
# Debugging: `curl -s 'https://wttr.in/Rome?format=j1' | ./weather.sh --stdin`
LOCATION="Rome"

parse() {
  json=$(cat)
  get() { printf '%s' "$json" | plutil -extract "$1" raw -o - - 2>/dev/null; }
  temp=$(get current_condition.0.temp_C)
  [ -z "$temp" ] && { echo '{"error": "no weather data"}'; return; }
  feels=$(get current_condition.0.FeelsLikeC)
  humidity=$(get current_condition.0.humidity)
  wind=$(get current_condition.0.windspeedKmph)
  code=$(get current_condition.0.weatherCode)
  desc=$(get current_condition.0.weatherDesc.0.value | sed 's/\\/\\\\/g; s/"/\\"/g')
  case "$code" in
    113) icon="sun.max.fill" ;;
    116) icon="cloud.sun.fill" ;;
    119|122) icon="cloud.fill" ;;
    143|248|260) icon="cloud.fog.fill" ;;
    200|386|389|392|395) icon="cloud.bolt.rain.fill" ;;
    179|227|230|323|326|329|332|335|338|368|371|350|374|377) icon="snowflake" ;;
    176|263|266|293|296|299|302|305|308|311|314|353|356|359|362|365) icon="cloud.rain.fill" ;;
    *) icon="cloud.fill" ;;
  esac
  echo "{\"temp\": $temp, \"feels_like\": ${feels:-$temp}, \"humidity\": ${humidity:-0}, \"wind_kmh\": ${wind:-0}, \"description\": \"$desc\", \"icon\": \"$icon\", \"location\": \"$LOCATION\"}"
}

if [ "$1" = "--stdin" ]; then
  parse
else
  place=$(printf '%s' "$LOCATION" | sed 's/ /+/g')
  json=$(curl -sf --max-time 8 "https://wttr.in/${place}?format=j1") || { echo '{"error": "offline or service unavailable"}'; exit 0; }
  printf '%s' "$json" | parse
fi
