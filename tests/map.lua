-- Headless test of the time map for Mesen2 (--testRunner). Run with `make test`.
-- The map is shown before each level: the eras on a line, finished ones green, Geeko blinking over the
-- next one; A or Start skips it after MAP_SKIP_FRAMES, otherwise it ends by itself after MAP_FRAMES.
-- Then the briefing (what the level asks, controls, points, penalties) waits for A or Start.
local T = dofile((os.getenv("ROOT") or ".") .. "/tests/lib.lua")
local u8, check, wait, press, wait_until, tuning, STATE = T.import("u8 check wait press wait_until tuning STATE")
local TILE_PX, HUD_COL, HUD_BAR_ROW, OAM_X, BOOT_FRAMES, REACT_FRAMES, STATE_FRAMES = T.import("TILE_PX HUD_COL HUD_BAR_ROW OAM_X BOOT_FRAMES REACT_FRAMES STATE_FRAMES")
local OFFSCREEN_Y = T.OAM_Y_HIDDEN

-- The map (src/map.c): five era nodes on one row. Eras count from 0, nodes from 1.
local NODE_COL = {4, 10, 16, 22, 28}
local NODE_ROW = 10
local NODES = #NODE_COL
local BOSS_NODE = NODES                  -- the last node is the boss's
local BOSS_EPOCH = NODES - 1
local LAST_ROOM_ERA = BOSS_EPOCH - 1     -- the last era before the boss
local STREET_ERAS = 4                    -- eras that have a race (the boss has none)
local NODE_WAITING, NODE_DONE, NODE_BOSS = "a8", "ac", "b0"   -- the first tile of a node, as hex
local SCREEN_COLS = 32
local TITLE_ROW, CAPTION_ROW, STOP_ROW = 5, 17, 19   -- "TIME MAP", "NEXT STOP" and the era's name: all centred
local FIRST_YEAR, LAST_YEAR = "1990", "2054"      -- the labels of the first and the last node
local PICKED_ERA = 2                                -- the era the picker is moved to (RIGHT twice)
local YEAR_ROW = 13                                  -- the years, one tile left of the first and the last node
local HINT_ROW, HINT = 26, "LEFT/RIGHT: PICK A LEVEL"   -- the level-select cheat's keys, centred

-- The HUD and the briefings, in tiles.
local HUD_ROW, HUD_LEN = 1, 25
local HUD_TIME_COL, HUD_TIME_LEN = 6, 5
local HUD_BAR_LABEL = "HACK "        -- the room's bar starts with this
local BRIEF_TITLE_ROW, BRIEF_PRESS_ROW = 4, 25       -- the level's name and "PRESS A OR START": centred
local BRIEF_TEXT_COL, BRIEF_WIDTH = 2, 26            -- the other lines are left-aligned; the widest fits BRIEF_WIDTH
local RACE_GOAL_ROW, RACE_CONTROLS_ROW, RACE_CRASH_ROW, RACE_POINTS_ROW = 7, 9, 13, 15
local ROOM_GOAL_ROW, ROOM_CONTROLS_ROW, ROOM_POINTS_ROW = 7, 10, 14
local TITLE_ART_COL, TITLE_ART_ROW = 20, 4
local ENDING_TITLE_COL, ENDING_TITLE_ROW = 1, 6
local ENDING_RANK_COL, ENDING_RANK_ROW = 1, 9

-- The sprite RAM: 4 bytes per sprite (y, tile, attributes, x); a sprite with y 240 or more is off the screen.
local OAM_SLOTS, OAM_SLOT_BYTES, OAM_Y = 64, 4, 0

-- The palette: 16 background entries; 0 (backdrop) and 3 (text) are the same in every era.
local PALETTE_ENTRIES, BACKDROP_ENTRY, TEXT_ENTRY = 16, 0, 3
local BLACK, WHITE = 0x0f, 0x30

-- Frames to wait.
local TAP_FRAMES = 2                  -- a button held long enough to register
local START_TAP_FRAMES = 3            -- START held to leave the title screen
local SETTLE_FRAMES = 5
local MAP_END_MARGIN = 5              -- on top of MAP_FRAMES, until the map has ended by itself
local MAP_PICK_MARGIN = 20            -- on top of MAP_FRAMES, a picked level must still be on the map
local BRIEF_HOLD_EXTRA = 60           -- on top of MAP_FRAMES, the briefing must still be there
local SKIP_MARGIN = 2                 -- on top of MAP_SKIP_FRAMES, A skips the map
local BLINK_WINDOW = 32               -- frames over which Geeko's blinking is counted
local BLINK_MIN, BLINK_MAX = 12, 20   -- frames he is drawn over a node, out of BLINK_WINDOW
local MAX_RUN_FRAMES = 8000     -- whole run: every map wait is MAP_SKIP_FRAMES or MAP_FRAMES long

