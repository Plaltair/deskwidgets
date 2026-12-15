#!/bin/bash
# Retakes the pictures of docs/images with the neutral light look: a pale wallpaper and white cards.
#
#   Tools/make-pictures.sh            all of them
#   Tools/make-pictures.sh studio     only the named ones: studio desktop widgets weather gif, or one example's
#                                     name (slideshow, pomodoro...)
#
# It runs the Debug build of the app (see AGENTS.md) against throwaway configs with made-up data (a fake
# music player, fake folders, a short to-do list), so nothing of yours appears and nothing of yours is touched.
# A window capture has no backdrop blur, so the cards are drawn as solid white here (`material` removed).
# The real glass is in the examples themselves. Needs a Mac with a screen; leave the mouse alone while it runs.
set -euo pipefail

root=$(cd "$(dirname "$0")/.." && pwd)
app="$root/.build/xcode/Build/Products/Debug/DeskWidgets.app/Contents/MacOS/DeskWidgets"
tools="$root/Tools/picture-tools.swift"
images="$root/docs/images"
work=$(mktemp -d)
trap 'kill $(jobs -p) 2>/dev/null || true' EXIT
[ -x "$app" ] || { echo "build the app first (xcodebuild ... DeskWidgetsApp)"; exit 1; }
pgrep -x DeskWidgets >/dev/null && { echo "quit DeskWidgets first: it would show up in the captures"; exit 1; }

read -r screen_w screen_h < <(osascript -e 'tell application "Finder" to get bounds of window of desktop' | awk -F', ' '{print $3, $4}')
wanted=${*:-studio desktop widgets weather gif}
want() { [[ " $wanted " == *" $1 "* ]]; }

# --- made-up data -------------------------------------------------------------------------------------------
data="$work/data"
mkdir -p "$data/Pictures" "$data/Downloads" "$data/Desktop"
pics="$root/Examples/widgets/images/slideshow"
cp "$pics/marmolada.jpg" "$data/Pictures/Alps.jpg"; cp "$pics/crete.jpg" "$data/Pictures/Crete.jpg"
cp "$pics/dunes.jpg" "$data/Pictures/Dunes.jpg"; cp "$pics/livigno.jpg" "$data/Pictures/Livigno.jpg"
pdf='%PDF-1.1\n1 0 obj<</Type/Catalog/Pages 2 0 R>>endobj 2 0 obj<</Type/Pages/Kids[3 0 R]/Count 1>>endobj 3 0 obj<</Type/Page/Parent 2 0 R/MediaBox[0 0 200 200]>>endobj\ntrailer<</Root 1 0 R>>\n'
printf '%b' "$pdf" > "$data/Pictures/Plan.pdf"
for place in Downloads Desktop; do
  cp "$pics/dunes.jpg" "$data/$place/Dunes.jpg"; cp "$pics/crete.jpg" "$data/$place/Crete.jpg"
  printf '%b' "$pdf" > "$data/$place/Report.pdf"; printf 'notes\n' > "$data/$place/Ideas.txt"; printf 'a,b\n1,2\n' > "$data/$place/Budget.csv"
done
# Newest first, as a folder sorted by date shows them.
n=0; for f in Plan.pdf Livigno.jpg Dunes.jpg Crete.jpg Alps.jpg; do n=$((n+1)); touch -t "20261215120$n" "$data/Pictures/$f"; done

