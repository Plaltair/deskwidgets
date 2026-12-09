#!/bin/sh
# Shows the current track of Music or Spotify, playing or paused.
# Prints: playing (true/false), has_track (true while a track is loaded, even paused), state, app, title, artist, album.
# The first time, macOS asks whether DeskWidgets may control the music app
# (System Settings > Privacy & Security > Automation).

escape() { printf '%s' "$1" | sed 's/\\/\\\\/g; s/"/\\"/g' | tr '\n\t' '  '; }

# Sets $result to "state|title|artist|album" for a loaded track, or to "" (not running, stopped,
# or an error). Sets $denied when macOS has not allowed the control yet.
query() {
  result=""
  # Only talk to an app that is already running: this never launches it.
  pgrep -qx "$1" || return 0
  out=$(osascript -e "tell application \"$1\"
    set playerStatus to player state as text
    if playerStatus is \"playing\" or playerStatus is \"paused\" then
      return playerStatus & \"|\" & (name of current track) & \"|\" & (artist of current track) & \"|\" & (album of current track)
    end if
  end tell" 2>&1) && result=$out && return 0
  case "$out" in *"-1743"*) denied=1 ;; esac
  return 0
}

denied=""
for app in Music Spotify; do
  query "$app"
  if [ -n "$denied" ]; then
    echo "{\"playing\": false, \"has_track\": false, \"error\": \"Allow DeskWidgets to control $app in System Settings > Privacy & Security > Automation\"}"
    exit 0
  fi
  if [ -n "$result" ]; then
    state=${result%%|*};   rest=${result#*|}
    title=${rest%%|*};     rest=${rest#*|}
    artist=${rest%%|*};    album=${rest#*|}
    playing=false; [ "$state" = "playing" ] && playing=true
    echo "{\"playing\": $playing, \"has_track\": true, \"state\": \"$state\", \"app\": \"$app\", \"title\": \"$(escape "$title")\", \"artist\": \"$(escape "$artist")\", \"album\": \"$(escape "$album")\"}"
    exit 0
  fi
done

echo '{"playing": false, "has_track": false}'
