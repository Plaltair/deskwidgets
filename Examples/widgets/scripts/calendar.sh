#!/bin/sh
# The current month as a grid, Monday first. No tools to install.
#
# Prints: title ("December 2026"), month (the name alone), today, the weekday names (d0..d6), their
# first letters (i0..i6) and six weeks (w0..w5) of seven cells each.
# Cells outside the month are empty strings. Names follow the language of your Mac (LANG).
# Debugging: ./calendar.sh 2027-02   shows another month (the widget always shows the current one).

month=${1:-$(date +%Y-%m)}
base="$month-01"
title=$(date -j -f "%Y-%m-%d" "$base" +"%B %Y" 2>/dev/null) || { echo '{"error": "bad month, use YYYY-MM"}'; exit 0; }
month_name=$(date -j -f "%Y-%m-%d" "$base" +%B)
today=""
[ "$month" = "$(date +%Y-%m)" ] && today=$(date +%d | sed 's/^0//')
first=$(date -j -f "%Y-%m-%d" "$base" +%u)                                         # weekday of the 1st: 1 = Monday ... 7 = Sunday
days=$(date -j -f "%Y-%m-%d" -v+1m -v-1d "$base" +%d | sed 's/^0//')              # number of days in the month

json="{\"title\": \"$title\", \"month\": \"$month_name\", \"today\": \"$today\""

# weekday names: start from a known Monday and add days
for i in 0 1 2 3 4 5 6; do
  name=$(date -j -v+${i}d -f "%Y-%m-%d" "2024-01-01" +%a)
  initial=$(printf '%s' "$name" | cut -c1)
  json="$json, \"d$i\": \"$name\", \"i$i\": \"$initial\""
done

day=1
for week in 0 1 2 3 4 5; do
  cells=""
  for col in 1 2 3 4 5 6 7; do
    cell=""
    if [ $((week * 7 + col)) -ge "$first" ] && [ "$day" -le "$days" ]; then
      cell=$day
      day=$((day + 1))
    fi
    cells="$cells${cells:+, }\"$cell\""
  done
  json="$json, \"w$week\": [$cells]"
done

echo "$json}"