# --- helpers ------------------------------------------------------------------------------------------------
# cfg <name> [widget...]: a config folder with these examples (or `--setup name`), made-up data and light cards.
cfg() {
  local dir="$work/cfg-$1"; shift
  rm -rf "$dir"; mkdir -p "$dir"
  XDG_CONFIG_HOME="$dir" "$root/Examples/install.sh" "$@" >/dev/null
  printf '%s\n' "- [ ] Water the plants" "- [ ] Review the pull request" "- [ ] Book train tickets" > "$dir/deskwidgets/notes.txt"
  for f in "$dir"/deskwidgets/widgets/*/widget.yaml; do
    perl -0pi -e 's/^[ \t]*material:\s*popover\n//mg; s/#FFFFFFB8/#FFFFFFD9/g;
                  s/material:\s*hudWindow,\s*color:\s*"#00000033"/color: "#00000066"/g;
                  s/material:\s*hudWindow(?=,?\s*radius)/color: "#FFFFFFEB"/g;
                  s/\nname:[^\n]*/$&\ntheme: light/ unless /\ntheme:/;
                  s/~\/Pictures/'"${data//\//\\/}"'\/Pictures/g; s/~\/Downloads/'"${data//\//\\/}"'\/Downloads/g;
                  s/~\/Desktop/'"${data//\//\\/}"'\/Desktop/g' "$f"
  done
  for s in "$dir"/deskwidgets/widgets/*/scripts/now-playing.sh; do
    [ -f "$s" ] && printf '#!/bin/sh\necho %s\n' "'{\"playing\": true, \"has_track\": true, \"state\": \"playing\", \"app\": \"Music\", \"title\": \"Northern Lights\", \"artist\": \"The Quiet Hours\", \"album\": \"Dawn\"}'" > "$s"
  done
  for s in "$dir"/deskwidgets/widgets/*/scripts/top-processes.sh; do
    [ -f "$s" ] && printf '#!/bin/sh\necho %s\n' "'{\"processes\": [{\"name\": \"Xcode\", \"cpu\": 34.2}, {\"name\": \"Safari\", \"cpu\": 12.6}, {\"name\": \"Music\", \"cpu\": 4.1}, {\"name\": \"Terminal\", \"cpu\": 2.3}, {\"name\": \"Finder\", \"cpu\": 0.8}]}'" > "$s"
  done
  for s in "$dir"/deskwidgets/widgets/weather/scripts/weather.sh; do [ -f "$s" ] && sed -i '' 's/^LOCATION=.*/LOCATION="Napoli"/' "$s"; done
  echo "$dir"
}

# start <cfg>: runs the app on it; sets $pid. The argument is an override for this process only: widgets you
# turned off in the app (a widget of the same name) would otherwise not show, and nothing is written to your settings.
start() {
  XDG_CONFIG_HOME="$1" DESKWIDGETS_CONFIG_DIR="$1/deskwidgets" TMPDIR="$1" "$app" -DeskWidgets.disabledWidgets "()" >/dev/null 2>&1 &
  pid=$!
}
stop() { kill "$pid" 2>/dev/null || true; wait "$pid" 2>/dev/null || true; }
windows() { swift "$tools" windows "$pid"; }
# grab <id> <file>: the window alone, with its transparent corners.
grab() { screencapture -x -o -l "$1" "$2"; }
# stable <id> <file>: waits until two captures in a row are identical (a photo is not in the middle of a fade).
stable() {
  local last=""
  for _ in $(seq 1 12); do
    grab "$1" "$2"; local now; now=$(md5 -q "$2")
    [ "$now" = "$last" ] && return 0
    last=$now; sleep 0.7
  done
}
wallpaper() { swift "$root/Tools/make-wallpaper.swift" "$work/wall-$1x$2.png" "$1" "$2" 2 >/dev/null; echo "$work/wall-$1x$2.png"; }

# --- one widget at a time -----------------------------------------------------------------------------------
shoot_one() { # shoot_one <example> <seconds to wait> <output>
  local dir; dir=$(cfg "$1" "$1")
  start "$dir"; sleep "$2"
  local line; line=$(windows | head -1)
  [ -n "$line" ] || { stop; echo "no window for $1"; return 1; }
  stable "${line%% *}" "$3"
  stop
  echo "$1 -> ${3#$root/}"
}

for name in pomodoro notes network quick-note quick-search downloads folder-icons top-processes; do
  if want widgets || want "$name"; then shoot_one "$name" 5 "$images/$name.png"; fi
done
if want widgets || want system-history; then shoot_one system-history 24 "$images/system-history.png"; fi
if want widgets || want slideshow; then shoot_one slideshow 6 "$images/slideshow.png"; fi
if want weather; then shoot_one weather 8 "$images/weather.png"; fi

