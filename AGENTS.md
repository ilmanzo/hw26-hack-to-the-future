# AGENTS.md

NES endless runner "Hack to the Future: Geeko McFly" (openSUSE Hack Week 26): race to 88 MPH, then hack terminals in era rooms against an 8-minute clock. UNROM 512 (mapper 30), C via llvm-mos + neslib + nesdoug.

Status and design: `plan.md` (section 0 is the only status document). History and reasons: `DIARY.md`. Balance numbers and the two dev cheats: `src/tuning.h`. Code: one module per concern in `src/`, each header says what others may use.

## Build, test, run

```bash
make podman                         # build the ROM in the container (no local llvm-mos here)
make                                # local build: mos-nes-unrom-512-clang on PATH (or CC=<path>), Python 3 + Pillow
make release                        # build release ROM (cheats off; make release-podman in container)
make test                           # headless Mesen2 (MESEN=, default ~/.local/opt/mesen2/Mesen); needs a built ROM
python3 tools/check_rooms.py [-v]   # read assets/rooms.txt, check every platform is in jump range; exit 1 = no
./run.sh                            # play in Nestopia (flatpak)
```

`make test` needs the default cheat switches in `tuning.h` (`DEV_LEVEL_SELECT 1`, `DEV_INVULNERABLE 0`). Generated, not sources: `hacktothefuture.nes/.elf/.mlb`, `assets/graphics.chr`, `assets/rooms.h`, `assets/street.h`.

## Keep in sync

* Art is ASCII in `tools/build_chr.py`; `src/` uses the tile ids as numbers. The race street is `assets/street.txt`, turned into tiles by `tools/street.py`. Edit those, not `graphics.chr`.
* The title picture is `assets/title_geeko.png` (96x112, NES colours of `tools/title_art.py`, at most 3 colours plus the teal backdrop per 16x16 block, at most 128 tiles); `make` turns it into `assets/title.chr` (CHR-RAM bank 1 = the font and the like with these tiles over 0x80-0xFF, switched in by the title, put back by `gfx_screen_off()`) and `assets/title.h` (map, attributes, palette).
* Rooms are drawn as ASCII in `assets/rooms.txt` (format at its top); `make` turns the playable ones into `assets/rooms.h`.
* Geeko is `assets/geeko.png`: 16 px wide, riding, ducking, riding with shut eye and flicked tail, ducking with shut eye, each 16x16 = 2x2 tiles row-major (`geeko.c` draws them tile by tile; the idle animation swaps only the tiles `build_chr.py` copies, which asserts the rest is unchanged). Colours and accepted formats: `tools/pngart.py`.
* The credits screen (`credits_text` in `screens.c`) names every track and art pack of the README's credits; `tests/smoke.lua` checks the CC-BY 3.0 tracks against the README.
* The tests read `#define` numbers from `src/` by name (`tests/lib.lua` `c_define()`: game states, hitboxes, `tuning.h`): keep the names, plain numeric values only. `tuning.h` holds plain numeric `#define`s only (the tests parse it).

## Numbers that depend on Geeko's art (re-check when redrawing)

Hitbox in `geeko.h` (x+2, w 12; standing y+1, h 15; crouched y+6, h 10). The board is in rows 10-15 of both poses: `GROUND_Y` 155 (`game.h`), `LANE_*` (`tuning.h`), shadow at lane+12 (`race_geeko.c`), fire trail y+7 / y+8 (it follows the hover bob, `race_geeko_lift()`) and crash star x+4, y+2 (`render.c`). The race drone flies 8 px above its lane (`obstacles.c` `place()`): its box must overlap the standing hitbox but not the crouched one. `room_geeko.c` and `room.c` hardcode 16 px of height; `check_rooms.py` assumes 2 tiles. The boss tongue (`boss.c`): drawn from the snout at x+15 (x+1 facing left), y+1; its box y+2, 6 high; the eye sits level with a platform at row 18.

## Gotchas

* `struct Box` and `struct Obstacle` keep x, y, width, height as their first four bytes (`check_collision()` reads them).
* At most 8 sprites per scanline, OAM order is priority; `tests/sprites.lua` measures every scene.
* Nestopia and TVs hide screen lines 0-7 and 232-239 (Mesen shows all 240): keep sprite pixels above line 232 (`T.lowest_sprite_line()`, checked in the race and in `tests/sprites.lua`).
* VRAM: the NMI flushes about 100 bytes per vblank, so write only what changed through the vram buffer. Direct `vram_*` needs `ppu_off()`. Start a whole-screen redraw with `gfx_screen_off()`.
* UNROM 512: the ROM needs `MAPPER_PRG_ROM_KB(64)` and `MAPPER_CHR_RAM_KB(32)` (`main.c`; the SDK default is 512 KB). The fixed 16 KB at $C000 holds the engine, the race, the HUD, the sfx data and the DPCM samples (the APU reads them only from there; built with `-Oz`, about 2.2 KB free); an overflow stops the link with "will not fit in region 'prg_rom_fixed'". Everything else is in one of three 16 KB banks at $8000 (`src/banks.h` lists them and what is free): audio 0, CHR data 1 (with the story screens and the time map), screens + room + boss + the street and title pictures 2. A file goes into a bank with the `#pragma clang section` lines of `banks.h`; its fixed-region entry points (after the second pragma, each `IN_BANK()`) are the only functions others may call, state comes back through RAM (`room_status`). String literals of a bank file go through `TEXT_AT()` / `TEXT_LIT()` (`gfx.h`): a plain literal lands in the fixed region. Never call `set_prg_bank()` from banked code without putting the bank back; the NMI's music engine restores whatever bank it found.
* CHR-RAM: `chr_load()` copies the tiles at boot (bank 0 the game's, bank 1 the title's, `gfx.h`); `set_chr_bank()` switches at once. The HUD split is a sprite 0 hit (`hud.c`): sprite 0 sits on the rule's line 31 in the race only, and `hud_scroll()` hangs if it is missing there (tested: scanline 31).
* Palettes: neslib changes the colours $0D, $1D, $2D and $3D (a palette with $2D shows $10): use other greys. The tests read the palette RAM, so they see what is shown.
* Font: space, `! " # % ' ( ) + , - . / :`, `0-9`, `A-Z` only. `vram_write` lengths in `screens.c` and `hud.c` are hand-counted.
* Audio is FamiTone2: never poke APU registers. New effects go in `assets/audio/sfx.txt`, new music is a FamiTracker 0.4.4 module (FamiStudio rejects 0.3.0 ones) listed in `tools/export_audio.sh`, then `tools/export_audio.sh`; all tracks share bank 0 (`assets/audio.s`, `sfx.c`), 12 of 16 KB used; DPCM samples (if any) cost fixed PRG.
* Tests: a button must be seen released for a frame before a press registers (`wait(3)` between a hold and a tap). Positions are 8.8 fixed point. Read PPU memory for text (screenshots lag). A Lua error in a Mesen callback hangs the runner. The label file lists struct fields as `name.0`, `name.1` (use `T.geeko`). `tests/trace.lua` + `diff` before and after shows a refactor kept the video identical.
