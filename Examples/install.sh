#!/bin/sh
# Copies example widgets into your DeskWidgets config folder.
#
#   ./Examples/install.sh                   install every example widget
#   ./Examples/install.sh clock system      install only these
#   ./Examples/install.sh --setup calm      install a ready-made desktop (several widgets that look good together)
#
# Existing files are never overwritten. Read a script before you run it: scripts run with your permissions.
set -e

here=$(cd "$(dirname "$0")" && pwd)
dest="${XDG_CONFIG_HOME:-$HOME/.config}/deskwidgets/widgets"
mkdir -p "$dest"

# install_widget <folder with the yaml> <name>
# Each widget gets a folder of its own: <name>/widget.yaml with its scripts and images.
install_widget() {
  src="$1/$2.yaml"
  name="$2"
  if [ ! -f "$src" ]; then
    echo "skip   $name (no such example)"
    return
  fi
  if [ -e "$dest/$name.yaml" ] || [ -e "$dest/$name/widget.yaml" ]; then
    echo "skip   $name (already installed)"
    return
  fi
  mkdir -p "$dest/$name/scripts"
  # what the widget watches outside its folder is one step further away from there
  sed 's|file: \.\./|file: ../../|' "$src" > "$dest/$name/widget.yaml"
  # copy the scripts this widget refers to (its data script and any button scripts)
  for script in $(grep -o '\./scripts/[A-Za-z0-9._-]*' "$src" | sed 's|^\./scripts/||' | sort -u); do
    [ -e "$dest/$name/scripts/$script" ] || cp -p "$here/widgets/scripts/$script" "$dest/$name/scripts/$script"
    # photos and other files a script works on live in widgets/images/<script name>/
    if [ -d "$here/widgets/images/${script%.sh}" ]; then
      mkdir -p "$dest/$name/images"
      cp -Rn "$here/widgets/images/${script%.sh}" "$dest/$name/images/" 2>/dev/null || true
    fi
  done
  # photos and other files a widget ships with live in widgets/images/<name>/
  if [ -d "$here/widgets/images/$name" ]; then
    mkdir -p "$dest/$name/images"
    cp -Rn "$here/widgets/images/$name" "$dest/$name/images/" 2>/dev/null || true
  fi
  rmdir "$dest/$name/scripts" 2>/dev/null || true
  echo "added  $name"
}

if [ "$1" = "--setup" ]; then
  setup="$2"
  folder="$here/setups/$setup"
  if [ -z "$setup" ] || [ ! -d "$folder" ]; then
    echo "usage: install.sh --setup <name>   (available: $(ls "$here/setups" | tr '\n' ' '))" >&2
    exit 1
  fi
  for file in "$folder"/*.yaml; do
    install_widget "$folder" "$(basename "$file" .yaml)"
  done
  echo "Done. The '$setup' setup appears automatically if the app is running."
  exit 0
fi

if [ $# -eq 0 ]; then
  set -- $(cd "$here/widgets" && ls *.yaml | sed 's/\.yaml$//')
fi
for name in "$@"; do
  install_widget "$here/widgets" "$name"
done
echo "Done. Widgets appear automatically if the app is running."
