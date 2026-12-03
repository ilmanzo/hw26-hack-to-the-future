-- Headless test of the rooms of the other eras (2000, 2010, 2020) for Mesen2 (--testRunner). Run with `make test`.
-- The level-select cheat (DEV_LEVEL_SELECT in src/tuning.h) starts room 2; finishing a room leads to the map
-- and the next room. Each room is checked for what the file assets/rooms.txt says (read back from the
-- generated assets/rooms.h): the HUD, the era's palette, where Geeko starts, every foe moving as designed
-- and hurting, and every terminal hackable and the gate opening. Room 1 is tests/room.lua.
local T = dofile((os.getenv("ROOT") or ".") .. "/tests/lib.lua")
local TILE_PX, HUD_COL, HUD_BAR_ROW, OAM_SPRITES, OAM_ENTRY_BYTES, OAM_Y_HIDDEN, OAM_TILE, OAM_X, BYTE_MAX, MAX_SPRITES_PER_LINE, FLOOR_Y, FP_ONE, BOOT_FRAMES, REACT_FRAMES, STATE_FRAMES = T.import("TILE_PX HUD_COL HUD_BAR_ROW OAM_SPRITES OAM_ENTRY_BYTES OAM_Y_HIDDEN OAM_TILE OAM_X BYTE_MAX MAX_SPRITES_PER_LINE FLOOR_Y FP_ONE BOOT_FRAMES REACT_FRAMES STATE_FRAMES")
local sym, u8, u16, poke, check = T.import("sym u8 u16 poke check")
local wait, press, wait_until, tuning, STATE = T.import("wait press wait_until tuning STATE")

local ROOT = os.getenv("ROOT") or "."
local rooms_h = assert(io.open(ROOT .. "/assets/rooms.h")):read("a")

-- Background tiles (src/room.c): the floor's lit edge and body, the laser's emitter and beam (blank while it is off), the
-- sparking machine's top-left and lower-right tile and the sparks.
local FLOOR_TOP, FLOOR_BODY = 0xc0, 0xc1
local EMITTER, BEAM_ON, BEAM_OFF = 0xf8, 0xf9, 0
local MACHINE_TL, MACHINE_BR, SPARKS = 0xfb, 0xfe, 0xfa
local TERM_BR_OFFSET = 3          -- a terminal's bottom-right tile is this far on from its top-left one

-- Tile coordinates and sizes.
local SPRITE_PX = 16              -- Geeko and the foes are 16x16
local FLOOR_COL, FLOOR_ROW = 0, 26
local TERM_TOP_DY, TERM_BOTTOM_DY = 2, 1      -- a terminal's top and bottom tile row, this many rows above its stand row
local SPARK_MACHINE_DROP = 1                  -- the machine's lower tile row is below its first
local SPARK_COLUMN_DY = 2                     -- the sparks start this many rows below the machine

-- The HUD and the result card, in tiles.
local HUD_CLOCK_ROW = 1
local HUD_CLOCK_LEN, HUD_BAR_LEN = 25, 8
local HACK_DIGIT_COL = 6          -- the digit in "HACK 0/2"
local CARD_COL, CARD_TERMS_ROW, CARD_TERMS_LEN = 8, 9, 13     -- "TERMINALS 2/2"

-- Palette RAM entries: the brick, and a terminal's frame, waiting screen and hacked screen.
local PAL_BRICK, PAL_FRAME, PAL_WAITING, PAL_HACKED = 2, 5, 6, 7
local HACKED_COLOUR = 0x2a        -- the green

-- OAM: 64 sprites of 4 bytes (y, tile, attributes, x); y at 240 or more is off screen.

-- Eras (1 = 2000 ... 3 = 2020); the first room is room 1 (tests/room.lua).
local FIRST_ERA, LAST_ERA = 1, 3
local FIRST_ROOM_EPOCH = 1

