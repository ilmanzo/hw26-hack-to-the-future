#!/bin/sh
# Records the playthrough headless in Mesen2 and builds the 30 s presentation: tools/video.sh [out.mp4]
set -e
cd "$(dirname "$0")/.."
MESEN=${MESEN:-$HOME/.local/opt/mesen2/Mesen}
PRELOAD=${MESEN_PRELOAD:-/usr/lib64/libstdc++.so.6}
OUT=${1:-tests/out/presentation.mp4}
FRAMES=${TMPDIR:-/tmp}/htf-frames
[ -f "$(dirname "$OUT")/cartridge.jpg" ] || { mkdir -p "$(dirname "$OUT")"; curl -sfL -o "$(dirname "$OUT")/cartridge.jpg" https://github.com/ilmanzo/hw26-hack-to-the-future/releases/download/concept-art/nes-box-cartridge-manual-photo-half.jpeg; }
rm -rf "$FRAMES"; mkdir -p "$FRAMES" tests/out
ROOT=$PWD FRAMES=$FRAMES LD_PRELOAD=$PRELOAD timeout 300 "$MESEN" --testRunner --nes.port1.type=NesController \
  --debug.scriptWindow.allowIoOsAccess=true hacktothefuture.nes tools/video_frames.lua | tee "$FRAMES/seg.txt" | grep -a "FAIL" && exit 1
python3 -I tools/video.py "$FRAMES" "$OUT"
