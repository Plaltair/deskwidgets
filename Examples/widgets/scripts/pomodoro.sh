#!/bin/sh
# Pomodoro timer: 25 minutes of focus, then a 5 minute break. Prints the state for the widget:
# phase (focus|break), running, time ("24:31"), percent (elapsed in this phase), sessions (focus rounds done).
# pomodoro-control.sh (the buttons) changes the state; this script only reads it, and moves to the next
# phase, with a notification (not with POMODORO_QUIET=1), when the time is up. The timer then waits for play.
FOCUS=1500
BREAK=300
STATE="${TMPDIR:-/tmp}/deskwidgets-pomodoro"

phase=focus; running=0; end=0; remaining=$FOCUS; sessions=0
[ -f "$STATE" ] && read -r phase running end remaining sessions < "$STATE"
now=$(date +%s)

if [ "$running" -eq 1 ]; then
  remaining=$((end - now))
  if [ "$remaining" -le 0 ]; then
    if [ "$phase" = focus ]; then
      sessions=$((sessions + 1)); phase=break; remaining=$BREAK; message="Focus round done. Take a break."
    else
      phase=focus; remaining=$FOCUS; message="Break over. Ready to focus?"
    fi
    running=0
    echo "$phase $running 0 $remaining $sessions" > "$STATE"
    [ -z "$POMODORO_QUIET" ] && osascript -e "display notification \"$message\" with title \"Pomodoro\"" >/dev/null 2>&1
  fi
fi

if [ "$phase" = focus ]; then total=$FOCUS; else total=$BREAK; fi
percent=$(( (total - remaining) * 100 / total ))
if [ "$running" -eq 1 ]; then flag=true; else flag=false; fi
printf '{"phase": "%s", "running": %s, "time": "%02d:%02d", "percent": %d, "sessions": %d}\n' \
  "$phase" "$flag" $((remaining / 60)) $((remaining % 60)) "$percent" "$sessions"
