#!/usr/bin/env python3
"""30 s presentation video: python3 tools/video.py FRAMES_DIR OUT.mp4 (frames and SEG lines from tools/video_frames.lua,
see tools/video.sh). Needs ffmpeg and Pillow."""
import os, subprocess, sys, tempfile
from PIL import Image, ImageDraw, ImageFont

FRAMES, OUT = sys.argv[1], sys.argv[2]
SEG = {l.split()[1]: int(l.split()[2]) for l in open(os.path.join(FRAMES, "seg.txt")) if l.startswith("SEG")}
W, H, GAME_H, FPS = 1280, 800, 720, 60
BG, FG, ACCENT = (23, 63, 79), (115, 186, 37), (255, 255, 255)   # teal, openSUSE green, white
MUSIC = os.path.expanduser("music-candidates/shiru8bit/danger_streets/danger_streets.mp3")
FONT = subprocess.check_output(["fc-match", "-f", "%{file}", "DejaVu Sans Mono:bold"]).decode()
CARTRIDGE = os.path.join(os.path.dirname(OUT), "cartridge.jpg")   # tools/video.sh downloads it
CART_SECS = 3.9
SNOW_SECS = 1
tmp = tempfile.mkdtemp()

def font(n): return ImageFont.truetype(FONT, n)

