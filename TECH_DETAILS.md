# Technical Details: Hack to the Future (Geeko McFly)

This document provides a comprehensive technical breakdown of how **Hack to the Future: Geeko McFly** works under the hood. It covers the system architecture, NES hardware interactions, gameplay engines, and how automated tests run using embedded Lua scripts inside the Mesen2 emulator.

---

## 1. High-Level Architecture & Game Flow

The game runs on a central state machine in `src/main.c`. Everything flows through an infinite frame loop synchronized with the television refresh rate (60 Hz NTSC, 1 frame every ~16.67 milliseconds).

### State Machine

```
               +------------------+
               |   STATE_TITLE    | <-----------------------------+
               +------------------+                               |
                        |                                         |
                        v                                         |
               +------------------+                               |
         +---> |    STATE_MAP     |                               |
         |     +------------------+                               |
         |              |                                         |
         |              v                                         |
         |     +------------------+                               |
         |     | STATE_BRIEF_RACE |                               |
         |     +------------------+                               |
         |              |                                         |
         |              v                                         |
         |     +------------------+                               |
         |     |    STATE_RACE    | ---> (Clock = 0) --------> +------------+
         |     |  (Reach 88 MPH)  |                            |   STATE_   |
         |     +------------------+                            |  GAMEOVER  |
         |              |                                      +------------+
         |              v                                             ^
         |     +------------------+                                   |
         |     |    STATE_WARP    |                                   |
         |     +------------------+                                   |
         |              |                                             |
         |              v                                             |
         |     +------------------+                                   |
         |     | STATE_BRIEF_ROOM |                                   |
         |     +------------------+                                   |
         |              |                                             |
         |              v                                             |
         |     +------------------+                                   |
         |     |    STATE_ROOM    | ---> (Clock = 0) -----------------+
         |     |  (Hack / Boss)   |
         |     +------------------+
         |              |
         |              v
         |     +------------------+
         |     |   STATE_RESULT   |
         |     +------------------+
         |              |
         +--------------+ (Advances epoch until Boss / Win)
```

### Game State Overview

* **`STATE_TITLE` / `STATE_CREDITS`**: Displays the title art or credits. Pressing Start or A seeds the pseudo-random number generator (`seed_rng()`) and initializes a session.
* **`STATE_MAP`**: Displays the time map timeline showing past, current, and upcoming eras.
* **`STATE_BRIEF_RACE` & `STATE_BRIEF_ROOM`**: Displays mission briefings and objective text before entering an era's race or room.
* **`STATE_RACE`**: The anti-gravity hoverboard endless runner. Accelerate from 54 MPH to 88 MPH while dodging obstacles.
* **`STATE_WARP`**: Visual time-travel transition triggered at 88 MPH. Flashes the palette white and rolls the HUD year counter to the target era.
* **`STATE_ROOM`**: Single-screen platformer room or the final boss arena.
* **`STATE_RESULT`**: Scorecard summarizing room completion, clean-run bonuses, and hacked terminal stats.
* **`STATE_GAMEOVER`**: Terminal screen triggered when the 8-minute countdown clock reaches zero or when the final boss is defeated.

---

## 2. NES Hardware & UNROM 512 Architecture

The Nintendo Entertainment System uses an 8-bit Ricoh 2A03 CPU (MOS 6502 core with audio registers) running at ~1.79 MHz and a Picture Processing Unit (PPU) running at ~5.37 MHz. The game uses the **UNROM 512** cartridge board (iNES mapper 30): 16 KB PRG banks, 8 KB CHR-RAM banks, no scanline counter, vertical mirroring.

### A. Split-Screen HUD with a Sprite 0 Hit

On standard NES hardware, changing horizontal or vertical scrolling shifts the entire screen at once. To keep the top HUD status bar stationary while the race road scrolls underneath, the engine waits for a sprite 0 hit:

```
+----------------------------------------------------------------+
| Scanlines 0 - 31: Stationary HUD (Nametable A)                 |
|   TIME 07:42   YEAR 1990   X1                                  |
|   SPD:54MPH    SCR:00240   HI:01200                            |
|   (line 31: the rule, a solid line; sprite 0 hits it)          |
+================================================================+ <-- split: scroll written on line 31
| Scanlines 32 - 239: Scrolling Playfield (Nametables A & B)     |
|                                                                |
|    [Geeko] ---->                                               |
|            ================ Road / Platforms ================= |
+----------------------------------------------------------------+
```