-- Where Geeko stands (px) to meet a foe, and what the foes' paths are checked against.
local BOT_SHELF_Y = 160           -- on the shelf of the bots
local SPARK_STAND_Y = 96          -- under the sparking machine
local BUG_HIT_X = 130             -- the bug walks over this spot
local FOE_HIT_DX = 4              -- stand this far in from a patrol's left end
local BOT_HIT_DX = 8
local AIM_X, AIM_Y = 104, 128     -- on the middle shelf, under a spawner: the tile reaches this shelf
local CEILING_HANG_FRAMES = 20    -- a hanging tile is harmless (its shadow is the warning)
local SPARK_SAFE_COLS = 3         -- the left of the third terminal's zone, this many tiles from the sparks
local POS_TOL_PX = 2              -- the default tolerance of near()
local PATH_TOL_PX = 4             -- of the walked length (the bots: BOT_PATH_TOL_PX)
local BOT_PATH_TOL_PX = 5

-- The laser blinks 60 frames on and 60 off, the sparks 40 frames of 120.
local BEAM_ON_MIN, BEAM_ON_MAX, BEAM_OFF_MIN = 110, 160, 80     -- of LASER_SAMPLE_FRAMES: about half
local QUIET_FRAMES = 4            -- the beam has been blank this many frames in a row: off, not blinking

-- Frames to wait.
local TAP_FRAMES = 2              -- a button held long enough to register
local MAP_READY_FRAMES = 25       -- the map takes SELECT (it ignores buttons for MAP_SKIP_FRAMES first)
local GHOST_FRAMES = 204          -- invuln, so that no hit counts; a multiple of 4 (no shake) that, after the frame's decrement, leaves Geeko drawn, not blinked out
local SPRITE_SCAN_FRAMES = 300    -- watching the sprites per scanline
local HACK_TIMEOUT_MARGIN = 10    -- on top of the era's hack frames, before a hack wait gives up
local GATE_FRAMES = 20            -- touching the open gate ends the room
local BUG_WATCH_FRAMES = 200
local POPUP_WATCH_FRAMES = 140    -- a popup cycle is 128 frames
local HOOK_WATCH_FRAMES = 140
local HOOK_HIT_FRAMES = 140
local CEILING_FALL_FRAMES = 200   -- until a ceiling tile is falling
local CEILING_HIT_FRAMES = 70     -- a tile falls 3 px a frame: 160 px takes about 54
local BUG_HIT_FRAMES = 140
local PADLOCK_WATCH_FRAMES = 200
local PADLOCK_HIT_FRAMES = 150
local LASER_SAMPLE_FRAMES = 240   -- two laser cycles
local BEAM_WAIT_FRAMES = 130      -- until the beam is on
local BEAM_OFF_WAIT_FRAMES = 200  -- until it is off
local BEAM_HIT_FRAMES = 25        -- it may only be blinking: 20 frames until it is on
local BEAM_SAFE_FRAMES = 25
local SPARKS_WAIT_FRAMES = 130    -- until the sparks are on
local SPARKS_HIT_FRAMES = 25
local SPARKS_SAFE_FRAMES = 125    -- a whole spark cycle (120 frames)
local BOT_WATCH_FRAMES = 260
local BOT_HIT_FRAMES = 200
local MAX_RUN_FRAMES = 12000

