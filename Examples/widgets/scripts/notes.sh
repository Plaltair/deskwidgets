#!/bin/sh
# Reads a plain text to-do list and prints it for the widget. No network: it is just your file.
#
# The file is notes.txt in the config folder (~/.config/deskwidgets/notes.txt). One task per line:
#   - [ ] something to do
#   - [x] something done
# Any other line is ignored, so you can add headings or comments. The file is created with a few
# sample tasks the first time this runs. Edit it with any editor: the widget follows within seconds.
#
# Prints: open (number of open tasks), done, more (how many are hidden), list (the first 6 open tasks, one per line,
# and a "+ N more" line when there are more).
FILE="${DESKWIDGETS_CONFIG_DIR:-$HOME/.config/deskwidgets}/notes.txt"
SHOW=6

if [ ! -f "$FILE" ]; then
  mkdir -p "$(dirname "$FILE")"
  printf '%s\n' "# My to-do list (one task per line)" "- [ ] Try the notes widget" \
    "- [ ] Edit this file with the pencil button" "- [x] Install DeskWidgets" > "$FILE"
fi

open=$(grep -c -E '^[[:space:]]*- \[ \]' "$FILE")
done=$(grep -c -i -E '^[[:space:]]*- \[x\]' "$FILE")
more=$((open > SHOW ? open - SHOW : 0))

list=$(grep -E '^[[:space:]]*- \[ \]' "$FILE" | sed -E 's/^[[:space:]]*- \[ \][[:space:]]*//' | head -n "$SHOW" |
  awk '{ gsub(/\\/, "\\\\"); gsub(/"/, "\\\""); gsub(/\t/, " "); printf "%s\342\227\213 %s", (n++ ? "\\n" : ""), $0 }')

[ "$more" -gt 0 ] && list="$list\n+ $more more"
printf '{"open": %d, "done": %d, "more": %d, "list": "%s"}\n' "$open" "$done" "$more" "$list"
