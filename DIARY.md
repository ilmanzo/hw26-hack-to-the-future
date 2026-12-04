# Development diary

One line per piece of work: date - what we did. Status and open work: `plan.md`; build, test and gotchas: `AGENTS.md`. The repo has no git history before 2026-10-12. Tool versions and the longer reasons are in the git history of this file.

2026-10-12 - Containerfile builds the llvm-mos SDK; the ROM it makes is byte-identical to the old one.

2026-10-12 - Geeko redrawn six times; settled on 16x16 (2x2 tiles) on a white hoverboard.

2026-10-12 - Headless Mesen2 runner and `tests/smoke.lua` (needs `LD_PRELOAD` libstdc++, port 1 as NES controller, Lua io on); found a drone that never hit a standing player.

2026-10-12 - HUD split bug fixed (sprite 0 on scanline 23); `tests/trace.lua` frame hashes as a refactor safety net.

2026-10-12 - Concept decided: race + hack; monolithic `main.c` split into modules.

2026-10-15 - Public GitHub repo, GPL-3.0; the Containerfile pins the SDK tarball by SHA256.

2026-10-16 - Crash noise that never stopped fixed, then FamiTone2 via FamiStudio export replaced raw APU writes; `chill` track and five effects.

2026-10-19 - Phase 0 fixes: score HUD columns, drone height, font `'` and `,`, sprites-per-scanline count from OAM, `make podman`.

2026-10-19 - Decided: no death, one clock, fixed time costs, constants in `tuning.h`.

2026-10-19 - MMC3 spike and port: IRQ split on scanline 23 replaces sprite 0, ROM 73,744 bytes.

2026-10-19 - Race without death, score, ranks, game over, warp, room 1 with `hero.c`/`room.c`, `tools/check_rooms.py`, a bot that plays room 1.

2026-10-19 - One Geeko body (`geeko.c`) shared by race and rooms; time map; sprites measured per scene.

2026-10-19 - Cheats `DEV_LEVEL_SELECT` and `DEV_INVULNERABLE`; stale HUD write and map timer wrap fixed; git history rewritten to drop references to another platform's game.

2026-10-23 - Free art: CC0 city street for the race, traffic cone; lanes (Up/Down), hopping bugs, bobbing foes; Right is the throttle.

2026-10-25 - Geeko drawn as `assets/geeko.png`; `pngart.py` reads it with Pillow; container gets Python 3.11 and Pillow.

2026-10-25 - Nearest lane moved up so Geeko stays above line 232 (Nestopia hides 8 lines top and bottom).

2026-10-25 - Rooms drawn as ASCII in `assets/rooms.txt`; `check_rooms.py` checks every platform; rooms 2-4 playable with their foes (patrol, hover, fall, laser, spark); build switched to `-Oz` (fixed PRG was full).

2026-10-25 - Hover bob; race shortened to 30 s (start 54 MPH); clock 10 -> 8 minutes; score constants retuned.

2026-10-26 - Level briefings (street and room); room hit costs 10 s; invulnerability 2 s with a 1 s screen shake.

2026-10-26 - Street palette per era; `check_rooms.py` sized gaps for 1 px/frame, now 2 px/frame.

2026-10-27 - Six music tracks, one per PRG bank (DPCM samples in fixed PRG); FamiStudio cannot read FamiTracker 0.3.0 modules.

2026-10-27 - Boss built as a hybrid (hack a terminal, lick the eye, 9 hit points); street picture moved to bank 1; era-specific terminals.

2026-10-27 - Falling CRTs became ceiling tiles, boss room got a firewall; street palettes darkened (neslib changes `$0D $1D $2D $3D`).

2026-11-03 - Briefings ignore A/Start for 60 frames; credits screen (SELECT on the title) names CC-BY 3.0 authors.

2026-11-16 - Cold screens of `screens.c` moved to bank 4 (about 2.2 KB fixed PRG free).

