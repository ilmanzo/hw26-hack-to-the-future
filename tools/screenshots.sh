#!/bin/sh
set -e

cd "$(dirname "$0")/.."

MESEN=${MESEN:-$HOME/.local/opt/mesen2/Mesen}
PRELOAD=${MESEN_PRELOAD:-/usr/lib64/libstdc++.so.6}

mkdir -p tests/out docs/screenshots

ROOT=$PWD LD_PRELOAD=$PRELOAD timeout 120 "$MESEN" --testRunner --nes.port1.type=NesController --debug.scriptWindow.allowIoOsAccess=true hacktothefuture.nes tools/screenshots.lua || exit 1

python3 -I - <<'E'
from PIL import Image

for name in ('title', 'race', 'hack', 'map', 'brief', 'boss', 'win'):
    src = f'tests/out/shot-{name}.png'
    dst = f'docs/screenshots/{name}.png'
    im = Image.open(src)
    assert im.size == (256, 240), f"{src} size is {im.size}, expected (256, 240)"
    im_x3 = im.resize((768, 720), Image.NEAREST)
    im_x3.save(dst)
E
