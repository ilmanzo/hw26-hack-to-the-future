-- Headless test of the rooms of the other eras (2000, 2010, 2020) for Mesen2 (--testRunner). Run with `make test`.
-- The level-select cheat (DEV_LEVEL_SELECT in src/tuning.h) starts room 2; finishing a room leads to the map
-- and the next room. Each room is checked for what the file assets/rooms.txt says (read back from the
-- generated assets/rooms.h): the HUD, the era's palette, where Geeko starts, every foe moving as designed
-- and hurting, and every terminal hackable and the gate opening. Room 1 is tests/room.lua.
local T = dofile((os.getenv("ROOT") or ".") .. "/tests/lib.lua")
local sym, u8, u16, poke, check = T.sym, T.u8, T.u16, T.poke, T.check
local wait, press, wait_until, tuning, STATE = T.wait, T.press, T.wait_until, T.tuning, T.STATE

local ROOT = os.getenv("ROOT") or "."
local rooms_h = assert(io.open(ROOT .. "/assets/rooms.h")):read("a")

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

local hero = T.geeko("hero")
local function hx() return hero.x() / 256 end
local function hy() return hero.y() / 256 end
local function ghost() poke(sym.invuln, 200) end          -- no hit counts while it is set

-- Min and max OAM x and y of every sprite with this first tile over n frames, and the path length of the
-- first one in x (what a patrol walks).
local function watch(tile, n)
  local r = {xlo = 255, xhi = 0, ylo = 255, yhi = 0, seen = 0, path = 0}
  local last
  for _ = 1, n do
    ghost()
    local first = true
    for i = 0, 63 do
      if emu.read(i * 4, T.OAM) < 240 and emu.read(i * 4 + 1, T.OAM) == tile then
        local x, y = emu.read(i * 4 + 3, T.OAM), emu.read(i * 4, T.OAM)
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
local function near(v, want, tol) return math.abs(v - want) <= (tol or 2) end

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
    local r = watch(TILE.BUG, 200)
    check(near(r.xlo, bug.c0 * 8) and near(r.xhi, (bug.c1 + 1) * 8 - 16), "the bug patrols its path (x " .. r.xlo .. ".." .. r.xhi .. ")")
    check(near(r.path, 200 * tuning("ROOM_FAST_SPEED") / 256, 4), "the bug walks fast: " .. r.path .. " px in 200 frames")
    local pop = foes_of(info, "POPUP")[1]
    r = watch(TILE.POPUP, 140)
    check(near(r.ylo, pop.row * 8 - tuning("ROOM_POPUP_PX")) and near(r.yhi, pop.row * 8 + tuning("ROOM_POPUP_PX")) and r.xlo == r.xhi,
          "the popup bobs up and down on its column (y " .. r.ylo .. ".." .. r.yhi .. ")")
    -- the ceiling tiles: a shadow first, then the tile falls and lands
    local shadow, falling, land = false, false, nil
    local tile_foe = foes_of(info, "CEILING")[1]
    for _ = 1, 260 do
      ghost()
      wait(1)
      for i = 0, 63 do
        if emu.read(i * 4, T.OAM) < 240 then
          local tile, x, y = emu.read(i * 4 + 1, T.OAM), emu.read(i * 4 + 3, T.OAM), emu.read(i * 4, T.OAM)
          if tile == TILE.SHADOW and x == tile_foe.c0 * 8 then shadow = true end
          if tile == TILE.CEILING and x == tile_foe.c0 * 8 then falling = true; land = math.max(land or 0, y) end
        end
      end
    end
    check(shadow and falling, "a ceiling tile shows its shadow, then falls")
    check(land and land >= 112 and land <= 128, "it lands on the shelf below (last y " .. tostring(land) .. ")")
    -- it hurts while it falls: stand under the first ceiling tile when it comes down
    wait_until(function() ghost(); for i = 0, 63 do if emu.read(i * 4 + 1, T.OAM) == TILE.CEILING and emu.read(i * 4 + 3, T.OAM) == tile_foe.c0 * 8 and emu.read(i * 4, T.OAM) < 240 then return true end end end, 200)
    check(hit_within(tile_foe.c0 * 8, 128, 50), "a falling ceiling tile hurts Geeko")
    check(hit_within(130, 192, 140), "the bug hurts Geeko (it walks over his spot)")
  end,
  [2] = function(info)
    local spark, pad, laser = foes_of(info, "SPARK")[1], foes_of(info, "PADLOCK")[1], foes_of(info, "LASER")[1]
    local r = watch(TILE.PADLOCK, 200)
    check(near(r.xlo, pad.c0 * 8) and near(r.xhi, (pad.c1 + 1) * 8 - 16), "the padlock patrols its path (x " .. r.xlo .. ".." .. r.xhi .. ")")
    check(near(r.path, 200 * tuning("ROOM_SLOW_SPEED") / 256, 4), "the padlock walks slowly: " .. r.path .. " px in 200 frames")
    check(hit_within(pad.c0 * 8 + 4, 192, 150), "the padlock hurts Geeko")
    -- the laser: emitters always, the beam 60 frames on and 60 off
    local mid = (laser.c0 + laser.c1) // 2
    check(nt(laser.c0, laser.row) == 0xF8 and nt(laser.c1, laser.row) == 0xF8, "the laser has an emitter at each end")
    local on, off = 0, 0
    for _ = 1, 240 do
      ghost(); wait(1)
      if nt(mid, laser.row) == 0xF9 then on = on + 1 else off = off + 1 end
    end
    check(on >= 110 and on <= 160 and off >= 80, "the beam is on about half of the time (" .. on .. " of 240 frames)")
    wait_until(function() ghost(); return nt(mid, laser.row) == 0xF9 end, 130)
    check(hit_within(mid * 8, 192, 25), "the beam hurts Geeko")      -- it may only be blinking: 20 frames until it is on
    local zeros = 0
    wait_until(function() ghost(); zeros = nt(mid, laser.row) == 0 and zeros + 1 or 0; return zeros >= 4 end, 200)   -- off, not blinking
    check(safe_for(mid * 8, 192, 25), "the beam is harmless while it is off")
    -- the sparks: a column under the machine, 40 frames of 120; the left of the third terminal's zone is safe
    local srow = spark.row + 2
    check(nt(spark.c0, spark.row) == 0xFB and nt(spark.c0 + 1, spark.row + 1) == 0xFE, "the sparking machine hangs from the ceiling")
    wait_until(function() ghost(); return nt(spark.c0, srow) == 0xFA end, 130)
    check(hit_within(spark.c0 * 8 + 4, 96, 25), "the sparks hurt Geeko under the machine")
    check(safe_for((spark.c0 - 3) * 8, 96, 125), "the left of the terminal's zone, 3 tiles from the sparks, is safe for a whole cycle")
  end,
  [3] = function(info)
    local bots, hook = foes_of(info, "BOT"), foes_of(info, "HOOK")[1]
    local r = watch(TILE.BOT, 260)
    check(near(r.xlo, bots[1].c0 * 8) and near(r.xhi, (bots[2].c1 + 1) * 8 - 16), "the two bots patrol their paths (x " .. r.xlo .. ".." .. r.xhi .. ")")
    check(near(r.path, 260 * tuning("ROOM_BOT_SPEED") / 256, 5), "a bot walks " .. r.path .. " px in 260 frames")
    check(hit_within(bots[1].c0 * 8 + 8, 160, 200), "a bot hurts Geeko")
    r = watch(TILE.HOOK, 140)
    check(near(r.ylo, hook.row * 8 - tuning("ROOM_HOOK_PX")) and near(r.yhi, hook.row * 8 + tuning("ROOM_HOOK_PX")) and r.xlo == r.xhi,
          "the hook bobs up and down on its column (y " .. r.ylo .. ".." .. r.yhi .. ")")
    check(hit_within(hook.c0 * 8, 192, 140), "the hook hurts Geeko on the floor under it")
  end,
}

