-- Headless test of the time map for Mesen2 (--testRunner). Run with `make test`.
-- The map is shown before each level: the eras on a line, finished ones green, Geeko blinking over the
-- next one; A or Start skips it after MAP_SKIP_FRAMES, otherwise it ends by itself after MAP_FRAMES.
-- Then the briefing (what the level asks, controls, points, penalties) waits for A or Start.
local T = dofile((os.getenv("ROOT") or ".") .. "/tests/lib.lua")
local u8, check, wait, press, wait_until, tuning, STATE = T.u8, T.check, T.wait, T.press, T.wait_until, T.tuning, T.STATE
local NODE_COL = {4, 10, 16, 22, 28}
local NODE_ROW = 10

-- Frames (out of n) in which a sprite stands above node i (Geeko's x is the node's column x 8).
local function geeko_frames_over(i, n)
  local seen = 0
  for _ = 1, n do
    for s = 1, 63 do
      if emu.read(s * 4 + 3, T.OAM) == NODE_COL[i] * 8 and emu.read(s * 4, T.OAM) < 240 then seen = seen + 1; break end
    end
    wait(1)
  end
  return seen
end

local function nodes() -- the first tile of every node: 0xa8 waiting, 0xac done, 0xb0 the boss
  local t = {}
  for i = 1, 5 do t[i] = string.format("%02x", T.nt_tile(NODE_COL[i], NODE_ROW)) end
  return table.concat(t, " ")
end

