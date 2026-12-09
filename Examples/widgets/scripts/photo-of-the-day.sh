#!/bin/sh
# Wikipedia's featured picture of the day, saved next to the widget so the `image` component can show it.
#
# Privacy: every refresh asks en.wikipedia.org for today's feed (your IP address is visible to Wikimedia), and
# the photo is downloaded once a day into images/potd/. DeskWidgets itself makes no network requests: this script
# does. Delete the widget if you do not want that. The photo's author and license are printed in the widget;
# most featured pictures are free to reuse with credit (see the file page on Commons).
#
# Debugging: `curl -s https://en.wikipedia.org/api/rest_v1/feed/featured/2026/01/01 | POTD_NO_DOWNLOAD=1 ./photo-of-the-day.sh --stdin`
DIR="images/potd"
UA="DeskWidgets-example/1.0"

escape() { printf '%s' "$1" | tr '\n\t' '  ' | sed 's/\\/\\\\/g; s/"/\\"/g'; }

parse() {
  json=$(cat)
  get() { printf '%s' "$json" | plutil -extract "$1" raw -o - - 2>/dev/null; }
  url=$(get image.thumbnail.source)
  [ -z "$url" ] && { echo '{"error": "no picture today"}'; return; }
  title=$(get image.description.text)
  artist=$(get image.artist.text)
  license=$(get image.license.type)
  day=${DAY:-$(date -u +%Y-%m-%d)}
  file="$DIR/$day.jpg"

  mkdir -p "$DIR"
  if [ ! -s "$file" ] && [ -z "$POTD_NO_DOWNLOAD" ]; then
    if curl -sfL --max-time 20 -A "$UA" -o "$file.part" "$url" && [ -s "$file.part" ]; then
      mv "$file.part" "$file"
      # Keep the folder small: only the last 3 days stay.
      ls -1 "$DIR"/*.jpg 2>/dev/null | sort -r | tail -n +4 | while read -r old; do rm -f "$old"; done
    else
      rm -f "$file.part"
      # Offline: show the last photo we have, if any.
      file=$(ls -1 "$DIR"/*.jpg 2>/dev/null | sort | tail -1)
      [ -z "$file" ] && { echo '{"error": "offline or service unavailable"}'; return; }
    fi
  fi
  credit="Photo: ${artist:-unknown}"
  [ -n "$license" ] && credit="$credit, $license"
  echo "{\"image\": \"$(escape "$file")\", \"title\": \"$(escape "${title:-Picture of the day}")\", \"credit\": \"$(escape "$credit")\"}"
}

if [ "$1" = "--stdin" ]; then
  parse
else
  feed=$(curl -sf --max-time 10 -A "$UA" "https://en.wikipedia.org/api/rest_v1/feed/featured/$(date -u +%Y/%m/%d)") || {
    last=$(ls -1 "$DIR"/*.jpg 2>/dev/null | sort | tail -1)
    if [ -n "$last" ]; then echo "{\"image\": \"$(escape "$last")\", \"title\": \"Offline\", \"credit\": \"showing the last photo\"}"
    else echo '{"error": "offline or service unavailable"}'; fi
    exit 0
  }
  printf '%s' "$feed" | parse
fi
