#!/bin/bash
# Fails fast if any script does not compile.
cd "$(dirname "$0")/.."
o=$(timeout 40 godot --headless --fixed-fps 60 --quit-after 5 2>&1 | grep -E "Parse Error|SCRIPT ERROR|Failed to load|res://.*:[0-9]+" | head -${1:-12})
[ -z "$o" ] && echo "scripts ok" || { echo "$o"; exit 1; }
