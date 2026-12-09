#!/bin/sh
# Button of the notes widget: marks the first open task as done ("- [ ]" becomes "- [x]").
FILE="${DESKWIDGETS_CONFIG_DIR:-$HOME/.config/deskwidgets}/notes.txt"
[ -f "$FILE" ] || exit 0
tmp="$FILE.tmp.$$"
awk '!changed && /^[ \t]*- \[ \]/ { sub(/\[ \]/, "[x]"); changed = 1 } { print }' "$FILE" > "$tmp" && mv "$tmp" "$FILE"