1. `render_all_sprites()` puts sprite 0 first in the OAM (`hud_split_sprite()`): tile `0x42`, a solid top row, behind the background, at x 8 on line 31.
2. `hud_scroll()`, called right after `ppu_wait_nmi()`, sets the HUD's scroll (the NMI applies it to the frame) and calls neslib's `split()`, which busy-waits for the hit.
3. The hit happens at the rule (nametable row 3's bottom pixel row, solid and the same all along), and `split()` writes `$2005` / `$2000` a few dots later: the street scrolls from line 32, and the rest of line 31 looks the same either way.
4. The wait costs about 31 scanlines of CPU time per race frame; the rest of the frame runs after it. Outside the race nothing is waited for. Without sprite 0 in the OAM the wait never ends.

### B. Bank Switching (PRG and CHR)

* **PRG-ROM (Program Code & Data):** 64 KB in 16 KB banks (`src/banks.h`).
  - `$C000-$FFFF` (16 KB) is the fixed bank (`prg_rom_fixed`): the engine, the race, the HUD, the sfx data and the DPCM samples (the APU reads them only from `$C000` up).
  - `$8000-$BFFF` is one of three switchable banks: 0 the six music tracks, 1 the CHR data, 2 the cold screens, the time map, the street and title pictures, the rooms, Geeko in a room and the boss. A bank file starts with `#pragma clang section text=... rodata=...` and ends its banked code with the same pragma reset; below that its entry points switch with `IN_BANK()` and switch back, so a call may come from any bank. The NMI's music engine saves and restores the bank itself (the shim in `sfx.c` gives FamiTone2 the two functions the SDK's UNROM 512 mapper lacks).
* **CHR-RAM (Graphics Patterns):** 32 KB, four 8 KB banks, the PPU sees one. `chr_load()` copies the tiles from bank 1 at boot: CHR bank 0 is `graphics.chr`, bank 1 the font and the like with the title picture (`assets/title.chr`) over background tiles `0x80-0xFF`. `set_chr_bank()` is one register write: the title switches to bank 1, `gfx_screen_off()` back to bank 0. Banks 2 and 3 are free for the era tilesets (their source data needs ROM: the image is 64 KB, so more eras mean a bigger image).

### C. VRAM Queueing

The PPU's video memory cannot be written directly while rendering is active without causing visual glitches ("PPU sparkle" or corrupting internal registers).
* During active gameplay frames, tile updates (such as score counters, terminal hacking progress bars, and gate tiles) are pushed into `nesdoug`'s VRAM buffer in CPU RAM.
* During the Vertical Blanking interval (`VBlank`, lasting ~2200 CPU cycles between frames), the NMI interrupt handler flushes this buffer directly to PPU VRAM.
* Full-screen switches (like loading a new room or drawing the title screen) disable rendering with `gfx_screen_off()` / `ppu_off()`, allowing direct bulk writes.

---

## 3. Frame Lifecycle in `main.c`

Every iteration of the core loop in `main.c` executes the following sequence:

```
                         [ ppu_wait_nmi() ]
                   (Waits for VBlank to start frame)
                                  |
                                  v
                      [ Screen Shake & HUD split ]
                   (Waits for sprite 0, race only)
                                  |
                                  v
                        [ Poll Controller ]
                     (pad_poll & get_pad_new)
                                  |
                                  v
                       [ State Machine Dispatch ]
              (state_race, state_room, state_warp, etc.)
                                  |
                                  v
                      [ Progress & Clock Ticks ]
              (Countdown timer, invulnerability decay)
                                  |
                                  v
                     [ Build OAM Sprite Buffer ]
                   (render_all_sprites / room / map)
                                  |
                                  v
                     [ Apply Shake to Sprites ]
                   (Shifts OAM X/Y to match camera)
```

1. **`ppu_wait_nmi()`**: Blocks until the PPU signals Vertical Blank. Pending VRAM buffer changes are transferred to VRAM during the NMI interrupt.
2. **`render_shake_update()` / `hud_scroll()`**: Updates camera shake offsets and sets up the PPU scroll registers and the sprite 0 split.
3. **`pad_poll()` & `get_pad_new()`**: Reads Controller 1 inputs, calculating both held buttons and newly pressed edges (`pad_new`).
4. **State Dispatch**: Invokes the logic for the current game state. Physics are stepped, collisions are tested, and tile updates are written to the VRAM buffer.
5. **Sprite Rendering (`render.c`)**: Clears the OAM memory buffer and repopulates it with active entities. Sprites are sorted and prioritized to prevent exceeding the NES hardware limit of 8 sprites per horizontal scanline.
6. **Sprite Shake Offset**: If screen shake is active, `render_shake_sprites()` adjusts all sprite coordinates in OAM to match background camera displacement.

