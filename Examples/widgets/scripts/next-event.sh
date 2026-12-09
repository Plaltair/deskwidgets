#!/bin/sh
# Your next calendar event, using icalBuddy (https://hasseg.org/icalBuddy/):
#   brew install ical-buddy
# The first run makes macOS ask for calendar access.

escape() { printf '%s' "$1" | sed 's/\\/\\\\/g; s/"/\\"/g'; }

if ! command -v icalBuddy >/dev/null 2>&1; then
  echo '{"has_event": false, "error": "icalBuddy not found. Install it with: brew install ical-buddy"}'
  exit 0
fi

# One line: "<when> @@ <title>" for the first event from now until the day after tomorrow.
line=$(icalBuddy -n -nc -nrd -b "" -eed -li 1 -iep "title,datetime" -po "datetime,title" -ps " @@ " \
  -tf "%H:%M" -df "%a %d %b" eventsToday+2 2>/dev/null | head -1)

if [ -z "$line" ]; then
  echo '{"has_event": false}'
  exit 0
fi

when=${line%% @@ *}
title=${line#* @@ }
echo "{\"has_event\": true, \"title\": \"$(escape "$title")\", \"when\": \"$(escape "$when")\"}"
