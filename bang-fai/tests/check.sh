#!/bin/bash
# Fails fast if any script does not compile.
cd "$(dirname "$0")/.."
c=.godot/global_script_class_cache.cfg      # new files with a class_name are only found after an import
[ -f $c ] && [ -z "$(find scripts audio guide -newer $c -type f ! -name '*.import' 2>/dev/null | head -1)" ] || { timeout 120 godot --headless --import >/dev/null 2>&1; touch $c 2>/dev/null; }
o=$(timeout 40 godot --headless --fixed-fps 60 --quit-after 5 2>&1 | grep -E "Parse Error|SCRIPT ERROR|Failed to load|res://.*:[0-9]+" | head -${1:-12})
[ -z "$o" ] && echo "scripts ok" || { echo "$o"; exit 1; }