---

## 4. Gameplay Subsystems

### A. Physics Engine (`geeko.c`, `race_geeko.c`, `room_geeko.c`)

* **Fixed-Point Math**: Movement positions and velocities use 8.8 fixed-point arithmetic (`0x100` = 1.0 pixel). This allows smooth sub-pixel acceleration and deceleration on an 8-bit integer CPU.
* **Constants (`src/geeko.h`)**:
  - Gravity: `GEEKO_GRAVITY = 0x38` (subpixels/frame²)
  - Jump Impulse: `GEEKO_JUMP = 0x4c0`
  - Variable Jump Cut: `GEEKO_JUMP_CUT = 0x180` (releasing the jump button early caps upward velocity)
  - Terminal Fall Velocity: `GEEKO_FALL_MAX = 0x700` (capped below 8 pixels/frame to prevent tunneling through single-tile platforms)
* **Input Assist Features (Platformer)**:
  - **Coyote Time (`COYOTE_FRAMES = 5`)**: Allows jumping up to 5 frames after stepping off a platform ledge.
  - **Jump Buffering (`JUMP_BUFFER_FRAMES = 6`)**: Remembers a jump input pressed up to 6 frames before touching the ground and triggers the jump immediately upon landing.
* **Hitboxes**: Geeko's 16x16 sprite has an internal bounding box (`x+2`, width 12; standing `y+1`, height 15; crouched `y+6`, height 10).

### B. Street Race Engine (`race_geeko.c`, `obstacles.c`, `progress.c`)

* **Lanes & Positioning**: Geeko's horizontal position is fixed at $X = 36$. Pressing Up or Down changes his road lane (`race_geeko_ground`). Holding Right boosts acceleration.
* **Obstacles**: Managed in `obstacles.c` across three types:
  - **Bugs**: Hop off the ground in a parabolic arc (`BUG_HOP_PX`).
  - **Cones**: Stationary ground obstacles (must be jumped over or lane-shifted away from).
  - **Cyber Drones**: Bob in a sine wave at head height (must be ducked under or lane-shifted away from).
* **Collision & Scoring**: When an obstacle passes Geeko's X coordinate without collision, `progress_dodge()` increments the dodge streak and score multiplier (up to $5\times$). Crashing slows Geeko by 10 MPH, resets the multiplier to $1\times$, subtracts 5 seconds from the master clock, and triggers invulnerability with screen shake.

### C. Room Platformer Engine (`room.c`, `room_geeko.c`)

* **Tile Grid & Collision**: Rooms are defined in `assets/rooms.txt` as ASCII maps and compiled into C structures by `tools/build_rooms.py`. On room load, solid platform bounding boxes are unpacked into a fast 1-bit-per-tile RAM bitmask checked via `room_solid()`.
* **Hacking Terminals**: Standing in front of a terminal and holding **B** increments its progress counter. A multi-tile progress bar fills above the terminal. Once complete, the terminal turns green, awards points, adds time (`+10s`), and plays a sound effect. When all room terminals are hacked, the exit gate tiles change to `TILE_GATE_OPEN`. Touching the open gate completes the room.
* **Room Foes**: Run deterministic movement patterns:
  - `MOVE_PATROL`: Standard platform walker (drones, bugs, bots).
  - `MOVE_HOVER`: Sine-wave bobbing drone.
  - `MOVE_FALL`: Ceiling hazard that appears in the ceiling with a warning shadow on the floor, hangs for `CEILING_SHADOW_FRAMES`, then drops.
  - `MOVE_LASER` / `MOVE_SPARK`: Timed hazards that cycle between inactive, warning/telegraph, and dangerous states.

### D. The Boss: Blackbox Corp (`boss.c`)

The 2020 era concludes with a multi-phase boss fight against Blackbox Corp:
1. Blackbox Corp starts protected behind an impenetrable firewall shield with its central eye closed.
2. Hacking a terminal drops the firewall and opens the eye for a timed window (`BOSS_OPEN_FRAMES = 420`, ~7 seconds).
3. Geeko moves close and taps **B** (away from terminals) to lash his tongue toward the eye.
4. Licking the open eye deals 1 damage. After 3 hits within a window, the eye closes and terminals must be re-hacked.
5. As boss HP decreases (starting from 9), additional arena hazards activate (flame jets, floor flame walls, security drones).
6. At 0 HP, death flashes trigger, the music halts, and the final exit gate opens.