local function finish_room(era, info)
  local max = tuning(HACK[era]) + 10
  local function hacked() return tonumber(T.nt_text(6, 2, 1)) end
  for k, t in ipairs(info.terms) do
    hero.teleport(t[2] * 8, t[1] * 8 - 16)
    wait(3)
    T.hold({b = true})
    for _ = 1, max do ghost(); wait(1); if hacked() == k then break end end
    T.hold({})
    check(hacked() == k, "terminal " .. k .. " of " .. #info.terms .. " at row " .. t[1] .. " col " .. t[2] .. " gets hacked")
  end
  hero.teleport(info.gate.col * 8, info.gate.row * 8 - 16)      -- Geeko stops at x 240: the gate at the right edge is reached from there
  check(wait_until(function() ghost(); return u8("game_state") == STATE.RESULT end, 20), "the open gate ends the room")
  wait(3)
  check(T.nt_text(8, 9, 13) == "TERMINALS " .. #info.terms .. "/" .. #info.terms, "the card shows " .. #info.terms .. "/" .. #info.terms .. " terminals")
end

local function room_test(era)
  local info = room_info(era)
  check(T.start_room(), "room " .. (era + 1) .. " starts")
  wait(3)
  local total = #info.terms
  check(T.nt_text(1, 1, 25):find("YEAR " .. YEAR[era], 1, true) ~= nil, "the HUD shows " .. YEAR[era])
  check(T.nt_text(1, 2, 8) == "HACK 0/" .. total, "the HUD shows HACK 0/" .. total)
  check(T.palette(2) == PALETTE2[era], "the brick has the era's palette (" .. string.format("%02x", T.palette(2)) .. ")")
  local t = info.terms[1]
  check(nt(t[2], t[1] - 2) == LOOK[era] and nt(t[2] + 1, t[1] - 1) == LOOK[era] + 3, "the terminals look like the era's (tile " .. string.format("%02x", nt(t[2], t[1] - 2)) .. ")")
  check(T.palette(5) == SCREEN[era][1] and T.palette(6) == SCREEN[era][2] and T.palette(7) == 0x2a, "their colours: frame, waiting screen, green when hacked (" .. string.format("%02x %02x %02x", T.palette(5), T.palette(6), T.palette(7)) .. ")")
  check(nt(0, 26) == 0xC0 and nt(0, 27) == 0xC1, "the floor is drawn: a lit edge on top of the body")
  check(hx() == info.start.col * 8 and hy() == info.start.row * 8 - 16, "Geeko starts at row " .. info.start.row .. " col " .. info.start.col)
  local worst = 0
  for _ = 1, 300 do ghost(); wait(1); worst = math.max(worst, T.max_sprites_per_scanline()) end
  check(worst <= 8, "at most 8 sprites on a scanline (" .. worst .. ")")
  foe_tests[era](info)
  poke(sym.invuln, 0)
  finish_room(era, info)
end

local function body()
  if not (T.needs("DEV_INVULNERABLE", 0) and T.needs("DEV_LEVEL_SELECT", 1)) then return end
  wait(30)
  check(T.enter_room(1), "the cheat starts the room of 2000")
  for era = 1, 3 do
    room_test(era)
    if era < 3 then
      press({a = true}, 2)
      check(wait_until(function() return u8("game_state") == STATE.MAP end, 10), "the card leads to the map")
      wait(25)
      press({select = true}, 2)
    end
  end
  T.shot("rooms-done")
end

T.run(body, 12000)
