-- Headless test of pause functionality for Mesen2 (--testRunner). Run with `make test`.
-- Tests Start pausing in both the race and a room: HUD row 2 shows the pause banner,
-- music is paused (one confirmation beep sounds), input is ignored, and clock/movement freeze.
-- Unpausing restores HUD row 2 text and score digits, resumes music, and continues game execution.
local T = dofile((os.getenv("ROOT") or ".") .. "/tests/lib.lua")
local sym, u8, u16, check = T.import("sym u8 u16 check")
local wait, press, wait_until, tuning, STATE = T.import("wait press wait_until tuning STATE")
local BOOT_FRAMES, REACT_FRAMES = T.BOOT_FRAMES, T.REACT_FRAMES

local PAUSE_TEXT = "PAUSED: PRESS START TO RESUME"
local PAUSE_COL, PAUSE_ROW = 1, 2
local PAUSE_LEN = #PAUSE_TEXT

local HUD_LABEL_COL, HUD_LABEL_ROW = 1, 2
local RACE_LABEL = "SPD:"
local ROOM_LABEL = "HACK"

local SCORE_COL, SCORE_ROW, SCORE_DIGITS = 16, 2, 5

local TAP_FRAMES = 2
local RELEASE_WAIT_FRAMES = 3
local SETTLE_FRAMES = 10
local HOLD_PAUSED_FRAMES = 60
local HOLD_RESUME_FRAMES = 30
local MUSIC_RESUME_FRAMES = 30
local MAP_SKIP_MARGIN = 2
local SCORE_POKE, MPH_POKE, MPH_COL = 1234, 33, 5
local MAX_RUN_FRAMES = 8000
local SHAKE_BLINK_INVULN = 95        -- shakes (bits 0, 1; above 60) and blinks out (bit 2), but past the race's crash pose (above 100)
local SHAKE_WATCH_FRAMES = 8          -- the shake offsets change every few frames (invuln bits)

local room_hero = T.geeko("room_geeko")

local function enter_level(level)
  wait(RELEASE_WAIT_FRAMES)
  if not T.open_map() then return false end
  if level == "race" then
    wait(tuning("MAP_SKIP_FRAMES") + MAP_SKIP_MARGIN)
    press({a = true}, TAP_FRAMES)
    return T.start_race()
  elseif level == "room" then
    press({select = true}, TAP_FRAMES)
    return T.start_room()
  end
  return false
end