### E. Audio Engine (`sfx.c`)

Audio playback is powered by **FamiTone2**:
* Music tracks are exported from FamiTracker/FamiStudio and stored together in PRG bank 0 (12 of 16 KB).
* Sound effects use 4 dedicated APU channel slots (`SLOT_PULSE1`, `SLOT_PULSE2`, `SLOT_TRIANGLE`, `SLOT_NOISE`), preventing overlapping sounds from stepping on channel frequency registers.

---

## 5. Automated Testing with Embedded Lua in Mesen2

The project features a fully automated, headless test suite executed inside the **Mesen2** NES emulator using embedded Lua scripts (`tests/*.lua`, orchestrated by `tests/lib.lua`).

### How the Test Pipeline Executes

```
      [ make test ]
            |
            v
  [ Python Verification ]
  - tools/pngart.py --selftest
  - tools/title_art.py --selftest
  - tools/check_rooms.py (validates jump reachability)
            |
            v
  [ Mesen2 Headless Runner ]
  - Spawns: Mesen --testRunner <ROM> <script.lua>
  - Loads tests/lib.lua
  - Loads RAM symbols from hacktothefuture.mlb
            |
            v
  [ Frame-by-Frame Execution ]
  - Lua coroutine controls inputs & checks assertions
  - emu.eventType.inputPolled -> injects controller buttons
  - emu.eventType.endFrame    -> resumes test coroutine
            |
            v
  [ Assertion Results & Exit Codes ]
  - emu.stop(0): Success
  - emu.stop(1): Test failure
  - emu.stop(2): Uncaught script error
```

### The Mechanics of `tests/lib.lua`

#### 1. Dynamic Symbol Resolution via `.mlb`
Hardcoding RAM memory addresses in test scripts creates fragile tests that break whenever variables move.
* When `mos-nes-unrom-512-clang` links the ROM, it produces a Mesen Label file (`hacktothefuture.mlb`).
* `tests/lib.lua` parses this label file on startup:
  ```lua
  for line in mlb:lines() do
    local lo, name = line:match("^R:(%x+)[-%x]*:(%S+)$")
    if lo then T.sym[name] = tonumber(lo, 16) end
  end
  ```
* Tests can read or write any C global variable or struct field directly by name:
  ```lua
  T.u8("game_state")       -- reads unsigned 8-bit variable
  T.u16("clock_frames")    -- reads unsigned 16-bit variable
  T.poke(T.sym.hp, 0)      -- writes value directly to RAM symbol
  ```

#### 2. Synchronized Configuration with `src/tuning.h`
`lib.lua` parses `#define` numerical constants directly from `src/tuning.h`:
```lua
local th = io.open(ROOT .. "/src/tuning.h")
for line in th:lines() do
  local name, val = line:match("^#define%s+([%w_]+)%s+(%d+)")
  if name then tuning[name] = tonumber(val) end
end
```
When gameplay balance numbers change (e.g., jump velocity, invulnerability duration, or room hack time), the test suite adapts automatically without manual updates.

#### 3. Coroutines and Virtual Controller Injection
Tests are written as standard sequential Lua functions running inside a coroutine:
```lua
T.run(function()
  T.start_game()
  T.check(T.u8("game_state") == T.STATE.RACE, "game entered race state")
  T.wait(60) -- wait 60 emulated frames
  T.press({a = true}, 2) -- press button 'A' for 2 frames
end, 1000) -- watchdog timeout of 1000 frames
```

Behind the scenes, `lib.lua` registers Mesen event callbacks:
* **`emu.eventType.inputPolled`**:
  Fires whenever the game's 6502 code reads Controller 1 (`$4016`). `lib.lua` calls `emu.setInput(held, 0)` to inject the exact virtual button states specified by `T.press()` or `T.hold()`.
* **`emu.eventType.endFrame`**:
  Fires at the end of every video frame scanline. It increments the frame watchdog counter and resumes the test coroutine (`coroutine.resume(co)`), running test assertions for that frame.

