# Hack to the Future (NES) - Game Design & Plan

Geeko (the openSUSE chameleon) races on an anti-gravity hoverboard until he hits **88 MPH**, travels through time, and **hacks the future**: in each IT era he hacks every terminal of a room to install openSUSE, avoiding era-themed foes. Final boss: **The Mainframe**, the AI of a closed-source megacorp that purges open-source systems.

**Two halves, one game:**
* **RACE**: an endless-runner street: change lanes (Up/Down), jump (A), duck (B) and hold Right to climb faster, from 54 to 88 MPH (30 s without Right); bugs hop, drones bob.
* **HACK**: single-screen rooms: run and jump on platforms, hold B next to a terminal to hack it, avoid foes, reach the gate.

There are no lives and no health: **one clock for the whole game (8 minutes)** is the only way to lose.

Numbers marked *proposed* are starting values to tune, not decisions. Balance numbers live in `src/tuning.h`. This file lists only what is **not built yet** (section 0 is the only status document); what is built is in the code, `tests/` and `DIARY.md`. Build, test and gotchas: `AGENTS.md`. Section numbers are stable: the sections of built things were removed, so there are gaps.

---

## 0. Status (2026-12-04)

Everything not named here is built and checked by `make test`.

**Built and finished by hand once** (2026-12-03: one full run, race to boss; that player finds controls, physics, difficulty and the clock sound; art is still a guess):
* The race economy: a 30 s race, the 8-minute clock, hit penalties, the flawless-game score model (`tests/smoke.lua`, now the sum of a clean race per era: 3,457 / 4,157 / 4,457 / 4,757). The race densities per era and the clock blinking in its last 30 s (`CLOCK_WARN_S`).
* Rooms 1-4 and the boss: the two 2020 hooks (±40 px, opposite phase; their rows 16 / 19 keep the bot rows under 8 sprites, `tests/rooms.lua`), foe speeds and timings, clean times, hack frames, the draft art of the newer foes, the 7 s boss opening and its 9 hit points, a start spot that is safe (room 3's was moved: the padlock's path began next to it), the bug's hop and the aimed ceiling tile's aim.
* Music and effects: heard through the hand run (nobody has judged the picks yet). The boss track `car_chase` is provisional.
* The era colours of the street (a first guess), the Hack Week 26 look: the title uses the openSUSE banner's art, license and credit not settled.
* The warp: one fixed year pair, no year table.
* Easter eggs (2026-12-03): the Konami code on the title turns the level select on in any build (`level_select` in `main.c`, `tests/release.lua`); a sound test on the credits (LEFT/RIGHT, `tests/eggs.lua`). Not judged by hand yet.
* The mainframe cracks: every boss hit cracks one more spot of the head (fixed scattered table in `boss.c`, light 0xA6 for hits 1-4, heavy 0xA7 for 5-9, drawn when the hit flash ends). Draft art; 0xA6/0xA7 were the last free background tile ids.

**Story screens (step 2.7, 2026-12-04):** the intro, one per era, the pre-boss and the ending are text blocks in `src/story.c` (BANK_CHR), shown by `main.c` after the title, after every result card and after the boss (before TO BE CONTINUED). A or Start advances one after `STORY_SKIP_FRAMES`. `tests/story.lua` checks every screen in sequence, that A is ignored at first, the glyphs, no sprites, and the map/ending that follows. Not played by hand yet.

**Not started:** a sequence table, per-era CHR banks and era art, the overload / WIN sequence of the boss, "+10" / "-5" popups on the HUD, sounds of their own for the hack tick, a finished terminal, the gate and a hit.