2026-11-16 - 1990 room got a second drone so every route has a hop; audit items 1-3 done (drop gaps, `MAX_FOES`/`MAX_TERMS` check, one room per era); Containerfile pinned to `bci-base:15.7`.

2026-11-16 - Hack Week 26 look: shared screens green on teal, title shows the banner's surfing Geeko (CHR ROM 16 KB, title tiles swapped in).

2026-11-20 - `room_solid()` was the frame-time cost: now a bitmap built at room load (`tests/frametime.lua` guards it); duplicated helpers removed; 
Geeko blinks his eye and flicks his tail.

2026-11-22 - Files renamed by role: `player.[ch]` -> `race_geeko.[ch]`, `hero.[ch]` -> `room_geeko.[ch]` (prefixes, statics and tests follow; `geeko.[ch]` is the shared body); trace identical, `make test` passes.

2026-11-22 - `DIARY.md` cut to one line per piece of work; `plan.md` lists only what is not built.

2026-11-22 - Audit: four findings (score model awards bonuses the game never gives, no CI, duplicated Geeko plumbing, latent wrap above the screen) added to plan.md section 0.

2026-11-27 - R1-R5 done: header comments reverted to HEAD, the new paragraph in main.c kept with the module map, autoconvert docstring moved above the imports; ROM code-identical.

2026-11-27 - Game over and TO BE CONTINUED show the title surfing Geeko (shared title_art_draw_b, art at row 4, text left); hud_scroll always arms the IRQ: game over after a race was drawn shifted 87 px. Coyote time, jump buffer and pause on Start in rooms (gem worker).

2026-11-30 - automated screenshots, updated also README and hackweek project page 

2026-11-30 - Font replaced by Press Start 2P (OFL, `assets/font/`, drawn at 8 px by `build_chr.py`); a rule under the HUD in nametable row 3 (the `_` tile). The two HUD lines are still 1 px apart: glyphs are 7 px in an 8 px cell.

2026-11-30 - Pause on Start in the race and rooms: PAUSED text on HUD row 2, clock, music and hit shake stop, a beep confirms (`pause_toggle` in `main.c`, `tests/pause.lua`).

2026-12-01 - Text screens in colour: each line picks a sub-palette (green prose, white values, yellow headings, orange warnings), the title/game over use the picture palette, the map got yellow accents and the credits blank lines so a heading owns its rows; the game over screen ignores the pad for 3 s (`GAMEOVER_LOCK_FRAMES`) and restarts only on Start.

2026-12-01 - Game over after a race or a room kept racing/room sprites on screen: `game_over_begin()` now sets `scene = SCENE_BLANK` (the loop redrew them every frame); `tests/smoke.lua` checks no sprite is shown.

2026-12-01 - Moved from MMC3 to UNROM 512 (mapper 30, hardware constraints): fixed PRG 24 -> 16 KB, so room.c / room_geeko.c / boss.c (bank 2), screens.c / map.c and the street (bank 1), the music (bank 0) and the CHR data (bank 3) are banked whole with `#pragma clang section` (`src/banks.h`); CHR-RAM bank 0 = game, 1 = title (a register write instead of 2 MMC3 writes); the HUD split is a sprite 0 hit on the rule's line 31 instead of the IRQ at 23; a shim gives FamiTone2 the `__get/__set_prg_bank` the SDK's UNROM 512 lacks; llvm-mos SDK v23.3.0 -> v23.4.0 (Containerfile and deploy.yml). Fixed PRG 14.5 of 16 KB.

2026-12-01 - Repacked into 64 KB (audio 0, CHR 1, screens + map + rooms + boss 2), string literals of bank files moved into their bank (`TEXT_LIT()`, fixed PRG 14.5 -> 13.6 KB); the SDK pin is only in the Containerfile (deploy.yml reads it); `tests/map.lua` follows `MAP_SKIP_FRAMES`.

