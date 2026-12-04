-- Headless test of room 1 (1990) for Mesen2 (--testRunner). Run with `make test`.
-- The level-select cheat on the time map (DEV_LEVEL_SELECT in src/tuning.h) starts the room.
-- Part 1 tests the pieces by teleporting Geeko (movement numbers, collision, hacking, the drone,
-- the gate, the result card); part 2 plays the whole room with a small bot that reads Geeko's and
-- the drone's position from RAM.
local T = dofile((os.getenv("ROOT") or ".") .. "/tests/lib.lua")
local HUD_COL, HUD_BAR_ROW, FLOOR_Y, GEEKO_TILE, OAM_ENTRY_BYTES, BYTE_MAX, FP_ONE, FRAMES_PER_S, BOOT_FRAMES, REACT_FRAMES, STATE_FRAMES = T.import("HUD_COL HUD_BAR_ROW FLOOR_Y GEEKO_TILE OAM_ENTRY_BYTES BYTE_MAX FP_ONE FRAMES_PER_S BOOT_FRAMES REACT_FRAMES STATE_FRAMES")
local sym, u8, u16, poke, check = T.import("sym u8 u16 poke check")
local wait, press, wait_until, tuning, STATE = T.import("wait press wait_until tuning STATE")

local hero = T.geeko("room_geeko")
local function hx() return hero.x() / FP_ONE end
local function hy() return hero.y() / FP_ONE end
local teleport = hero.teleport
local function foe_x(i) return T.foe_x(i) / FP_ONE end      -- foe 0 the middle shelf, foe 1 the left shelf overhead, foe 2 the floor
local function term_prog(i) return emu.read(sym.term_prog + i, T.RAM) end

-- Background tiles (src/room.c, the 1990 skin): the floor's lit edge and body, a terminal's top-left (waiting, hacked) and
-- bottom-right (hacked), the gate's top-left and other corner (shut, open).
local FLOOR_TOP, FLOOR_BODY = 0xc0, 0xc1
local TERM_IDLE, TERM_DONE_TL, TERM_DONE_BR = 0x90, 0x94, 0x97
local GATE_SHUT_TL, GATE_SHUT_BR, GATE_OPEN_TL, GATE_OPEN_BR = 0x98, 0x9d, 0x9e, 0xa3

-- Tile coordinates (col, row) of the floor, the terminals (top-left tile) and the gate.
local FLOOR_COL, FLOOR_ROW, FLOOR_BODY_COL = 0, 26, 5
local MID_TERM_COL, MID_TERM_ROW, RIGHT_TERM_COL, RIGHT_TERM_ROW = 16, 16, 26, 20
local GATE_COL, GATE_TOP_ROW, GATE_BOTTOM_COL, GATE_BOTTOM_ROW = 0, 23, 1, 25

local TERMS = 2                                   -- terminals in the room (assets/rooms.txt, room 1)

-- HUD and result card text, in tiles (src/hud.c, src/screens.c).
local HUD_CLOCK_ROW = 1
local HUD_CLOCK_LEN, HUD_BAR_LEN = 25, 8
local HACK_DIGIT_COL = 6                          -- the digit in "HACK 0/2"
local CLOCK_VALUE_COL, CLOCK_VALUE_LEN = 6, 5     -- the "MM:SS" after "TIME "
local YEAR_SUFFIX = "  YEAR 1990  X1"             -- what follows the clock
local CARD_COL, CARD_TITLE_ROW, CARD_TERMS_ROW, CARD_BONUS_ROW = 8, 6, 9, 10
local CARD_TITLE, CARD_NO_BONUS, CARD_CLEAN = "INSTALL COMPLETE", "HIT: NO BONUS", "CLEAN ROOM BONUS"
local CARD_TERMS = "TERMINALS " .. TERMS .. "/" .. TERMS

local function hacked() return T.nt_text(HACK_DIGIT_COL, HUD_BAR_ROW, 1) end

