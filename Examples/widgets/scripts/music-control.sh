#!/bin/sh
# Controls the player that is running: Music or Spotify.
# Usage: music-control.sh playpause | next | previous
# It never launches a player; if none is running it does nothing.
#
# For playpause it waits (up to 3 seconds) until the player reports the new state. Music keeps saying
# "playing" for a moment after a pause (it fades out), and the widget reads the state as soon as this
# script ends: without the wait it would briefly show the old state again.

case "$1" in
  playpause|next|previous) command="$1" ;;
  *) echo "usage: music-control.sh playpause|next|previous" >&2; exit 2 ;;
esac

for app in Music Spotify; do
  pgrep -qx "$app" || continue
  case "$command" in
    next) osascript -e "tell application \"$app\" to next track" ;;
    previous) osascript -e "tell application \"$app\" to previous track" ;;
    playpause)
      osascript -e "tell application \"$app\"
        set startState to player state as text
        playpause
        repeat 30 times
          if (player state as text) is not startState then exit repeat
          delay 0.1
        end repeat
      end tell" ;;
  esac
  exit 0
done
exit 0
