#!/bin/bash
# Two real processes: find a room, join by code, ready up, story, round, back to the room, kick.
cd "$(dirname "$0")/.."; P=${PORT:-24620}
(timeout 30 godot --headless -- --flow=host --port=$P 2>&1 | grep -E "ERROR|at:|FLOW" | sed 's/^/host   /') &
sleep 1
(timeout 28 godot --headless -- --flow=client --port=$P 2>&1 | grep -E "ERROR|at:|FLOW" | sed 's/^/client /') &
wait