-- The room (assets/rooms.txt, room 1): x is the left of Geeko's box, y the top.
local START_X = 80                                -- column 10
local NEAR_DRONE_X = 120                          -- the drone patrols the floor from 112 on
local LOW_SHELF_Y, MID_SHELF_Y = 160, 128         -- Geeko's y on the left and right shelves, and on the middle one
local UNDER_PLATFORM_X, ABOVE_PLATFORM_Y = 40, 100    -- the platform on row 22, columns 3-9, overhead / a drop onto it
local LAND_X = 120                                -- drop onto the middle shelf: clear of the drones over the other two
local DRONE_ROW_Y, DRONE_DROP_PX = 192, 10        -- Geeko falls from this far above the drone's row: overlap
local RIGHT_TERM_X, MID_TERM_X = 200, 128         -- standing in the hack zone of the right / middle terminal
local HITBOX_W = 12                            -- Geeko's and a foe's box (geeko.h, room.c)
local GATE_TOUCH_X = 4                            -- next to the open gate

-- OAM (struct of 4 bytes per sprite: y, tile, attributes, x): the sprites that carry Geeko and the drone.
local GEEKO_CROUCH_TILE = 0x04  -- the top-left tile of the riding pose / the crouched one (hacking)
local DRONE_OAM_Y_ADDR = 0                        -- OAM slot 0 is the drone

-- Movement numbers (plan 4a), 8.8 fixed point.
local FULL_SPEED_VX = 0x200                       -- 2 px per frame
local ACCEL_FRAMES_MIN, ACCEL_FRAMES_MAX = 21, 23       -- about 22 frames to full speed
local STOP_FRAMES_MIN, STOP_FRAMES_MAX = 31, 34         -- about 32 frames to stop ...
local STOP_DIST_MIN, STOP_DIST_MAX = 27, 35             -- ... in about 31 px
local JUMP_RISE_MIN, JUMP_RISE_MAX = 47, 51             -- a full jump rises about 49 px
local HOP_RISE_MIN, HOP_RISE_MAX = 5, 35                -- a tap on A: a short hop (exclusive bounds)
local BUMP_MIN_Y = 182                                  -- the head stops the jump under the platform
local DRONE_BOB_TOL_PX = 2
local HIT_PENALTY_SLACK = 8                       -- frames the clock may have moved on after a hit
local HACK_SLACK_FRAMES = 6                       -- a hack takes the HACK_FRAMES, at most this many more
local HACK_CLOCK_SLACK = 2                        -- frames the clock may be off
local FRESH_CLOCK_SLACK = 20                      -- a fresh game's clock has run at most this many frames
local BOT_MAX_SECONDS = 60                        -- the bot's route takes less than this

-- The bot's route (part 2): where it walks to, how it jumps, how close is close enough.
local BOT_START_X, LEFT_SHELF_EDGE_X = 4, 64      -- left of the left shelf; its right edge
local MID_SHELF_STOP_X = 160                      -- the middle shelf's right end: the drop starts here
local BOT_RIGHT_TERM_X = 208                      -- inside the right terminal's zone
local DROP_LANDED_X = 190                         -- it has dropped onto the right shelf
local HOP_LEAD_PX = 24                            -- the bot jumps when the drone is this close ahead (hitbox edge to hitbox edge)
local HOP_HOLD_FRAMES = 34                        -- A held through the whole jump
local WALK_TOL_PX = 3
local WALK_DEFAULT_FRAMES = 240
local STOPPED_SPEED = 0.3                         -- px per frame
local BRAKE_PX_PER_V2 = 8                         -- braking distance is about this times the speed squared
local LOW_JUMP_AIR, LOW_JUMP_GLIDE = 30, 10       -- A held for this many frames, then the direction alone: up to the left shelf
local MID_JUMP_AIR, MID_JUMP_GLIDE = 36, 0        -- ... to the middle shelf


local HACK_FRAMES = tuning("HACK_FRAMES_1990")
local BONUS = tuning("HACK_TIME_BONUS_S") * FRAMES_PER_S
local PENALTY = tuning("ROOM_HIT_TIME_PENALTY_S") * FRAMES_PER_S

