-- Headless smoke test of the race for Mesen2 (--testRunner). Run with `make test`.
-- Helpers live in tests/lib.lua; balance numbers come from src/tuning.h.
local T = dofile((os.getenv("ROOT") or ".") .. "/tests/lib.lua")
local sym, u8, u16, poke, check = T.sym, T.u8, T.u16, T.poke, T.check
local wait, press, wait_until, tuning, STATE = T.wait, T.press, T.wait_until, T.tuning, T.STATE

local PENALTY = tuning("HIT_TIME_PENALTY_S") * 60      -- frames
local OBS_SIZE, OBS_BUG, OBS_DRONE = T.OBS_SIZE, T.OBS_BUG, T.OBS_DRONE
local start_game, set_obstacle, plant = T.start_game, T.set_obstacle, T.plant

-- Scanlines (< 240) on which the game writes PPUSCROLL mid-frame, i.e. where split() lands.
local split_lines = {}
emu.addMemoryCallback(function()
  local line = emu.getState()["ppu.scanline"]
  if line < 240 then split_lines[line] = true end
end, emu.callbackType.write, 0x2005, 0x2005)

-- Second HUD text row as the PPU shows it (nametable A row 2, columns 1..29).
local function hud_row() return T.nt_text(1, 2, 29) end

-- Let the game spawn a drone itself (the type is random) and drop it onto the player's lane, keeping
-- the height the game gives a drone above its lane. Other types are discarded.
local function plant_spawned_drone(lane)
  for _ = 1, 600 do
    poke(sym.spawn_timer, 0)
    wait(1)
    for slot = 0, 1 do
      local o = sym.obstacles + slot * OBS_SIZE
      if emu.read(o + 5, T.RAM) == 1 then
        if emu.read(o + 4, T.RAM) == OBS_DRONE then
          poke(sym.spawn_timer, 255)
          poke(o, 46)                -- on Geeko: x, his lane, the lowest point of the bob
          poke(o + 8, lane)
          poke(o + 9, 0)
          wait(2)
          return true
        end
        poke(o + 5, 0)
      end
    end
  end
  return false
end

local player = T.geeko("player")

local function wait_vulnerable() wait_until(function() return u8("invuln") == 0 end, 200) end

