#!/bin/sh
# Prints the current time as a Unix timestamp (the widget formats it with the `date` filter) and the hour
# of the day, 0-23 (handy for a greeting).
echo "{\"time\": $(date +%s), \"hour\": $(date +%-H)}"
