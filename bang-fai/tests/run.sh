#!/bin/bash
# usage: tests/run.sh [driver args]   e.g. tests/run.sh --auto --tier=1 --seed=3
cd "$(dirname "$0")/.."
timeout "${T:-170}" godot --headless --fixed-fps 60 -- "$@" 2>&1 | grep -vE '^\s*$|^Godot|GDScript backtrace|^\s+\[' | awk '!/ERROR|^ +at:/ {print; next} {c[$0]++; if (c[$0]==1) print}'
