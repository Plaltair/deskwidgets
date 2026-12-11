#!/bin/sh
# Field of the quick note widget: adds the typed text as a new open task ("- [ ] text") to notes.txt.
# The text arrives as the first argument, exactly as typed (it never goes through a shell).
FILE="${DESKWIDGETS_CONFIG_DIR:-$HOME/.config/deskwidgets}/notes.txt"
# A line break inside the text would make two tasks; keep it on one line.
line=$(printf '%s' "$1" | tr '\n\r\t' '   ' | sed -e 's/^ *//' -e 's/ *$//')
[ -n "$line" ] || exit 0
mkdir -p "$(dirname "$FILE")"
# Starts on a new line even when the file does not end with one.
[ -s "$FILE" ] && [ -n "$(tail -c 1 "$FILE")" ] && printf '\n' >> "$FILE"
printf '%s\n' "- [ ] $line" >> "$FILE"
