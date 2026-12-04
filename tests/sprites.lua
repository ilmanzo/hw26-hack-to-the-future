-- Sprites per scanline for Mesen2 (--testRunner). Run with `make test`.
-- The PPU draws at most 8 sprites per scanline and drops the rest in OAM order, so every scene the
-- game can show is measured here (OAM read through the sprite RAM), in its worst arrangement.
local T = dofile((os.getenv("ROOT") or ".") .. "/tests/lib.lua")
local u8, poke, check, wait, wait_until, STATE = T.import("u8 poke check wait wait_until STATE")
local GROUND_Y, OBS_STAND_PX, BUG_H, FP_ONE, ROOM_DRONE_Y, ABOVE_DRONE_PX, BOOT_FRAMES, STATE_FRAMES = T.import("GROUND_Y OBS_STAND_PX BUG_H FP_ONE ROOM_DRONE_Y ABOVE_DRONE_PX BOOT_FRAMES STATE_FRAMES")
local OBS_BUG, OBS_DRONE = T.OBS_BUG, T.OBS_DRONE

-- Positions in pixels: the race obstacles stand on Geeko's lane (GROUND_Y in src/game.h), the drone flies above it.
local BUG_Y = GROUND_Y - OBS_STAND_PX
local DRONE_Y, DRONE_H = GROUND_Y - T.tuning("DRONE_LIFT_PX"), 10
local NEAR_OBS_X, FAR_OBS_X = 130, 170                  -- two obstacles ahead of Geeko
local CRASH_BYSTANDER_X = 100                           -- the second obstacle in the crash scene

-- Speeds: fast, but under the warp speed (no fire trail in the race), then one tick below it.
local RACE_MPH = 80
local ALMOST_WARP_MPH = T.tuning("MPH_WARP") - 1

-- What each scene can add up to on one scanline (the hardware draws 8, the rest vanish).
local MAX_PER_SCANLINE = 8
local BOUND_RACE = 6          -- Geeko 2 + two obstacles of 2
local BOUND_JUMP = 8          -- ... + his shadow's 2
local BOUND_CRASH = 7         -- the crash pose and star with two obstacles
local BOUND_WARP = 8          -- Geeko, two obstacles and the fire trail (2 flames)
local BOUND_ROOM = 4          -- Geeko and the drone
local BOUND_MAP = 2           -- Geeko only

-- Frames to wait or to sample.
local TAP_FRAMES = 2         -- a button held long enough to register
local PLACE_FRAMES = 2        -- after placing obstacles
local SCENE_SETTLE_FRAMES = 3 -- after a screen change
local SAMPLE_FRAMES = 4       -- frames over which busiest() looks, in most scenes
local WARP_SAMPLE_FRAMES = 8
local CRASH_SAMPLE_FRAMES = 8
local MAP_SAMPLE_FRAMES = 16
local JUMP_RISE_FRAMES = 8    -- Geeko is in the air
local LAND_FRAMES = 60        -- ... and down again
local KNOCKBACK_FRAMES = 6    -- after a drone hit in a room
local WARP_START_FRAMES = 80  -- the warp starts
local INVULN_MARGIN_FRAMES = 30
local MAX_RUN_FRAMES = 2000

local function busiest(frames)       -- the fire trail's second flame flickers: look at several frames
  local m = 0
  for _ = 1, frames do m = math.max(m, T.max_sprites_per_scanline()); wait(1) end
  return m
end
local function report(scene, found, bound)   -- bound: what the scene can add up to, itself at most 8
  print(string.format("INFO  %-58s %d sprites on the busiest scanline", scene, found))
  check(found <= bound and bound <= MAX_PER_SCANLINE, scene .. ": at most " .. bound .. " per scanline (found " .. found .. ")")
  check(T.lowest_sprite_line() <= T.VISIBLE_BOTTOM, scene .. ": nothing below the visible screen (lowest sprite pixel on line " ..
        T.lowest_sprite_line() .. ", visible down to " .. T.VISIBLE_BOTTOM .. ")")
end

