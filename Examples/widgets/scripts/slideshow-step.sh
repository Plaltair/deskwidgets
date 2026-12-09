#!/bin/sh
# Moves the slideshow by hand: slideshow-step.sh next | previous
# It restarts the timer, so the photo you land on stays for a full period.
PERIOD=8
DIR="images/slideshow"
STATE="${TMPDIR:-/tmp}/deskwidgets-slideshow"

case "$1" in
  next) step=1 ;;
  previous) step=-1 ;;
  *) echo "usage: slideshow-step.sh next|previous" >&2; exit 2 ;;
esac

count=0
for f in "$DIR"/*.jpg "$DIR"/*.jpeg "$DIR"/*.png; do
  [ -f "$f" ] && count=$((count + 1))
done
[ "$count" -eq 0 ] && exit 0

start=0; offset=0
[ -f "$STATE" ] && read -r start offset < "$STATE"
now=$(date +%s)
index=$(( ( (now - start) / PERIOD + offset ) % count ))
[ "$index" -lt 0 ] && index=$((index + count))
index=$(( (index + step + count) % count ))
echo "$now $index" > "$STATE"