-- Room n (0-based) from the generated header: terminals {row, col}, the gate, the start and the foes.
local function room_info(n)
  local info = {terms = {}, foes = {}}
  for r, c in rooms_h:match("room" .. n .. "_terms%[%] = { ([^}]*) }"):gmatch("(%d+), (%d+)") do
    info.terms[#info.terms + 1] = {tonumber(r), tonumber(c)}
  end
  for name, r, c0, c1 in rooms_h:match("room" .. n .. "_foes%[%] = { (.-) };"):gmatch("{FOE_(%u+), (%d+), (%d+), (%d+)}") do
    info.foes[#info.foes + 1] = {name = name, row = tonumber(r), c0 = tonumber(c0), c1 = tonumber(c1)}
  end
  local g = {rooms_h:match("{ room" .. n .. "_rects, %d+, room" .. n .. "_terms, %d+, (%d+), (%d+), (%d+), (%d+), (%d+), ")}
  info.gate = {row = tonumber(g[1]), col = tonumber(g[2]), w = tonumber(g[3])}
  info.start = {row = tonumber(g[4]), col = tonumber(g[5])}
  return info
end

local hero = T.geeko("room_geeko")
local function hx() return hero.x() / FP_ONE end
local function hy() return hero.y() / FP_ONE end
local function ghost() poke(sym.invuln, GHOST_FRAMES) end          -- no hit counts while it is set

-- y, tile and x of OAM sprite i (y is OAM_Y_HIDDEN or more if it is off screen).
local function sprite(i)
  local a = i * OAM_ENTRY_BYTES
  return emu.read(a, T.OAM), emu.read(a + OAM_TILE, T.OAM), emu.read(a + OAM_X, T.OAM)
end

-- Min and max OAM x and y of every sprite with this first tile over n frames, and the path length of the
-- first one in x (what a patrol walks).
local function watch(tile, n)
  local r = {xlo = BYTE_MAX, xhi = 0, ylo = BYTE_MAX, yhi = 0, seen = 0, path = 0}
  local last
  for _ = 1, n do
    ghost()
    local first = true
    for i = 0, OAM_SPRITES - 1 do
      local y, t, x = sprite(i)
      if y < OAM_Y_HIDDEN and t == tile then
        r.xlo, r.xhi, r.ylo, r.yhi, r.seen = math.min(r.xlo, x), math.max(r.xhi, x), math.min(r.ylo, y), math.max(r.yhi, y), r.seen + 1
        if first then
          if last then r.path = r.path + math.abs(x - last) end
          last, first = x, false
        end
      end
    end
    wait(1)
  end
  return r
end
local function near(v, want, tol) return math.abs(v - want) <= (tol or POS_TOL_PX) end

-- Put Geeko somewhere (px) with no hit pending, and say whether a hit lands within n frames.
local function hit_within(x, y, n)
  poke(sym.invuln, 0)
  hero.teleport(x, y)
  for _ = 1, n do
    wait(1)
    if u8("invuln") > 0 then return true end
  end
  return false
end
-- ... and whether nothing hits him for n frames.
local function safe_for(x, y, n)
  return not hit_within(x, y, n)
end

local TILE = {BUG = 0x10, POPUP = 0x28, CEILING = 0x2C, PADLOCK = 0x30, HOOK = 0x34, BOT = 0x38, SHADOW = 0x22}
local function foes_of(info, name) local l = {} for _, f in ipairs(info.foes) do if f.name == name then l[#l + 1] = f end end return l end

local PALETTE2 = {[1] = 0x10, [2] = 0x2c, [3] = 0x1a}        -- room_bg_palette[era][2] in src/palettes.h
local LOOK = {[1] = 0xd8, [2] = 0xe3, [3] = 0xeb}          -- term_tile[era] in src/room.c: the first tile of the era's terminal
local SCREEN = {[1] = {0x10, 0x12}, [2] = {0x30, 0x21}, [3] = {0x00, 0x24}}   -- palette 1 in src/palettes.h: frame, waiting screen
local YEAR = {[1] = "2000", [2] = "2010", [3] = "2020"}
local HACK = {[1] = "HACK_FRAMES_2000", [2] = "HACK_FRAMES_2010", [3] = "HACK_FRAMES_2020"}

local function nt(c, r) return T.nt_tile(c, r) end

-- The foes of each era's room (era 1 = 2000 ... 3 = 2020).
local foe_tests = {
  [1] = function(info)
    local bug = foes_of(info, "BUG")[1]
    local r = watch(TILE.BUG, BUG_WATCH_FRAMES)
    check(near(r.xlo, bug.c0 * TILE_PX) and near(r.xhi, (bug.c1 + 1) * TILE_PX - SPRITE_PX), "the bug patrols its path (x " .. r.xlo .. ".." .. r.xhi .. ")")
    check(near(r.path, BUG_WATCH_FRAMES * tuning("ROOM_FAST_SPEED") / FP_ONE, PATH_TOL_PX), "the bug walks fast: " .. r.path .. " px in " .. BUG_WATCH_FRAMES .. " frames")
    check(near(r.ylo, bug.row * TILE_PX - tuning("BUG_HOP_PX")) and near(r.yhi, bug.row * TILE_PX),
          "the bug hops " .. tuning("BUG_HOP_PX") .. " px off the ground (y " .. r.ylo .. ".." .. r.yhi .. ")")
    local pop = foes_of(info, "POPUP")[1]
    r = watch(TILE.POPUP, POPUP_WATCH_FRAMES)
    check(near(r.ylo, pop.row * TILE_PX - tuning("ROOM_POPUP_PX")) and near(r.yhi, pop.row * TILE_PX + tuning("ROOM_POPUP_PX")) and r.xlo == r.xhi,
          "the popup bobs up and down on its column (y " .. r.ylo .. ".." .. r.yhi .. ")")
    -- The ceiling tiles: a shadow appears over Geeko's column, hangs harmless for a while, then the tile falls there.
    -- One foe at a time, so a hit is the one under test.
    local tiles, bug_idx = {}, nil
    for idx, f in ipairs(info.foes) do
      if f.name == "CEILING" then tiles[#tiles + 1] = idx - 1 end
      if f.name == "BUG" then bug_idx = idx - 1 end
    end
    poke(sym.foe_mask, 1 << tiles[1])
    hero.teleport(AIM_X, AIM_Y)
    poke(sym.invuln, 0)
    poke(sym.foe_cnt + tiles[1], tuning("ROOM_FOE_CYCLE") - 1)        -- its shadow appears next frame
    wait(2)
    local want_x = math.floor(hx() / TILE_PX) * TILE_PX
    local shadow, hang_y = false, nil
    for i = 0, OAM_SPRITES - 1 do
      local y, tile, x = sprite(i)
      if y < OAM_Y_HIDDEN then
        if tile == TILE.SHADOW and x == want_x then shadow = true end
        if tile == TILE.CEILING and x == want_x then hang_y = hang_y or y end
      end
    end
    check(shadow and hang_y, "the ceiling tile aims its shadow at Geeko's column (x " .. want_x .. ")")
    local safe = true
    for _ = 1, CEILING_HANG_FRAMES do wait(1); safe = safe and u8("invuln") == 0 end
    check(safe, "a hanging ceiling tile is harmless: the shadow is the warning")
    check(wait_until(function()
      for i = 0, OAM_SPRITES - 1 do
        local y, tile, x = sprite(i)
        if tile == TILE.CEILING and x == want_x and y < OAM_Y_HIDDEN and y > hang_y then return true end
      end
    end, CEILING_FALL_FRAMES), "it falls at the aimed column (x " .. want_x .. ")")
    check(hit_within(AIM_X, AIM_Y, CEILING_HIT_FRAMES), "the falling ceiling tile hurts Geeko under it")
    -- Hacking pins Geeko in place (and resets the bar if he steps away), so a tile must not aim at him there.
    local term = info.terms[1]
    poke(sym.foe_mask, 1 << tiles[1])
    poke(sym.invuln, 0)
    hero.teleport(term[2] * TILE_PX, term[1] * TILE_PX - SPRITE_PX)
    wait(REACT_FRAMES)
    poke(sym.foe_cnt + tiles[1], tuning("ROOM_FOE_CYCLE") - 1)     -- its shadow would appear next frame
    T.hold({b = true})
    wait(CEILING_HANG_FRAMES)
    check(emu.read(sym.foe_cnt + tiles[1], T.RAM) == tuning("ROOM_FOE_CYCLE") - 1,
          "a ceiling tile waits while Geeko hacks: it cannot aim at a spot he cannot leave")
    T.hold({})
    wait(2)
    check(emu.read(sym.foe_cnt + tiles[1], T.RAM) < tuning("CEILING_SHADOW_FRAMES"), "it aims again once he lets go")
    poke(sym.foe_mask, 1 << bug_idx)
    check(hit_within(BUG_HIT_X, FLOOR_Y, BUG_HIT_FRAMES), "the bug hurts Geeko (it walks over his spot)")
    poke(sym.foe_mask, 0xff)
  end,
  [2] = function(info)
    local spark, pad, laser = foes_of(info, "SPARK")[1], foes_of(info, "PADLOCK")[1], foes_of(info, "LASER")[1]
    local r = watch(TILE.PADLOCK, PADLOCK_WATCH_FRAMES)
    check(near(r.xlo, pad.c0 * TILE_PX) and near(r.xhi, (pad.c1 + 1) * TILE_PX - SPRITE_PX), "the padlock patrols its path (x " .. r.xlo .. ".." .. r.xhi .. ")")
    check(near(r.path, PADLOCK_WATCH_FRAMES * tuning("ROOM_SLOW_SPEED") / FP_ONE, PATH_TOL_PX), "the padlock walks slowly: " .. r.path .. " px in " .. PADLOCK_WATCH_FRAMES .. " frames")
    check(hit_within(pad.c0 * TILE_PX + FOE_HIT_DX, FLOOR_Y, PADLOCK_HIT_FRAMES), "the padlock hurts Geeko")
    -- the laser: emitters always, the beam 60 frames on and 60 off
    local mid = (laser.c0 + laser.c1) // 2
    check(nt(laser.c0, laser.row) == EMITTER and nt(laser.c1, laser.row) == EMITTER, "the laser has an emitter at each end")
    local on, off = 0, 0
    for _ = 1, LASER_SAMPLE_FRAMES do
      ghost(); wait(1)
      if nt(mid, laser.row) == BEAM_ON then on = on + 1 else off = off + 1 end
    end
    check(on >= BEAM_ON_MIN and on <= BEAM_ON_MAX and off >= BEAM_OFF_MIN, "the beam is on about half of the time (" .. on .. " of " .. LASER_SAMPLE_FRAMES .. " frames)")
    wait_until(function() ghost(); return nt(mid, laser.row) == BEAM_ON end, BEAM_WAIT_FRAMES)
    check(hit_within(mid * TILE_PX, laser.row * TILE_PX, BEAM_HIT_FRAMES), "the beam hurts Geeko")      -- Geeko is put in the beam's row; it may only be blinking: 20 frames until it is on
    local zeros = 0
    wait_until(function() ghost(); zeros = nt(mid, laser.row) == BEAM_OFF and zeros + 1 or 0; return zeros >= QUIET_FRAMES end, BEAM_OFF_WAIT_FRAMES)   -- off, not blinking
    check(safe_for(mid * TILE_PX, laser.row * TILE_PX, BEAM_SAFE_FRAMES), "the beam is harmless while it is off")
    -- the sparks: a column under the machine, 40 frames of 120; the left of the third terminal's zone is safe
    local srow = spark.row + SPARK_COLUMN_DY
    check(nt(spark.c0, spark.row) == MACHINE_TL and nt(spark.c0 + 1, spark.row + SPARK_MACHINE_DROP) == MACHINE_BR, "the sparking machine hangs from the ceiling")
    wait_until(function() ghost(); return nt(spark.c0, srow) == SPARKS end, SPARKS_WAIT_FRAMES)
    check(hit_within(spark.c0 * TILE_PX + FOE_HIT_DX, SPARK_STAND_Y, SPARKS_HIT_FRAMES), "the sparks hurt Geeko under the machine")
    check(safe_for((spark.c0 - SPARK_SAFE_COLS) * TILE_PX, SPARK_STAND_Y, SPARKS_SAFE_FRAMES), "the left of the terminal's zone, 3 tiles from the sparks, is safe for a whole cycle")
  end,
  [3] = function(info)
    local bots, hooks = foes_of(info, "BOT"), foes_of(info, "HOOK")
    local r = watch(TILE.BOT, BOT_WATCH_FRAMES)
    check(near(r.xlo, bots[1].c0 * TILE_PX) and near(r.xhi, (bots[2].c1 + 1) * TILE_PX - SPRITE_PX), "the two bots patrol their paths (x " .. r.xlo .. ".." .. r.xhi .. ")")
    check(near(r.path, BOT_WATCH_FRAMES * tuning("ROOM_BOT_SPEED") / FP_ONE, BOT_PATH_TOL_PX), "a bot walks " .. r.path .. " px in " .. BOT_WATCH_FRAMES .. " frames")
    check(hit_within(bots[1].c0 * TILE_PX + BOT_HIT_DX, BOT_SHELF_Y, BOT_HIT_FRAMES), "a bot hurts Geeko")
    local left, right = hooks[1].c0 < hooks[2].c0 and hooks[1] or hooks[2], hooks[1].c0 < hooks[2].c0 and hooks[2] or hooks[1]
    local left_top_y = left.row * TILE_PX - tuning("ROOM_HOOK_PX")
    local right_bottom_y = right.row * TILE_PX + tuning("ROOM_HOOK_PX")
    local lr = {xlo = BYTE_MAX, xhi = 0, ylo = BYTE_MAX, yhi = 0}
    local rr = {xlo = BYTE_MAX, xhi = 0, ylo = BYTE_MAX, yhi = 0}
    local right_at_left_top
    for _ = 1, HOOK_WATCH_FRAMES do
      ghost()
      local ly, lx, ry, rx
      for i = 0, OAM_SPRITES - 1 do
        local y, t, x = sprite(i)
        if y < OAM_Y_HIDDEN and t == TILE.HOOK then
          if x == left.c0 * TILE_PX then ly, lx = y, x end
          if x == right.c0 * TILE_PX then ry, rx = y, x end
        end
      end
      if ly and lx then
        lr.xlo, lr.xhi = math.min(lr.xlo, lx), math.max(lr.xhi, lx)
        lr.ylo, lr.yhi = math.min(lr.ylo, ly), math.max(lr.yhi, ly)
        if ly == left_top_y and ry then right_at_left_top = ry end
      end
      if ry and rx then
        rr.xlo, rr.xhi = math.min(rr.xlo, rx), math.max(rr.xhi, rx)
        rr.ylo, rr.yhi = math.min(rr.ylo, ry), math.max(rr.yhi, ry)
      end
      wait(1)
    end
    check(near(lr.ylo, left.row * TILE_PX - tuning("ROOM_HOOK_PX")) and near(lr.yhi, left.row * TILE_PX + tuning("ROOM_HOOK_PX")) and lr.xlo == lr.xhi,
          "the left hook bobs up and down on its column (y " .. lr.ylo .. ".." .. lr.yhi .. ")")
    check(near(rr.ylo, right.row * TILE_PX - tuning("ROOM_HOOK_PX")) and near(rr.yhi, right.row * TILE_PX + tuning("ROOM_HOOK_PX")) and rr.xlo == rr.xhi,
          "the right hook bobs up and down on its column (y " .. rr.ylo .. ".." .. rr.yhi .. ")")
    check(right_at_left_top and near(right_at_left_top, right_bottom_y, 4),
          "the hooks move in opposite phase (right hook at y " .. tostring(right_at_left_top) .. " when left at top)")
    check(hit_within(right.c0 * TILE_PX, FLOOR_Y, HOOK_HIT_FRAMES), "the right hook hurts Geeko on the floor under it")
    hero.teleport(32, 160)
    wait(REACT_FRAMES)
    local shelf_worst = 0
    for _ = 1, 256 do
      ghost()
      wait(1)
      shelf_worst = math.max(shelf_worst, T.max_sprites_per_scanline())
    end
    check(shelf_worst <= MAX_SPRITES_PER_LINE, "at most 8 sprites on a scanline while standing on the shelf (" .. shelf_worst .. ")")
  end,
}

local function finish_room(era, info)
  local max = tuning(HACK[era]) + HACK_TIMEOUT_MARGIN
  local function hacked() return tonumber(T.nt_text(HACK_DIGIT_COL, HUD_BAR_ROW, 1)) end
  for k, t in ipairs(info.terms) do
    hero.teleport(t[2] * TILE_PX, t[1] * TILE_PX - SPRITE_PX)
    wait(REACT_FRAMES)
    T.hold({b = true})
    for _ = 1, max do ghost(); wait(1); if hacked() == k then break end end
    T.hold({})
    check(hacked() == k, "terminal " .. k .. " of " .. #info.terms .. " at row " .. t[1] .. " col " .. t[2] .. " gets hacked")
  end
  hero.teleport(info.gate.col * TILE_PX, info.gate.row * TILE_PX - SPRITE_PX)      -- Geeko stops at x 240: the gate at the right edge is reached from there
  check(wait_until(function() ghost(); return u8("game_state") == STATE.RESULT end, GATE_FRAMES), "the open gate ends the room")
  wait(REACT_FRAMES)
  check(T.nt_text(CARD_COL, CARD_TERMS_ROW, CARD_TERMS_LEN) == "TERMINALS " .. #info.terms .. "/" .. #info.terms, "the card shows " .. #info.terms .. "/" .. #info.terms .. " terminals")
end

local function room_test(era)
  local info = room_info(era)
  check(T.start_room(), "room " .. (era + 1) .. " starts")
  wait(REACT_FRAMES)
  local total = #info.terms
  check(T.nt_text(HUD_COL, HUD_CLOCK_ROW, HUD_CLOCK_LEN):find("YEAR " .. YEAR[era], 1, true) ~= nil, "the HUD shows " .. YEAR[era])
  check(T.nt_text(HUD_COL, HUD_BAR_ROW, HUD_BAR_LEN) == "HACK 0/" .. total, "the HUD shows HACK 0/" .. total)
  check(T.palette(PAL_BRICK) == PALETTE2[era], "the brick has the era's palette (" .. string.format("%02x", T.palette(PAL_BRICK)) .. ")")
  local t = info.terms[1]
  check(nt(t[2], t[1] - TERM_TOP_DY) == LOOK[era] and nt(t[2] + 1, t[1] - TERM_BOTTOM_DY) == LOOK[era] + TERM_BR_OFFSET, "the terminals look like the era's (tile " .. string.format("%02x", nt(t[2], t[1] - TERM_TOP_DY)) .. ")")
  check(T.palette(PAL_FRAME) == SCREEN[era][1] and T.palette(PAL_WAITING) == SCREEN[era][2] and T.palette(PAL_HACKED) == HACKED_COLOUR, "their colours: frame, waiting screen, green when hacked (" .. string.format("%02x %02x %02x", T.palette(PAL_FRAME), T.palette(PAL_WAITING), T.palette(PAL_HACKED)) .. ")")
  check(nt(FLOOR_COL, FLOOR_ROW) == FLOOR_TOP and nt(FLOOR_COL, FLOOR_ROW + 1) == FLOOR_BODY, "the floor is drawn: a lit edge on top of the body")
  check(hx() == info.start.col * TILE_PX and hy() == info.start.row * TILE_PX - SPRITE_PX, "Geeko starts at row " .. info.start.row .. " col " .. info.start.col)
  local worst = 0
  for _ = 1, SPRITE_SCAN_FRAMES do ghost(); wait(1); worst = math.max(worst, T.max_sprites_per_scanline()) end
  check(worst <= MAX_SPRITES_PER_LINE, "at most 8 sprites on a scanline (" .. worst .. ")")
  foe_tests[era](info)
  poke(sym.invuln, 0)
  finish_room(era, info)
end

local function body()
  if not (T.needs("DEV_INVULNERABLE", 0) and T.needs("DEV_LEVEL_SELECT", 1)) then return end
  wait(BOOT_FRAMES)
  check(T.enter_room(FIRST_ROOM_EPOCH), "the cheat starts the room of 2000")
  for era = FIRST_ERA, LAST_ERA do
    room_test(era)
    if era < LAST_ERA then
      press({a = true}, TAP_FRAMES)
      check(wait_until(function() return u8("game_state") == STATE.MAP end, STATE_FRAMES), "the card leads to the map")
      wait(MAP_READY_FRAMES)
      press({select = true}, TAP_FRAMES)
    end
  end
  T.shot("rooms-done")
end

T.run(body, MAX_RUN_FRAMES)
