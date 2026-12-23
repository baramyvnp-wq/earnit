#!/bin/bash
# usage: tests/shots.sh OUTDIR "2,8" [driver args]
cd "$(dirname "$0")/.."; out="$1"; at="$2"; shift 2; mkdir -p "$out"
LP_NUM_THREADS=1 timeout "${T:-240}" xvfb-run -a -s "-screen 0 1280x720x24" godot --rendering-driver opengl3 --audio-driver Dummy --fixed-fps 30 --resolution "${RES:-1280x720}" -- --shots="$out" --at="$at" "$@" 2>&1 | grep -E "ERROR|SHOT|at:|RESULT" | awk '{c[$0]++; if (c[$0]<=2) print}'
