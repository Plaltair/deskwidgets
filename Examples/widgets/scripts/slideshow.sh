#!/bin/sh
# Picks the photo to show from images/slideshow/ and prints it for the widget.
# Photos change every PERIOD seconds by themselves; slideshow-step.sh (the < > buttons) moves them by hand.
#
# Prints: image (path relative to the widget file), title, index (1-based), count, dots ("● ○ ○ …").
# Add your own .jpg/.jpeg/.png files to the folder: they are picked up on the next run.
PERIOD=8
DIR="images/slideshow"
STATE="${TMPDIR:-/tmp}/deskwidgets-slideshow"

escape() { printf '%s' "$1" | sed 's/\\/\\\\/g; s/"/\\"/g'; }

set -- "$DIR"/*.jpg "$DIR"/*.jpeg "$DIR"/*.png
files=""; count=0
for f in "$@"; do
  [ -f "$f" ] || continue
  files="$files$f
"
  count=$((count + 1))
done
if [ "$count" -eq 0 ]; then
  echo "{\"error\": \"no photos in $DIR\", \"count\": 0}"
  exit 0
fi

start=0; offset=0
[ -f "$STATE" ] && read -r start offset < "$STATE"
now=$(date +%s)
index=$(( ( (now - start) / PERIOD + offset ) % count ))
[ "$index" -lt 0 ] && index=$((index + count))

file=$(printf '%s' "$files" | sed -n "$((index + 1))p")
base=${file##*/}
title=$(sed -n "s/^$base|//p" "$DIR/captions.txt" 2>/dev/null | head -1)
[ -z "$title" ] && title=$(printf '%s' "${base%.*}" | tr '_-' '  ')

dots=""
i=0
while [ "$i" -lt "$count" ]; do
  if [ "$i" -eq "$index" ]; then dots="${dots}● "; else dots="${dots}○ "; fi
  i=$((i + 1))
done

echo "{\"image\": \"$(escape "$file")\", \"title\": \"$(escape "$title")\", \"index\": $((index + 1)), \"count\": $count, \"dots\": \"${dots% }\"}"