-- Frames to wait.
local TAP_FRAMES = 2              -- a button held long enough to register
local TELEPORT_FRAMES = 2         -- after a teleport, Geeko is in place
local GATE_TOUCH_FRAMES = 10      -- touching the open gate ends the room
local BOB_WATCH_FRAMES = 70       -- Geeko's hover bob (a few cycles)
local DRONE_WATCH_FRAMES = 130    -- the drone's bob
local WALK_TIMEOUT_FRAMES = 60    -- to full speed, to a stop, to land
local WALL_WALK_FRAMES = 60       -- long enough to run into the left wall
local JUMP_WATCH_FRAMES = 70      -- a full jump has peaked and is coming down
local HOP_WATCH_FRAMES = 50
local BUMP_WATCH_FRAMES = 40
local SETTLE_FRAMES = 30          -- Geeko has come to rest
local FALL_FRAMES = 60            -- Geeko has dropped onto the platform
local HIT_REACT_FRAMES = 6        -- the drone's hit has landed
local SHAKE_WATCH_FRAMES = 30     -- covers the whole shake
local SHAKE_END_MARGIN = 4        -- invuln has run this much past the shake
local SHAKE_TIMEOUT_MARGIN = 10   -- on top of SHAKE_FRAMES, before the wait gives up
local STILL_FRAMES = 6            -- the screen stays still this long
local INVULN_TIMEOUT_MARGIN = 30  -- on top of INVULN_FRAMES
local SHORT_HACK_FRAMES = 20      -- B held, then let go too early
local HACK_TIMEOUT_MARGIN = 10    -- on top of HACK_FRAMES, before a hack wait gives up
local MAP_SKIP_MARGIN = 2         -- on top of MAP_SKIP_FRAMES
local BOT_HACK_MARGIN = 40        -- ditto, for the bot (it may still be braking)
local BOT_WALK_FRAMES = 200       -- the bot reaches a spot
local BOT_DROP_FRAMES = 120       -- the bot walks off a shelf and lands
local BOT_SETTLE_FRAMES = 10      -- after a jump or a drop, the bot has stopped
local BOT_ROUTE_FRAMES = 600      -- the bot walks to the gate
local MAX_RUN_FRAMES = 9000

local NEXT_EPOCH = 1              -- the card leads to 2000

local enter_room, hold_b_until = T.enter_room, T.hold_b_until

