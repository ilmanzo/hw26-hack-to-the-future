---
name: project-music-direction
description: NES game music (2026-10-27): six tracks in the game from free packs, one per bank; the user's picks and which ones FamiStudio cannot read (FTM 0.3.0)
metadata:
  type: project
---

User found the one old track ("chill") cheesy and wants a track per part of the game; no copyrighted songs (film theme declined 2026-10-26: repo is public GPL-3.0, only CC0 and CC-BY with attribution kept, see [[feedback-asset-licences]]).

**In the game (2026-10-27):** intro/map/briefings/result card `nes_19-upbeat`; street `danger_streets`; rooms `nes_11-soft_then_loud` (1990, 2010) and `voidfiller` (2000, 2020); game over `nes_07-jazz`; boss `car_chase` (provisional). Credits in the README (CC-BY ones by shiru8bit with the OpenGameArt URL). Pipeline: `.ftm` in `assets/audio/` -> `tools/export_audio.sh` (FamiStudio) -> one bank per track (`assets/audio.s`, `sfx_music()`); DPCM samples sit in the fixed region and cost PRG (about 1 KB left).

**Why it is partial:** the user's picks `intruder_alert`, `lone_fighter`, `encounter`, `you_cant_stop_the_disco` are FamiTracker 0.3.0 modules, which FamiStudio rejects (8 of the 13 Shiru modules are). The user keeps choosing by title, so check the module version (uint32 after the 18-byte header; 0x440 ok, 0x420 sometimes, 0x300 never) before offering a track. NSF import is possible but loses every note's volume: not used.

**How to apply:** open items are the user re-saving those modules in FamiTracker 0.4.6 (then add them to `TRACKS` in `tools/export_audio.sh`, a bank in `audio.s` and `sfx.c`; the street should alternate with the disco track), and listening to the result in the game (nobody has). Candidates and licences: `music-candidates/CREDITS.md`. Status: plan.md section 0 and 7b. Related: [[project-nes-game-state]].