local function body()
  if not (T.needs("DEV_INVULNERABLE", 0) and T.needs("DEV_LEVEL_SELECT", 1)) then return end
  wait(BOOT_FRAMES)
  check(T.start_game(), "start a game")
  poke(T.sym.mph, RACE_MPH)                                  -- fast, but under 88: no fire trail in the race

  -- The race: two ground obstacles at Geeko's height (Geeko 2 + 2 x 2).
  T.set_obstacle(0, NEAR_OBS_X, BUG_Y, BUG_H, OBS_BUG); T.set_obstacle(1, FAR_OBS_X, BUG_Y, BUG_H, OBS_BUG)
  wait(PLACE_FRAMES)
  report("race: Geeko and two ground obstacles", busiest(SAMPLE_FRAMES), BOUND_RACE)

  -- A drone at head height over a ground obstacle: more rows overlap, the count stays the same.
  T.set_obstacle(0, NEAR_OBS_X, DRONE_Y, DRONE_H, OBS_DRONE); T.set_obstacle(1, FAR_OBS_X, BUG_Y, BUG_H, OBS_BUG)
  wait(PLACE_FRAMES)
  report("race: a drone and a ground obstacle", busiest(SAMPLE_FRAMES), BOUND_RACE)

  -- A jump: Geeko, his shadow on the lane and two obstacles (the shadow adds 2 on its rows).
  T.hold({a = true}); wait(JUMP_RISE_FRAMES)
  T.set_obstacle(0, NEAR_OBS_X, BUG_Y, BUG_H, OBS_BUG); T.set_obstacle(1, FAR_OBS_X, BUG_Y, BUG_H, OBS_BUG)
  wait(PLACE_FRAMES)
  report("race: Geeko jumping, his shadow and two obstacles", busiest(SAMPLE_FRAMES), BOUND_JUMP)
  T.hold({}); wait(LAND_FRAMES)

  -- The crash pose and burst (Geeko ducking + the star) with two obstacles in the same rows: the first
  -- 20 frames after a hit.
  T.plant(OBS_BUG, BUG_Y, BUG_H)
  T.set_obstacle(1, CRASH_BYSTANDER_X, BUG_Y, BUG_H, OBS_BUG)
  local m = 0
  for _ = 1, CRASH_SAMPLE_FRAMES do m = math.max(m, T.max_sprites_per_scanline()); wait(1) end
  report("race: the crash burst, Geeko and two obstacles", m, BOUND_CRASH)
  wait_until(function() return u8("invuln") == 0 end, T.tuning("INVULN_FRAMES") + INVULN_MARGIN_FRAMES)

  -- 88 MPH: the warp starts, the scene freezes with the fire trail (2 flames) and both obstacles.
  poke(T.sym.mph, ALMOST_WARP_MPH)
  check(wait_until(function() return u8("game_state") == STATE.WARP end, WARP_START_FRAMES), "88 MPH starts the warp")
  T.set_obstacle(0, NEAR_OBS_X, BUG_Y, BUG_H, OBS_BUG); T.set_obstacle(1, FAR_OBS_X, BUG_Y, BUG_H, OBS_BUG)
  wait(SCENE_SETTLE_FRAMES)
  report("warp: Geeko, two obstacles and the fire trail", busiest(WARP_SAMPLE_FRAMES), BOUND_WARP)

  -- A room: Geeko, a drone, a knock back.
  check(T.start_room(), "the warp ends on the room briefing, A starts the room")
  wait(SCENE_SETTLE_FRAMES)
  report("room: Geeko and the drone", busiest(SAMPLE_FRAMES), BOUND_ROOM)
  T.geeko("room_geeko").teleport(T.foe_x(T.FLOOR_DRONE) / FP_ONE, ROOM_DRONE_Y - ABOVE_DRONE_PX)
  wait(KNOCKBACK_FRAMES)
  report("room: Geeko knocked back by the drone", busiest(SAMPLE_FRAMES), BOUND_ROOM)

  -- The map: Geeko only.
  T.finish_room()
  T.press({a = true}, TAP_FRAMES)
  check(wait_until(function() return u8("game_state") == STATE.STORY end, STATE_FRAMES), "the next era's story")
  T.skip_story()
  check(wait_until(function() return u8("game_state") == STATE.MAP end, STATE_FRAMES), "the map")
  local seen = 0
  for _ = 1, MAP_SAMPLE_FRAMES do seen = math.max(seen, T.max_sprites_per_scanline()); wait(1) end
  report("map: Geeko blinking over an era", seen, BOUND_MAP)
end

T.run(body, MAX_RUN_FRAMES)