local function check_pause(level)
  -- Step 1: start level, wait to settle, snapshot state, verify row 2 label.
  check(enter_level(level), level .. ": enter level")
  wait(SETTLE_FRAMES)

  local expected_state = level == "race" and STATE.RACE or STATE.ROOM
  local expected_label = level == "race" and RACE_LABEL or ROOM_LABEL

  check(u8("game_state") == expected_state, level .. ": state is " .. level)
  local label = T.nt_text(HUD_LABEL_COL, HUD_LABEL_ROW, #expected_label)
  check(label == expected_label, level .. ": row 2 text starts with " .. expected_label .. " (found '" .. label .. "')")

  T.poke16("score", SCORE_POKE)      -- not what the static HUD text shows: the resume must redraw it
  if level == "race" then T.poke(T.sym.mph, MPH_POKE) end
  wait(REACT_FRAMES)
  local snap_time = u16("time_left")
  local snap_scroll = level == "race" and u16("scroll_x") or nil
  local snap_mph = level == "race" and u8("mph") or nil
  local snap_x = level == "room" and room_hero.x() or nil

  -- Step 2: tap Start, check confirmation beep, pause text, and state unchanged.
  press({start = true}, TAP_FRAMES)
  wait(REACT_FRAMES)
  check(T.sounding() ~= "", level .. ": confirmation beep sounds on pause (sounding: '" .. T.sounding() .. "')")
  local pause_banner = T.nt_text(PAUSE_COL, PAUSE_ROW, PAUSE_LEN)
  check(pause_banner == PAUSE_TEXT, level .. ": row 2 shows '" .. PAUSE_TEXT .. "' (found '" .. pause_banner .. "')")
  check(u8("game_state") == expected_state, level .. ": game_state unchanged while paused")

  -- Step 3: hold RIGHT (and A in race) 60 frames; check silence and frozen state.
  T.hold(level == "race" and {right = true, a = true} or {right = true})
  wait(HOLD_PAUSED_FRAMES)
  T.hold({})

  check(T.sounding() == "", level .. ": silence while paused (music paused, beep finished; sounding: '" .. T.sounding() .. "')")
  check(u16("time_left") == snap_time, level .. ": clock frozen while paused (" .. u16("time_left") .. " == " .. snap_time .. ")")
  if level == "race" then
    check(u16("scroll_x") == snap_scroll, level .. ": scroll_x frozen while paused (" .. u16("scroll_x") .. " == " .. snap_scroll .. ")")
    check(u8("mph") == snap_mph, level .. ": mph frozen while paused (" .. u8("mph") .. " == " .. snap_mph .. ")")
  else
    check(room_hero.x() == snap_x, level .. ": hero x frozen while paused (" .. room_hero.x() .. " == " .. snap_x .. ")")
  end
  check(u8("game_state") == expected_state, level .. ": game_state still " .. level .. " (no game over)")

  -- Step 4: tap Start to unpause, check unpause beep, music resumes, row 2 restored with digits.
  wait(RELEASE_WAIT_FRAMES)
  press({start = true}, TAP_FRAMES)
  wait(REACT_FRAMES)
  check(T.sounding() ~= "", level .. ": unpause confirmation beep sounds (sounding: '" .. T.sounding() .. "')")

  wait(MUSIC_RESUME_FRAMES)
  check(T.sounding() ~= "", level .. ": music sounds after unpause (sounding: '" .. T.sounding() .. "')")

  local restored_banner = T.nt_text(PAUSE_COL, PAUSE_ROW, PAUSE_LEN)
  check(restored_banner ~= PAUSE_TEXT, level .. ": row 2 text no longer paused")
  local restored_label = T.nt_text(HUD_LABEL_COL, HUD_LABEL_ROW, #expected_label)
  check(restored_label == expected_label, level .. ": row 2 text restored to " .. expected_label .. " (found '" .. restored_label .. "')")

  local score_text = T.nt_text(SCORE_COL, SCORE_ROW, SCORE_DIGITS)
  check(tonumber(score_text) and tonumber(score_text) >= SCORE_POKE, level .. ": score digits redrawn after resume (found '" .. score_text .. "')")
  if level == "race" then
    local spd = tonumber(T.nt_text(MPH_COL, SCORE_ROW, 2))
    check(spd and math.abs(spd - u8("mph")) <= 2 and spd ~= 20, level .. ": speed digits redrawn after resume (found " .. tostring(spd) .. ", mph " .. u8("mph") .. ")")
  end

  -- Step 5: hold RIGHT 30 frames; position advances and clock ticks down.
  local mid_time = u16("time_left")
  local mid_scroll = level == "race" and u16("scroll_x") or nil
  local mid_x = level == "room" and room_hero.x() or nil

  T.hold({right = true})
  wait(HOLD_RESUME_FRAMES)
  T.hold({})

  check(u16("time_left") < mid_time, level .. ": time_left decreased after resume (" .. u16("time_left") .. " < " .. mid_time .. ")")
  if level == "race" then
    check(u16("scroll_x") > mid_scroll, level .. ": scroll_x advanced after resume (" .. u16("scroll_x") .. " > " .. mid_scroll .. ")")
  else
    check(room_hero.x() > mid_x, level .. ": hero x advanced after resume (" .. room_hero.x() .. " > " .. mid_x .. ")")
  end

  -- Step 6: pause twice in a row toggles back to running.
  wait(RELEASE_WAIT_FRAMES)
  press({start = true}, TAP_FRAMES)
  wait(RELEASE_WAIT_FRAMES)
  press({start = true}, TAP_FRAMES)
  wait(REACT_FRAMES)

  local toggle_banner = T.nt_text(PAUSE_COL, PAUSE_ROW, PAUSE_LEN)
  check(toggle_banner ~= PAUSE_TEXT, level .. ": double tap Start leaves game unpaused")

  local toggle_time = u16("time_left")
  local toggle_scroll = level == "race" and u16("scroll_x") or nil

  wait(HOLD_RESUME_FRAMES)

  check(u16("time_left") < toggle_time, level .. ": time_left decreased after toggle unpause (" .. u16("time_left") .. " < " .. toggle_time .. ")")
  if level == "race" then
    check(u16("scroll_x") > toggle_scroll, level .. ": scroll_x advanced after toggle unpause (" .. u16("scroll_x") .. " > " .. toggle_scroll .. ")")
  end
  wait(RELEASE_WAIT_FRAMES)
end

-- A hit's screen shake stops while paused (invuln stays frozen, the shake comes back on resume).
local function check_shake_stops(level)
  local function shaking() return u8("shake_x") ~= 0 or u8("shake_y") ~= 0 end
  local function shook_within(frames)
    for _ = 1, frames do wait(1); if shaking() then return true end end
    return false
  end
  T.poke(T.sym.invuln, T.BYTE_MAX)
  check(shook_within(SHAKE_WATCH_FRAMES), level .. ": the screen shakes after a hit")
  press({start = true}, TAP_FRAMES)
  wait(REACT_FRAMES)
  T.poke(T.sym.invuln, SHAKE_BLINK_INVULN)     -- frozen at a value that shakes and blinks Geeko out
  wait(REACT_FRAMES)
  check(not shaking() and not shook_within(SHAKE_WATCH_FRAMES), level .. ": no shake while paused")
  check(T.oam_index(T.GEEKO_TILE) ~= nil, level .. ": Geeko stays drawn while paused (no blink)")
  wait(RELEASE_WAIT_FRAMES)
  press({start = true}, TAP_FRAMES)
  check(shook_within(SHAKE_WATCH_FRAMES), level .. ": the shake goes on after resume")
end

local function body()
  T.needs("DEV_LEVEL_SELECT", 1)
  wait(BOOT_FRAMES)

  for _, level in ipairs({"race", "room"}) do
    T.section("pause in " .. level)
    check_pause(level)
    check_shake_stops(level)
  end
end

T.run(body, MAX_RUN_FRAMES)
