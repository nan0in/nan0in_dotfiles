#!/usr/bin/env bash
set -uo pipefail

# Freeze every output before the Clavis region selector becomes visible.
# Successful output names are printed one per line so the QML side can map
# each screen to its own PNG without guessing which grim call failed.
umask 077

directory=${1:?missing capture directory}
shift

mkdir -p -- "$directory" || exit 1

for output in "$@"; do
    if grim -o "$output" -t png "$directory/$output.png" 2>/dev/null; then
        printf '%s\n' "$output"
    fi
done