local function body()
  if not T.needs("DEV_LEVEL_SELECT", 1) then return end
  wait(30)
  press({start = true}, 3)
  check(wait_until(function() return u8("game_state") == STATE.MAP end, 10), "Start on the title screen shows the time map")
  wait(3)
  check(T.nt_text(12, 5, 8) == "TIME MAP" and T.nt_text(11, 17, 9) == "NEXT STOP", "the map has its title and caption")
  check(T.nt_text(3, 13, 4) == "1990" and T.nt_text(27, 13, 4) == "2054", "the eras are labelled with their years")
  check(T.nt_text(11, 19, 9) == "UNIX LABS", "the next stop is named (found '" .. T.nt_text(11, 19, 9) .. "')")
  check(nodes() == "a8 a8 a8 a8 b0", "no era done yet, the boss at the end (" .. nodes() .. ")")
  check(T.palette(0) == 0x0f, "the map has a black background")
  check(T.nt_text(1, 1, 25) == T.full_clock() .. "  YEAR 1985  X1", "the HUD stays on the map (found '" .. T.nt_text(1, 1, 25) .. "')")
  T.shot("map")

  local on = geeko_frames_over(1, 32)
  check(on >= 12 and on <= 20, "Geeko blinks over the first era (visible in " .. on .. " of 32 frames)")
  check(u8("game_state") == STATE.MAP, "still on the map")
  press({a = true}, 2)
  check(wait_until(function() return u8("game_state") == STATE.BRIEF_RACE end, 10), "A skips the map after the minimum time and shows the street briefing")
  wait(3)

  -- The street briefing: the level, the goal, the controls, the points and penalties (numbers from
  -- tuning.h), the HUD; the clock stands still and nothing ends it but A or Start.
  local function n(name) return tostring(tuning(name)) end
  local function line(row, text) return T.nt_text(2, row, #text) == text end
  check(T.nt_text(8, 4, 15) == "LEVEL 1: STREET", "the briefing names the level and the part (found '" .. T.nt_text(8, 4, 15) .. "')")
  check(line(7, "REACH " .. n("MPH_WARP") .. " MPH TO TIME WARP"), "the briefing gives the race goal (found '" .. T.nt_text(2, 7, 26) .. "')")
  check(line(9, "UP/DOWN: CHANGE LANE") and line(10, "A: JUMP    B: DUCK") and line(11, "HOLD RIGHT: GO FASTER"), "the briefing lists the race controls")
  local crash = "CRASH: -" .. n("CRASH_MPH_LOSS") .. " MPH, -" .. n("HIT_TIME_PENALTY_S") .. " SEC"
  check(line(13, crash), "the briefing gives the crash penalty (found '" .. T.nt_text(2, 13, #crash) .. "')")
  check(line(15, "DODGE: +" .. n("DODGE_POINTS") .. " PTS EACH") and line(16, "KEEP DODGING: SCORE UP TO X" .. n("MULT_MAX")), "the briefing gives the dodge points")
  check(not T.on_screen("TERMINAL") and not T.on_screen("GATE"), "the room's instructions are not on it")
  check(T.nt_text(8, 25, 16) == "PRESS A OR START", "the briefing says how to begin")
  check(T.blank_glyphs() == "", "every character of the briefing has a glyph (blank: '" .. T.blank_glyphs() .. "')")
  check(T.nt_text(1, 1, 25) == T.full_clock() .. "  YEAR 1985  X1", "the HUD stays on the briefing (found '" .. T.nt_text(1, 1, 25) .. "')")
  check(T.max_sprites_per_scanline() == 0, "no sprites on the briefing")
  T.shot("brief")
  local left = T.u16("time_left")
  wait(tuning("MAP_FRAMES") + 60)
  check(u8("game_state") == STATE.BRIEF_RACE and T.u16("time_left") == left, "the briefing does not time out and the clock stands still")
  press({start = true}, 2)
  check(wait_until(function() return u8("game_state") == STATE.PLAYING end, 10), "Start on the briefing begins the race")
  wait(5)

  -- A pressed too early is ignored: the map is still there after 10 frames.
  T.poke(T.sym.game_state, STATE.TITLE)
  press({start = true}, 3)
  wait_until(function() return u8("game_state") == STATE.MAP end, 10)
  press({a = true}, 2)
  check(u8("game_state") == STATE.MAP, "A in the first frames does not skip the map")
  -- and without any input the map ends by itself after MAP_FRAMES
  check(wait_until(function() return u8("game_state") == STATE.BRIEF_RACE end, tuning("MAP_FRAMES") + 5), "the map ends by itself and the street briefing shows")
  check(T.start_race(), "A on the briefing begins the race")

  -- After a room the next era is up: the first one is green, Geeko blinks over the second.
  check(T.enter_room(), "enter room 1")
  T.finish_room()
  press({a = true}, 2)
  check(wait_until(function() return u8("game_state") == STATE.MAP end, 10), "the result card leads to the map")
  wait(3)
  check(nodes() == "ac a8 a8 a8 b0", "the first era is done (" .. nodes() .. ")")
  check(T.nt_text(8, 19, 15) == " DOT-COM FARM  ", "the next stop is the 2000 era")
  check(geeko_frames_over(2, 32) >= 12, "Geeko blinks over the second era")
  T.shot("map-2")

  -- The boss has no race: its map leads to the briefing of its room, and the game ends with TO BE CONTINUED after the
  -- room, with score and rank.
  check(T.enter_room(), "enter room 1 again")
  T.poke(T.sym.epoch, 3)
  T.finish_room()
  press({a = true}, 2)
  check(wait_until(function() return u8("game_state") == STATE.MAP end, 10), "the last room leads to the map")
  wait(3)
  check(nodes() == "ac ac ac a8 b0" or nodes() == "ac ac ac ac b0", "three eras done (" .. nodes() .. ")")
  check(T.nt_text(9, 19, 13) == "THE MAINFRAME" and geeko_frames_over(5, 32) >= 12, "Geeko blinks over the boss")
  check(wait_until(function() return u8("game_state") == STATE.BRIEF_ROOM end, tuning("MAP_FRAMES") + 5), "the boss map leads to the room briefing, not a race")
  check(T.start_room(), "A on the briefing starts the boss room")
  wait(3)
  check(T.nt_text(1, 1, 25):find("YEAR 2020", 1, true) ~= nil, "the boss room is in 2020 (found '" .. T.nt_text(1, 1, 25) .. "')")
  check(T.finish_boss(), "the boss room ends at its gate once the boss is beaten (tests/boss.lua plays the fight)")
  press({a = true}, 2)
  check(wait_until(function() return u8("game_state") == STATE.GAMEOVER end, 10), "the result card after the boss ends the game")
  wait(3)
  check(T.nt_text(8, 6, 15) == "TO BE CONTINUED", "the ending says TO BE CONTINUED")
  check(T.nt_text(7, 9, 5) == "RANK ", "the ending shows the rank")
  T.shot("ending")
  press({a = true}, 2)
  check(wait_until(function() return u8("game_state") == STATE.MAP end, 10) and u8("epoch") == 0, "A starts a new game at the first era")

  -- The level-select cheat (DEV_LEVEL_SELECT): LEFT/RIGHT pick a level, A races it, SELECT enters its room.
  check(T.open_map(), "open the map for the cheat")
  check(T.nt_text(4, 26, 24) == "LEFT/RIGHT: PICK A LEVEL", "the map shows the cheat's keys")
  press({right = true}, 2); wait(3)
  check(u8("epoch") == 1 and nodes() == "ac a8 a8 a8 b0", "RIGHT picks the second era (" .. nodes() .. ")")
  check(T.nt_text(8, 19, 15) == " DOT-COM FARM  ", "the caption follows (found '" .. T.nt_text(8, 19, 15) .. "')")
  check(geeko_frames_over(2, 32) >= 12, "Geeko blinks over the picked era")
  for _ = 1, 4 do press({right = true}, 2); wait(3) end
  check(u8("epoch") == 4 and nodes() == "ac ac ac ac b0", "RIGHT stops at the boss (epoch " .. u8("epoch") .. ")")
  press({left = true}, 2); wait(3)
  press({left = true}, 2); wait(3)
  check(u8("epoch") == 2 and nodes() == "ac ac a8 a8 b0", "LEFT goes back (" .. nodes() .. ")")
  check(wait_until(function() return u8("game_state") ~= STATE.MAP end, tuning("MAP_FRAMES") + 20) == false, "a picked level does not time out")
  T.shot("map-pick")
  press({a = true}, 2)
  check(wait_until(function() return u8("game_state") == STATE.BRIEF_RACE end, 10), "A shows the street briefing of the picked era")
  wait(3)
  check(T.nt_text(8, 4, 15) == "LEVEL 3: STREET", "the briefing is the picked level's (found '" .. T.nt_text(8, 4, 15) .. "')")
  check(T.start_race(), "A on the briefing races the picked era")
  wait(3)
  check(T.nt_text(1, 1, 25) == "TIME " .. T.nt_text(6, 1, 5) .. "  YEAR 2000  X1", "the race is in the era's year (found '" .. T.nt_text(1, 1, 25) .. "')")
  -- The street changes colour with the era: the same picture, four palettes (race_bg_palette in src/palettes.h).
  local seen = {}
  for era = 0, 3 do
    check(T.open_map(), "open the map for the street of era " .. era)
    for _ = 1, era do press({right = true}, 2); wait(3) end
    wait(tuning("MAP_SKIP_FRAMES") + 2)
    press({a = true}, 2)
    check(T.start_race(), "race of era " .. era)
    wait(5)
    local pal = {}
    for i = 0, 15 do pal[#pal + 1] = string.format("%02x", T.palette(i)) end
    seen[era] = table.concat(pal, " ")
    check(T.palette(0) == 0x0f and T.palette(3) == 0x30, "the street of era " .. era .. " keeps the black backdrop and the white text (" .. seen[era] .. ")")
    T.shot("street-" .. era)
  end
  local distinct = {}
  for era = 0, 3 do distinct[seen[era]] = true end
  local n_distinct = 0
  for _ in pairs(distinct) do n_distinct = n_distinct + 1 end
  check(n_distinct == 4, "each era has its own street colours (" .. n_distinct .. " different of 4)")

  -- SELECT on the map shows the room briefing (the warp's is checked in smoke.lua); A starts the room.
  check(T.open_map(), "open the map for the room briefing")
  press({right = true}, 2); wait(3)
  press({select = true}, 2)
  check(wait_until(function() return u8("game_state") == STATE.BRIEF_ROOM end, 10), "SELECT shows the room briefing")
  wait(3)
  check(T.nt_text(9, 4, 13) == "LEVEL 2: ROOM", "the room briefing names the level (found '" .. T.nt_text(9, 4, 13) .. "')")
  check(line(7, "HACK ALL TERMINALS") and line(8, "THEN REACH THE OPEN GATE"), "the room briefing gives the goal")
  check(line(10, "D-PAD: RUN    A: JUMP") and line(11, "STAND AT A TERMINAL AND") and line(12, "HOLD B TO HACK IT"), "the room briefing lists the controls")
  local hacked = "HACKED: +" .. n("TERMINAL_POINTS") .. " PTS, +" .. n("HACK_TIME_BONUS_S") .. " SEC"
  check(line(14, hacked) and line(15, "CLEAN ROOM: +" .. n("CLEAN_ROOM_POINTS") .. " PTS") and line(16, "FOE HIT: -" .. n("ROOM_HIT_TIME_PENALTY_S") .. " SEC, NO BONUS"), "the room briefing gives the points and the penalty (found '" .. T.nt_text(2, 14, #hacked) .. "')")
  check(not T.on_screen("LANE") and not T.on_screen("CRASH") and not T.on_screen("DODGE"), "the street's instructions are not on it")
  check(T.blank_glyphs() == "", "every character of the room briefing has a glyph (blank: '" .. T.blank_glyphs() .. "')")
  check(T.nt_text(1, 1, 25):find("YEAR 2000", 1, true) ~= nil and T.nt_text(1, 2, 5) == "HACK ", "the HUD is the room's, in 2000 (found '" .. T.nt_text(1, 1, 25) .. "')")
  T.shot("brief-room")
  check(T.start_room(), "A on the room briefing starts the room")
  check(T.enter_room(3), "SELECT enters the room of the fourth era")
  wait(3)
  check(u8("epoch") == 3 and T.nt_text(1, 1, 25) == T.full_clock() .. "  YEAR 2020  X1", "room of 2020 (found '" .. T.nt_text(1, 1, 25) .. "')")
  check(T.open_map(), "open the map again")
  for _ = 1, 4 do press({right = true}, 2); wait(3) end
  press({select = true}, 2)
  check(T.start_room(), "SELECT on the boss map enters the boss room")
end

T.run(body, 4000)
