#!/bin/bash
# usage: tests/balance.sh "TIER SEED" "TIER SEED" ...   sloppy human + 3 bots, four at a time
cd "$(dirname "$0")/.."; tests/check.sh || exit 1
printf '%s\n' "$@" | T=55 xargs -P 4 -L 1 bash -c 'tests/run.sh --auto --follow --sloppy --tier=$0 --seed=$1' | python3 -c "
import sys,json
for l in sys.stdin:
    if l.startswith('RESULT'):
        d=json.loads(l[7:]); print('rocket',d['tier']+1,'seed',d['seed'],'WIN ' if d['win'] else 'LOSE',int(d['height']),'m | time',d['time'],'misfires',d['misfires'],'powder',d['powder'],'pots',d['pots'],'|',' '.join(d['route'][1:-1]))
    else: print(l.strip()[:260])"