local function centred(len) return (SCREEN_COLS - len) // 2 end
local function at_centre(row, len) return T.nt_text(centred(len), row, len) end
local function hud() return T.nt_text(HUD_COL, HUD_ROW, HUD_LEN) end
local function reach(state, frames) return wait_until(function() return u8("game_state") == state end, frames or STATE_FRAMES) end
local function tap(button) press({[button] = true}, TAP_FRAMES); wait(REACT_FRAMES) end

-- Frames (out of n) in which a sprite stands above node i (Geeko's x is the node's column x 8).
local function geeko_frames_over(i, n)
  local seen = 0
  for _ = 1, n do
    for s = 1, OAM_SLOTS - 1 do
      if emu.read(s * OAM_SLOT_BYTES + OAM_X, T.OAM) == NODE_COL[i] * TILE_PX and emu.read(s * OAM_SLOT_BYTES + OAM_Y, T.OAM) < OFFSCREEN_Y then seen = seen + 1; break end
    end
    wait(1)
  end
  return seen
end

local function nodes() -- the first tile of every node: waiting, done or the boss
  local t = {}
  for i = 1, NODES do t[i] = string.format("%02x", T.nt_tile(NODE_COL[i], NODE_ROW)) end
  return table.concat(t, " ")
end
-- What nodes() shows when `done` eras are finished.
local function nodes_after(done)
  local t = {}
  for i = 1, NODES - 1 do t[i] = i <= done and NODE_DONE or NODE_WAITING end
  t[NODES] = NODE_BOSS
  return table.concat(t, " ")
end

