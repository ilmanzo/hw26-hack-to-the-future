---
name: feedback-asset-licenses
description: Which third-party art licenses the user accepts for the NES game (CC0 and CC-BY with attribution kept); shortlist of candidate packs found 2026-10-23
metadata:
  node_type: memory
  type: feedback
  originSessionId: 6f21dd22-f2bf-4f4c-9f5a-dd468ea91ee3
  modified: 2026-10-23T14:56:28.360Z
---

User accepts third-party pixel art that is **CC0 or CC-BY, provided the attribution is kept** (said 2026-10-23, while the asset search ran). Repo license is GPL-3.0.

**Why:** hack week project, art is thin outside Geeko; free assets would fill gaps (era tiles, foes).
**How to apply (music too, 2026-10-26: keep a `SOURCE.txt` with the author, license, page and attribution line next to every song):** keep a credits file (and the credits screen, a plan.md open item) with author, title, URL, license for every asset used. CC-BY-SA 3.0 is not one-way compatible with GPLv3 (4.0 is): avoid unless a GPL-3.0 option is also offered. No NC licenses.

**Verified 2026-10-23 (downloaded to /tmp/httf-assets, checker /tmp/httf-tools/nes_check.py: <=4 colours per 8x8 tile and per 16x16 attribute block, <=4 palettes):** "8-bit City Tile Set" by gnudist (CC0, OGA) `longstreet.gif` = 302x32-tile side-scrolling street, fully NES-conformant, 4 palettes, 368 unique tiles (107 in the first 64 columns = fits one 128-tile bank): race background. "More NES-like Tiles" by ILIKESCIFI (CC0) `megacommando.png` = sci-fi tech tiles in blue/orange/green/pink/grey, tiles conformant: room tiles per era. User decisions: replace existing art, keep Geeko unless better (no free chameleon exists: OGA 0 hits chameleon/gecko, Slinking Skinks is paid). Rejected: Mega Bot (blobby), troid (castle), Secret Service (isometric), Pixel City (one building), bunker office (top-down), 4-colour interior (Game Boy green), sci-fi-interior/techno-bricks (not conformant).

Earlier shortlist (license read from each OpenGameArt page, sizes/palettes NOT verified, no image viewed): Abandonauts 8x8 (Adam Atomic, CC0, sci-fi tiles), Mega Bot Assets Pack (ansimuz, CC0), 16x16 dark tech base tileset (devurandom, CC0, has the 8x8 original), chasersgaming NES sets (CC0, 8x8 in NES limits), Pixel Drone (knik1985, CC0), Kenney 1-Bit Pack (CC0, 16x16), Platformer Bugs from Last Escape (Redshrike, CC-BY 3.0 option). Nothing found for hoverboard, CRT, floppy, terminal, server rack, paperclip, padlock, hourglass, crab. Related: [[feedback-art-and-image-prompts]], [[project-nes-game-state]].
