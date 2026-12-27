#!/bin/sh
# scan.sh DIR...: list strings that identify a person, a machine or a home network (one regular expression in the file private-patterns)
export LC_ALL=C P="$(cat "$(dirname "$0")/private-patterns")"
for d; do find "$d" -type f -print0 | xargs -0 -P8 -n200 sh -c '/usr/bin/grep -aoHE ".{0,40}($P).{0,40}" "$@"' x; done | tr -c '[:print:]\n' '.' | cut -c1-230
