#!/bin/bash
# Two real processes over ENet: host + client, both driven by bot brains, 2 bots filling in.
cd "$(dirname "$0")/.."; P=${PORT:-24601}
A="--auto --port=$P --humans=2 --limit=${LIMIT:-200} --fake_voice"
(timeout ${T:-100} godot --headless -- --host $A --tier=${1:-0} --seed=${2:-3} 2>&1 | grep -E "ERROR|at:|RESULT|TIMEOUT|STUCK|HOST" | sort | uniq -c | sed 's/^/host   /') &
sleep 1.5
(timeout ${T:-98} godot --headless -- --join=127.0.0.1 $A 2>&1 | grep -E "ERROR|at:|RESULT|TIMEOUT|STUCK" | sort | uniq -c | sed 's/^/client /') &
wait