#### 4. Direct Hardware State Inspection
The test harness directly inspects internal NES hardware state without needing screenshot OCR:
* **VRAM / Nametable Text (`T.nt_text(col, row, len)`)**: Reads tile indices directly from PPU Nametable memory (`emu.memType.nesPpuMemory` at `$2000`). Because text tile indices match ASCII codes, it reconstructs on-screen strings to verify HUD and dialog output.
* **OAM Sprite Inspection (`T.max_sprites_per_scanline()`)**: Iterates through the 64 sprite entries in OAM memory (`emu.memType.nesSpriteRam`) to calculate scanline sprite density and ensure the hardware limit of 8 sprites per line is never exceeded.
* **Scroll Verification (`T.vblank_scroll()`)**: Registers an address write callback on `$2005` (`PPU_SCROLL`) during scanlines $\ge 240$ to capture and verify camera shake offsets written during VBlank.
* **APU Sound Output (`T.sounding()`)**: Queries Mesen's internal APU state (envelope counters, length counters, volume registers) to verify that sound channels are actively playing audio.

#### 5. Watchdog Protection & Linux Preload Workaround
* **Watchdogs**: Every test specifies a maximum frame allowance (`max_frames`). If a state change hangs or an infinite loop occurs, the watchdog terminates execution with exit code `1`.
* **Linux `LD_PRELOAD`**: Running Mesen2 headlessly on certain Linux distributions can trigger a `std::bad_cast` exception inside `MesenCore.so`. The `Makefile` automatically preloads the host system's `libstdc++.so.6` (`MESEN_PRELOAD ?= /usr/lib64/libstdc++.so.6`) when invoking test runs.

---

## 6. Project Directory Map

```
.
├── assets/               # Artwork, music, sound, level descriptions
│   ├── audio/            # FamiTone2 sound effects & exported music
│   ├── geeko.png         # 16x16 Geeko sprite sheet
│   ├── rooms.txt         # ASCII platformer room layouts
│   ├── street.txt        # ASCII city street scrolling tiles
│   └── title_geeko.png   # Full-screen title illustration
├── memory/               # Project memory and design decisions
├── src/                  # C game engine code
│   ├── main.c            # Entry point and top-level game state machine
│   ├── geeko.c           # Shared player physics and idle animation
│   ├── race_geeko.c      # Street race hoverboard physics and lanes
│   ├── room_geeko.c      # Platformer running, jumping, and collision
│   ├── obstacles.c       # Street race obstacle spawning and behavior
│   ├── room.c            # Platformer room logic, terminals, and foes
│   ├── boss.c            # Blackbox Corp boss arena and tongue attack
│   ├── hud.c             # HUD status bar and the sprite 0 scroll split
│   ├── render.c          # OAM sprite compositing and screen shake
│   ├── progress.c        # Score, speed, clock, and multiplier tracking
│   ├── sfx.c             # FamiTone2 sound and music drivers
│   ├── map.c             # Time map level select display
│   ├── screens.c         # Title, briefings, result cards, and credits
│   └── tuning.h          # Game balance constants and developer cheats
├── tests/                # Headless Mesen2 Lua test suite
│   ├── lib.lua           # Test runner harness, symbols, and helpers
│   ├── smoke.lua         # Full race-to-warp integration test
│   ├── room.lua          # Platformer mechanics, hacking, and gate test
│   ├── rooms.lua         # Playability checks for all era rooms
│   ├── boss.lua          # Full automated boss battle playthrough
│   ├── sprites.lua       # Scanline sprite density verification
│   └── frametime.lua     # Frame execution time benchmarks
├── tools/                # Python asset generation and validation tools
│   ├── build_chr.py      # Generates graphics.chr pattern tables
│   ├── build_rooms.py    # Compiles rooms.txt into C headers
│   ├── check_rooms.py    # Mathematical jump reachability validator
│   ├── pngart.py         # Validates PNG palette constraints
│   └── title_art.py      # Compiles title image into CHR tiles for CHR-RAM bank 1
├── Containerfile         # Podman/Docker image with pinned llvm-mos SDK
└── Makefile              # Build targets and test orchestration
```

---

## 7. Key Compiler & Toolchain Flags

The project builds using `mos-nes-unrom-512-clang` (Clang targeting the 6502 architecture):

* `-Oz`: Optimizes aggressively for binary size. (On the 6502, smaller instruction footprints avoid memory exhaustion in the fixed 16 KB PRG bank while reducing CPU cycle fetch overhead).
* `-flto`: Enables whole-program Link-Time Optimization, allowing static stack frame overlaying and cross-module zero-page variable allocation.
* `-ffunction-sections -fdata-sections` / `-Wl,--gc-sections`: Emits functions and global tables into distinct ELF sections and strips unreferenced library code.
* `-Wl,--print-memory-usage`: Displays exact memory utilization across internal RAM, Zero Page, and PRG/CHR ROM banks at link time.