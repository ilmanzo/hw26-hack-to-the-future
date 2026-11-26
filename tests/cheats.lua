-- The development cheats of src/tuning.h do what their switches say, for Mesen2 (--testRunner).
-- DEV_LEVEL_SELECT and DEV_INVULNERABLE are build options: this test follows whichever way the ROM
-- was built, so it also proves that a release build (both 0) has no cheat in it.
local T = dofile((os.getenv("ROOT") or ".") .. "/tests/lib.lua")
local u8, u16, poke, check, wait, press, wait_until, tuning, STATE = T.u8, T.u16, T.poke, T.check, T.wait, T.press, T.wait_until, T.tuning, T.STATE
local GROUND_Y, OBS_STAND_PX, BUG_H, FP_ONE, ROOM_DRONE_Y, ABOVE_DRONE_PX, OFFSCREEN_Y, BOOT_FRAMES, REACT_FRAMES = T.GROUND_Y, T.OBS_STAND_PX, T.BUG_H, T.FP_ONE, T.ROOM_DRONE_Y, T.ABOVE_DRONE_PX, T.OAM_Y_HIDDEN, T.BOOT_FRAMES, T.REACT_FRAMES

-- The map's cheat hint (src/map.c): centred on this row of the 32-column screen.
local HINT, HINT_ROW, SCREEN_COLS = "LEFT/RIGHT: PICK A LEVEL", 26, 32
local HINT_COL = (SCREEN_COLS - #HINT) // 2

-- The race (see tests/sprites.lua): an obstacle on Geeko's lane at the start; his speed is set well above MPH_START.
local BUG_Y = GROUND_Y - OBS_STAND_PX
local MPH_ABOVE_START = 30                  -- a hit never takes the speed below MPH_START

-- The sprite RAM: slot 0 is Geeko in the race; y 240 or more is off screen.
local GEEKO_SLOT_Y = 0

-- Frames to wait or to sample, and what the checks allow.
local TAP_FRAMES = 2                        -- a button held long enough to register
local BLINK_FRAMES = 40                     -- frames over which Geeko's blinking is counted
local BLINK_MIN, BLINK_MAX = 12, 28         -- frames he is drawn out of BLINK_FRAMES
local NEVER_RUNS_OUT_FRAMES = 150           -- invulnerability must last this long
local DRONE_FRAMES = 10                     -- frames Geeko stands in the drone
local CLOCK_SLACK_FRAMES = 4                -- the clock may tick this much without a penalty (a hit costs seconds)
local DRONE_CLOCK_SLACK_FRAMES = 12         -- the same over DRONE_FRAMES
local INVULN_MARGIN_FRAMES = 5              -- on top of INVULN_FRAMES, before it has run out
local MAX_RUN_FRAMES = 3000

local function blinking(frames)      -- frames (out of n) in which Geeko's sprites are drawn
  local drawn = 0
  for _ = 1, frames do
    if emu.read(GEEKO_SLOT_Y, T.OAM) < OFFSCREEN_Y then drawn = drawn + 1 end
    wait(1)
  end
  return drawn
end

local function body()
  wait(BOOT_FRAMES)

  -- Level select: LEFT/RIGHT and SELECT on the map.
  check(T.open_map(), "open the map")
  press({right = true}, TAP_FRAMES); wait(REACT_FRAMES)
  if tuning("DEV_LEVEL_SELECT") == 1 then
    check(u8("epoch") == 1, "level select ON: RIGHT picks the next level")
    check(T.nt_text(HINT_COL, HINT_ROW, #HINT) == HINT, "level select ON: the map shows the keys")
  else
    check(u8("epoch") == 0, "level select OFF: RIGHT does nothing")
    check(T.nt_text(HINT_COL, HINT_ROW, #HINT) ~= HINT, "level select OFF: no hint on the map")
    press({select = true}, TAP_FRAMES); wait(REACT_FRAMES)
    check(u8("game_state") == STATE.MAP, "level select OFF: SELECT does not start a room")
  end

  -- Invulnerability: nothing hits Geeko, who blinks all the time.
  T.poke(T.sym.game_state, STATE.TITLE)
  check(T.start_game(), "start a game")
  local M0 = T.tuning("MPH_START") + MPH_ABOVE_START
  poke(T.sym.mph, M0)
  local t0 = u16("time_left")
  T.plant(T.OBS_BUG, BUG_Y, BUG_H)
  if tuning("DEV_INVULNERABLE") == 1 then
    check(u8("mph") == M0 and t0 - u16("time_left") <= CLOCK_SLACK_FRAMES, "invulnerability ON: an obstacle on Geeko does nothing")
    local zero = false
    for _ = 1, NEVER_RUNS_OUT_FRAMES do if u8("invuln") == 0 then zero = true end; wait(1) end
    check(not zero, "invulnerability ON: it never runs out")
    local drawn = blinking(BLINK_FRAMES)
    check(drawn >= BLINK_MIN and drawn <= BLINK_MAX, "invulnerability ON: Geeko blinks (drawn in " .. drawn .. " of " .. BLINK_FRAMES .. " frames)")
    if tuning("DEV_LEVEL_SELECT") == 1 then
      check(T.enter_room(), "enter room 1")
      T.geeko("room_geeko").teleport(T.foe_x(T.FLOOR_DRONE) / FP_ONE, ROOM_DRONE_Y - ABOVE_DRONE_PX)
      t0 = u16("time_left")
      wait(DRONE_FRAMES)
      check(t0 - u16("time_left") <= DRONE_CLOCK_SLACK_FRAMES, "invulnerability ON: the drone costs no time")
    end
  else
    check(u8("mph") == M0 - T.tuning("CRASH_MPH_LOSS"), "invulnerability OFF: a hit costs 10 MPH (mph " .. u8("mph") .. ")")
    wait(tuning("INVULN_FRAMES") + INVULN_MARGIN_FRAMES)
    check(u8("invuln") == 0, "invulnerability OFF: it runs out")
  end
end

T.run(body, MAX_RUN_FRAMES)
