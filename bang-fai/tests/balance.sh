#!/bin/bash
# usage: tests/balance.sh "--chapter=0 --seed=1" "--tier=2 --weather=2 --diff=2 --seed=5" ...
# A clumsy simulated player plus 3 bots, four rounds at a time. CAREFUL=1 simulates a steady-handed one.
[ -n "$CAREFUL" ] || export SLOPPY=--sloppy
cd "$(dirname "$0")/.."; tests/check.sh || exit 1
printf '%s\n' "$@" | T=${T:-90} xargs -P 4 -I{} bash -c 'tests/run.sh --auto --follow $SLOPPY {}' | python3 -c "
import sys,json
for l in sys.stdin:
    if l.startswith('RESULT'):
        d=json.loads(l[7:]); st={}
        for v in d['stats'].values():
            for k,x in v.items(): st[k]=st.get(k,0)+x
        print('ch',d['chapter']+1,'rocket',d['tier']+1,['Relaxed','Festival','Legend'][d['diff']],d['weather'],'| WIN ' if d['win'] else '| LOSE',int(d['height']),'m | time',int(d['time']),'of',d['limit'],'misfires',d['misfires'],'powder',int(d['powder']),'|',{k:int(v) for k,v in st.items() if k not in('carry','air')},'|',' '.join(d['route'][1:-1]))
    elif not l.startswith('JOLT'): print(l.strip()[:260])"