local function body()
  if not (T.needs("DEV_INVULNERABLE", 0) and T.needs("DEV_LEVEL_SELECT", 1)) then return end
  wait(BOOT_FRAMES)
  check(u8("game_state") == STATE.TITLE, "boots to title screen")
  check(enter_room(), "the level-select cheat starts room 1 from the map")
  wait(REACT_FRAMES)
  check(T.nt_text(HUD_COL, HUD_BAR_ROW, HUD_BAR_LEN) == "HACK 0/" .. TERMS, "HUD row 2 shows HACK 0/2 (found '" .. T.nt_text(HUD_COL, HUD_BAR_ROW, HUD_BAR_LEN) .. "')")
  check(T.nt_text(HUD_COL, HUD_CLOCK_ROW, HUD_CLOCK_LEN) == T.full_clock() .. YEAR_SUFFIX, "HUD row 1 shows the clock and 1990 (found '" .. T.nt_text(HUD_COL, HUD_CLOCK_ROW, HUD_CLOCK_LEN) .. "')")
  check(T.nt_tile(FLOOR_COL, FLOOR_ROW) == FLOOR_TOP and T.nt_tile(FLOOR_BODY_COL, FLOOR_ROW + 1) == FLOOR_BODY, "floor tiles are drawn (solid top and body)")
  check(T.nt_tile(MID_TERM_COL, MID_TERM_ROW) == TERM_IDLE and T.nt_tile(RIGHT_TERM_COL, RIGHT_TERM_ROW) == TERM_IDLE, "both terminals are drawn")
  check(T.nt_tile(GATE_COL, GATE_TOP_ROW) == GATE_SHUT_TL and T.nt_tile(GATE_BOTTOM_COL, GATE_BOTTOM_ROW) == GATE_SHUT_BR, "the gate is drawn, closed")
  check(hx() == START_X and hy() == FLOOR_Y, "Geeko starts on the floor at column 10 (x " .. hx() .. ", y " .. hy() .. ")")
  T.shot("room")

  -- The hoverboard floats: standing still, Geeko is drawn up to GEEKO_BOB_PX px above where he stands, never below.
  local blo, bhi = BYTE_MAX, 0
  for _ = 1, BOB_WATCH_FRAMES do
    wait(1)
    local y = emu.read(T.oam_index(GEEKO_TILE) * OAM_ENTRY_BYTES, T.OAM)
    blo, bhi = math.min(blo, y), math.max(bhi, y)
  end
  check(bhi == FLOOR_Y and bhi - blo == tuning("GEEKO_BOB_PX"), "Geeko bobs on the hoverboard (drawn at y " .. blo .. ".." .. bhi .. ", he stands at " .. FLOOR_Y .. ")")

  -- The drone bobs up from its patrol row and back (ROOM_DRONE_BOB_PX); OAM slot 0 is the drone.
  local lo, hi = BYTE_MAX, 0
  for _ = 1, DRONE_WATCH_FRAMES do
    wait(1)
    local y = emu.read(DRONE_OAM_Y_ADDR, T.OAM)
    lo, hi = math.min(lo, y), math.max(hi, y)
  end
  local bob = tuning("ROOM_DRONE_BOB_PX")
  check(hi - lo >= bob - DRONE_BOB_TOL_PX and hi - lo <= bob, "the room drone bobs up and down by about " .. bob .. " px (OAM y " .. lo .. ".." .. hi .. ")")

  -- Movement numbers (plan 4a): about 22 frames to full speed, about 32 to stop, jump apex about 49 px.
  local frames = 0
  T.hold({left = true})
  wait_until(function() frames = frames + 1; return hero.vx() <= -FULL_SPEED_VX end, WALK_TIMEOUT_FRAMES)
  check(frames >= ACCEL_FRAMES_MIN and frames <= ACCEL_FRAMES_MAX, "full speed after about 22 frames (" .. frames .. ")")
  local x0 = hx()
  T.hold({})
  frames = 0
  wait_until(function() frames = frames + 1; return hero.vx() == 0 end, WALK_TIMEOUT_FRAMES)
  local dist = x0 - hx()
  check(frames >= STOP_FRAMES_MIN and frames <= STOP_FRAMES_MAX and dist >= STOP_DIST_MIN and dist <= STOP_DIST_MAX, "stops in about 32 frames and 31 px (" .. frames .. " frames, " .. string.format("%.1f", dist) .. " px)")
  T.hold({left = true})
  wait(WALL_WALK_FRAMES)
  T.hold({})
  wait(REACT_FRAMES)
  check(hx() == 0 and hero.vx() == 0, "the left screen edge is a wall (x " .. hx() .. ")")

  teleport(NEAR_DRONE_X, FLOOR_Y)    -- the drone is at 112+ on the floor: stay clear of it by jumping near the start instead
  wait(TELEPORT_FRAMES)
  teleport(START_X, FLOOR_Y)
  wait(TELEPORT_FRAMES)
  local top = FLOOR_Y
  T.hold({a = true})
  for _ = 1, JUMP_WATCH_FRAMES do wait(1); top = math.min(top, hy()) end
  T.hold({})
  check(FLOOR_Y - top >= JUMP_RISE_MIN and FLOOR_Y - top <= JUMP_RISE_MAX, "a full jump rises about 49 px (" .. (FLOOR_Y - top) .. ")")
  wait_until(function() return hero.grounded() == 1 end, WALK_TIMEOUT_FRAMES)
  check(hy() == FLOOR_Y, "lands back on the floor")
  wait(REACT_FRAMES)                        -- A must be seen released first, or there is no new press
  top = FLOOR_Y
  press({a = true}, TAP_FRAMES)             -- a tap: short hop
  for _ = 1, HOP_WATCH_FRAMES do wait(1); top = math.min(top, hy()) end
  check(FLOOR_Y - top > HOP_RISE_MIN and FLOOR_Y - top < HOP_RISE_MAX, "letting go of A early gives a shorter jump (" .. (FLOOR_Y - top) .. " px)")

  -- Collision: under a platform the head stops the jump; above it Geeko lands on top.
  teleport(UNDER_PLATFORM_X, FLOOR_Y)       -- platform (row 22, columns 3-9) is overhead
  wait(TELEPORT_FRAMES)
  top = FLOOR_Y
  T.hold({a = true})
  for _ = 1, BUMP_WATCH_FRAMES do wait(1); top = math.min(top, hy()) end
  T.hold({})
  check(top >= BUMP_MIN_Y, "the head hits the platform above (rose to y " .. top .. ")")
  wait(SETTLE_FRAMES)
  teleport(LAND_X, ABOVE_PLATFORM_Y)
  wait(FALL_FRAMES)
  check(math.floor(hy()) == MID_SHELF_Y and hero.grounded() == 1, "Geeko lands on the platform (y " .. hy() .. ")")

  -- Coyote time: walk off a ledge and press A 3 frames after leaving it: Geeko jumps (vy < 0).
  teleport(60, LOW_SHELF_Y)
  wait(TELEPORT_FRAMES)
  T.hold({right = true})
  wait_until(function() return hero.grounded() == 0 end, 30)
  T.hold({})
  wait(2)
  press({a = true}, 1)
  check(hero.vy() < 0, "coyote: walk off a ledge and press A 3 frames after leaving it: Geeko jumps (vy < 0)")
  wait_until(function() return hero.grounded() == 1 end, JUMP_WATCH_FRAMES)
  wait(SETTLE_FRAMES)

  -- Jump buffer: press A 3 frames before landing: Geeko jumps on the landing frame.
  teleport(LAND_X, ABOVE_PLATFORM_Y)
  wait(1)
  local drop_frames = 0
  while hero.grounded() == 0 do
    wait(1)
    drop_frames = drop_frames + 1
  end
  wait(SETTLE_FRAMES)
  teleport(LAND_X, ABOVE_PLATFORM_Y)
  wait(1)
  for _ = 1, drop_frames - 4 do wait(1) end
  press({a = true}, 1)
  wait(1)
  wait(1)
  wait(1)
  wait(1)
  check(hero.vy() < 0, "buffer: press A 3 frames before landing: Geeko jumps on the landing frame")
  wait_until(function() return hero.grounded() == 1 end, JUMP_WATCH_FRAMES)
  wait(SETTLE_FRAMES)

  -- Pause on Start in a room (G4)
  local px0 = hx()
  local pt0 = u16("time_left")
  press({start = true}, TAP_FRAMES)
  wait(REACT_FRAMES)
  T.hold({right = true})
  wait(30)
  T.hold({})
  check(hx() == px0 and u16("time_left") == pt0, "pause: while paused Geeko x and clock stay unchanged")
  press({start = true}, TAP_FRAMES)
  wait(REACT_FRAMES)
  T.hold({right = true})
  wait(10)
  T.hold({})
  check(hx() > px0, "pause: unpausing resumes and Geeko moves")
  wait(SETTLE_FRAMES)

  -- The drone: a touch costs time, knocks Geeko back, starts the invulnerability.
  wait_until(function() return u8("invuln") == 0 end, tuning("INVULN_FRAMES") + INVULN_TIMEOUT_MARGIN)
  wait(TELEPORT_FRAMES)
  teleport(foe_x(T.FLOOR_DRONE), DRONE_ROW_Y - DRONE_DROP_PX)    -- falls onto the drone's row: overlap
  local t0 = u16("time_left")
  wait(HIT_REACT_FRAMES)
  check(u8("invuln") > 0 or u8("hit_taken") == 1, "touching the drone is a hit")
  check(t0 - u16("time_left") >= PENALTY and t0 - u16("time_left") <= PENALTY + HIT_PENALTY_SLACK, "a hit in a room costs " .. tuning("ROOM_HIT_TIME_PENALTY_S") .. " s")
  T.shot("room-hit")

  -- The whole room shakes for the first SHAKE_FRAMES of the invulnerability (nothing scrolls in a room, so the
  -- shift is all there is), then it stops.
  local SP, SF = tuning("SHAKE_PX"), tuning("SHAKE_FRAMES")
  local maxx, maxy = 0, 0
  for _ = 1, SHAKE_WATCH_FRAMES do
    wait(1)
    local x, y = T.vblank_scroll()
    maxx, maxy = math.max(maxx, x), math.max(maxy, y)
  end
  check(maxx > 0 and maxx <= SP and maxy > 0 and maxy <= SP, "a hit shakes the room by up to " .. SP .. " px (found " .. maxx .. ", " .. maxy .. ")")
  wait_until(function() return u8("invuln") <= tuning("INVULN_FRAMES") - SF - SHAKE_END_MARGIN end, SF + SHAKE_TIMEOUT_MARGIN)
  local still = 0
  for _ = 1, STILL_FRAMES do wait(1); local x, y = T.vblank_scroll(); still = still + x + y end
  check(still == 0 and u8("invuln") > 0, "the shake ends after SHAKE_FRAMES, the invulnerability goes on (offsets " .. still .. ", invuln " .. u8("invuln") .. ")")

  -- Hacking: hold B in the zone. Releasing resets. Finishing gives time and points.
  wait_until(function() return u8("invuln") == 0 end, tuning("INVULN_FRAMES") + INVULN_TIMEOUT_MARGIN)
  teleport(RIGHT_TERM_X, LOW_SHELF_Y)       -- right platform, terminal at column 26: zone x 200..231
  wait(REACT_FRAMES)
  local score0 = u16("score")
  T.hold({b = true}); wait(SHORT_HACK_FRAMES); T.hold({})
  wait(TELEPORT_FRAMES)
  check(term_prog(1) == 0 and hacked() == "0", "releasing B resets the hack")
  t0 = u16("time_left")
  frames = 0
  local ylo, yhi = BYTE_MAX, 0                     -- crouched while hacking: no bob
  check(hold_b_until(function()
    frames = frames + 1
    local i = T.oam_index(GEEKO_CROUCH_TILE)
    if i then local y = emu.read(i * OAM_ENTRY_BYTES, T.OAM); ylo, yhi = math.min(ylo, y), math.max(yhi, y) end
    return hacked() == "1"
  end, HACK_FRAMES + HACK_TIMEOUT_MARGIN), "holding B for " .. HACK_FRAMES .. " frames hacks the terminal")
  check(yhi == ylo and yhi == LOW_SHELF_Y, "Geeko does not bob while he hacks (drawn at y " .. ylo .. ".." .. yhi .. ")")
  check(frames >= HACK_FRAMES and frames <= HACK_FRAMES + HACK_SLACK_FRAMES, "the hack takes about " .. HACK_FRAMES .. " frames (" .. frames .. ")")
  check(u16("time_left") >= t0 - frames - HACK_CLOCK_SLACK + BONUS, "a hacked terminal gives " .. tuning("HACK_TIME_BONUS_S") .. " s")
  check(u16("score") - score0 >= tuning("TERMINAL_POINTS"), "a hacked terminal gives " .. tuning("TERMINAL_POINTS") .. " points")
  wait(REACT_FRAMES)
  check(T.nt_tile(RIGHT_TERM_COL, RIGHT_TERM_ROW) == TERM_DONE_TL and T.nt_tile(RIGHT_TERM_COL + 1, RIGHT_TERM_ROW + 1) == TERM_DONE_BR, "the hacked terminal is drawn green")
  check(T.nt_tile(GATE_COL, GATE_TOP_ROW) == GATE_SHUT_TL, "the gate stays shut with one terminal left")

  -- Second terminal opens the gate; reaching the gate ends the room with a result card.
  teleport(MID_TERM_X, MID_SHELF_Y)         -- middle platform, terminal at column 16: zone x 120..151
  wait(REACT_FRAMES)
  check(hold_b_until(function() return hacked() == tostring(TERMS) end, HACK_FRAMES + HACK_TIMEOUT_MARGIN), "the second terminal is hacked")
  wait(REACT_FRAMES)
  check(T.nt_tile(GATE_COL, GATE_TOP_ROW) == GATE_OPEN_TL and T.nt_tile(GATE_BOTTOM_COL, GATE_BOTTOM_ROW) == GATE_OPEN_BR, "the gate opens when everything is hacked")
  teleport(GATE_TOUCH_X, FLOOR_Y)
  check(wait_until(function() return u8("game_state") == STATE.RESULT end, GATE_TOUCH_FRAMES), "touching the open gate ends the room")
  wait(REACT_FRAMES)
  check(T.nt_text(CARD_COL, CARD_TITLE_ROW, #CARD_TITLE) == CARD_TITLE, "the result card appears")
  check(T.nt_text(CARD_COL, CARD_BONUS_ROW, #CARD_NO_BONUS) == CARD_NO_BONUS, "a room with a hit gets no clean-room bonus (found '" .. T.nt_text(CARD_COL, CARD_BONUS_ROW, #CARD_CLEAN) .. "')")
  check(T.nt_text(CARD_COL, CARD_TERMS_ROW, #CARD_TERMS) == CARD_TERMS, "the card shows the terminals")
  T.shot("room-result")
  press({a = true}, TAP_FRAMES)
  check(wait_until(function() return u8("game_state") == STATE.STORY end, STATE_FRAMES), "A on the card shows the next era's story")
  T.skip_story()
  check(wait_until(function() return u8("game_state") == STATE.MAP end, STATE_FRAMES), "the story leads to the time map")
  check(u8("epoch") == NEXT_EPOCH, "the next era is 2000 (epoch " .. u8("epoch") .. ")")
  wait(tuning("MAP_SKIP_FRAMES") + MAP_SKIP_MARGIN)
  press({a = true}, TAP_FRAMES)
  check(T.start_race(), "A skips the map, A on the briefing starts the next race")
  wait(REACT_FRAMES)
  check(T.nt_text(HUD_COL, HUD_CLOCK_ROW, HUD_CLOCK_LEN) == "TIME " .. T.nt_text(CLOCK_VALUE_COL, HUD_CLOCK_ROW, CLOCK_VALUE_LEN) .. YEAR_SUFFIX, "the next race is in 1990 (found '" .. T.nt_text(HUD_COL, HUD_CLOCK_ROW, HUD_CLOCK_LEN) .. "')")

  -- A clean run gets the bonus: hack both without a hit.
  check(enter_room(), "enter the room again")
  wait(REACT_FRAMES)
  check(u16("score") == 0 and u16("time_left") > tuning("GAME_TIME_S") * FRAMES_PER_S - FRESH_CLOCK_SLACK, "a fresh game: score 0, full clock")
  T.finish_room()
  check(T.nt_text(CARD_COL, CARD_BONUS_ROW, #CARD_CLEAN) == CARD_CLEAN, "a room without a hit gets the clean-room bonus")
  check(u16("score") == TERMS * tuning("TERMINAL_POINTS") + tuning("CLEAN_ROOM_POINTS"),
        "score = 2 terminals + clean room (" .. u16("score") .. ")")
  ---------------------------------------------------------------------------------------------
  -- Part 2: a bot plays the room from the start with the pad only (reads Geeko and the drone).
  ---------------------------------------------------------------------------------------------
  local function walk_to(x, tol, max)       -- run to x, braking early enough to stop on it (about 8 v^2 px)
    for _ = 1, max or WALK_DEFAULT_FRAMES do
      local d = x - hx()
      local v = math.abs(hero.vx()) / FP_ONE
      if math.abs(d) <= tol and v < STOPPED_SPEED then T.hold({}); return true end
      if (d > 0) == (hero.vx() >= 0) and math.abs(d) <= BRAKE_PX_PER_V2 * v * v + tol then
        T.hold({})                           -- coast
      elseif d > 0 then T.hold({right = true}) else T.hold({left = true}) end
      wait(1)
    end
    T.hold({}); return false
  end
  local function on_surface(y) return math.floor(hy()) == y and hero.grounded() == 1 end

  check(enter_room(), "bot: start the room again")
  wait(REACT_FRAMES)
  local frame0 = T.frame

  -- Route: left shelf, up to the middle shelf (terminal 1), across to the right shelf (terminal 2) after
  -- the drone that patrols the middle shelf's right end has turned away, off the right shelf's right edge,
  -- then left along the floor past the floor drone (a hop) to the gate.
  local function hop_walk(dir, foe, done, max)    -- walk in dir; jump over foe when it is close ahead
    local air = 0
    for _ = 1, max do
      if done() then T.hold({}); return true end
      local gap = dir == "right" and foe_x(foe) - hx() - HITBOX_W or hx() - foe_x(foe) - HITBOX_W
      if air > 0 then
        air = air - 1
        T.hold({a = true, [dir] = true})
      elseif hero.grounded() == 1 and gap > 0 and gap < HOP_LEAD_PX then
        air = HOP_HOLD_FRAMES
        T.hold({a = true, [dir] = true})
      else
        T.hold({[dir] = true})
      end
      wait(1)
    end
    T.hold({}); return false
  end
  local function jump(dir, air, glide)      -- hold A and a direction, then glide on with the direction only
    T.hold({a = true, [dir] = true}); wait(air)
    T.hold({[dir] = true}); wait(glide)
    T.hold({}); wait(BOT_SETTLE_FRAMES)
  end
  check(walk_to(BOT_START_X, WALK_TOL_PX, BOT_WALK_FRAMES), "bot: walks to the left of the left shelf")
  jump("right", LOW_JUMP_AIR, LOW_JUMP_GLIDE)
  check(on_surface(LOW_SHELF_Y), "bot: jumps onto the left shelf (x " .. hx() .. ", y " .. hy() .. ")")
  check(walk_to(LEFT_SHELF_EDGE_X, WALK_TOL_PX, BOT_WALK_FRAMES), "bot: walks to the shelf's right edge")
  jump("right", MID_JUMP_AIR, MID_JUMP_GLIDE)
  check(on_surface(MID_SHELF_Y), "bot: jumps onto the middle shelf (x " .. hx() .. ", y " .. hy() .. ")")
  check(walk_to(MID_TERM_X, WALK_TOL_PX, BOT_WALK_FRAMES), "bot: walks to terminal 1")
  check(hold_b_until(function() return hacked() == "1" end, HACK_FRAMES + BOT_HACK_MARGIN), "bot: hacks terminal 1")

  -- the drone patrols the right end of the middle shelf: cross only while it is over the right shelf and
  -- heading further right; then step off the edge slowly (a jump here overshoots the short shelf below)
  local function shelf_drone_clear()
    local x0 = foe_x(0)
    wait(1)
    return x0 > DROP_LANDED_X and foe_x(0) > x0
  end
  check(wait_until(shelf_drone_clear, BOT_ROUTE_FRAMES), "bot: waits for the shelf drone to turn away")
  check(walk_to(MID_SHELF_STOP_X, WALK_TOL_PX, BOT_WALK_FRAMES), "bot: walks to the middle shelf's right end")
  T.hold({right = true})
  wait_until(function() return hero.grounded() == 0 end, 30)
  T.hold({})
  wait_until(function() return on_surface(LOW_SHELF_Y) end, BOT_DROP_FRAMES)
  T.hold({left = true})
  wait_until(function() return math.abs(hero.vx()) < FP_ONE / 8 end, WALK_TIMEOUT_FRAMES)
  T.hold({})
  check(on_surface(LOW_SHELF_Y) and hx() >= DROP_LANDED_X, "bot: drops onto the right shelf (x " .. hx() .. ", y " .. hy() .. ")")
  check(walk_to(BOT_RIGHT_TERM_X, WALK_TOL_PX, BOT_WALK_FRAMES), "bot: walks to terminal 2")
  check(hold_b_until(function() return hacked() == tostring(TERMS) end, HACK_FRAMES + BOT_HACK_MARGIN), "bot: hacks terminal 2")
  wait(REACT_FRAMES)
  check(T.nt_tile(GATE_COL, GATE_TOP_ROW) == GATE_OPEN_TL, "bot: the gate is open")

  T.hold({right = true})                    -- off the right edge, down to the floor
  wait_until(function() return on_surface(FLOOR_Y) end, BOT_DROP_FRAMES)
  T.hold({}); wait(BOT_SETTLE_FRAMES)
  check(on_surface(FLOOR_Y), "bot: drops onto the floor (x " .. hx() .. ")")
  check(hop_walk("left", T.FLOOR_DRONE, function() return u8("game_state") == STATE.RESULT end, BOT_ROUTE_FRAMES),
        "bot: hops over the floor drone and reaches the gate")
  local elapsed = T.frame - frame0
  print(string.format("INFO  bot playthrough: %d frames (%.1f s), %s", elapsed, elapsed / FRAMES_PER_S,
        u8("hit_taken") == 1 and "hit at least once" or "no hits"))
  check(u16("time_left") > 0 and elapsed < BOT_MAX_SECONDS * FRAMES_PER_S, "bot: the room takes under a minute")
  check(u16("score") >= TERMS * tuning("TERMINAL_POINTS"), "bot: score has the two terminals (" .. u16("score") .. ")")
  wait(REACT_FRAMES)
  T.shot("room-bot-result")
end

T.run(body, MAX_RUN_FRAMES)
