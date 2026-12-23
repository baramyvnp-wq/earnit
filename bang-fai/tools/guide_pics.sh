#!/bin/bash
# Renders the pictures in the how-to-play book from the game itself. Needs xvfb and Python with Pillow.
cd "$(dirname "$0")/.."; o=$(mktemp -d); mkdir -p guide
seq 1 7 | RES=1500x600 xargs -P 4 -I{} bash -c 'tests/shots.sh '$o'/{} 1.6 --pic={} | grep -E "SCRIPT|res://"'
python3 -c "
from PIL import Image; import glob,sys
for i in range(1,8):
    f=glob.glob('$o/%d/*.png'%i)[0]; im=Image.open(f).convert('RGB'); print(i,im.size)
    im.resize((1000,400),Image.LANCZOS).save('guide/%d.webp'%i,quality=80)"