2026-12-02 - Races harder by era: 1990 has no drones and gaps (and their minimum) 12 frames longer, 2010 / 2020 5 / 10 shorter; the smoke model sums a clean race of each era (25,738, target 26,000 kept). The clock blinks (white, 8 frames on / 8 off) in its last 30 s: red was dropped, no palette entry is free (the street uses all 12 race colours, the room HUD text is the brick highlight) and a sprite overlay cost more than it was worth. Room 2020: a second hook on the left, both ±40 px in opposite phase (hover foes alternate phase by index); the hooks are centred on rows 16 and 19, because two hooks crossing the bots' rows together with Geeko on the shelf make 10 sprites. Workers: gem (race, 2 rounds), Haiku (clock), agy (hooks); Sonnet reviews.

2026-12-03 - `tests/room.lua` green again after aa1bce7 added a third 1990 drone (row 20, over the left shelf): `T.FLOOR_DRONE` is now foe 2, the landing / jump-buffer drops use the middle shelf (no drone overhead), the hit test waits out the invulnerability first, and the bot waits for the shelf drone to turn away and steps off the middle shelf slowly instead of jumping (a jump overshoots the 48 px shelf below). Plan section 0: CI and free-space numbers corrected, the Makefile item closed.

2026-12-03 - Step 5.6: the room bug hops with the race bug's formula (one `bug_hop()` in `game.h` for both places), and a ceiling tile aims at Geeko's tile column when its 30-frame shadow appears (so no hack spot under a spawner is safe); it falls where it aimed. `tests/rooms.lua` checks bug path + hop + hurt, the aimed shadow, the harmless hang and the falling hit. Bank 2 free space 1.5 -> 1.2 KB.

2026-12-03 - First hand playthrough: the whole game finished once (race, four rooms, boss) with the music and effects heard; controls, physics, difficulty and the 8-minute clock hold up. README and plan section 0 drop "never played by hand" and "music unheard", both now rested on that one player. Title picture: the committed `assets/title_geeko.png` was stale (it no longer matched `title.chr`), the hand-drawn version regenerates to the committed tiles (115 of 128), and `docs/screenshots/title.png` was recaptured from it.

2026-12-03 - Foes recoloured so they read against every era's street: the bug and the room's foes are yellow with a dark brown outline (sprite palette 2), the drone and Geeko's shadow are cyan/white on black (palette 1), the cone moved to palette 3 (dark brown, orange, white) to keep its old look - which also turned the fire trail's tips and the crash star from yellow to white and the hook's outline brown. Four sub-palettes for five needs, so the cone shares with the FX. Cyan, blue and purple were what the two obstacles used to wear, and on the grey road and the dark sky they read as one more piece of scenery. `docs/screenshots/` recaptured.

2026-12-03 - Room 2000's upper-right terminal was unhackable: a ceiling tile aimed at Geeko every 40-80 frames and a hack pins him for 75, so the drop was a hit he could not dodge. A tile no longer aims while he hacks: it waits in the ceiling and aims as soon as he lets go (`src/room.c`; `tests/rooms.lua` checks the wait and the aim after letting go). The boss tongue is a solid 2 px red line (tiles 0x40 / 0x41 in `tools/build_chr.py`): a sprite cannot use the eye's red, so the red took palette 3's dark brown slot and the cone and hook outlines are now red too. `tools/screenshots.sh` and `tools/video.sh` were run again so the docs and the presentation show it.

2026-12-03 - The boss screenshot was full of dots, and so was the arena after a hack: on the frame the eye shuts (both terminals redrawn, the floor flames and the HUD) the NMI flush of the VRAM buffer overruns vblank by a few writes, and writes that land while the PPU is rendering go to the address it is fetching from - CHR-RAM here, so every empty tile drew a dot until the room reloaded. The sparks are now two vertical runs (2 entries instead of one per row, half the bytes) and `terminals_lock()` skips a bar that is already empty. The boss fight now leaves CHR-RAM identical to `graphics.chr`, whole fight checked, and `docs/screenshots/boss.png` was recaptured.

