#!/bin/sh
# Copies example widgets into your DeskWidgets config folder.
#
#   ./Examples/install.sh              install every example
#   ./Examples/install.sh clock system install only these
#
# Existing files are never overwritten. Read a script before you run it: scripts run with your permissions.
set -e

here=$(cd "$(dirname "$0")" && pwd)
dest="${XDG_CONFIG_HOME:-$HOME/.config}/deskwidgets/widgets"
mkdir -p "$dest/scripts"

if [ $# -eq 0 ]; then
  set -- $(cd "$here/widgets" && ls *.yaml | sed 's/\.yaml$//')
fi

for name in "$@"; do
  src="$here/widgets/$name.yaml"
  if [ ! -f "$src" ]; then
    echo "skip   $name (no such example)"
    continue
  fi
  if [ -e "$dest/$name.yaml" ]; then
    echo "skip   $name (already installed)"
    continue
  fi
  cp "$src" "$dest/$name.yaml"
  # copy the scripts this widget refers to (its data script and any button scripts)
  for script in $(grep -o '\./scripts/[A-Za-z0-9._-]*' "$src" | sed 's|^\./scripts/||' | sort -u); do
    [ -e "$dest/scripts/$script" ] || cp -p "$here/widgets/scripts/$script" "$dest/scripts/$script"
  done
  # photos and other files a widget ships with live in widgets/images/<name>/
  if [ -d "$here/widgets/images/$name" ]; then
    mkdir -p "$dest/images"
    cp -Rn "$here/widgets/images/$name" "$dest/images/" 2>/dev/null || true
  fi
  echo "added  $name"
done
echo "Done. Widgets appear automatically if the app is running."
