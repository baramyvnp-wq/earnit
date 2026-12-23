#!/bin/bash
# Builds everything into build/. Needs Godot 4.7.2 and its export templates.
# usage: tools/export.sh [windows|linux|web]   (default: all)
cd "$(dirname "$0")/.."; set -e
mkdir -p build/windows build/linux build/web_raw build/site
what="${1:-all}"
run(){ godot --headless --export-release "$1" > "build/$1.log" 2>&1 || { tail -5 "build/$1.log"; exit 1; }; }
if [[ $what == all || $what == windows ]]; then
  run Windows; cp THIRD_PARTY.txt HOW_TO_PLAY.txt build/windows/
  (cd build && python3 -c "
import zipfile,os
z=zipfile.ZipFile('BangFai-windows.zip','w',zipfile.ZIP_DEFLATED,compresslevel=6)
for f in sorted(os.listdir('windows')): z.write('windows/'+f,'BangFai/'+f)")
fi
if [[ $what == all || $what == linux ]]; then run Linux; cp THIRD_PARTY.txt HOW_TO_PLAY.txt build/linux/; fi
if [[ $what == all || $what == web ]]; then
  run Web
  gzip -9 -c build/web_raw/index.wasm > build/site/engine.bin
  gzip -9 -c build/web_raw/index.pck > build/site/game.bin
  cp build/web_raw/index.js build/web_raw/index.audio.worklet.js build/web_raw/index.audio.position.worklet.js build/site/
  n=$(( $(stat -c %s build/site/engine.bin) + $(stat -c %s build/site/game.bin) ))
  sed "s/\$PACKED_BYTES/$n/" build/web_raw/index.html > build/site/index.html
fi
ls -la build/*.zip build/site 2>/dev/null
