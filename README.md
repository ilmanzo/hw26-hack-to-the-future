# Hack to the Future: Geeko McFly

*openSUSE Hack Week 26 (Nov 30 - Dec 4, 2026)*  
*"Where We're Going, We Don't Need Roads"*  
🎮 **Play in Browser:** [https://ilmanzo.github.io/hw26-hack-to-the-future/](https://ilmanzo.github.io/hw26-hack-to-the-future/)

An NES game starring **Geeko**, the openSUSE chameleon, on an anti-gravity hoverboard. Race down a city street from 54 to **88 MPH**: change lanes, hold Right to speed up, jump hopping bugs and traffic cones, duck under bobbing cyber drones.

The finished game has two halves: the **race** (an endless runner that ends in a time warp) and the **hack** (era rooms where Geeko hacks terminals to install openSUSE, ending at a boss called Blackbox Corp: hack a terminal to open its eye, then lick the eye with the tongue). See [`plan.md`](plan.md).

## Screenshots

![Title screen](docs/screenshots/title.png)  
Title screen with the Hack Week 26 surfing Geeko.

![Road run](docs/screenshots/race.png)  
Street race: dodge bugs and drones on the road to 88 MPH.

![Hacking a terminal in the 1990 room](docs/screenshots/hack.png)  
Hacking a terminal in the 1990 room to install openSUSE.

![Time map with the boss as the next stop](docs/screenshots/map.png)  
Time map: next stop BLACKBOX CORP.

![Boss briefing](docs/screenshots/brief.png)  
Boss briefing: hack a terminal to open the eye, 9 hits beat Blackbox Corp.

![Boss fight: BLACKBOX CORP](docs/screenshots/boss.png)  
Boss fight against Blackbox Corp, with the tongue on the cracked head.

![WIN card](docs/screenshots/win.png)  
WIN card after the boss: clock left, finish bonus, score and rank.

## Status

| Piece | State |
|---|---|
| Race: a city street Geeko moves up and down (lanes), jump/duck, 3 obstacle types that hop or bob, 54 → 88 MPH in about 30 s; a crash slows you and costs time, never ends the run | Works, smoke-tested |
| One 8-minute clock for the whole game; game over only when it runs out, with score and rank | Works |
| Score: speed, dodge streaks (x1 to x5), hacked terminals, clean rooms; ranks NEWBIE to ROOT | Works |
| HUD with a sprite 0 scroll split, FamiTone2 sound effects and six music tracks (intro and menus, street, two for the rooms, boss, game over), all in one PRG bank | Works, tested (which track plays where, that it sounds) and heard through a full playthrough |
| 88 MPH time warp: flash, the year rolls, the room appears | Works (draft) |
| Rooms (1990, 2000, 2010, 2020): run and jump with coyote time (5 frames) and jump buffer (6 frames), pause on Start (race and rooms: text, clock and music stop, a beep confirms), hack terminals (hold `B`), era foes and hazards, exit gate | Played by hand and by bots (`tests/room.lua`, `tests/rooms.lua`, `tests/pause.lua`) |
| Time map between levels (eras on a line, Geeko blinking over the next); dev cheats for testing (pick any level, invulnerability) overridable in `src/tuning.h` (disabled in release builds) | Works |
| UNROM 512 (mapper 30) port: PRG banks, CHR-RAM banks, sprite 0 HUD split | Done |
| Title, credits and shared screens: Hack Week 26 look (green prose, white values and yellow headings on teal; surfing Geeko on title, game over and TO BE CONTINUED), credits screen on SELECT | Works |
| The boss, BLACKBOX CORP: hack a terminal to open its eye, lick the eye with the tongue (9 hits), dodge its firewall (flame jets, a wall of flames) and a drone, which ramp up as it loses hit points | Played through to the end by hand and by a bot (`tests/boss.lua`); the art is still a first sketch |
| Story screens (intro, one per era, pre-boss, ending): text-only blocks, A/Start after 60 frames | Works, bot-tested (`tests/story.lua`) |
| Boss overload and WIN card: palette flashes, three cracks over the eye, room shake, gate, time left, finish bonus, final score and rank | Works, bot-tested (`tests/boss.lua`) |
| Per-era CHR banks | Not started |

### Known limits

* **One hand playthrough so far:** the whole game (race, four rooms, boss) was finished by hand once, and the music and effects were heard in it; controls, physics and difficulty hold up, but balance rests on that one player.
* **PRG nearly full:** about 1.7 KB free in the fixed PRG region.
* **No real hardware test:** only Mesen2 was checked: no second emulator and no physical NES yet.

Open work is listed in [`plan.md`](plan.md) section 0.

## Controls

| Action | Input |
|---|---|
| Jump | `A` (rooms: also `D-Pad Up`) |
| Move across the road (race) | `D-Pad Up` / `Down` |
| Duck (race) | `B` |
| Speed up (race) | hold `D-Pad Right` |
| Run (room) | `D-Pad Left` / `Right` |
| Hack a terminal (room) | hold `B` next to it |
| Lick with the tongue (boss room) | tap `B` away from a terminal |
| Pause (rooms) | `Start` |
| Start / skip the map | `Start` or `A` |
| Restart after game over (the screen ignores the pad for 3 s) | `Start` |
| View credits (title screen) | `Select` |
| Level select (on in the dev ROM, `DEV_LEVEL_SELECT`; the release ROM hides a way to turn it on): pick a level on the map | `Left` / `Right`, then `A` for its race or `Select` for its room |

**Secrets:** the title and the credits screens hide something each. Hint: a classic code, and a jukebox.

## Build

`make` needs the llvm-mos compiler `mos-nes-unrom-512-clang` on your `PATH` (or `make CC=<path>`) and Python 3 with Pillow; the container (`make podman` / `make release-podman`) has the SDK pinned by version and SHA256.

```bash
# Container (podman or docker)
podman build -t llvm-mos -f Containerfile .
podman run --rm -v "$PWD":/src:Z llvm-mos make          # or 'make release'
# Alternatively: make podman / make release-podman

# Local llvm-mos SDK (its bin directory on PATH, or give the compiler)
make CC=/path/to/llvm-mos/bin/mos-nes-unrom-512-clang
make release                                            # builds without dev cheats

make clean   # removes the .nes and the generated assets/graphics.chr

make web     # starts local HTTP server for in-browser play at http://localhost:8000/docs/

./run.sh     # plays the ROM in the Nestopia flatpak
```

The default output is `hacktothefuture.nes` (65,552 bytes, iNES 2.0). `make release` (or `make release-podman`) builds `hacktothefuture-release.nes` (65,552 bytes) without dev cheats (`DEV_LEVEL_SELECT=0`, `DEV_INVULNERABLE=0`). Both run in any NES emulator (Mesen, FCEUX, Nestopia, RetroArch).

`make test` runs headless tests in [Mesen2](https://www.mesen.ca/): the race, clock, score, rooms, map, sprites, cheats, music, and boss. `make test-release` tests the release build (`tests/release.lua`). Both need a built ROM and the Mesen path; see [`AGENTS.md`](AGENTS.md).

## Play in Browser

Play the game directly in any modern web browser via WebAssembly (Nostalgist / FCEUmm core) with gamepad, keyboard, and touch controls:

* **Live site:** **[https://ilmanzo.github.io/hw26-hack-to-the-future/](https://ilmanzo.github.io/hw26-hack-to-the-future/)**
* **Local play:** run `make web` and open `http://localhost:8000/docs/`.
* **Drag and drop:** dropping any `.nes` file directly into the browser page runs it immediately.

## Technical specs

* **Hardware target:** NES, UNROM 512 (mapper 30; the board must be wired for vertical mirroring): 64 KB PRG-ROM image (a fixed 16 KB and three 16 KB banks: music, graphics and story and map, screens and rooms and boss) + 32 KB CHR-RAM (two 8 KB banks used: the game's tiles, the title's).
* **Code:** C via [llvm-mos](https://github.com/llvm-mos/llvm-mos-sdk) with `neslib` and `nesdoug`.
* **Art:** Geeko is a PNG sheet (`assets/geeko.png`, read by `tools/pngart.py`); the other tiles are ASCII art in `tools/build_chr.py` and `assets/street.txt` (the race background). They generate `assets/graphics.chr`.
* **Video:** sprite 0 hit split (fixed HUD, scrolling playfield); a city street in the race, black rooms.
* **Sound:** FamiTone2 music and effects (music exported from FamiTracker modules with FamiStudio, `tools/export_audio.sh`; all tracks in one 16 KB PRG bank, switched by the engine; DPCM samples in the fixed region).

## More docs

* [`plan.md`](plan.md): game design and roadmap
* [`DIARY.md`](DIARY.md): what was done and the tool notes
* [`AGENTS.md`](AGENTS.md): build, test and gotchas, for contributors and coding agents

## Credits

* Music (each track by its author; the modules are in `assets/audio/`, the other candidates in `music-candidates/`):
  * Intro, map, briefings and result cards: "nes_19-upbeat" by Phillip Miller ("redactionary"), CC0, from the [Free NES Music Pack](https://opengameart.org/content/free-nes-music-pack) on OpenGameArt.
  * Hacking rooms, 1990 and 2010: "nes_11-soft_then_loud" by Phillip Miller ("redactionary"), CC0, same pack.
  * Street race: "Danger Streets" by shiru8bit, CC-BY 3.0, https://opengameart.org/content/8-bit-chiptune-danger-streets
  * Hacking rooms, 2000 and 2020: "Voidfiller" by shiru8bit, CC-BY 3.0, https://opengameart.org/content/8-bit-chiptune-voidfiller
  * Boss room (provisional): "Car Chase" by shiru8bit, CC-BY 3.0, https://opengameart.org/content/8-bit-chiptune-car-chase
  * Game over screen: "nes_07-jazz" by Phillip Miller ("redactionary"), CC0, same pack.
  
  The CC-BY 3.0 tracks were converted to the NES sound engine (FamiTone2) without other changes.
* Race background (a city street): "8-bit City Tile Set" by gnudist, from [OpenGameArt](https://opengameart.org/content/8-bit-city-tile-set), CC0; a 64-column loop of it is `assets/street.txt` (made by `tools/import_street.py`).
* Font: "Press Start 2P" by CodeMan38, [SIL OFL 1.1](assets/font/OFL.txt), from [Google Fonts](https://fonts.google.com/specimen/Press+Start+2P); `tools/build_chr.py` draws it at 8 px into the font tiles (`assets/font/`).

## License

[GPL-3.0](LICENSE).

The ROM links the C runtime, `neslib` and `nesdoug` from llvm-mos-sdk. The SDK is Apache-2.0 with LLVM Exceptions; its NES libraries carry an MIT notice (© 2018 Doug Fraker). See the SDK's [LICENSE](https://github.com/llvm-mos/llvm-mos-sdk/blob/main/LICENSE).