def card(name, title, lines, footer=None):
    im = Image.new("RGB", (W, H), BG); d = ImageDraw.Draw(im)
    d.text((W // 2, 130), title, font=font(54), fill=FG, anchor="mm")
    y = 250
    for l in lines:
        d.text((140, y), l, font=font(28), fill=ACCENT); y += 64
    if footer: d.text((W // 2, H - 60), footer, font=font(28), fill=FG, anchor="mm")
    p = f"{tmp}/{name}.png"; im.save(p); return p

def caption(name, text):
    im = Image.new("RGB", (W, H), BG); d = ImageDraw.Draw(im)
    d.text((W // 2, GAME_H + 40), text, font=font(34), fill=FG, anchor="mm")
    p = f"{tmp}/{name}.png"; im.save(p); return p

def game_clip(name, start, frames, text, still=False):
    bg = caption(name, text)
    out = f"{tmp}/{name}.mp4"
    subprocess.run(["ffmpeg", "-y", "-loglevel", "error", "-loop", "1", "-i", bg, "-framerate", str(FPS)] + (["-loop", "1"] if still else ["-start_number", str(start)]) + [
        "-i", f"{FRAMES}/f%05d.png" if not still else f"{FRAMES}/f{start:05d}.png", "-frames:v", str(frames), "-filter_complex",
        f"[1:v]scale={GAME_H * 256 // 240}:{GAME_H}:flags=neighbor[g];[0:v][g]overlay=(W-w)/2:0:shortest=1,format=yuv420p,fps={FPS}", out], check=True)
    return out

def card_clip(name, png, secs):
    out = f"{tmp}/{name}.mp4"
    subprocess.run(["ffmpeg", "-y", "-loglevel", "error", "-loop", "1", "-framerate", str(FPS), "-i", png, "-t", str(secs),
        "-vf", "format=yuv420p", out], check=True)
    return out

END = card("end", "HACK TO THE FUTURE", [
    "Geeko McFly - openSUSE Hack Week 26", "",
    "Play: ilmanzo.github.io/hw26-hack-to-the-future",
    "Project: hackweek.opensuse.org/26/projects/",
    "hack-to-the-future-geeko-mcfly-nes", "License: GPL-3.0"],
    'Music: "Danger Streets" by shiru8bit, CC-BY 3.0, opengameart.org')

snow = f"{tmp}/snow.mp4"   # the TV loses the signal between the photo and the game
subprocess.run(["ffmpeg", "-y", "-loglevel", "error", "-f", "lavfi", "-i", f"color=c=gray:s={W}x{H}:r={FPS}:d={SNOW_SECS}",
    "-vf", "noise=alls=100:allf=t+u,gblur=sigma=0.8:sigmaV=0,format=yuv420p", "-c:v", "libx264", "-crf", "18", snow], check=True)

clips = [
    snow,
    card_clip("intro", END, 3.5),
    game_clip("title", SEG["title"] + 60, 180, "openSUSE Hack Week 26 - an NES game", still=True),
    game_clip("race", SEG["race"], 480, "RACE: dodge bugs, cones and drones to 88 MPH"),
    game_clip("warp", SEG["warp"], 60, "...and travel through time"),
    game_clip("room", SEG["room"] + 12, min(400, SEG["map"] - SEG["room"] - 12), "HACK: install openSUSE on the era's terminals"),
    game_clip("boss", SEG["boss"], 300, "Final boss: THE MAINFRAME"),
    card_clip("limits", card("limits", "NES LIMITS, ON PURPOSE", [
        "* 2 KB of RAM, 1.79 MHz 6502",
        "* 64 KB ROM in 16 KB banks; the fixed one",
        "  holds the engine and has ~2.7 KB free",
        "* 8 sprites per scanline, or they flicker",
        "* ~100 bytes of video RAM per vblank",
        "* 4 colours per palette, no floats, no malloc"]), 4),
    card_clip("end", END, 3.9),
]
def dur(path):
    return float(subprocess.check_output(["ffprobe", "-v", "error", "-show_entries", "format=duration", "-of", "csv=p=0", path]))

def concat(name, parts):
    lst = f"{tmp}/{name}.txt"; open(lst, "w").write("".join(f"file '{c}'\n" for c in parts))
    return lst

# CRT look on the game and cards (not the cartridge photo): bloom, scanlines (one dark row per 3 px = one NES line),
# noise, vignette, slight barrel
mask = Image.new("RGB", (W, H), (255, 255, 255)); md = ImageDraw.Draw(mask)
for y in range(2, H, 3): md.line([(0, y), (W, y)], fill=(140, 140, 140))
mask.save(f"{tmp}/mask.png")
CRT = ("[0:v]format=gbrp,split[a][b];[b]gblur=sigma=3[bl];[a][bl]blend=all_mode=screen:all_opacity=0.3[s];"
       "[1:v]format=gbrp[m];[s][m]blend=all_mode=multiply,noise=alls=10:allf=t,vignette=PI/4.5,lenscorrection=k1=0.06:k2=0.06,format=yuv420p[v]")
crt = f"{tmp}/crt.mp4"
subprocess.run(["ffmpeg", "-y", "-loglevel", "error", "-f", "concat", "-safe", "0", "-i", concat("crt", clips), "-loop", "1", "-i", f"{tmp}/mask.png",
    "-filter_complex", CRT, "-map", "[v]", "-t", str(sum(dur(c) for c in clips)), "-r", str(FPS), "-c:v", "libx264", "-crf", "18", crt], check=True)

cart = f"{tmp}/cart.mp4"   # concept art, plain: fitted on the background colour, slow zoom-in
subprocess.run(["ffmpeg", "-y", "-loglevel", "error", "-loop", "1", "-framerate", str(FPS), "-i", CARTRIDGE, "-t", str(CART_SECS), "-vf",
    f"scale={W}:{H}:force_original_aspect_ratio=decrease,pad={W}:{H}:(ow-iw)/2:(oh-ih)/2:color=0x173f4f,"
    f"zoompan=z='1+0.0003*on':d=1:s={W}x{H}:fps={FPS},format=yuv420p", "-c:v", "libx264", "-crf", "18", cart], check=True)

subprocess.run(["ffmpeg", "-y", "-loglevel", "error", "-f", "concat", "-safe", "0", "-i", concat("all", [cart, crt]), "-i", MUSIC,
    "-f", "lavfi", "-i", f"anoisesrc=c=white:a=0.3:d={SNOW_SECS}", "-t", "40", "-map", "0:v", "-filter_complex",
    f"[2:a]adelay={int(CART_SECS * 1000)}|{int(CART_SECS * 1000)}[n];[1:a][n]amix=inputs=2:normalize=0,afade=t=out:st=38:d=2[a]", "-map", "[a]",
    "-c:v", "libx264", "-crf", "20", "-c:a", "aac", "-b:a", "160k", OUT], check=True)
print("wrote", OUT)
