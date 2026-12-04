-- tools/screenshots.lua: Headless capture of docs/screenshots/{title,race,hack,boss}.png
local T = dofile((os.getenv("ROOT") or ".") .. "/tests/lib.lua")
local u8, u16, check, wait, press, wait_until, STATE = T.import("u8 u16 check wait press wait_until STATE")
local OAM_ENTRY_BYTES, TILE_PX, HUD_COL, HUD_BAR_ROW, FLOOR_Y, GEEKO_TILE, BOOT_FRAMES, REACT_FRAMES, STATE_FRAMES, FRAMES_PER_S = T.import("OAM_ENTRY_BYTES TILE_PX HUD_COL HUD_BAR_ROW FLOOR_Y GEEKO_TILE BOOT_FRAMES REACT_FRAMES STATE_FRAMES FRAMES_PER_S")

local TAP_FRAMES = 2
local TURN_TAP_FRAMES = 1
local TELEPORT_FRAMES = 2
local TURN_FRAMES = 12
local SETTLE_FRAMES = 5
local BOSS_MAP_STEPS = 4
local MAX_RUN_FRAMES = 5000


local function body()
  if not T.needs("DEV_LEVEL_SELECT", 1) then return end

  -- 1: Title screen
  print("INFO  capturing title")
  wait(BOOT_FRAMES + 30)
  wait(2)
  print(string.format("INFO  shot-title at frame %d (%.2f s)", T.frame, T.frame / FRAMES_PER_S))
  T.shot("shot-title")
  wait(3)

  -- 2: Race screen
  print("INFO  capturing race")
  check(T.start_game(), "start race")
  T.hold({right = true})
  wait(240)

  local function obstacle_on_screen()
    for slot = 0, 1 do
      local active = emu.read(T.sym.obstacles + slot * T.OBS_SIZE + 5, T.RAM)
      local x = emu.read(T.sym.obstacles + slot * T.OBS_SIZE + 0, T.RAM)
      if active == 1 and x >= 40 and x <= 200 then
        return true
      end
    end
    return false
  end

  local function race_ready()
    local mph = u8("mph")
    local invuln = u8("invuln")
    local geeko_vis = (invuln == 0) and (T.oam_index(GEEKO_TILE) ~= nil)
    return mph >= 60 and geeko_vis and obstacle_on_screen()
  end

  local race_wait = 0
  while race_wait < 360 and not race_ready() do
    wait(1)
    race_wait = race_wait + 1
  end

  wait(2)
  print(string.format("INFO  shot-race at frame %d (%.2f s), mph=%d", T.frame, T.frame / FRAMES_PER_S, u8("mph")))
  T.shot("shot-race")
  T.hold({})
  wait(3)

  -- 3: Hack screen (1990 room, era 0)
  print("INFO  capturing hack")
  check(T.enter_room(0), "enter 1990 room")
  wait(SETTLE_FRAMES)

  local hero = T.geeko("room_geeko")
  local RIGHT_TERM_X, LOW_SHELF_Y = 200, 160
  hero.teleport(RIGHT_TERM_X, LOW_SHELF_Y)
  wait(REACT_FRAMES)

  local hack_frames = T.tuning("HACK_FRAMES_1990")
  T.hold({b = true})
  wait_until(function()
    local prog = emu.read(T.sym.term_prog + 1, T.RAM)
    return prog >= (hack_frames // 2)
  end, hack_frames)
  wait(2)
  local prog = emu.read(T.sym.term_prog + 1, T.RAM)
  print(string.format("INFO  shot-hack at frame %d (%.2f s), term_prog=%d/%d", T.frame, T.frame / FRAMES_PER_S, prog, hack_frames))
  T.shot("shot-hack")
  T.hold({})
  wait(3)

  -- 4: Map, boss briefing, boss fight and WIN card
  print("INFO  capturing map")
  check(T.open_map(), "open map for boss")
  for _ = 1, BOSS_MAP_STEPS do
    press({right = true}, TAP_FRAMES)
    wait(REACT_FRAMES)
  end
  print(string.format("INFO  shot-map at frame %d (%.2f s)", T.frame, T.frame / FRAMES_PER_S))
  T.shot("shot-map")

  press({select = true}, TAP_FRAMES)
  check(wait_until(function() return u8("game_state") == STATE.BRIEF_ROOM end, STATE_FRAMES), "boss briefing")
  wait(REACT_FRAMES)
  print(string.format("INFO  shot-brief at frame %d (%.2f s)", T.frame, T.frame / FRAMES_PER_S))
  T.shot("shot-brief")
  check(T.start_room(), "start boss room")
  wait(SETTLE_FRAMES)

  local EYE_MID_COL, EYE_MID_ROW = 15, 15
  local EYE_OPEN = 0xd2
  local function eye() return T.nt_tile(EYE_MID_COL, EYE_MID_ROW) end

  local LEFT_TERM_X, RIGHT_TERM_X, TERM_STAND_Y = 16, 224, 160
  local LEFT_PLATFORM_X, RIGHT_PLATFORM_X, PLATFORM_Y = 88, 152, 128
  local GATE_X, GATE_FLOOR_Y = 240, 192    -- tests/lib.lua's FLOOR_Y: Geeko standing on the floor (row 26)
  hero = T.geeko("room_geeko")

  local function hack(terminal_x)
    hero.teleport(terminal_x, TERM_STAND_Y)
    wait(REACT_FRAMES)
    check(T.hold_b_until(function() return eye() == EYE_OPEN end, T.tuning("HACK_FRAMES_BOSS") + 20), "hack opens eye")
    wait(3)
  end

  -- One lick from a platform (tests/boss.lua's round(); no checks, this run only needs the pictures).
  local function lick(side)
    hero.teleport(side == "left" and LEFT_PLATFORM_X or RIGHT_PLATFORM_X, PLATFORM_Y)
    wait(TELEPORT_FRAMES)
    press({[side == "left" and "right" or "left"] = true}, TURN_TAP_FRAMES)
    wait(TURN_FRAMES)
    local was = u8("hp")
    press({b = true}, TAP_FRAMES)
    check(wait_until(function() return u8("hp") == was - 1 end, 30), "the lick takes a hit point")
    wait(T.tuning("BOSS_FLASH_FRAMES") + 3)     -- the crack follows the flash
    wait(T.tuning("TONGUE_WAIT_FRAMES") + 4)
  end

  -- Hit 1, caught with the tongue out.
  hack(LEFT_TERM_X)
  hero.teleport(LEFT_PLATFORM_X, PLATFORM_Y)
  wait(TELEPORT_FRAMES)
  press({right = true}, TURN_TAP_FRAMES)
  wait(TURN_FRAMES)
  press({b = true}, TAP_FRAMES)
  local TONGUE_TILE = 0x40
  wait_until(function() return T.oam_index(TONGUE_TILE) ~= nil end, 5)
  -- Wait for 6-frame hit flash to pass so background is restored
  wait(6)
  wait(2)
  print(string.format("INFO  shot-boss at frame %d (%.2f s), eye=0x%02x, tongue_oam=%s", T.frame, T.frame / FRAMES_PER_S, eye(), tostring(T.oam_index(TONGUE_TILE) ~= nil)))
  T.shot("shot-boss")
  wait(3)
  wait(T.tuning("TONGUE_WAIT_FRAMES"))

  -- Hits 2-9: this opening, then the left terminal again, then the right one.
  for _ = 1, 2 do lick("left") end
  hack(LEFT_TERM_X)
  for _ = 1, 3 do lick("left") end
  hack(RIGHT_TERM_X)
  for _ = 1, 3 do lick("right") end

  -- Beaten: the overload, then the gate and the WIN card.
  wait(T.tuning("BOSS_OVERLOAD_FRAMES") + 20)
  hero.teleport(GATE_X, GATE_FLOOR_Y)
  check(wait_until(function() return u8("game_state") == STATE.RESULT end, STATE_FRAMES), "the gate ends the room")
  check(wait_until(function() return T.on_screen("BLACKBOX CORP PURGED") end, STATE_FRAMES), "the WIN card is drawn")
  wait(30)      -- the card's writes drain through the NMI's VRAM buffer over a few frames
  print(string.format("INFO  shot-win at frame %d (%.2f s)", T.frame, T.frame / FRAMES_PER_S))
  T.shot("shot-win")
  wait(3)
  print("INFO  all screenshots captured")
end

T.run(body, MAX_RUN_FRAMES)
