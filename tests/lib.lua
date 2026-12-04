-- Shared helpers for the Mesen2 test scripts (tests/*.lua, run by `make test`). Load with
--   local T = dofile((os.getenv("ROOT") or ".") .. "/tests/lib.lua")
-- RAM addresses are resolved by name from hacktothefuture.mlb (re-generated on every link), so the
-- tests survive RAM layout changes. Mesen's working directory is not the caller's, so the project
-- root comes in the ROOT environment variable (see `make test`). Balance numbers are read from
-- src/tuning.h with T.tuning("NAME"), so the tests follow the tuned values.
local T = {}
local ROOT = os.getenv("ROOT") or "."
T.ROOT = ROOT
local HEX = 16
local EXIT_OK, EXIT_FAILED, EXIT_ERROR = 0, 1, 2   -- the runner's exit codes
T.RAM = emu.memType.nesInternalRam
T.PPU = emu.memType.nesPpuMemory   -- pattern tables at $0000, nametable A at $2000
T.OAM = emu.memType.nesSpriteRam
-- game_state values (src/main.c STATE_*); the helper is defined below, so this is set after it.
local STATE_DEFINES = {TITLE = "STATE_TITLE", RACE = "STATE_RACE", GAMEOVER = "STATE_GAMEOVER", WARP = "STATE_WARP",
  ROOM = "STATE_ROOM", RESULT = "STATE_RESULT", MAP = "STATE_MAP", BRIEF_RACE = "STATE_BRIEF_RACE",
  BRIEF_ROOM = "STATE_BRIEF_ROOM", CREDITS = "STATE_CREDITS", STORY = "STATE_STORY"}

T.sym = {}
local mlb = io.open(ROOT .. "/hacktothefuture.mlb")
if not mlb then print("ERROR cannot open " .. ROOT .. "/hacktothefuture.mlb"); emu.stop(EXIT_ERROR); return T end
for line in mlb:lines() do
  local lo, name = line:match("^R:(%x+)[-%x]*:(%S+)$")
  if lo then T.sym[name] = tonumber(lo, HEX) end
end
mlb:close()
local sym, RAM = T.sym, T.RAM

-- Hardware and layout numbers the helpers below rely on.
local NT_BASE, NT_COLS, NT_ROWS = 0x2000, 32, 30     -- nametable A
local HUD_ROWS = 3                                    -- the HUD fills rows 0-2
local TEXT_TILE_FIRST, TEXT_TILE_LAST = 0x21, 0x5f    -- text tiles: tile index == ASCII (space is 0x20: blank)
local TILE_BYTES, TILE_PLANE_BYTES = 16, 8            -- one 8x8 tile in the pattern table: two bit planes of 8 bytes
local SPRITE_PATTERN_BASE = 0x1000                    -- sprites use pattern table 1
local PPU_SCROLL = 0x2005                             -- the scroll register the NMI writes in vblank
local VBLANK_FIRST_SCANLINE = 240
local SIGN_BIT, WORD = 0x8000, 0x10000                -- a signed 16 bit field
local BYTE_RADIX = 256                            -- a 16 bit value in RAM is low byte + BYTE_RADIX * high byte
local SECS_PER_MIN = 60
local FIELD_X, FIELD_Y, FIELD_VX, FIELD_VY, FIELD_GROUNDED, FIELD_FACING_LEFT = 0, 1, 2, 3, 4, 5   -- src/geeko.h struct Geeko, in order

-- The value of "#define NAME <number>" (decimal or 0x hex) in ROOT .. "/" .. path. A constant that moved or was
-- renamed must fail loudly: a hand copy would quietly keep testing the old number.
local function c_define(path, name)
  local f = assert(io.open(ROOT .. "/" .. path), "cannot open " .. path)
  for line in f:lines() do
    local val = line:match("^#define%s+" .. name .. "%s+(0[xX]%x+)") or line:match("^#define%s+" .. name .. "%s+(%d+)")
    if val then f:close(); return tonumber(val) end
  end
  f:close()
  error("no numeric #define " .. name .. " in " .. path)
end

T.STATE = {}
for key, define in pairs(STATE_DEFINES) do T.STATE[key] = c_define("src/main.c", define) end

-- Numbers shared by the test files (each file takes what it needs: local X = T.X). The ones that live in the C
-- sources are read with c_define() (src/tuning.h through T.tuning()); the room-layout ones are written out here.
T.TILE_PX = 8
T.FP_ONE = 256                                    -- 1 px in 8.8 fixed point
T.FRAMES_PER_S = 60
T.BYTE_MAX = 255
T.OAM_SPRITES = c_define("src/game.h", "OAM_SPRITES")
T.OAM_ENTRY_BYTES = c_define("src/game.h", "OAM_ENTRY_BYTES")   -- entry: y, tile, attributes, x
T.OAM_Y_HIDDEN = c_define("src/game.h", "OAM_Y_HIDDEN")         -- a sprite at this y or below is off screen
T.OAM_TILE, T.OAM_X = 1, 3                        -- offsets of the tile number and of x in an entry
T.MAX_SPRITES_PER_LINE = 8                        -- the PPU draws no more than this many on a scanline
T.GEEKO_TILE = 0x00                               -- the top-left tile of Geeko's sprite
T.HUD_COL, T.HUD_BAR_ROW = 1, 2                   -- the HUD's second row starts here
T.FLOOR_Y = 192                                   -- Geeko's top y when he stands on a room's floor (row 26)
T.OBS_STAND_PX = c_define("src/obstacles.c", "OBS_STAND_PX")   -- ground things stand this far above their lane
T.BUG_H = c_define("src/obstacles.c", "OBS_BOX_H")             -- the race bug's hitbox height
T.ROOM_DRONE_Y = 192                              -- the 1990 room's floor drone (foe 1; foe 0 patrols the middle shelf): its patrol row (24) in pixels ...
T.ABOVE_DRONE_PX = 10                             -- ... and how far above it Geeko is put to land on it
T.BOOT_FRAMES = 30                                -- the game is up after this many frames
T.REACT_FRAMES = 3                                -- the game has reacted to a screen change, a button or a teleport
T.STATE_FRAMES = 10                               -- a change of game_state
T.GROUND_Y = c_define("src/game.h", "GROUND_Y")   -- Geeko's start lane in the race (sprite top y, standing)
T.GEEKO_X = c_define("src/game.h", "GEEKO_X")     -- Geeko's fixed horizontal screen position
local TILE_PX, FP_ONE, OAM_SPRITES, OAM_ENTRY_BYTES, OAM_Y_HIDDEN, OAM_TILE = T.TILE_PX, T.FP_ONE, T.OAM_SPRITES, T.OAM_ENTRY_BYTES, T.OAM_Y_HIDDEN, T.OAM_TILE
local REACT_FRAMES, STATE_FRAMES, FLOOR_Y, OBS_STAND_PX = T.REACT_FRAMES, T.STATE_FRAMES, T.FLOOR_Y, T.OBS_STAND_PX

-- Frames to wait.
local TAP_FRAMES = 2              -- a button held long enough to register
local TAP_LONG_FRAMES = 3         -- a longer tap (Start, on the title and the map)
local ROOM_LOAD_FRAMES = 30       -- loading a room takes up to ~10 frames
local BRIEF_WAIT_FRAMES = 120     -- a warp or a map timeout until a briefing
-- The compiler may split a one-element-used array into name.0 (see T.geeko): accept both.
local GEEKO_OFFSET = {[0] = 0, 2, 4, 6, 8, 9}     -- byte offsets in struct Geeko, for a build that keeps it whole (-Oz)
local function field_addr(name)                        -- "race_geeko.1": the label, or the whole struct's label plus the offset
  local base, i = name:match("^(.-)%.(%d+)$")
  return sym[name] or (base and sym[base] and GEEKO_OFFSET[tonumber(i)] and sym[base] + GEEKO_OFFSET[tonumber(i)])
end
local function addr(name) return assert(sym[name] or sym[name .. ".0"] or field_addr(name), "no symbol " .. name) end
function T.u8(name)    return emu.read(addr(name), RAM) end
function T.u16(name)   return T.u8(name) + BYTE_RADIX * emu.read(addr(name) + 1, RAM) end
T.FLOOR_DRONE = 2                  -- room 1's foes: 0 over the middle shelf, 1 over the left one, 2 on the floor
function T.foe_x(i)    local a = addr("foe_x") + 2 * i; return emu.read(a, RAM) + BYTE_RADIX * emu.read(a + 1, RAM) end
function T.poke(a, v)  emu.write(a, v, RAM) end
function T.poke16(name, v) emu.write(addr(name), v % BYTE_RADIX, RAM); emu.write(addr(name) + 1, v // BYTE_RADIX, RAM) end

-- The clock as the HUD shows it at the start of a game ("TIME 08:00"), from GAME_TIME_S.
function T.full_clock() local s = T.tuning("GAME_TIME_S"); return string.format("TIME %02d:%02d", s // SECS_PER_MIN, s % SECS_PER_MIN) end

local tuning = {}
function T.tuning(name)
  if not tuning[name] then
    local ok, val = pcall(c_define, "src/tuning.h", name)
    assert(ok, "no numeric #define " .. name .. " in src/tuning.h")
    tuning[name] = val
  end
  return tuning[name]
end

-- A struct Geeko (src/geeko.h) in RAM. The label file lists a struct field by field (name.0 = x,
-- .1 = y, .2 = vx, .3 = vy, .4 = grounded, .5 = facing_left) or, in a smaller build (-Oz), lists it whole;
-- the compiler may drop fields a level never uses (the race has no vx and no facing), so a missing
-- field reads as nil.
-- T.geeko("race_geeko") is the race, T.geeko("room_geeko") a room. x and y are 8.8 fixed point.
function T.geeko(name)
  local function addr(i) return field_addr(name .. "." .. i) end
  local function rd16(i) local a = addr(i); return a and emu.read(a, RAM) + BYTE_RADIX * emu.read(a + 1, RAM) end
  local function rd8(i) local a = addr(i); return a and emu.read(a, RAM) end
  local function signed(v) return v and (v >= SIGN_BIT and v - WORD or v) end
  local function wr16(i, v) local a = addr(i); emu.write(a, v % BYTE_RADIX, RAM); emu.write(a + 1, v // BYTE_RADIX, RAM) end
  return {
    x = function() return rd16(FIELD_X) end, y = function() return rd16(FIELD_Y) end,
    vx = function() return signed(rd16(FIELD_VX)) end, vy = function() return signed(rd16(FIELD_VY)) end,
    grounded = function() return rd8(FIELD_GROUNDED) end, facing_left = function() return rd8(FIELD_FACING_LEFT) end,
    teleport = function(px, py) wr16(FIELD_X, math.floor(px * FP_ONE)); wr16(FIELD_Y, math.floor(py * FP_ONE)); wr16(FIELD_VX, 0); wr16(FIELD_VY, 0) end,
  }
end

T.failures = 0

-- A test that depends on a build option in src/tuning.h says so, instead of failing in a confusing way.
function T.needs(name, value)
  local ok = T.tuning(name) == value
  T.check(ok, string.format("the tests need %s %d in src/tuning.h (it is %d)", name, value, T.tuning(name)))
  return ok
end
T.checks = 0
local section_name, failed_sections = nil, {}   -- failed_sections: names in order, each once
-- T.section("name") heads the checks that follow; the summary names the sections that failed.
function T.section(name)
  section_name = name
  print("-- " .. name)
end
function T.check(cond, msg)
  print((cond and "PASS  " or "FAIL  ") .. msg)
  T.checks = T.checks + 1
  if not cond then
    T.failures = T.failures + 1
    local last = failed_sections[#failed_sections]
    if section_name and last ~= section_name then failed_sections[#failed_sections + 1] = section_name end
  end
end
-- local a, b = T.import("a b"): T.a, T.b (spares a line of "T.x, T.y, ..." in each test file).
function T.import(names)
  local out = {}
  for name in names:gmatch("%S+") do
    if T[name] == nil then error("T." .. name .. " does not exist", 2) end
    out[#out + 1] = T[name]
  end
  return table.unpack(out)
end

-- The scroll the NMI writes in each vblank ($2005: x, then y; the last two writes of the frame): what the
-- screen shake changes. T.vblank_scroll() returns x, y.
local scroll_prev, scroll_last = 0, 0
emu.addMemoryCallback(function(_, value)
  if emu.getState()["ppu.scanline"] >= VBLANK_FIRST_SCANLINE then scroll_prev, scroll_last = scroll_last, value end
end, emu.callbackType.write, PPU_SCROLL, PPU_SCROLL)
function T.vblank_scroll() return scroll_prev, scroll_last end

-- Which APU channels are really sounding right now, read from the emulated APU state (a channel
-- sounds when its length counter runs and its volume is above 0). Independent of how the sound is
-- produced, so it also catches a note that never stops.
function T.sounding()
  local st, out = emu.getState(), {}
  for _, ch in ipairs({"square1", "square2", "noise"}) do
    local p = "apu." .. ch .. ".envelope."
    local vol = st[p .. "constantVolume"] and st[p .. "volume"] or st[p .. "counter"]
    if st[p .. "lengthCounter.counter"] > 0 and vol > 0 then out[#out + 1] = ch end
  end
  if st["apu.triangle.lengthCounter.counter"] > 0 and st["apu.triangle.linearCounter"] > 0 then out[#out + 1] = "triangle" end
  return table.concat(out, ",")
end

-- Text on nametable A at (col, row), len characters.
function T.nt_text(col, row, len)
  local c = {}
  for i = 0, len - 1 do c[#c + 1] = string.char(emu.read(NT_BASE + row * NT_COLS + col + i, T.PPU)) end
  return table.concat(c)
end
-- Whether text appears on a row of nametable A (rows 3-29, below the HUD).
function T.on_screen(text)
  for row = HUD_ROWS, NT_ROWS - 1 do
    if T.nt_text(0, row, NT_COLS):find(text, 1, true) then return true end
  end
  return false
end
function T.nt_tile(col, row) return emu.read(NT_BASE + row * NT_COLS + col, T.PPU) end

-- Characters on screen that have no glyph: text tiles (0x21..0x5F, tile index == ASCII) whose
-- pattern in the BG pattern table is blank. Returns them as a string.
function T.blank_glyphs()
  local bad = {}
  for i = 0, NT_COLS * NT_ROWS - 1 do
    local t = emu.read(NT_BASE + i, T.PPU)
    if t >= TEXT_TILE_FIRST and t <= TEXT_TILE_LAST then
      local blank = true
      for b = 0, TILE_BYTES - 1 do
        if emu.read(t * TILE_BYTES + b, T.PPU) ~= 0 then blank = false; break end
      end
      if blank then bad[#bad + 1] = string.char(t) end
    end
  end
  return table.concat(bad)
end

-- Most sprites OAM puts on one scanline (sprite 0 included). The PPU draws only 8 per scanline
-- and drops the rest in OAM order, so more than 8 means something vanishes.
function T.max_sprites_per_scanline()
  local count, max = {}, 0
  for i = 0, OAM_SPRITES - 1 do
    local y = emu.read(i * OAM_ENTRY_BYTES, T.OAM)
    if y < OAM_Y_HIDDEN then
      for line = y + 1, y + TILE_PX do
        count[line] = (count[line] or 0) + 1
        if count[line] > max then max = count[line] end
      end
    end
  end
  return max
end

-- A palette RAM entry ($3F00-$3F1F); entry 0 is the background colour.
function T.palette(i) return emu.read(i, emu.memType.nesPaletteRam) end
-- Does background tile 0x80 in the PPU hold the 16 bytes at `offset` of a CHR file? It tells which CHR
-- banks are switched in: the title's picture (assets/title.chr, offset 0) or the game's tiles (graphics.chr, 0x800).
local TILE_BYTES, BG_HI_TILE_ADDR = 16, 0x0800
function T.bg_hi_tile_from(file, offset)
  local f = assert(io.open(ROOT .. "/" .. file, "rb"))
  f:seek("set", offset)
  local want = f:read(TILE_BYTES)
  f:close()
  for i = 1, TILE_BYTES do
    if emu.read(BG_HI_TILE_ADDR + i - 1, T.PPU) ~= want:byte(i) then return false end
  end
  return true
end
T.SCREEN_BACKDROP = c_define("src/palettes.h", "HW_TEAL")   -- map, briefings, credits, result card, title

function T.shot(name)
  local f = io.open(ROOT .. "/tests/out/" .. name .. ".png", "wb")
  if f then f:write(emu.takeScreenshot()); f:close() end
end

-- Harness: the test body is a coroutine that yields once per frame.
local held = {}
function T.hold(buttons) held = buttons end
function T.wait(n) for _ = 1, n do coroutine.yield() end end
function T.press(buttons, n) held = buttons; T.wait(n); held = {} end
function T.wait_until(fn, max)
  for _ = 1, max do
    if fn() then return true end
    coroutine.yield()
  end
  return fn()
end

-- A briefing ignores A and Start for BRIEF_SKIP_FRAMES after it appears.
local function wait_brief_skip() T.wait(T.tuning("BRIEF_SKIP_FRAMES") + REACT_FRAMES) end

-- Story screens (src/story.c) come after the title and between the levels, before the time map. A story
-- screen ignores A and Start for STORY_SKIP_FRAMES; advance_story does that and presses Start. skip_story
-- advances every story screen on the way to the map (the intro and the first era's share one stop).
function T.advance_story()
  if T.u8("game_state") ~= T.STATE.STORY then return false end
  T.wait(T.tuning("STORY_SKIP_FRAMES") + REACT_FRAMES)
  T.press({start = true}, TAP_FRAMES)
  T.wait(REACT_FRAMES)
  return true
end
function T.skip_story(max)
  for _ = 1, max or 3 do
    if T.u8("game_state") ~= T.STATE.STORY then return true end
    T.advance_story()
  end
  return T.u8("game_state") ~= T.STATE.STORY
end

-- Race helpers. start_race: on the street briefing, press A and wait for the race. start_game: press Start
-- (or another button), advance the story, skip the time map, then start_race.
function T.start_race()
  if not T.wait_until(function() return T.u8("game_state") == T.STATE.BRIEF_RACE end, STATE_FRAMES) then return false end
  wait_brief_skip()
  T.press({a = true}, TAP_FRAMES)
  return T.wait_until(function() return T.u8("game_state") == T.STATE.RACE end, STATE_FRAMES)
end

function T.start_game(button)
  T.press({[button or "start"] = true}, TAP_LONG_FRAMES)
  if not T.wait_until(function()
           local s = T.u8("game_state")
           return s == T.STATE.MAP or s == T.STATE.STORY
         end, STATE_FRAMES) then return false end
  if not T.skip_story() then return false end
  if not T.wait_until(function() return T.u8("game_state") == T.STATE.MAP end, STATE_FRAMES) then return false end
  T.wait(T.tuning("MAP_SKIP_FRAMES") + TAP_FRAMES)
  T.press({a = true}, TAP_FRAMES)
  return T.start_race()
end

-- Obstacles (struct Obstacle in obstacles.c: x, y, width, height, type, active, hit, scored, lane, phase;
-- 10 bytes). y is the sprite's top; the lane is what the game places it by (ground things OBS_STAND_PX above it, the
-- drone DRONE_LIFT_PX), and phase 0 is the bug on the ground and the drone at its lowest.
T.OBS_SIZE = 10                   -- sizeof(struct Obstacle) with its padding, not a #define
T.OBS_BUG = c_define("src/obstacles.c", "OBS_BUG")
T.OBS_CONE = c_define("src/obstacles.c", "OBS_CONE")
T.OBS_DRONE = c_define("src/obstacles.c", "OBS_DRONE")
local OBS_WIDTH = c_define("src/obstacles.c", "OBS_BOX_W")
local NO_SPAWN_FRAMES = 255       -- the spawn timer's longest value
function T.set_obstacle(slot, x, y, h, typ)
  T.poke(sym.spawn_timer, NO_SPAWN_FRAMES)  -- no random spawns while the test is in control
  local lane = y + (typ == T.OBS_DRONE and T.tuning("DRONE_LIFT_PX") or OBS_STAND_PX)
  for i, v in ipairs({x, y, OBS_WIDTH, h, typ, 1, 0, 0, lane, 0}) do T.poke(sym.obstacles + slot * T.OBS_SIZE + i - 1, v) end
end
-- The first OAM slot that holds this tile, or nil.
function T.oam_index(tile)
  for i = 0, OAM_SPRITES - 1 do
    if emu.read(i * OAM_ENTRY_BYTES, T.OAM) < OAM_Y_HIDDEN and emu.read(i * OAM_ENTRY_BYTES + OAM_TILE, T.OAM) == tile then return i end
  end
end
-- The lowest screen line that has a sprite pixel on it (an 8x8 tile at OAM y shows its rows on y+1 .. y+8; blank
-- rows do not count). Nestopia and TVs hide lines 0-7 and 232-239 (overscan): VISIBLE_BOTTOM is the last that counts.
T.VISIBLE_BOTTOM = 231
function T.lowest_sprite_line()
  local low = 0
  for i = 0, OAM_SPRITES - 1 do
    local y, tile = emu.read(i * OAM_ENTRY_BYTES, T.OAM), emu.read(i * OAM_ENTRY_BYTES + OAM_TILE, T.OAM)
    if y < OAM_Y_HIDDEN then
      for r = TILE_PX - 1, 0, -1 do
        local a = SPRITE_PATTERN_BASE + tile * TILE_BYTES + r
        if emu.read(a, T.PPU) | emu.read(a + TILE_PLANE_BYTES, T.PPU) ~= 0 then low = math.max(low, y + 1 + r); break end
      end
    end
  end
  return low
end
-- The race's lane (see race_geeko.c): the sprite's top y while standing. Sets it directly (movement is tested
-- with the pad); Geeko lands in it.
function T.set_lane(l)
  T.poke(sym.race_geeko_ground, l)
  T.poke16("race_geeko.1", l * FP_ONE)
end
-- Plant obstacle 0 right on top of the race's Geeko.
local PLANT_X = T.GEEKO_X + 10  -- overlaps Geeko's box
function T.plant(typ, y, h)
  T.set_obstacle(0, PLANT_X, y, h, typ)
  T.wait(TAP_FRAMES)
end

-- On the room briefing (it follows the warp, or the cheat's SELECT on the map; a room already running
-- counts): press A and wait for the room.
function T.start_room()
  local function state() return T.u8("game_state") end
  if not T.wait_until(function() return state() == T.STATE.BRIEF_ROOM or state() == T.STATE.ROOM end, BRIEF_WAIT_FRAMES) then return false end
  if state() == T.STATE.BRIEF_ROOM then
    wait_brief_skip()
    T.press({a = true}, TAP_FRAMES)
  end
  return T.wait_until(function() return state() == T.STATE.ROOM end, ROOM_LOAD_FRAMES)
end

-- Room helpers. The level-select cheat (DEV_LEVEL_SELECT in src/tuning.h) is how the tests reach a
-- room: Start opens the time map (the title logic runs in any state once game_state is poked back to
-- the title), RIGHT picks the era, SELECT shows its room briefing, A starts the room.
function T.open_map()
  T.poke(sym.game_state, T.STATE.TITLE)
  T.wait(TAP_FRAMES)                    -- a Start still held from the caller must be seen released first
  T.press({start = true}, TAP_LONG_FRAMES)
  if not T.wait_until(function()
           local s = T.u8("game_state")
           return s == T.STATE.MAP or s == T.STATE.STORY
         end, STATE_FRAMES) then return false end
  if not T.skip_story() then return false end
  return T.wait_until(function() return T.u8("game_state") == T.STATE.MAP end, STATE_FRAMES)
end

function T.enter_room(epoch)
  assert(T.tuning("DEV_LEVEL_SELECT") == 1, "this test needs DEV_LEVEL_SELECT 1 in src/tuning.h")
  if not T.open_map() then return false end
  for _ = 1, epoch or 0 do T.press({right = true}, TAP_FRAMES); T.wait(TAP_FRAMES) end
  T.press({select = true}, TAP_FRAMES)
  return T.start_room()
end

function T.hold_b_until(fn, max)
  held = {b = true}
  local ok = T.wait_until(fn, max)
  held = {}
  return ok
end

-- Hack both terminals of room 1 by teleporting Geeko next to them (the HUD digit counts them), then
-- put Geeko in the open gate. Returns once the result card is up.
local ROOM1_TERMINALS = { { 200, 160 }, { 128, 128 } }       -- x, y of Geeko beside each terminal of room 1
local ROOM1_GATE_X = 4
local HACKED_COUNT_COL, HACKED_COUNT_ROW = 6, 2              -- the HUD digit that counts the hacked terminals
local HACK_MARGIN_FRAMES = 10                                -- on top of the hack time
function T.finish_room()
  local hero = T.geeko("room_geeko")
  local max = T.tuning("HACK_FRAMES_2020") + HACK_MARGIN_FRAMES        -- the longest era
  local function hacked() return T.nt_text(HACKED_COUNT_COL, HACKED_COUNT_ROW, 1) end
  for n, spot in ipairs(ROOM1_TERMINALS) do
    hero.teleport(spot[1], spot[2]); T.wait(REACT_FRAMES)
    T.hold_b_until(function() return hacked() == tostring(n) end, max)
  end
  hero.teleport(ROOM1_GATE_X, FLOOR_Y)
  local ok = T.wait_until(function() return T.u8("game_state") == T.STATE.RESULT end, STATE_FRAMES)
  T.wait(REACT_FRAMES)
  return ok
end

-- The boss room (era 4): the boss has no hit points left at once, its death flashes run, and Geeko goes into the open
-- gate. Returns once the result card is up.
local BOSS_GATE_X = 240                                    -- the gate at the right edge, columns 30-31
function T.finish_boss()
  T.poke(T.sym.hp, 0)
  T.wait(T.tuning("BOSS_OVERLOAD_FRAMES") + HACK_MARGIN_FRAMES)
  T.geeko("room_geeko").teleport(BOSS_GATE_X, FLOOR_Y)
  local ok = T.wait_until(function() return T.u8("game_state") == T.STATE.RESULT end, STATE_FRAMES)
  T.wait(REACT_FRAMES)
  return ok
end

-- Run body() as the test. max_frames is the watchdog (a hung run would never stop).
function T.run(body, max_frames)
  local co = coroutine.create(body)
  local done = false   -- emu.stop() is asynchronous: callbacks still fire for a few frames
  T.frame = 0          -- frames run so far (read it to time something)
  local function finish()
    done = true
    print(string.format("%d checks, %d failed", T.checks, T.failures))
    if #failed_sections > 0 then print("failed in: " .. table.concat(failed_sections, "; ")) end
    print(T.failures == 0 and "ALL PASSED" or (T.failures .. " FAILED"))
    emu.stop(T.failures == 0 and EXIT_OK or EXIT_FAILED)
  end
  emu.addEventCallback(function() emu.setInput(held, 0) end, emu.eventType.inputPolled)
  emu.addEventCallback(function()
    if done then return end
    T.frame = T.frame + 1
    if T.frame > max_frames then T.check(false, "watchdog: test did not finish in " .. max_frames .. " frames"); return finish() end
    local ok, err = coroutine.resume(co)
    if not ok then print("ERROR " .. tostring(err)); return emu.stop(EXIT_ERROR) end
    if coroutine.status(co) == "dead" then finish() end
  end, emu.eventType.endFrame)
end

return T