2026-12-03 - Two easter eggs, implemented by opencode workers (deepseek-v4-flash) and refute-reviewed by Sonnet: UP UP DOWN DOWN LEFT RIGHT LEFT RIGHT B A on the title sets `level_select` (was the compile-time `DEV_LEVEL_SELECT` gate in `state_map` and the map hint), so the release ROM can unlock the level select; the final A is eaten, and a mashed extra UP still counts (the only self-overlap of the pattern is its leading UPs). The credits got a sound test: LEFT/RIGHT play the six tracks and name them, A/START restore the intro track; the credits' spacer rows were reworked so lines of different inks never share an attribute row pair. README hints at both.

2026-12-03 - The boss's head cracks as the fight goes on: each hit point taken cracks one more spot (nine fixed, scattered spots: rooms use no random numbers and the tests need fixed places), hits 1-4 a light crack (0xA6), 5-9 a heavy one (0xA7), split in the backdrop colour with a white lip. The tile waits for the end of the hit flash: on the hit frame the eye may shut, and that frame's VRAM buffer is already at its vblank budget. Background tile ids are now all used (0xA6/0xA7 were the last).

2026-12-04 - Ceiling cameras as decoration, two per room (`assets/rooms.txt` letter `v`, row 3): a 16x8 sprite from three free sprite tiles (0x0C-0x0E, the right one lit and unlit) with a cyan recording light blinking every `CAM_BLINK_FRAMES`; no hitbox, no clock effect. `check_rooms.py` checks a camera is below the HUD and two tiles wide; `tests/cameras.lua` checks all five rooms draw theirs and that the light blinks. `draw_cams()` sits in the fixed region because bank 2 overflowed by 64 bytes (now 72 B free); `rooms.h` carries the (row, column) pairs in a new `RoomDef` field.