local function body()
  if not T.needs("DEV_INVULNERABLE", 0) then return end
  wait(30)
  check(u8("game_state") == STATE.TITLE, "boots to title screen")
  check(u8("music_playing") == 0, "the title screen plays the intro track (track " .. u8("music_playing") .. ")")
  local blank = T.blank_glyphs()
  check(blank == "", "every character on the title screen has a glyph (blank: '" .. blank .. "')")
  T.shot("title")

  check(start_game(), "Start begins the game")
  check(u8("mph") == tuning("MPH_START"), "starts at " .. tuning("MPH_START") .. " MPH")
  local full = tuning("GAME_TIME_S") * 60
  check(u16("time_left") > full - 20 and u16("time_left") <= full, "the clock starts full")
  check(T.nt_text(1, 1, 25) == T.full_clock() .. "  YEAR 1985  X1", "HUD row 1 shows the clock, year and multiplier (found '" .. T.nt_text(1, 1, 25) .. "')")
  check(T.palette(0) == 0x0f and T.palette(7) == 0x21, "the race is a black-backed street with a blue sky colour (background " .. string.format("%02x", T.palette(0)) .. ", sky " .. string.format("%02x", T.palette(7)) .. ")")
  poke(sym.spawn_timer, 255)

  -- The HUD occupies scanlines 8..23 (tile rows 1-2); the scroll split must land on 23 so the
  -- playfield scrolls from 24. A hit earlier scrolls the bottom strokes of the HUD text.
  split_lines = {}
  wait(20)
  local lines = {}
  for line in pairs(split_lines) do lines[#lines + 1] = line end
  check(#lines == 1 and lines[1] == 23, "scroll split lands on scanline 23 (found: " .. table.concat(lines, ",") .. ")")

  press({b = true}, 5)
  check(u8("player_ducking") == 1, "B ducks")
  wait(2)
  check(u8("player_ducking") == 0, "releasing B stands up")

  local ground = player.y()
  local lane0 = math.floor(ground / 256)       -- the start lane
  -- The hoverboard floats: standing in his lane, Geeko is drawn up to GEEKO_BOB_PX px above it and never below.
  local blo, bhi = 255, 0
  for _ = 1, 70 do
    poke(sym.spawn_timer, 255)
    wait(1)
    local i = T.oam_index(0x00)
    if i then local y = emu.read(i * 4, T.OAM); blo, bhi = math.min(blo, y), math.max(bhi, y) end
  end
  check(bhi == lane0 and bhi - blo == tuning("GEEKO_BOB_PX"), "Geeko bobs on the hoverboard (drawn at y " .. blo .. ".." .. bhi .. ", his lane is " .. lane0 .. ")")
  press({a = true}, 1)
  wait(5)
  check(player.grounded() == 0 and player.y() < ground, "A jumps")
  check(wait_until(function() return player.grounded() == 1 end, 120)
        and player.y() == ground, "lands back on the ground")

  -- The jump is the code shared with the rooms (geeko.c): a held jump rises 49 px, a tap hops less.
  local top = ground
  T.hold({a = true})
  for _ = 1, 70 do wait(1); top = math.min(top, player.y()) end
  T.hold({})
  check((ground - top) / 256 >= 47 and (ground - top) / 256 <= 51, "a held jump rises about 49 px, as in the rooms (" .. string.format("%.1f", (ground - top) / 256) .. ")")
  wait_until(function() return player.grounded() == 1 end, 120)
  wait(3)
  top = ground
  press({a = true}, 2)
  for _ = 1, 40 do wait(1); top = math.min(top, player.y()) end
  check((ground - top) / 256 > 2 and (ground - top) / 256 < 24, "letting go of A early gives a shorter jump (" .. string.format("%.1f", (ground - top) / 256) .. " px)")
  wait_until(function() return player.grounded() == 1 end, 120)
  wait(3)

  wait(40)
  check(u16("score") > 0, "score increases while playing")
  check(wait_until(function() return T.sounding():find("square1") ~= nil end, 120), "music plays while playing (Pulse 1 sounds)")
  T.shot("playing")

  -- Lanes: Up and Down move Geeko across the road (LANE_SPEED px a frame, between LANE_TOP_Y and
  -- LANE_BOTTOM_Y); A still jumps and Up does not; a jump lands in its lane; obstacles hit by box
  -- overlap, so one on a far lane misses, one a few px off still hits; nearer ones are drawn over Geeko.
  local TOP, BOTTOM, SPEED = tuning("LANE_TOP_Y"), tuning("LANE_BOTTOM_Y"), tuning("LANE_SPEED")
  local function lane() return math.floor(player.y() / 256) end
  local function quiet(n) poke(sym.spawn_timer, 255); wait(n) end   -- no random spawns meanwhile
  T.hold({down = true}); quiet(10); T.hold({})
  check(lane() - lane0 >= 9 * SPEED and lane() - lane0 <= 11 * SPEED, "Down moves Geeko down the road " .. SPEED .. " px a frame (lane " .. lane() .. ")")
  T.hold({up = true}); quiet(3)
  check(player.grounded() == 1, "Up alone does not jump")
  quiet(100); T.hold({})
  check(lane() == TOP, "the farthest lane stops at " .. TOP .. " (lane " .. lane() .. ")")
  T.hold({down = true}); quiet(120); T.hold({})
  check(lane() == BOTTOM, "the nearest lane stops at " .. BOTTOM .. " (lane " .. lane() .. ")")
  local function visible(what)
    check(T.lowest_sprite_line() <= T.VISIBLE_BOTTOM, what .. " stays above the hidden bottom lines (lowest sprite pixel on line " ..
          T.lowest_sprite_line() .. ", visible down to " .. T.VISIBLE_BOTTOM .. ")")
  end
  visible("Geeko in the nearest lane")
  T.set_obstacle(0, 120, BOTTOM - 1, 14, OBS_BUG); wait(2)
  visible("an obstacle in the nearest lane")
  poke(sym.obstacles + 5, 0)
  wait(3)
  press({a = true}, 1)
  wait(8)
  check(player.grounded() == 0 and T.oam_index(0x22) ~= nil, "a jump shows the shadow on the lane")
  visible("the shadow in the nearest lane")
  check(wait_until(function() return player.grounded() == 1 end, 120) and lane() == BOTTOM, "a jump lands in the lane it started from")
  wait(2)
  check(T.oam_index(0x22) == nil, "no shadow on the ground")
  local t0 = u16("time_left")
  plant(OBS_BUG, BOTTOM - 40 - 1, 14)
  check(u8("invuln") == 0 and t0 - u16("time_left") <= 4, "an obstacle on a lane 40 px away misses Geeko")
  plant(OBS_BUG, BOTTOM - 8 - 1, 14)
  check(u8("invuln") > 0, "an obstacle 8 px off Geeko's lane still hits him")
  wait_vulnerable()
  T.set_lane(180)
  poke(sym.obstacles + T.OBS_SIZE + 5, 0)               -- slot 1 empty: the first bug in OAM is slot 0's
  T.set_obstacle(0, 100, 200 - 1, 14, OBS_BUG)          -- a lane nearer than Geeko's: drawn first
  wait(3)
  check(T.oam_index(0x10) < T.oam_index(0x00), "an obstacle nearer than Geeko is drawn over him")
  T.set_obstacle(0, 100, 160 - 1, 14, OBS_BUG)          -- a lane farther: drawn after him
  wait(3)
  check(T.oam_index(0x10) > T.oam_index(0x00), "an obstacle farther than Geeko is drawn behind him")
  T.set_obstacle(0, 0, 0, 14, OBS_BUG); poke(sym.obstacles + 5, 0)
  T.set_lane(lane0)
  wait(3)

  -- Right is the throttle: holding it makes the MPH climb BOOST_MULT times faster.
  local MULT = tuning("BOOST_MULT")
  local m0, f0 = u8("mph"), 4 * tuning("RACE_FRAMES_PER_MPH")
  T.hold({right = true}); quiet(f0); T.hold({})
  local gained = u8("mph") - m0
  check(gained >= 4 * MULT - 1 and gained <= 4 * MULT + 1, "holding Right climbs " .. MULT .. "x faster: " .. gained .. " MPH in " .. f0 .. " frames, " .. 4 .. " without")
  m0 = u8("mph")
  quiet(f0)
  check(u8("mph") - m0 >= 3 and u8("mph") - m0 <= 5, "without Right the climb is the normal one (" .. (u8("mph") - m0) .. " MPH in " .. f0 .. " frames)")

  -- The game aims its obstacles at Geeko's lane: every spawn is within LANE_AIM of it.
  local AIM = tuning("LANE_AIM")
  for slot = 0, 1 do poke(sym.obstacles + slot * T.OBS_SIZE + 5, 0) end      -- clear stale ones
  local aimed, spawns = true, 0
  for _ = 1, 4 do
    poke(sym.spawn_timer, 0)
    wait(2)
    for slot = 0, 1 do
      local o = sym.obstacles + slot * T.OBS_SIZE
      if emu.read(o + 5, T.RAM) == 1 then
        spawns = spawns + 1
        if math.abs(emu.read(o + 8, T.RAM) - lane0) > AIM then aimed = false end
        poke(o + 5, 0)
      end
    end
  end
  check(spawns >= 2 and aimed, "obstacles spawn within " .. AIM .. " px of Geeko's lane (" .. spawns .. " spawns)")
  poke(sym.spawn_timer, 255)

  -- Foes move up and down. The drone only rises above its flying line (never into a ducking Geeko); the
  -- bug sits on the ground for half of its 64-frame cycle, then hops up by BUG_HOP_PX.
  local function sample_y(typ, y, h, n)
    T.set_obstacle(0, 200, y, h, typ)
    local lo, hi = 255, 0
    for _ = 1, n do
      poke(sym.obstacles, 200)                           -- hold it in place: it would scroll off the screen
      wait(1)
      local v = emu.read(sym.obstacles + 1, T.RAM)
      lo, hi = math.min(lo, v), math.max(hi, v)
    end
    poke(sym.obstacles + 5, 0)
    return lo, hi
  end
  local far = lane0 + 60                                 -- a lane Geeko is not on
  local lo, hi = sample_y(T.OBS_DRONE, far - 8, 10, 90)
  check(hi == far - 8 and lo <= far - 8 - (tuning("DRONE_BOB_PX") - 2), "a drone bobs up from its flying line and never below it (y " .. lo .. ".." .. hi .. ")")
  lo, hi = sample_y(OBS_BUG, far - 1, 14, 90)
  check(hi == far - 1 and lo <= far - 1 - (tuning("BUG_HOP_PX") - 4), "a bug hops up from the ground and lands again (y " .. lo .. ".." .. hi .. ")")

  -- One main-loop iteration per video frame: scroll advances exactly speed_px every frame.
  -- (A frame that overruns vblank would skip an NMI and the HUD/scroll would stutter.)
  poke(sym.spawn_timer, 255)
  local m0 = u8("mph")                       -- start just after an mph step: speed_px cannot change in the window
  wait_until(function() return u8("mph") ~= m0 end, 120)
  wait(3)
  local scroll0, speed = u16("scroll_x"), u8("speed_px")
  wait(30)
  check(u16("scroll_x") - scroll0 == speed * 30, "main loop keeps up with 60 fps (no dropped frames; scrolled " .. (u16("scroll_x") - scroll0) .. ", speed " .. speed .. " x 30, mph " .. u8("mph") .. ")")

  -- jumping clears a ground obstacle: no hit, no time lost beyond the frames that passed
  T.hold({a = true})                         -- hold A: a full jump
  wait_until(function() return player.y() < ground - 30 * 256 end, 30)
  local t0 = u16("time_left")
  plant(OBS_BUG, lane0 - 1, 14)
  T.hold({})
  check(u8("game_state") == STATE.PLAYING and t0 - u16("time_left") <= 4, "jumping clears a ground obstacle")
  wait_until(function() return player.grounded() == 1 end, 120)

  -- A hit slows Geeko, costs time, starts the invulnerability; it does not end the game. Start well above
  -- MPH_START: a crash never takes the speed below it.
  local M0 = tuning("MPH_START") + 30
  poke(sym.mph, M0)
  t0 = u16("time_left")
  plant(OBS_BUG, lane0 - 1, 14)
  check(u8("game_state") == STATE.PLAYING, "a crash does not end the game")
  check(u8("mph") == M0 - tuning("CRASH_MPH_LOSS"), "a crash costs " .. tuning("CRASH_MPH_LOSS") .. " MPH (now " .. u8("mph") .. ")")
  local lost = t0 - u16("time_left")
  check(lost >= PENALTY and lost <= PENALTY + 4, "a crash costs " .. tuning("HIT_TIME_PENALTY_S") .. " s of clock (lost " .. lost .. " frames)")
  check(u8("invuln") > 0, "a crash starts the invulnerability")

  -- The screen shakes for the first SHAKE_FRAMES of it: the scroll the NMI writes, and the sprites with it.
  -- Then it stops while the invulnerability goes on.
  local SP, SF, GX = tuning("SHAKE_PX"), tuning("SHAKE_FRAMES"), 36       -- GEEKO_X in game.h
  local maxx, maxy, late_max, end_max, glued, unglued = 0, 0, 0, 0, 0, 0
  for f = 1, SF + 12 do
    wait(1)
    local x, y = T.vblank_scroll()
    maxx, maxy = math.max(maxx, x), math.max(maxy, y)
    if f >= SF - 12 and f <= SF - 3 then late_max = math.max(late_max, x, y) end
    if f >= SF + 6 then end_max = math.max(end_max, x, y) end
    local sx = u8("shake_x")
    if f == 5 then T.shot("shake") end
    if sx > 0 then
      local at_shaken, at_home = false, false
      for i = 0, 63 do
        local oy, ox = emu.read(sym.OAM_BUF + i * 4, T.RAM), emu.read(sym.OAM_BUF + i * 4 + 3, T.RAM)
        if oy < 240 and ox == GX - sx then at_shaken = true end
        if oy < 240 and ox == GX then at_home = true end
      end
      if at_shaken then glued = glued + 1 end
      if at_home then unglued = unglued + 1 end
    end
  end
  check(maxx == SP and maxy == SP, "the scroll shakes by up to " .. SP .. " px in x and y after a hit (found " .. maxx .. ", " .. maxy .. ")")
  check(late_max <= 1, "the shake shrinks to 1 px before it ends (found " .. late_max .. ")")
  check(end_max == 0 and u8("invuln") > 0, "no shake after SHAKE_FRAMES, while the invulnerability goes on (found " .. end_max .. ", invuln " .. u8("invuln") .. ")")
  check(glued >= 8 and unglued == 0, "Geeko's sprites shake with the screen (moved in " .. glued .. " frames, left in place in " .. unglued .. ")")
  t0 = u16("time_left")
  local m1 = u8("mph")                                   -- the speed climbs while we waited: compare with it
  plant(OBS_BUG, lane0 - 1, 14)
  check(u8("mph") >= m1 and t0 - u16("time_left") <= 4, "no second hit while invulnerable")
  wait_vulnerable()
  m1 = u8("mph")
  plant(OBS_BUG, lane0 - 1, 14)
  check(u8("mph") <= m1 - tuning("CRASH_MPH_LOSS") + 1, "hit again once the invulnerability is over (mph " .. m1 .. " -> " .. u8("mph") .. ")")
  T.shot("crash")

  -- Dodges: an obstacle that passes Geeko untouched gives points times the multiplier.
  wait_vulnerable()
  local DODGE = tuning("DODGE_POINTS")
  local function dodge()
    local s0, d0 = u16("score"), u16("dodges")
    set_obstacle(0, 21, lane0 - 1, 14, OBS_BUG)     -- just left of Geeko, already past
    wait(2)
    return u16("score") - s0, u16("dodges") - d0
  end
  local gain, count = dodge()
  check(count == 1 and gain >= DODGE and gain <= DODGE + 8, "a dodge scores " .. DODGE .. " x1 (gained " .. gain .. ")")
  dodge(); dodge()
  check(u8("mult") == 2, "three dodges in a row raise the multiplier to 2 (mult " .. u8("mult") .. ")")
  gain = dodge()
  check(gain >= 2 * DODGE and gain <= 2 * DODGE + 8, "the next dodge scores x2 (gained " .. gain .. ")")
  plant(OBS_BUG, lane0 - 1, 14)
  check(u8("mult") == 1, "a hit puts the multiplier back to 1")

  -- Drones fly at head height: a standing player is hit, a ducking one passes under.
  wait_vulnerable()
  poke(sym.mph, M0)
  t0 = u16("time_left")
  check(plant_spawned_drone(lane0), "the game spawns a drone")
  lost = t0 - u16("time_left")
  check(u8("mph") == M0 - tuning("CRASH_MPH_LOSS") and lost >= PENALTY, "standing player is hit by a drone")
  T.shot("drone-hit")
  wait_vulnerable()
  T.hold({b = true})
  wait(3)
  poke(sym.mph, M0)
  t0 = u16("time_left")
  check(plant_spawned_drone(lane0), "the game spawns another drone")
  check(u8("mph") == M0 and t0 - u16("time_left") <= 70, "ducking player passes under a drone")
  T.hold({})

  -- The clock running out is the only game over; the screen shows score and rank.
  poke(sym.invuln, 255)
  T.poke16("score", 14000)
  T.poke16("time_left", 120)
  check(wait_until(function() return u8("game_state") == STATE.GAMEOVER end, 130), "the game ends when the clock reaches 0")
  wait(3)   -- the text reaches the PPU through the VRAM buffer, one NMI later
  check(T.nt_text(11, 6, 9) == "GAME OVER" and T.nt_text(7, 11, 18) == "PRESS A TO RESTART",
        "game over screen says GAME OVER / PRESS A TO RESTART")
  check(T.nt_text(10, 8, 11) == string.format("SCORE %05d", u16("score")), "game over screen shows the score")
  check(T.nt_text(7, 9, 18) == "RANK SYSADMIN     ", "game over screen shows the rank (found '" .. T.nt_text(7, 9, 18) .. "')")
  local want = string.format("SPD:%02dMPH  SCR:%05d HI:%05d", u8("mph"), u16("score"), u16("hi_score"))
  check(hud_row() == want, "HUD shows the real numbers (screen '" .. hud_row() .. "', want '" .. want .. "')")
  check(T.nt_text(6, 1, 5) == "00:00", "the HUD clock shows 00:00")
  T.shot("gameover")

  check(u8("music_playing") == 5 and wait_until(function() return T.sounding() ~= "" end, 300), "the game over screen plays its own track (track " .. u8("music_playing") .. ", sounding '" .. T.sounding() .. "')")
  check(start_game("a") and u16("score") == 0, "A after game over restarts with score 0")
  check(u16("time_left") > full - 20, "restart refills the clock")

  -- A clean race: with the invulnerability held up (no hits), 88 MPH takes about 30 s, and the points
  -- of that race feed the model of a flawless run below.
  local frames = 0
  local reached = wait_until(function()
    poke(sym.invuln, 255)
    frames = frames + 1
    return u8("mph") >= 88
  end, 4500)
  local expected = (tuning("MPH_WARP") - tuning("MPH_START")) * tuning("RACE_FRAMES_PER_MPH")
  check(reached and frames >= expected - 60 and frames <= expected + 60 and frames >= 1700 and frames <= 1900,
        "a clean race reaches 88 MPH in about 30 s (" .. frames .. " frames, expected " .. expected .. ")")
  local race_score, race_dodges = u16("score"), u16("dodges")
  print(string.format("INFO  clean race: %d points, %d dodges, multiplier %d", race_score, race_dodges, u8("mult")))
  check(race_dodges >= 25, "a clean race passes at least 25 obstacles (" .. race_dodges .. ")")
  check(u16("time_left") >= full - frames - 60, "no time lost in the clean race")

  -- Model of a flawless game (plan.md 8a.6/8a.7): 4 clean races, 18 terminals, 5 clean rooms, and
  -- the clock left at the end times FINISH_POINTS_PER_S. Room and boss times are guesses until the
  -- rooms are measured; the target is 26,000.
  local rooms_guess, boss_guess, races = 25 + 35 + 40 + 50, 60, 4
  local spent = races * frames // 60 + rooms_guess + boss_guess - 18 * tuning("HACK_TIME_BONUS_S")
  local left = math.min(tuning("GAME_TIME_S") - spent, tuning("TIME_MAX_S"))
  local perfect = races * race_score + 18 * tuning("TERMINAL_POINTS") + 5 * tuning("CLEAN_ROOM_POINTS")
                  + left * tuning("FINISH_POINTS_PER_S")
  print(string.format("INFO  flawless game model: %d points (races %d, terminals %d, clean rooms %d, finish %d)",
        perfect, races * race_score, 18 * tuning("TERMINAL_POINTS"), 5 * tuning("CLEAN_ROOM_POINTS"),
        left * tuning("FINISH_POINTS_PER_S")))
  check(math.abs(perfect - 26000) <= 500, "a flawless game is worth about 26,000 points (model: " .. perfect .. ")")

  -- 88 MPH starts the time warp; for its first half second the race scene is frozen, with the fire trail.
  check(u8("game_state") == STATE.WARP, "88 MPH starts the warp")

  -- Worst case for the 8-sprites-per-scanline limit: both obstacle slots at Geeko's height plus
  -- the 88 MPH fire trail (frozen in the warp's first frames).
  for slot = 0, 1 do set_obstacle(slot, 130 + 40 * slot, lane0 - 1, 14, OBS_BUG) end
  local function worst(n)   -- the trail's second flame flickers, so look at several frames
    local m = 0
    for _ = 1, n do m = math.max(m, T.max_sprites_per_scanline()); wait(1) end
    return m
  end
  wait(3)
  local most = worst(8)
  check(most <= 8, "at most 8 sprites per scanline at 88 MPH (found " .. most .. ")")

  -- The warp ends on the room's briefing, A starts the room (1990).
  check(wait_until(function() return u8("game_state") == STATE.BRIEF_ROOM end, 120), "the warp ends on the room briefing")
  wait(3)
  check(T.nt_text(9, 4, 13) == "LEVEL 1: ROOM" and T.nt_text(2, 7, 18) == "HACK ALL TERMINALS", "the room briefing is up (found '" .. T.nt_text(9, 4, 13) .. "')")
  check(T.nt_text(1, 1, 25) == T.nt_text(1, 1, 5) .. T.nt_text(6, 1, 5) .. "  YEAR 1990  X" .. T.nt_text(25, 1, 1) and T.nt_text(1, 2, 5) == "HACK ",
        "the HUD on the briefing is the room's, in 1990 (found '" .. T.nt_text(1, 1, 25) .. "' / '" .. T.nt_text(1, 2, 8) .. "')")
  check(T.palette(0) == 0x0f, "the briefing has a black background")
  local left = u16("time_left")
  wait(120)
  check(u8("game_state") == STATE.BRIEF_ROOM and u16("time_left") == left, "the room briefing waits and the clock stands still")
  check(T.start_room(), "A on the room briefing starts the room")
  wait(3)
  check(T.palette(0) == 0x0f, "a room has a black background (background colour " .. string.format("%02x", T.palette(0)) .. ")")
  check(T.nt_text(1, 1, 25) == T.nt_text(1, 1, 5) .. T.nt_text(6, 1, 5) .. "  YEAR 1990  X" .. T.nt_text(25, 1, 1),
        "the HUD shows the room's year, 1990 (found '" .. T.nt_text(1, 1, 25) .. "')")
  check(T.nt_text(1, 2, 8) == "HACK 0/2", "the HUD shows the terminals to hack")
  T.shot("warp-room")
end

T.run(body, 16000)