# --- the studio setup on a desktop --------------------------------------------------------------------------
if want studio; then
  dir=$(cfg studio --setup studio)
  start "$dir"; sleep 9
  caps="$work/studio"; mkdir -p "$caps"; args=()
  while read -r id x y w h; do
    # Told apart by where each one sits on this screen.
    col=$(( x + w / 2 < screen_w / 3 ? 0 : x + w / 2 > screen_w * 2 / 3 ? 2 : 1 ))
    row=$(( y + h / 2 < screen_h / 3 ? 0 : y + h / 2 > screen_h * 2 / 3 ? 2 : 1 ))
    stable "$id" "$caps/$row$col.png"; args+=("$caps/$row$col.png" "$x" "$y" "$w" "$h")
  done < <(windows)
  stop
  swift "$tools" compose "$(wallpaper 1680 1050)" "$images/studio.jpg" 1680 1050 "$screen_w" "$screen_h" 2400 "${args[@]}"
  echo "studio -> docs/images/studio.jpg"
fi

# --- several examples together ------------------------------------------------------------------------------
if want desktop; then
  caps="$work/desktop"; mkdir -p "$caps"; args=()
  place() { # place <example> <x> <y> <seconds>: where it goes on the 1600 x 1000 desktop
    local dir; dir=$(cfg "d-$1" "$1"); start "$dir"; sleep "$4"
    local line; line=$(windows | head -1); read -r id _ _ w h <<<"$line"
    stable "$id" "$caps/$1.png"; stop
    args+=("$caps/$1.png" "$2" "$3" "$w" "$h")
  }
  place clock 60 50 4; place calendar 520 50 4; place system-history 860 50 20; place system-gauges 1240 50 6
  place notes 1240 300 5; place pomodoro 1240 560 5; place top-processes 640 640 5
  place slideshow 40 620 6; place now-playing 1060 830 5
  MENUBAR=0 swift "$tools" compose "$(wallpaper 1600 1000)" "$images/desktop.jpg" 1600 1000 1600 1000 1600 "${args[@]}"
  echo "desktop -> docs/images/desktop.jpg"
fi

# --- the animated picture: still, then moving under the pointer ---------------------------------------------
now() { perl -MTime::HiRes=time -e 'printf "%.3f", time'; }
if want gif; then
  dir=$(cfg gif gif); start "$dir"; sleep 5
  read -r id x y w h < <(windows | head -1)
  frames="$work/gif"; mkdir -p "$frames"; n=0
  tile_w=360; tile_h=300; tile=$(wallpaper $tile_w $tile_h)
  tx=$(( (tile_w - w) / 2 )); ty=$(( (tile_h - h) / 2 ))
  # Capturing is quick, composing is slow: take every frame first, then put them on the wallpaper.
  capture() { for _ in $(seq 1 "$1"); do n=$((n+1)); grab "$id" "$(printf '%s/f%03d-window.png' "$frames" "$n")"; done; }
  cx=$(( x + w / 2 )); cy=$(( y + h / 2 ))
  swift "$tools" pointer $(( cx - 400 )) $(( cy + 300 )); sleep 0.8; capture 3
  swift "$tools" glide $(( cx - 400 )) $(( cy + 300 )) "$cx" "$cy"; sleep 0.1
  t0=$(now); capture 24; t1=$(now)
  swift "$tools" glide "$cx" "$cy" $(( cx - 400 )) $(( cy + 300 )); sleep 0.8; capture 3
  stop
  delay=$(perl -e "printf '%.2f', ($t1 - $t0) / 24")
  for f in "$frames"/f???-window.png; do
    MENUBAR=0 swift "$tools" compose "$tile" "${f%-window.png}.png" $tile_w $tile_h $tile_w $tile_h 720 "$f" $tx $ty $w $h
  done
  swift "$tools" gif "$images/gif-widget.gif" "$delay" 720 "$frames"/f???.png
  echo "gif -> docs/images/gif-widget.gif ($n frames, ${delay}s each)"
fi