2026-12-04 - Story screens (step 2.7): a text-only renderer and table (`src/story.c`, new `STATE_STORY` in `main.c`) show the intro and the 1990 story after the title, the next era's story after every result card, the boss's story before its map and the ending story before TO BE CONTINUED. A or Start advances one after `STORY_SKIP_FRAMES` (60: the result card's A must not skip it); A pressed earlier is ignored. The code and the seven text blocks sit in the CHR bank (`BANK_CHR` 11.5 KB used, 4.5 free) because bank 2 had only 72 bytes; fixed PRG free is now about 1.9 KB. `tests/story.lua` walks every screen in sequence by poking the result state, checks the text, the glyphs, no sprites and what follows; `tests/lib.lua` grew `skip_story()` and all tests that wait for the map now pass the story screens, and `tests/music.lua` resets its DPCM watch after the long story path (the last room's sample write could be caught before the boss's).

2026-12-04 - Story text reframed: the villain is BLACKBOX CORP (a placeholder name), an evil closed-source megacorp; its machines are the weapon, not the thing the story is against. The intro, one line per era (the corp's rise: garage, farm, cloud, AI), the pre-boss screen and the ending all name the corp; `tests/story.lua` follows the new text.

2026-12-04 - Boss overload and WIN (step 7.4, D13): the last hit starts 180 frames of backdrop flashes (every 8) while three cracks spread over the eye's ring and the room shakes left/right (`render_shake_overload()` + a sprite 0 split, `hud_scroll_room()`: the HUD stays still); then the gate opens. Touching it draws a WIN card (in `src/story.c`'s CHR bank, because bank 2 has 12 bytes free) with the clock left, the finish bonus (seconds left times `FINISH_POINTS_PER_S`, added to the score), the final score and rank; A then shows the ending story. `BOSS_DEATH_FRAMES` became `BOSS_OVERLOAD_FRAMES`. The flawless-game model now matches the real awards (12 room terminals, 5 clean rooms, 9 boss hits, finish bonus): about 25,018 points, so ROOT is reachable. `tests/boss.lua` checks the flashes, the three cracks, the timing, the card's numbers and the story; A1 of the audit is closed.

2026-12-04 - The boss is BLACKBOX CORP in the ROM as in the story: the map caption (` BLACKBOX CORP `, still 15 characters wide), the boss brief's last line (`HITS BEAT BLACKBOX CORP`), the pre-boss story (the corp opens its eye), the WIN card (`BLACKBOX CORP PURGED`, `ITS SERVERS ARE SILENT.`) and the intro (`ITS AGENTS PURGE`) no longer name the boss after its machine; the room name in `assets/rooms.txt` and the comments in `boss.h`, `tuning.h`, `story.h`, `build_chr.py`, `video.py` follow, and `tests/map.lua` / `tests/boss.lua` check the new text. The fixed PRG is unchanged (1,722 B free). `docs/index.html`, `TECH_DETAILS.md` and `concept-art/PROMPTS.md` follow; only the image filename `illustration-mainframe-boss-tongue-vs-crab.jpeg` keeps the old word (the file is outside the repo). The screenshots were re-run: byte-identical, because the cameras commit had already refreshed them (a crack and both room cameras show).

2026-12-04 - CHR-RAM corrupted in the boss fight, found while recapturing the screenshots: when the eye shuts, the eye's 4 tiles, both terminals (8 tiles) and the score update in the same frame, and the NMI's VRAM flush overran vblank by a few writes that landed in CHR-RAM. Tile 0 (the empty background) then showed the noise, so every room gap and card was garbage from the third hit on; `tests/boss.lua` never looked at CHR. The terminals now come back one frame after the eye shuts (`boss_unlock` in `src/room.c`; a frame later is invisible), and `tests/boss.lua` compares CHR-RAM tile 0 with `assets/graphics.chr` after every opening and on the WIN card. The first `win.png` was the proof: a full screen of junk.

2026-12-04 - `tools/screenshots.lua` also captures the time map, the boss briefing and the WIN card (it now plays the boss to the end: 9 hits, the overload, the gate), `tools/screenshots.sh` upscales all seven, and `README.md` and the Pages page (`docs/index.html`) show them in a screens gallery. Pages is not a branch: `.github/workflows/deploy.yml` uploads `docs/` as the Pages artifact on every push to main.

2026-12-04 - The Hack Week project page (hackweek.opensuse.org/26/projects/hack-to-the-future-geeko-mcfly-nes) hotlinks `https://raw.githubusercontent.com/ilmanzo/hw26-hack-to-the-future/readme-screenshots/docs/screenshots/{title,race,hack,boss}.png`, not Pages: that branch was still at the pre-camera screenshots. Pushed the current title/race/hack/boss plus map/brief/win to `readme-screenshots` (`acc8dd4`); raw serves the new files at once. The three new pictures need three more `![...](raw URL)` lines in the project description (site login) to show up there.

2026-12-04 - The Pages deploy failed on `update assets`: the release link ended bank 2 four bytes over 16 KB on GitHub's runner (`prg_rom_2 16388/16384`), while the local SDK built it one byte under, so the CHR fix had eaten the whole margin without anyone noticing. `map.c` moved to the CHR bank (`BANK_MAP` in `src/banks.h`, 2.9 KB free there); both builds now leave 938 B in bank 2 and 2.9 KB in bank 1, and the bank lines in `AGENTS.md`, `README.md` and `plan.md` follow. The screenshots were re-run on the new layout: identical bytes.

2026-12-04 - A3 (audit, duplicated Geeko plumbing): the hover-bob clock is `struct Geeko`'s last field (`bob_timer`) and `geeko_lift()` reads it, so `race_geeko.c` / `room_geeko.c` no longer keep their own timer and the two `*_lift()` wrappers are gone; the race's crouch is in the struct too (`race_geeko.crouched`, set after the ground check) and the structs are `extern` in their headers so `render.c` and `boss.c` call `geeko_lift()` directly. `geeko_lift()` is `noinline`: four callers inlined it into +64 B of fixed PRG, now one copy (dev build back to 1,722 B free, release 1,658 B). `tests/trace.lua` byte-identical, `make test` passes, `tests/lib.lua` knows the two new field indices.
