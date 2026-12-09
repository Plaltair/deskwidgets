#!/bin/sh
# Shows the track playing in Music or Spotify.
# The first time, macOS asks whether DeskWidgets may control the music app
# (System Settings > Privacy & Security > Automation).

escape() { printf '%s' "$1" | sed 's/\\/\\\\/g; s/"/\\"/g' | tr '\n\t' '  '; }

query() {
  # Only talk to an app that is already running: this never launches it.
  pgrep -qx "$1" || return 1
  osascript -e "tell application \"$1\"
    if player state is playing then
      return (name of current track) & \"|\" & (artist of current track) & \"|\" & (album of current track)
    end if
  end tell" 2>&1
}

for app in Music Spotify; do
  result=$(query "$app")
  case "$result" in
    *"-1743"*)
      echo "{\"playing\": false, \"error\": \"Allow DeskWidgets to control $app in System Settings > Privacy & Security > Automation\"}"
      exit 0 ;;
  esac
  if [ -n "$result" ]; then
    title=${result%%|*};   rest=${result#*|}
    artist=${rest%%|*};    album=${rest#*|}
    echo "{\"playing\": true, \"app\": \"$app\", \"title\": \"$(escape "$title")\", \"artist\": \"$(escape "$artist")\", \"album\": \"$(escape "$album")\"}"
    exit 0
  fi
done

echo '{"playing": false}'
