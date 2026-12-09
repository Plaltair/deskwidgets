#!/bin/sh
# Controls the player that is running: Music or Spotify.
# Usage: music-control.sh playpause | next | previous
# It never launches a player; if none is running it does nothing.

case "$1" in
  playpause|next|previous) command="$1" ;;
  *) echo "usage: music-control.sh playpause|next|previous" >&2; exit 2 ;;
esac

# AppleScript spells these two commands differently.
case "$command" in
  next) verb="next track" ;;
  previous) verb="previous track" ;;
  playpause) verb="playpause" ;;
esac

for app in Music Spotify; do
  if pgrep -qx "$app"; then
    osascript -e "tell application \"$app\" to $verb"
    exit 0
  fi
done
exit 0