Limits, so nobody is surprised:
* The flow is hard-coded in the state functions of `main.c`. After the 2020 room the map shows the boss (no race), then its room, then TO BE CONTINUED.
* Foes: at most 4 per room (`MAX_FOES`), no random numbers, the laser and the sparks are background tiles (too many sprites otherwise).
* **Fixed PRG has about 1.9 KB free** (16 KB at $C000). More content goes in a bank (`src/banks.h`: audio 4.1 KB free, CHR 4.5, screens + rooms 142 bytes; the image is 64 KB, the UNROM 512 takes up to 512 KB), or tracks without DPCM (two tracks' samples take 2 KB of the fixed region).
* Not tried: real hardware (UNROM 512 board wired for vertical mirroring; the sprite 0 split is timed in Mesen only), a second emulator, the browser build with its FCEUmm core.

**Next (open):**
* Tune from more playthroughs by hand (the map: LEFT/RIGHT pick the era, SELECT starts its room). The 30 s race and the 8-minute clock passed the first hand run; other race ideas if 30 s still drags: the warp at a lower speed, a quicker climb.
* **Difficulty should rise with the eras** (8a.4b). The races already do (1990 no drones and longer gaps, 2000 as before, 2010 / 2020 shorter gaps: `OBS_GAP_EASY_FRAMES`, `OBS_GAP_HARD_STEP_FRAMES`); the rooms do not yet: the charger is the next hazard (cheapest in code and PRG); then the turret, the slow homer and the decoy terminal.
* **Music:** the picks `intruder_alert`, `lone_fighter`, `encounter` and `you_cant_stop_the_disco` are FamiTracker 0.3.0 modules, which FamiStudio cannot read: the user re-saves them in FamiTracker 0.4.6 (then add them to `TRACKS` in `tools/export_audio.sh` and a bank in `assets/audio.s`), or an NSF import (loses the volume of every note). The street music does not alternate yet.
* **Boss:** the security cameras to hack (built 2026-12-04: two blinking decor sprites in every room, `tests/cameras.lua`; hacking them or making them foes is still open), the overload shake and WIN screen, the agents of 8b, sounds of its own (the lash reuses the duck chirp, a hit the crash noise), art beyond a grey head and a red eye. Other hazard ideas: 8a.4a.
* The moving platform of 2020 (carry Geeko, step 5.4): the file draws its whole travel as a fixed platform.
* Score: the finish bonus (needs WIN), a par-time bonus, hidden pickups.
* **Audit of 2026-11-03, still open:**
  7. *Nice.* `NO_REACH_CHECK=1` (`build_rooms.py`, turns the reach error into a warning) is only in the old diary: one line in `AGENTS.md`, or delete it.
  8. *Nice.* `Containerfile` is pinned to the tag `bci-base:15.7`, not a digest; the SDK is pinned by SHA256 but the zypper packages (`python311-Pillow`) are not.
  Not checked by the audit: `build_chr.py`, `street.py`, `pngart.py`, the Lua tests other than `room.lua`, real hardware.
* **Audit of 2026-11-22** (read `src/`, `tools/check_rooms.py`, `build_rooms.py`, Makefile, Containerfile; not `screens.c`, `map.c`, the music, the other tools), in order of leverage:
  A1. *Should, decision D13.* **The score and clock model tests a game that does not exist.** `tests/smoke.lua:116-118,508-518` assumes 18 terminals and a finish bonus (`left * FINISH_POINTS_PER_S`, 5,610 of its 25,938 points), but `FINISH_POINTS_PER_S` is read nowhere in `src/`, and the built rooms have 2+3+3+4+2 = 14 terminals of which the 2 in the boss room give no points and no time (`room.c:299-303`). Estimate of a flawless game: 4 races 17,028 (measured clean race 4,257) + 12 terminals 1,200 + 5 clean rooms 1,500 + 9 boss hits 900 = about 20,600, below `RANK_4_SCORE` 21,000: **ROOT looks unreachable**; the clock gets +120 s from terminals, not +180 s (8:00 clock, D9). Not measured by a playthrough. Fix: after D13, either build the finish bonus (with the WIN screen) or change the model and the thresholds to what the game awards; the smoke test then models the real terminal count.
  A2. *Nice.* **Mesen tests are not in CI.** `.github/workflows/deploy.yml` builds dev + release from the Containerfile's SDK pin, runs `tools/check_rooms.py` and the two `--selftest`s, then publishes Pages and the releases. Running the Lua suite on a runner needs the Mesen binary and the `LD_PRELOAD` workaround: investigate first.
  A3. *Nice.* **Duplicated Geeko plumbing:** `race_geeko.c` and `room_geeko.c` each keep a bob timer incremented every frame, a one-line `*_lift()` wrapper over `geeko_lift()`, and a draw that starts with `if (geeko_hidden()) return;`. Move the bob timer into `struct Geeko` as the last field (`tests/lib.lua` reads fields by index) and drop the two wrappers (about 15 lines); `tests/trace.lua` must stay identical.
  A4. *Nice.* **Latent wrap above the screen:** `room_geeko.c:62-80` computes `py` in a byte, so a jump whose apex (49.2 px) goes above y 0 wraps Geeko to the bottom; no room reaches it (highest standing row 10, 15 px of margin). Fix: `check_rooms.py` fails a surface above row 10 (or `move_y` clamps at 0).
* Open decisions: section 9.

---

## 1. The loop (target)

```
        +--------------------------- repeat for each epoch ----------------------------+
        |                                                                              |
TITLE -> STORY -> MAP -> BRIEF -> RACE -> WARP -> BRIEF -> ROOM (hack terminals)
                                                              |
                          all terminals green -> exit gate opens -> reach it -> RESULT card
                                                              |
                                  last epoch done?  no -> MAP -> BRIEF -> RACE ...
                                                    yes -> MAP -> BOSS: THE MAINFRAME -> ENDING (WIN)
```

Built: everything but the WIN/ENDING sequence (the boss room's ending story screen still leads to TO BE CONTINUED). The flow should be driven by a **sequence table** (a list of `STORY`, `RACE`, `ROOM(n)`, `BOSS` rows) that `main.c` steps through: step 2.1. Rooms per epoch: 1 (D4).

---
## 2. Concept art (`concept-art/`)

Eleven images, named by content (renamed from `Gemini_Generated_Image_*` on 2026-10-15). The image files are not in the repo (`*.jpeg` is gitignored); they are linked from an external site. Four were inspected on 2026-10-12 (they existed as low-res `17917…jpg` plus a 2752x1536 copy; the low-res copies have since been removed) and are catalogued below. The other seven (renders from `concept-art/PROMPTS.md` and NES-style mock-ups, `nes-*` and `illustration-race-*` / `illustration-1990-*`) are identified by filename only.

| File | Shows | Design takeaways |
|---|---|---|
| `box-cartridge-manual-photo.jpeg` (a photo mock-up of box + cartridge + manual) | Box art "ゲーコング" by **GEEKO SOFT**. Geeko with goggles, thumbs up, spiral tail, sitting on a CRT between tower PCs; green binary rain over server racks; orange diagonal banner. Styled as a retro home-computer box, not NES. | Tone and palette (black, openSUSE green, orange, CRT cyan glow). A NES box/cart label would need a re-brand. Geeko wears goggles; ours does not (cheap to add) |
| `illustration-server-room-tongue-hack-guard-drone.jpeg` | **1990 stage.** Two-tier steel catwalk with railings. Geeko crouches on the upper tier and hacks a beige tower + CRT showing a green `>_ openSUSE` prompt, with cyan particles. A server at the right shows a **blue screen**. Below: a hovering **security drone** and an **armoured guard**, each with a red **vision cone**. HUD: portrait + health bar, `LIVES x3`, score, inventory slots (tower/terminal/etc. with counts), tool slots (wrench, hourglass) | Unhacked = blue screen, hacked = green terminal (cheap, readable state change). Vision cones imply stealth: foes are dangerous when you are in the cone. Two tiers fit one NES screen |
| `illustration-tail-hang-laser-grid-laptop.jpeg` | **2010 stage.** Geeko **hangs by its tail** from an overhead pipe and hacks a **laptop** on a hovering platform (openSUSE logo on screen). Hazards: red **laser tripwires** across the floor, a sparking ceiling machine. HUD: health + energy bars, lives, score, wrench + laptop slots, openSUSE badge | The ceiling hang is not in the game (jumping instead). Hazards that are not creatures (lasers, sparks) are cheap to implement and era-flavoured |
| `illustration-mainframe-boss-tongue-vs-crab.jpeg` | **Boss: THE MAINFRAME.** A monolith with a huge red slit-pupil eye, a teal swirl emblem, red circuit lines, smoke, flanked by server racks. Geeko leaps along a catwalk; its tongue is a magenta lightning bolt hitting an **orange pixel crab** (AI agent, shown glitching into green code); a second crab hovers; a cyan star sparkle. HUD: boss bar "THE MAINFRAME", player health + energy, lives, score | Boss = one static, big, readable sprite group + projectiles. The boss bar can be the count of unhacked terminals. The crab is the model for the PINCHBOT agent (8b.2) |

Conflicts between the art and this plan:
* The art hacks with the **tongue** (and uses it as a weapon on the boss). The game has **no weapons**: hack by standing in a zone and holding B. The tongue is not part of the sprite.
* The art is a side-scrolling platformer with health bars; the plan has no health and no lives (decision 2026-10-19: no death, only the clock ends the game).

---

## 3. Epochs (all values *proposed*)

| # | Year | Terminal look | Terminals | Hack time | Foes (concept art in **bold**) | Hazards |
|---|---|---|---|---|---|---|
| 1 | 1990 | beige tower + CRT | 2 | 60 frames | **security drone**, **armoured guard with flashlight cone**, floppy disk frisbees | loose cables |
| 2 | 2000 | beige desktop + flat LCD | 3 | 75 | Y2K bug, popup windows, a paperclip-style helper | falling ceiling tiles |
| 3 | 2010 | laptops (on hovering platforms) | 3 | 90 | malware padlock, "updating..." hourglass blob | **laser tripwires**, **sparking ceiling machine** |
| 4 | 2020 | phones / tablets / cloud racks | 4 | 105 | phishing hook, bot swarm | moving platforms |
| B | the AI era | the Mainframe's 6 terminals | 6 | 120 | The Mainframe + **crab AI agents** | - |

* Moods: 1990 UNIX labs / BBS (warm red brick, CRT glow); 2000 dot-com server farm (steel racks, blue LEDs, firewalls); 2010 cloud (white cleanroom panels, cyan fibre); 2020 AI edge (dark chassis, neon green traces); the boss is the 2054 AI Citadel (obsidian, neon green).

* Foes are era-flavoured re-skins of 4 behaviours, so code stays small: **patrol** (walks a platform), **hover** (sine path), **stationary hazard** (laser, spark, energy field), **projectile**. New foe = new tiles, not new code.

---

## 7. NES constraints and what they force

1. **CHR budget (the biggest issue).** One 8 KB tileset (256 background tiles, 256 sprite tiles) is shared by the font, the race street (it took the free ids), the room tiles and the map; (2026-10-27) only 0xA6, 0xA7 and the font's unused ASCII slots were free. The title picture lives in its own CHR units (8-9) switched in by the title. Four eras plus a boss with distinct terminals, platforms and foes will not fit: bank the CHR **per era** in the UNROM 512's CHR-RAM (the warp flash is where to swap; M3).
2. **Sprites per scanline: 8.** Measured from OAM by `tests/sprites.lua` (race 6, crash burst 7, warp with the fire trail 8, rooms 4, boss 6). A room with three 2-tile foes would be 8; the boss with 3 agents is exactly 8. Draw order puts the least important sprites last.
3. **RAM 2 KB.** Room layouts, foe lists and text stay `const` in PRG.
4. **VRAM buffer:** about 100 bytes per vblank. Bigger updates need `ppu_off()`.

---

## 8. Roadmap (open steps)

Hack Week 26 is 2026-11-30 to 12-04. The milestones are ordered so the game is **playable after every milestone**; the cut lines at the end say where to stop if time runs out. Only open steps are listed. State column: **Draft** (works, to be finished), **Partial**, **Open**.

Rules for every step: it ends with `make test` green; logic gets a check (`tests/*.lua`); a change that must not alter the picture is checked with `tests/trace.lua` (diff identical); one `DIARY.md` line; commit only when asked. Sizes are relative (S, M, L), not time.

### M1. Platform

| # | Step | Done when | Size | State |
|---|---|---|---|---|
| 1.4 | Run the ROM in a second emulator (Nestopia: `./run.sh`) and look at the HUD; real hardware if a cart is available | no garbled HUD row (only the user can judge this; Mesen is the only emulator checked) | S | Open |

### M2. Game loop skeleton

| # | Step | Done when | Size | State |
|---|---|---|---|---|
| 2.1 | Sequence table: `struct Step {kind, arg}` rows (`STORY`, `RACE`, `WARP`, `ROOM`, `BOSS`, `WIN`) and a `seq_index`; `main.c` runs the current row (today the flow is hard-coded in the state functions) | a test pokes `seq_index` to jump to any row | M | Open |
| 2.2 | Font: add what the story text needs and decide lowercase (D3; it would sit at `0x61-0x7A`, in a common CHR bank) | the glyph test scans every screen state, not only the title | S | Partial |
| 2.5 | Warp at 88 MPH: a year table instead of one fixed year pair | smoke test: each era's warp ends in its room showing its year | S | Draft |

### M3. Era graphics foundation (CHR-RAM banking)

The CHR-RAM has four 8 KB banks (`chr_load()`, `gfx.h`): bank 0 is the game's tileset, bank 1 the title's; banks 2 and 3 are free. **Per era: one bank** (a full 8 KB tileset: font and Geeko copied, the era's street, room decor and foes), switched with one `set_chr_bank()` during the warp flash; the loader copies each era's file from the CHR bank (`BANK_CHR` has 5.9 KB of 16 free, so the eras need a bigger image, or tiles shared between eras copied by the loader). The title already uses its own bank, a first use of the same idea.

| # | Step | Done when | Size | State |
|---|---|---|---|---|
| 3.1 | `build_chr.py` emits one 8 KB tileset per era (named layout: common tiles, era N tiles); `chr-rom.s` includes them, `chr_load()` copies them, `MAPPER_PRG_ROM_KB` / `MAPPER_CHR_RAM_KB` as needed | `graphics.chr` size asserted; ROM boots | M | Open |
| 3.2 | `chr_set_era(n)`: one `set_chr_bank()`, done during the warp flash (the NMI re-syncs the register, so it is safe at any time) | test: tile `0x80` read through `nesPpuMemory` differs between era 0 and era 1 after the warp | S | Open |
| 3.3 | Two throwaway era tilesets (recolour of the current one) to prove the swap in a screenshot | screenshot differs; palette per era in `palettes.h` | S | Open |

### M4. Room engine

| # | Step | Done when | Size | State |
|---|---|---|---|---|
| 4.8 | Room 1 (1990) with its era art (catwalk, tower, CRT): today a brick, a terminal and a gate tile set | screenshots | L | Draft |

### M5. Foes and hazards

| # | Step | Done when | Size | State |
|---|---|---|---|---|
| 5.4 | Moving platforms (carry Geeko) and mines, only when an era needs them (2010, 2020) | test: Geeko on a moving platform moves with it | M | Open |
| 5.7 | Charger (a state machine: patrol, rush, rest) | test: it rushes when Geeko is within 5 tiles on its row and rests after | M | Open |
| 5.8 | Turret and its projectile | test: a bullet every 90 frames, it stops at a wall, it hurts | M | Open |
| 5.9 | Slow homer, decoy terminal, bouncer | each has a test | M | Open |
| 5.10 | `MAX_FOES` 6; the safe-start check and a hack-spot-exposure check in `check_rooms.py` (the foe paths and cycles become part of the room model) | the checker names a room whose start is within 3 tiles of a hazard | M | Open |

### M6. Era content

Repeat per era; 1990 first. The rooms of all four eras exist as drafts with their foes.

| # | Step | Done when | Size | State |
|---|---|---|---|---|
| 6.1 | Era recipe: BG and sprite tiles in `build_chr.py`, palettes, room rectangles, foe list, story text, warp year; RACE background art per era (optional) | bot playthrough completes the room; glyph and sprite checks pass | M per era | Open |
| 6.2 | 1990: the guard (patrol); the floppy frisbees are the turret of 5.8 | as above | M | Open |
| 6.3 | 2000: the paperclip helper | as above | M | Open |
| 6.4 | 2010: laptops on hovering platforms | as above | M | Open |
| 6.5 | 2020 or 2054 (D2): phones, clouds; moving platforms (5.4); a bot playthrough | as above | M | Open |
| 6.6 | The difficulty curve of 8a.4b: each room gets its added hazards, the per-era knobs go into `tuning.h`, the clean times are measured | a first playthrough costs about twice the clean time of every room | M | Open |

### M7. Boss: The Mainframe

The hybrid is built (an arena with two terminals, a tongue and 9 hit points). The first design, with agents and lanes, is section 8b: 7.2 and 7.4 are what is left of it.

| # | Step | Done when | Size | State |
|---|---|---|---|---|
| 7.2 | Agents and lanes (8b.2): PINCHBOT, WHIRLY, TWINKLE; lane = (tier, side); fixed 16-entry spawn table, at most 3 on screen; a terminal closes its lane, both of a tier close the type; an agent hit costs the hit penalty | test: lanes close one per terminal (lane flags in RAM); a hit costs the penalty once | L | Open |
| 7.4 | Overload (8b.3): 180 frames of flashes, eye cracks and a room-only shake, then WIN with the time left and the finish bonus (`FINISH_POINTS_PER_S`) | test: beat the boss, WIN reached | M | Open |

### M8. Polish and release

| # | Step | Done when | Size | State |
|---|---|---|---|---|
| 8.1 | Credits: add the license notices of nesdoug (MIT), neslib (public domain) and FamiTone2 to the credits screen (it names the music and art authors) | screen text, glyph test | S | Partial |
| 8.2 | Sound: era music (more songs, same export path), dedicated effects for the hack tick, a finished terminal, the gate, a hit | `smoke.lua` audio checks extended | M | Open |
| 8.3 | Ending screen. `make release` already compiles both cheats out (`RELEASE_CFLAGS`); the defaults stay on for `make test` | screenshots | M | Open |
| 8.4 | `README.md` and `AGENTS.md` match the finished game; real-hardware or flash-cart run if available | docs reviewed | S | Open |
| 8.5 | Optional: hi-score saved in battery PRG-RAM (`MAPPER_USE_BATTERY`; not tried) | survives an emulator restart | S | Open |

### Cut lines

* **C, after M5 + 6.3-6.4:** three eras.
* **D:** everything, with the boss.

---

## 8a. Room design (open)

The rooms that exist are drawn in `assets/rooms.txt` (format at the top of that file) and checked by `tools/check_rooms.py` (the jump envelope comes from `src/geeko.h`; it is **not** the emulator, a recorded-input playthrough is still the proof). Below: the hazards, built and still to build, and how difficulty should grow. Everything marked *proposed* is a starting value.

### 8a.4a Hazard catalogue

Built: the hopping bug and the aimed ceiling tile (step 5.6, `tests/rooms.lua`). Letters are those of `assets/rooms.txt`. Costs are my **estimates** (nothing measured): each behaviour is about 150-400 bytes of PRG, and about 2.2 KB are free (section 0), so a few more fit before bank switching.

| Hazard | Letter | Behaviour | Why it is hard / how to beat it | Cost |
|---|---|---|---|---|
| **Hopping bug** | `b` | PATROL plus a hop every 64 frames (the race bug's formula, `BUG_HOP_PX`) | you jump while it hops | about 8 lines |
| **Aimed ceiling tile** | `c` | SPAWNER whose column is Geeko's tile column when the shadow appears | no hack spot under a ceiling spawner is safe; the 30-frame shadow is the warning | about 3 lines |
| **Charger** | `g` | PATROL; when Geeko is within 5 tiles on its row band it rushes at double speed for 30 frames, then rests 60 | bait it, then jump or climb | about 15 lines |
| **Turret** | `t` | SHOOTER: a small projectile along its row every 90 frames at 1.5 px/frame until a wall; its position comes from the cycle, so no extra slot | jump over the bullets; a rhythm | about 15 lines |
| **Slow homer** | `w` | HOMER: drifts through walls towards Geeko at about 0.3 px/frame | constant pressure: it eats the clock if he lingers, so hack, move, hack | about 15 lines |
| **Decoy terminal** | `MM` over `MM` | looks like a terminal; holding B in its zone is a hit (phishing) | read the screen colour of the real ones | small |
| **Bouncer** | `u` at two opposite corners | a diagonal path in the box between the letters: two triangle waves with different periods | looks random, is deterministic | small |

Notation (proposed): `g-----g` a path like the patrol; `t>` and `<t` a turret firing right or left; a vertical path as two equal letters joined by `|` in a column. Terrain hazards (a conveyor floor that pushes Geeko, a platform that crumbles 30 frames after he lands on it) are a later idea; they need a change of the solid list.

### 8a.4b Difficulty by era (proposed)

The game should get harder from room to room. **Today it does not**: room 2 has the most foes (4), rooms 3 and 4 have 3, because the designed foes were built first. The curve below is the target; the numbers are *proposed*.

| Era | Foes today | Add | Target | The new idea |
|---|---|---|---|---|
| 1990 UNIX Labs | drone (2) | the guard of 6.2, or nothing | 2-3 | every route has a patrol to hop |
| 2000 Dot-com farm | bug, popup, 2 ceiling tiles (4) | nothing: the bug hops and the tiles aim now | 4 | timing of hurdles and a telegraphed drop |
| 2010 Cloud cleanroom | laser, sparks, padlock (3) | a turret | 4 | rhythm hazards; a hack spot under fire |
| 2020 AI edge | hook, 2 bots (3) | a charger, a slow homer, a decoy terminal | 6 | hazards that react to Geeko |
| Boss (8b) | none | agents in lanes, all behaviours | - | the whole set at once |

Rules (proposed):
* A new hazard appears **alone first**, with a tell (a blink or a shadow of at least 20 frames), at a place with a safe approach; the next room combines it with older ones.
* **A hack spot is the cheapest place for difficulty**: a hit costs 10 s and resets the hack in progress. From 2010 every room has a hack spot exposed to a hazard with a safe half or an off window; from 2020 two.
* **Safe start**: no hazard path within 3 tiles of Geeko's start (room 3's start had to move for this); the checker should test it.
* Foe count per room: 6 at most (`MAX_FOES` is 4 now; the RAM cost is small). The binding limit is 8 sprites per scanline: at most 3 foe sprites on the same rows; the laser, the sparks and the machine are background tiles and do not count.
* Per-era knobs in `tuning.h` (proposed): foe speed 100%, 100%, 115%, 130%; the on-time of the laser and the sparks +10 points of their cycle per era after the one they first appear in (today a laser is on 50% of its cycle, the sparks 33%); the hack time already grows (60, 75, 90, 105 frames). The hit penalty stays 5 s.
* The check is the measured clean time against the clean times guessed in the flawless-game model of `tests/smoke.lua`: each room should cost a first-time player about twice the clean time (a first-time player at twice the room and boss times ends with about 2:00 on the 8-minute clock, so sloppy play can run out the clock).

---

## 8b. Boss design (detailed): THE MAINFRAME

**What was built instead (2026-10-27): the hybrid** (`src/boss.c`, `BOSS_*` and `TONGUE_*` in `tuning.h`: one arena, hack a terminal to open the eye, lick it for 9 hits). The design below, with its six terminals, lanes and agents (hack only, no weapon), is NOT built; the tongue is new. Kept for the agents and the overload sequence, which a later step may add.

Design of the final arena (step M7). Same room engine, same rules as 8a, drafts as in 8a.



The map is the last room of `assets/rooms.txt`. No gate: the sixth terminal triggers the overload. Hack 120 frames each. The Mainframe itself is background art above row 12: a monolith head (about cols 12-19, rows 3-11, decor tiles, not solid) with a 4 x 4 tile eye; the centre of the arena is open, so Geeko can cross on the floor.
Route per side: floor, up the bottom tier, middle tier, top tier; the sides are linked across the floor. Minimum hacking time 6 x 2 s = 12 s; clean boss time about 60 s (guess).

### 8b.2 Agents and lanes

An agent type belongs to a tier; a **lane** is (tier, side): agents of that tier leave the eye towards that side at head height of that tier. Both of the older rules hold: **a hacked terminal closes its own lane** (tier, side); **both terminals of a tier close the agent type for good**; every terminal also takes 1/6 off the boss bar.

| Agent (renamed) | Tier / terminals | Movement (all *proposed*) |
|---|---|---|
| PINCHBOT (orange crab) | top: `(14, 5)`, `(14, 25)` | fast 1.5 px/frame outward at tier head height (sprite y 96), vertical jitter of at most 8 px, changes every 16 frames |
| WHIRLY (teal swirl) | middle: `(18, 10)`, `(18, 20)` | 0.75 px/frame outward on a sine, amplitude 16 px, period 64 frames, centre y 128 |
| TWINKLE (cyan star) | bottom: `(22, 3)`, `(22, 27)` | 1 px/frame outward along the floor, bouncing 24 px high every 40 frames (floor y 192) |

* **Spawner:** every `SPAWN_FRAMES` (proposed 90, minus 10 per hacked terminal, so the boss gets faster as it gets weaker) take the next open lane from a fixed 16-entry table (no random numbers: reproducible tests), skip it if 3 agents are on screen. The agent appears at the screen centre with 20 frames of flash, then flies out; leaving the screen frees its slot.
* **Sprites:** 3 agents x 2 + Geeko 2 = 8 per scanline at most (the measured limit of the race holds here too).
* **Contact:** same as a room hit (`clock_sub(ROOM_HIT_TIME_PENALTY_S)`, knockback, invulnerability); a hit also leaves the hack zone, which resets the hack.
* **Terminals:** each one finished gives `clock_add(HACK_TIME_BONUS_S)`.

### 8b.3 HUD and finish

* HUD row 1: `THE MAINFRAME` followed by one `#` per unhacked terminal; row 2: `TIME mm:ss` and score.
* **Overload** (sixth terminal): 180 frames. Agents vanish, the eye cracks in 3 tile stages, the palette flashes every 8 frames, and the room shakes while the HUD stays still: the HUD keeps its own scroll (`hud_scroll()` writes the HUD part and the split part separately, so the room can shake while the HUD stays). Nametable B's left and right edge columns must be filled so the shake shows no garbage. Then the `WIN` row: ending story screen and the time left.
* **Background colour (decided 2026-10-19):** a **deep violet** (`0x03`) rather than black: it makes the red eye, the orange agents and the green terminals stand out, and it is clearly not the black of the other rooms. Alternatives: a dark crimson (`0x06`, danger, but the red eye blends in) or the room black with red flashes. The overload flashes the whole palette (`pal_bright`) as the warp does.
* **Tile budget (estimate, tight):** head about 12 + eye 2 frames x 16 = 32 + terminal 8 + cracks about 12 = 64 decor tiles, which is why the decor range is 96 tiles (`0x80-0xBF` and `0xE0-0xFF`).

### 8b.4 Tests

Recorded-input playthrough (fixed spawn table): hack all six, reach `WIN`; lanes close one per terminal (read the lane flags from RAM); an agent hit lowers the clock by the penalty once; the boss bar in the HUD row equals the unhacked count; at most 8 sprites per scanline in the worst scene.

---

## 9. Open decisions

Decisions already made are in `DIARY.md`.

| # | Question | Default if not answered | Needed by |
|---|---|---|---|
| D2 | 4th epoch: 2020 (the brief) or 2054 | 2020, with the Mainframe as the 2054 AI era | 6.5 |
| D3 | Story text: uppercase only, or add lowercase | uppercase only | 2.2 |
| D4 | Rooms per epoch (8 minutes fits one; more rooms need a longer clock, and the 16-bit counter stops at 18:12) | 1 | 6.1 |
| D5 | Branding: the openSUSE logo and AI agents named after real products in the concept art. Proposed renames: **PINCHBOT** (orange blocky crab), **WHIRLY** (teal swirl), **TWINKLE** (cyan star), redrawn rather than copied (`concept-art/PROMPTS.md`). Check the openSUSE logo guidelines | proposed names | 7.2 |
| D9 | Time economy amounts (`tuning.h`: race penalty 5 s, room penalty 10 s, bonus 10 s, cap 480 s). A flawless run needs about 2:30 of the 8:00; a first-time player at twice the guessed room and boss times is near the limit | keep the proposed amounts | tuning |
| D10 | Hit knockback and invulnerability (10 frames of knockback, `INVULN_FRAMES` 120) are my values | keep | tuning |
| D11 | Hazards per era (8a.4b): the table of targets, `MAX_FOES` 6, the per-era speed and on-time knobs, and which planned hazards (8a.4a) go in first | the table as written; the charger next (the bug and the aimed tile are built) | 5.7 |
| D12 | The Hack Week banner art on the title: license and credit | ask the user | 8.1 |
| D13 | A1: build the finish bonus and the WIN screen (the flawless game reaches ROOT, the score model stays), or fix the model and the rank thresholds to the real awards (boss terminals give no points or time) | build the bonus: the clock left at the end is the reward the design promised | A1 |

---

## 10. Licenses of the neighbouring projects

Checked 2026-10-12 from each project's `LICENSE` / README in `nesdev/` (siblings of this repo). License files cover the repo's *code*; art, music and levels can carry their own terms, noted where the README says so.

| Project (upstream) | License | Reusable here? |
|---|---|---|
| `nesdoug-llvm` (mysterymath's llvm-mos port of Doug Fraker's nesdoug tutorials) | MIT, Copyright 2018 Doug Fraker | Yes, with the notice kept. **Our ROM already links `nesdoug`** (and `neslib`) |
| `neslib` (Shiru), as shipped in the SDK | Header says "consider it Public Domain" | Yes. Also linked already |
| `file-fixers` (wendelscardua; computer-themed RPG, Game Off 2021) | MIT, 2021 Wendel Scardua | Yes. Closest in theme, MMC3, but uses cc65 and FamiTone 5 |
| `mbh-A53-witchnwiz` (mhughson) | MIT, 2022 Matthew Hughson. Credits: Shiru (neslib, famitone), nesdoug, norill (donut integration, mapper 28), JRoatch (donut compression), each with their own terms | Yes for the game code; check the credited libraries separately |
| `famidash` (tfdsoft; a Geometry Dash fan game) | MIT, 2023-2024 TFDSoft | Code yes. It is a fan game: names and levels are third-party IP, and the music/graphics are by many contributors with no separate license stated. Do not copy content |
| `nes-starter-kit` (cppchriscpp) | MIT text (copyright holder line left blank). README: art and music "technically public domain (CC0)", asks for credit | Code yes; assets per README, credit them |
| `from-below` (mhughson/mbh-firstnes) | `game/License.txt` is **nesdoug's** MIT; the repo has no license for the game itself | **No**: unlicensed game code/art/music means all rights reserved. Ideas only |
| `MK1_NES` (Mojon Twins, MT Engine MK1) | **LGPL-3.0**; README: game assets in the testers and examples are donationware | Linking is fine; copying engine code carries LGPL terms. Do not copy assets |

What this means for this repo (`LICENSE` is GPL-3.0 since 2026-10-15; the bullets below are the reasoning that led there):
* Nothing here is *forced* on us as long as we copy no code or assets. We already ship MIT / public-domain library code (nesdoug, neslib, FamiTone2) in the ROM: keep a credits file with their notices (step 8.1; the README credits the music track).
* Copying nothing from other projects, any license works. MIT would match most of the neighbours. **Chosen: GPL-3.0** (`LICENSE`).
* The MIT/CC0 projects (`file-fixers`, `witchnwiz`, `nes-starter-kit`, `nesdoug-llvm`) are safe sources if we want a reference implementation to copy from; `from-below` and `famidash` content are not.