local function body()
  if not T.needs("DEV_LEVEL_SELECT", 1) then return end
  wait(BOOT_FRAMES)
  press({start = true}, START_TAP_FRAMES)
  check(reach(STATE.STORY), "Start on the title screen shows a story screen")
  check(T.skip_story(), "the story screens advance")
  check(reach(STATE.MAP), "the story leads to the time map")
  wait(REACT_FRAMES)
  check(at_centre(TITLE_ROW, #"TIME MAP") == "TIME MAP" and at_centre(CAPTION_ROW, #"NEXT STOP") == "NEXT STOP", "the map has its title and caption")
  check(T.nt_text(NODE_COL[1] - 1, YEAR_ROW, #FIRST_YEAR) == FIRST_YEAR and T.nt_text(NODE_COL[BOSS_NODE] - 1, YEAR_ROW, #LAST_YEAR) == LAST_YEAR, "the eras are labelled with their years")
  check(at_centre(STOP_ROW, #"UNIX LABS") == "UNIX LABS", "the next stop is named (found '" .. at_centre(STOP_ROW, #"UNIX LABS") .. "')")
  check(nodes() == nodes_after(0), "no era done yet, the boss at the end (" .. nodes() .. ")")
  check(T.palette(BACKDROP_ENTRY) == T.SCREEN_BACKDROP, "the map has the Hack Week teal background")
  check(hud() == T.full_clock() .. "  YEAR 1985  X1", "the HUD stays on the map (found '" .. hud() .. "')")
  T.shot("map")

  local on = geeko_frames_over(1, BLINK_WINDOW)
  check(on >= BLINK_MIN and on <= BLINK_MAX, "Geeko blinks over the first era (visible in " .. on .. " of 32 frames)")
  check(u8("game_state") == STATE.MAP, "still on the map")
  wait(tuning("MAP_SKIP_FRAMES") + SKIP_MARGIN)     -- A is ignored before that
  press({a = true}, TAP_FRAMES)
  check(reach(STATE.BRIEF_RACE), "A skips the map after the minimum time and shows the street briefing")
  wait(REACT_FRAMES)

  -- The street briefing: the level, the goal, the controls, the points and penalties (numbers from
  -- tuning.h), the HUD; the clock stands still and nothing ends it but A or Start.
  local function n(name) return tostring(tuning(name)) end
  local function line(row, text) return T.nt_text(BRIEF_TEXT_COL, row, #text) == text end
  check(at_centre(BRIEF_TITLE_ROW, #"LEVEL 1: STREET") == "LEVEL 1: STREET", "the briefing names the level and the part (found '" .. at_centre(BRIEF_TITLE_ROW, #"LEVEL 1: STREET") .. "')")
  check(line(RACE_GOAL_ROW, "REACH " .. n("MPH_WARP") .. " MPH TO TIME WARP"), "the briefing gives the race goal (found '" .. T.nt_text(BRIEF_TEXT_COL, RACE_GOAL_ROW, BRIEF_WIDTH) .. "')")
  check(line(RACE_CONTROLS_ROW, "UP/DOWN: CHANGE LANE") and line(RACE_CONTROLS_ROW + 1, "A: JUMP    B: DUCK") and line(RACE_CONTROLS_ROW + 2, "HOLD RIGHT: GO FASTER"), "the briefing lists the race controls")
  local crash = "CRASH: -" .. n("CRASH_MPH_LOSS") .. " MPH, -" .. n("HIT_TIME_PENALTY_S") .. " SEC"
  check(line(RACE_CRASH_ROW, crash), "the briefing gives the crash penalty (found '" .. T.nt_text(BRIEF_TEXT_COL, RACE_CRASH_ROW, #crash) .. "')")
  check(line(RACE_POINTS_ROW, "DODGE: +" .. n("DODGE_POINTS") .. " PTS EACH") and line(RACE_POINTS_ROW + 1, "KEEP DODGING: SCORE UP TO X" .. n("MULT_MAX")), "the briefing gives the dodge points")
  check(not T.on_screen("TERMINAL") and not T.on_screen("GATE"), "the room's instructions are not on it")
  check(at_centre(BRIEF_PRESS_ROW, #"PRESS A OR START") == "PRESS A OR START", "the briefing says how to begin")
  check(T.blank_glyphs() == "", "every character of the briefing has a glyph (blank: '" .. T.blank_glyphs() .. "')")
  check(hud() == T.full_clock() .. "  YEAR 1985  X1", "the HUD stays on the briefing (found '" .. hud() .. "')")
  check(T.max_sprites_per_scanline() == 0, "no sprites on the briefing")
  T.shot("brief")
  press({a = true}, TAP_FRAMES); wait(REACT_FRAMES)
  check(u8("game_state") == STATE.BRIEF_RACE, "A right after the briefing appears is ignored")
  local left = T.u16("time_left")
  wait(tuning("MAP_FRAMES") + BRIEF_HOLD_EXTRA)
  check(u8("game_state") == STATE.BRIEF_RACE and T.u16("time_left") == left, "the briefing does not time out and the clock stands still")
  press({start = true}, TAP_FRAMES)
  check(reach(STATE.RACE), "Start on the briefing begins the race")
  wait(SETTLE_FRAMES)

  -- A pressed too early is ignored: the map is still there after 10 frames.
  T.poke(T.sym.game_state, STATE.TITLE)
  press({start = true}, START_TAP_FRAMES)
  reach(STATE.STORY)
  T.skip_story()
  reach(STATE.MAP)
  press({a = true}, TAP_FRAMES)
  check(u8("game_state") == STATE.MAP, "A in the first frames does not skip the map")
  -- and without any input the map ends by itself after MAP_FRAMES
  check(reach(STATE.BRIEF_RACE, tuning("MAP_FRAMES") + MAP_END_MARGIN), "the map ends by itself and the street briefing shows")
  check(T.start_race(), "A on the briefing begins the race")

  -- After a room the next era is up: the first one is green, Geeko blinks over the second.
  check(T.enter_room(), "enter room 1")
  T.finish_room()
  press({a = true}, TAP_FRAMES)
  check(reach(STATE.STORY), "the result card leads to the next era's story screen")
  check(T.skip_story(), "the story screen advances")
  check(reach(STATE.MAP), "the result card leads to the map")
  wait(REACT_FRAMES)
  check(nodes() == nodes_after(1), "the first era is done (" .. nodes() .. ")")
  check(at_centre(STOP_ROW, #" DOT-COM FARM  ") == " DOT-COM FARM  ", "the next stop is the 2000 era")
  check(geeko_frames_over(PICKED_ERA, BLINK_WINDOW) >= BLINK_MIN, "Geeko blinks over the second era")
  T.shot("map-2")

  -- The boss has no race: its map leads to the briefing of its room, and the game ends with TO BE CONTINUED after the
  -- room, with score and rank.
  check(T.enter_room(), "enter room 1 again")
  T.poke(T.sym.epoch, LAST_ROOM_ERA)
  T.finish_room()
  press({a = true}, TAP_FRAMES)
  check(reach(STATE.STORY), "the last room leads to the boss's story screen")
  check(T.skip_story(), "the boss story advances")
  check(reach(STATE.MAP), "the last room leads to the map")
  wait(REACT_FRAMES)
  check(nodes() == nodes_after(LAST_ROOM_ERA) or nodes() == nodes_after(BOSS_EPOCH), "three eras done (" .. nodes() .. ")")
  check(at_centre(STOP_ROW, #"THE MAINFRAME") == "THE MAINFRAME" and geeko_frames_over(BOSS_NODE, BLINK_WINDOW) >= BLINK_MIN, "Geeko blinks over the boss")
  check(reach(STATE.BRIEF_ROOM, tuning("MAP_FRAMES") + MAP_END_MARGIN), "the boss map leads to the room briefing, not a race")
  check(T.start_room(), "A on the briefing starts the boss room")
  wait(REACT_FRAMES)
  check(hud():find("YEAR 2020", 1, true) ~= nil, "the boss room is in 2020 (found '" .. hud() .. "')")
  check(T.finish_boss(), "the boss room ends at its gate once the boss is beaten (tests/boss.lua plays the fight)")
  press({a = true}, TAP_FRAMES)
  check(reach(STATE.STORY), "the result card after the boss shows the ending story")
  wait(REACT_FRAMES)
  check(T.on_screen("TO BE CONTINUED."), "the ending story closes the story")
  check(T.skip_story(), "the ending story advances")
  check(reach(STATE.GAMEOVER), "the result card after the boss ends the game")
  wait(REACT_FRAMES)
  check(T.nt_text(ENDING_TITLE_COL, ENDING_TITLE_ROW, #"TO BE CONTINUED") == "TO BE CONTINUED", "the ending says TO BE CONTINUED")
  check(T.nt_text(ENDING_RANK_COL, ENDING_RANK_ROW, #"RANK ") == "RANK ", "the ending shows the rank")
  check(T.bg_hi_tile_from("assets/title.chr", 0) and T.nt_tile(TITLE_ART_COL, TITLE_ART_ROW + 1) ~= 0, "the ending shows the surfing Geeko picture")
  wait(REACT_FRAMES)   -- the frame the screen was drawn in may still show it blank
  T.shot("ending")
  press({a = true}, TAP_FRAMES)
  wait(REACT_FRAMES)
  check(u8("game_state") == STATE.GAMEOVER, "A does not restart the ending")
  wait(tuning("GAMEOVER_LOCK_FRAMES"))
  press({start = true}, TAP_FRAMES)
  reach(STATE.STORY)
  T.skip_story()
  check(reach(STATE.MAP) and u8("epoch") == 0, "Start after the ending's pause starts a new game at the first era")

  -- The level-select cheat (DEV_LEVEL_SELECT): LEFT/RIGHT pick a level, A races it, SELECT enters its room.
  check(T.open_map(), "open the map for the cheat")
  check(at_centre(HINT_ROW, #HINT) == HINT, "the map shows the cheat's keys")
  tap("right")
  check(u8("epoch") == 1 and nodes() == nodes_after(1), "RIGHT picks the second era (" .. nodes() .. ")")
  check(at_centre(STOP_ROW, #" DOT-COM FARM  ") == " DOT-COM FARM  ", "the caption follows (found '" .. at_centre(STOP_ROW, #" DOT-COM FARM  ") .. "')")
  check(geeko_frames_over(PICKED_ERA, BLINK_WINDOW) >= BLINK_MIN, "Geeko blinks over the picked era")
  for _ = 1, BOSS_EPOCH do tap("right") end    -- more than enough: it stops at the boss
  check(u8("epoch") == BOSS_EPOCH and nodes() == nodes_after(BOSS_EPOCH), "RIGHT stops at the boss (epoch " .. u8("epoch") .. ")")
  tap("left")
  tap("left")
  check(u8("epoch") == PICKED_ERA and nodes() == nodes_after(PICKED_ERA), "LEFT goes back (" .. nodes() .. ")")
  check(wait_until(function() return u8("game_state") ~= STATE.MAP end, tuning("MAP_FRAMES") + MAP_PICK_MARGIN) == false, "a picked level does not time out")
  T.shot("map-pick")
  press({a = true}, TAP_FRAMES)
  check(reach(STATE.BRIEF_RACE), "A shows the street briefing of the picked era")
  wait(REACT_FRAMES)
  check(at_centre(BRIEF_TITLE_ROW, #"LEVEL 3: STREET") == "LEVEL 3: STREET", "the briefing is the picked level's (found '" .. at_centre(BRIEF_TITLE_ROW, #"LEVEL 3: STREET") .. "')")
  check(T.start_race(), "A on the briefing races the picked era")
  wait(REACT_FRAMES)
  check(hud() == "TIME " .. T.nt_text(HUD_TIME_COL, HUD_ROW, HUD_TIME_LEN) .. "  YEAR 2000  X1", "the race is in the era's year (found '" .. hud() .. "')")
  -- The street changes colour with the era: the same picture, four palettes (race_bg_palette in src/palettes.h).
  local seen = {}
  for era = 0, STREET_ERAS - 1 do
    check(T.open_map(), "open the map for the street of era " .. era)
    for _ = 1, era do tap("right") end
    wait(tuning("MAP_SKIP_FRAMES") + SKIP_MARGIN)
    press({a = true}, TAP_FRAMES)
    check(T.start_race(), "race of era " .. era)
    wait(SETTLE_FRAMES)
    local pal = {}
    for i = 0, PALETTE_ENTRIES - 1 do pal[#pal + 1] = string.format("%02x", T.palette(i)) end
    seen[era] = table.concat(pal, " ")
    check(T.palette(BACKDROP_ENTRY) == BLACK and T.palette(TEXT_ENTRY) == WHITE, "the street of era " .. era .. " keeps the black backdrop and the white text (" .. seen[era] .. ")")
    T.shot("street-" .. era)
  end
  local distinct = {}
  for era = 0, STREET_ERAS - 1 do distinct[seen[era]] = true end
  local n_distinct = 0
  for _ in pairs(distinct) do n_distinct = n_distinct + 1 end
  check(n_distinct == STREET_ERAS, "each era has its own street colours (" .. n_distinct .. " different of 4)")

  -- SELECT on the map shows the room briefing (the warp's is checked in smoke.lua); A starts the room.
  check(T.open_map(), "open the map for the room briefing")
  tap("right")
  press({select = true}, TAP_FRAMES)
  check(reach(STATE.BRIEF_ROOM), "SELECT shows the room briefing")
  wait(REACT_FRAMES)
  check(at_centre(BRIEF_TITLE_ROW, #"LEVEL 2: ROOM") == "LEVEL 2: ROOM", "the room briefing names the level (found '" .. at_centre(BRIEF_TITLE_ROW, #"LEVEL 2: ROOM") .. "')")
  check(line(ROOM_GOAL_ROW, "HACK ALL TERMINALS") and line(ROOM_GOAL_ROW + 1, "THEN REACH THE OPEN GATE"), "the room briefing gives the goal")
  check(line(ROOM_CONTROLS_ROW, "D-PAD: RUN    A: JUMP") and line(ROOM_CONTROLS_ROW + 1, "STAND AT A TERMINAL AND") and line(ROOM_CONTROLS_ROW + 2, "HOLD B TO HACK IT"), "the room briefing lists the controls")
  local hacked = "HACKED: +" .. n("TERMINAL_POINTS") .. " PTS, +" .. n("HACK_TIME_BONUS_S") .. " SEC"
  check(line(ROOM_POINTS_ROW, hacked) and line(ROOM_POINTS_ROW + 1, "CLEAN ROOM: +" .. n("CLEAN_ROOM_POINTS") .. " PTS") and line(ROOM_POINTS_ROW + 2, "FOE HIT: -" .. n("ROOM_HIT_TIME_PENALTY_S") .. " SEC, NO BONUS"), "the room briefing gives the points and the penalty (found '" .. T.nt_text(BRIEF_TEXT_COL, ROOM_POINTS_ROW, #hacked) .. "')")
  check(not T.on_screen("LANE") and not T.on_screen("CRASH") and not T.on_screen("DODGE"), "the street's instructions are not on it")
  check(T.blank_glyphs() == "", "every character of the room briefing has a glyph (blank: '" .. T.blank_glyphs() .. "')")
  check(hud():find("YEAR 2000", 1, true) ~= nil and T.nt_text(HUD_COL, HUD_BAR_ROW, #HUD_BAR_LABEL) == HUD_BAR_LABEL, "the HUD is the room's, in 2000 (found '" .. hud() .. "')")
  T.shot("brief-room")
  check(T.start_room(), "A on the room briefing starts the room")
  check(T.enter_room(LAST_ROOM_ERA), "SELECT enters the room of the fourth era")
  wait(REACT_FRAMES)
  check(u8("epoch") == LAST_ROOM_ERA and hud() == T.full_clock() .. "  YEAR 2020  X1", "room of 2020 (found '" .. hud() .. "')")
  check(T.open_map(), "open the map again")
  for _ = 1, BOSS_EPOCH do tap("right") end
  press({select = true}, TAP_FRAMES)
  check(T.start_room(), "SELECT on the boss map enters the boss room")
end

T.run(body, MAX_RUN_FRAMES)
