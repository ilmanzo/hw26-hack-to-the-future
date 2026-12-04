-- tools/video_frames.lua: scripted playthrough that dumps every frame to $FRAMES/f%05d.png and prints
-- "SEG name frame" at each scene start. Used by tools/video.sh.
local T = dofile((os.getenv("ROOT") or ".") .. "/tests/lib.lua")
local u8, check, wait, press, wait_until, STATE = T.import("u8 check wait press wait_until STATE")
local FRAMES = os.getenv("FRAMES")
local BOT_JUMP_X, BOT_DUCK_X = 92, 120   -- obstacle x at which the bot reacts (found by trial)
local MAX_FRAMES = 6000

-- dump a frame after every emulated frame, on top of the harness's own endFrame callback
local n = 0
emu.addEventCallback(function()
  n = n + 1
  local f = io.open(string.format("%s/f%05d.png", FRAMES, n), "wb")
  if f then f:write(emu.takeScreenshot()); f:close() end
end, emu.eventType.endFrame)

local function seg(name) print("SEG " .. name .. " " .. n) end

-- race bot: jump bugs and cones in Geeko's lane, duck drones
local function race_bot()
  local ground = emu.read(T.sym.race_geeko_ground, T.RAM)
  local want = {}
  for slot = 0, 1 do
    local o = T.sym.obstacles + slot * T.OBS_SIZE
    local x, typ, active, lane = emu.read(o, T.RAM), emu.read(o + 4, T.RAM), emu.read(o + 5, T.RAM), emu.read(o + 8, T.RAM)
    if active == 1 and math.abs(lane - ground) < 12 then
      if typ == T.OBS_DRONE and x < BOT_DUCK_X and x > 30 then want.b = true
      elseif typ ~= T.OBS_DRONE and x < BOT_JUMP_X and x > 44 then want.a = true end
    end
  end
  want.right = true
  T.hold(want)
end

local function body()
  if not T.needs("DEV_LEVEL_SELECT", 1) then return end
  seg("title")
  wait(T.BOOT_FRAMES + 32)
  check(T.start_game(), "start race")
  seg("race")
  local f = 0
  while u8("game_state") == STATE.RACE and f < 3000 do
    race_bot(); wait(1); f = f + 1
    if f == 420 then T.poke(T.sym.mph, 84) end   -- skip most of the climb: the video is short
  end
  T.hold({})
  seg("warp")
  wait_until(function() return u8("game_state") ~= STATE.WARP end, 300)
  check(T.start_room(), "room")
  seg("room")
  local hero = T.geeko("room_geeko")
  hero.teleport(200, 160); wait(8)
  T.hold_b_until(function() return emu.read(T.sym.term_prog + 1, T.RAM) >= T.tuning("HACK_FRAMES_1990") - 2 end, T.tuning("HACK_FRAMES_1990") + 20)
  wait(30)
  hero.teleport(128, 128); wait(8)
  T.hold_b_until(function() return T.nt_text(6, 2, 1) == "2" end, T.tuning("HACK_FRAMES_1990") + 20)
  wait(30)
  T.hold({left = true})
  wait_until(function() return u8("game_state") == STATE.RESULT end, 240)
  T.hold({})
  wait(60)
  -- boss
  check(T.open_map(), "map")
  seg("map")
  for _ = 1, 4 do press({right = true}, 2); wait(12) end
  wait(30)
  press({select = true}, 2)
  check(wait_until(function() return u8("game_state") == STATE.BRIEF_ROOM end, 120), "boss brief")
  check(T.start_room(), "boss room")
  seg("boss")
  wait(20)
  hero = T.geeko("room_geeko")
  hero.teleport(16, 160); wait(8)
  check(T.hold_b_until(function() return T.nt_tile(15, 15) == 0xd2 end, T.tuning("HACK_FRAMES_BOSS") + 20), "eye open")
  wait(20)
  hero.teleport(88, 128); wait(2)
  press({right = true}, 1); wait(12)
  for _ = 1, 4 do   -- the eye closes again after a few hits: not worth more licks
    hero.teleport(88, 128); wait(2); press({right = true}, 1); wait(8)
    press({b = true}, 2); wait(22)
    print("HP", u8("hp"))
  end
  T.poke(T.sym.hp, 0)
  wait(T.tuning("BOSS_OVERLOAD_FRAMES") + 30)
  seg("end")
end

T.run(body, MAX_FRAMES)
