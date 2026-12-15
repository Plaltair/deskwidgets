#!/bin/sh
# Current weather from wttr.in, a free service.
#
# >>> Change LOCATION to your city. <<<
# Privacy: every refresh sends this location (and your IP address) to wttr.in.
# DeskWidgets itself makes no network requests: this script does. Delete the widget if you do not want that.
#
# Debugging: `curl -s 'https://wttr.in/Rome?format=j1' | ./weather.sh --stdin`
LOCATION="Rome"

# "07:12 PM" -> minutes since midnight (empty when it is not a time).
mins() {
  printf '%s' "$1" | awk 'NF == 2 && $1 ~ /^[0-9]+:[0-9][0-9]$/ { split($1, t, ":"); h = t[1] % 12; if ($2 == "PM") h += 12; print h * 60 + t[2] }'
}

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
  # Night: after sunset or before sunrise in the city. wttr.in gives sunrise and sunset in the
  # city's time but the observation in UTC (some answers also have the city's time), so when
  # there is no local time the offset comes from the longitude and the middle of the day.
  night=false
  rise=$(mins "$(get weather.0.astronomy.0.sunrise)")
  sunset=$(mins "$(get weather.0.astronomy.0.sunset)")
  local_time=$(get current_condition.0.localObsDateTime | cut -d' ' -f2-)
  if [ -n "$local_time" ]; then
    now=$(mins "$local_time"); lon=0; local=1
  else
    now=$(mins "$(get current_condition.0.observation_time)")
    lon=$(get nearest_area.0.longitude); local=0
  fi
  if [ -n "$now" ] && [ -n "$rise" ] && [ -n "$sunset" ]; then
    night=$(awk -v now="$now" -v rise="$rise" -v set="$sunset" -v lon="${lon:-0}" -v local="$local" '
      function md(x) { x = x % 1440; return x < 0 ? x + 1440 : x }
      BEGIN {
        off = local ? 0 : (rise + set) / 2 - (720 - 4 * lon)
        print (md(now - (rise - off)) >= md(set - rise)) ? "true" : "false"
      }' 2>/dev/null)
    [ "$night" = true ] || night=false
  fi
  # Symbol, and the two colors of the card (top, bottom): like the macOS weather widget.
  case "$code" in
    113) icon="sun.max.fill"; top="#2F6FC4"; bottom="#6CB0EC"
         [ "$night" = true ] && icon="moon.stars.fill" ;;
    116) icon="cloud.sun.fill"; top="#3F72B5"; bottom="#7FAEDB"
         [ "$night" = true ] && icon="cloud.moon.fill" ;;
    119|122) icon="cloud.fill"; top="#56677D"; bottom="#8A99AC" ;;
    143|248|260) icon="cloud.fog.fill"; top="#6A737F"; bottom="#A1A9B3" ;;
    200|386|389|392|395) icon="cloud.bolt.rain.fill"; top="#2D3240"; bottom="#586073" ;;
    179|227|230|323|326|329|332|335|338|368|371|350|374|377) icon="snowflake"; top="#5A6E86"; bottom="#A6B8CC" ;;
    176|263|266|293|296|299|302|305|308|311|314|353|356|359|362|365) icon="cloud.rain.fill"; top="#3C4A5C"; bottom="#6A7B8E" ;;
    *) icon="cloud.fill"; top="#56677D"; bottom="#8A99AC" ;;
  esac
  if [ "$night" = true ]; then
    case "$code" in
      113|116) top="#22264A"; bottom="#3D4A74" ;;
      *) top="#262A3A"; bottom="#454C62" ;;
    esac
  fi
  echo "{\"temp\": $temp, \"feels_like\": ${feels:-$temp}, \"humidity\": ${humidity:-0}, \"wind_kmh\": ${wind:-0}, \"description\": \"$desc\", \"icon\": \"$icon\", \"location\": \"$LOCATION\", \"night\": $night, \"top\": \"${top}F2\", \"bottom\": \"${bottom}F2\"}"
}

if [ "$1" = "--stdin" ]; then
  parse
else
  place=$(printf '%s' "$LOCATION" | sed 's/ /+/g')
  json=$(curl -sf --max-time 8 "https://wttr.in/${place}?format=j1") || { echo '{"error": "offline or service unavailable"}'; exit 0; }
  printf '%s' "$json" | parse
fi
