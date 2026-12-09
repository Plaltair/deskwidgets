#!/bin/sh
# Prints the current time as a Unix timestamp; the widget formats it with the `date` filter.
echo "{\"time\": $(date +%s)}"
