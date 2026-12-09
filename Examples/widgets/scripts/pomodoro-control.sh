#!/bin/sh
# Buttons of the pomodoro widget: pomodoro-control.sh toggle | reset | skip
#   toggle  start or pause the timer
#   reset   back to a full focus round, paused (keeps the count of finished rounds)
#   skip    jump to the other phase (focus <-> break), paused
FOCUS=1500
BREAK=300
STATE="${TMPDIR:-/tmp}/deskwidgets-pomodoro"

phase=focus; running=0; end=0; remaining=$FOCUS; sessions=0
[ -f "$STATE" ] && read -r phase running end remaining sessions < "$STATE"
now=$(date +%s)
[ "$running" -eq 1 ] && remaining=$((end - now))
[ "$remaining" -lt 1 ] && remaining=1

case "$1" in
  toggle)
    if [ "$running" -eq 1 ]; then running=0; end=0
    else running=1; end=$((now + remaining)); fi ;;
  reset)
    phase=focus; running=0; end=0; remaining=$FOCUS ;;
  skip)
    if [ "$phase" = focus ]; then phase=break; remaining=$BREAK; else phase=focus; remaining=$FOCUS; fi
    running=0; end=0 ;;
  *) echo "usage: pomodoro-control.sh toggle|reset|skip" >&2; exit 2 ;;
esac
echo "$phase $running $end $remaining $sessions" > "$STATE"
