"""
autoconvert-experiment.py
Experimental script from the concept-art phase. It tries to scale an arbitrary image down to the
NES colour and tile limits: it maps each colour to the nearest NES colour and looks for the best
4-colour palette per 16x16 block.
"""
import sys
from PIL import Image
P="""747474 24188C 0000A8 44009C 8C0074 A80010 A40000 7C0800 402C00 004400 005000 003C14 183C5C 000000 000000 000000
BCBCBC 0070EC 2038EC 8000F0 BC00BC E40058 D82800 C84C0C 887000 009400 00A800 009038 008088 000000 000000 000000
FCFCFC 3CBCFC 5C94FC CC88FC F478FC FC74B4 FC7460 FC9838 F0BC3C 80D010 4CDC48 58F898 00E8D8 787878 000000 000000
FCFCFC A8E4FC C4D4FC D4C8FC FCC4FC FCC4D8 FCBCB0 FCD8A8 FCE4A0 E0FCA0 A8F0BC B0FCCC 9CFCF0 C4C4C4 000000 000000"""
NES=[tuple(int(h[i:i+2],16) for i in (0,2,4)) for h in P.split()]
BG=0x0c
# art colour -> NES id, and what to fall back to when the block's palette lacks it
REF={(0x54,0x72,0x70):BG,(0x36,0x36,0x36):0x0f,(0x24,0x39,0xaa):0x02,(0xcb,0x80,0x4e):0x27,(0xe8,0x80,0x40):0x27,
     (0x8d,0xc5,0xa1):0x2a,(0x83,0x94,0x77):BG,(0x71,0x76,0x6c):BG,(0x54,0x77,0x61):BG,(0x9a,0xa8,0xa4):BG,(0x3f,0x76,0x5a):0x1a,(0x5c,0xb0,0x78):0x1a,(0xff,0xff,0xff):0x30,
     (0xe0,0x70,0x90):0x25,(0x70,0x70,0x70):0x00,(0x57,0x53,0x4b):0x0f}
FALL={0x2a:[0x1a,0x30],0x1a:[0x2a,0x0f],0x25:[0x27,0x30],0x02:[0x0f],0x00:[0x0f,0x30],0x30:[0x2a,0x00],0x27:[0x0f]}
SUBS=[[0x0f,0x1a,0x2a],[0x0f,0x27,0x1a],[0x0f,0x30,0x00],[0x0f,0x30,0x1a]]
src,out,W,H=sys.argv[1],sys.argv[2],int(sys.argv[3]),int(sys.argv[4])
im=Image.open(src).convert("RGB").resize((W,H),Image.BOX); px=im.load()
d=lambda a,b:sum((x-y)**2 for x,y in zip(a,b))
ids=[[REF[min(REF,key=lambda r:d(r,px[x,y]))] for x in range(W)] for y in range(H)]
def put(c,cols):
    if c in cols: return c,0
    for f in FALL.get(c,[]):
        if f in cols: return f,1
    return BG,3
o=Image.new("RGB",(W,H)); op=o.load()
for by in range(0,H,16):
  for bx in range(0,W,16):
    cells=[(x,y) for y in range(by,min(by+16,H)) for x in range(bx,min(bx+16,W))]
    cols=min(([BG]+s for s in SUBS),key=lambda cs:sum(put(ids[y][x],cs)[1] for x,y in cells))
    for x,y in cells: op[x,y]=NES[put(ids[y][x],cols)[0]]
tiles={tuple(op[x,y] for y in range(ty,ty+8) for x in range(tx,tx+8)) for ty in range(0,H,8) for tx in range(0,W,8)}
print(out,"unique tiles",len(tiles))
o.resize((W*3,H*3),Image.NEAREST).save(out)
