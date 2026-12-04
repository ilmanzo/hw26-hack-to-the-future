-- BLACKBOX CORP (src/boss.c, arena in assets/rooms.txt), for Mesen2 (--testRunner): the arena and the HUD, a terminal opening
-- the eye, the tongue taking hit points (and not away from the eye), the eye shutting after BOSS_HITS_PER_WINDOW hits and
-- the terminals coming back, the foes ramping up, the death and the gate. Needs DEV_LEVEL_SELECT 1 and DEV_INVULNERABLE 0.
local T = dofile((os.getenv("ROOT") or ".") .. "/tests/lib.lua")
local u8, u16, check, wait, press, wait_until, STATE = T.import("u8 u16 check wait press wait_until STATE")
local OAM_ENTRY_BYTES, TILE_PX, HUD_COL, HUD_BAR_ROW, FLOOR_Y, GEEKO_TILE, BOOT_FRAMES, REACT_FRAMES, STATE_FRAMES, FRAMES_PER_S = T.import("OAM_ENTRY_BYTES TILE_PX HUD_COL HUD_BAR_ROW FLOOR_Y GEEKO_TILE BOOT_FRAMES REACT_FRAMES STATE_FRAMES FRAMES_PER_S")

-- Background tiles (src/boss.c, src/room.c): the middle of the eye, a terminal's top-left, the gate's top-left.
local EYE_SHUT, EYE_OPEN, TERM_IDLE, TERM_DONE, GATE_SHUT, GATE_OPEN = 0xce, 0xd2, 0xeb, 0xef, 0x98, 0x9e   -- the boss has the 2020 terminals

-- CHR-RAM must still hold the ROM's tiles: a VRAM flush that overruns vblank writes into it, and then the empty
-- background (tile 0) shows that noise. Tile 0 is the one every card and empty room area is made of.
local BLANK_CHR = (function() local f = assert(io.open(T.ROOT .. "/assets/graphics.chr", "rb")); local d = f:read(16); f:close(); return d end)()
local function chr_intact()
  for i = 1, 16 do if emu.read(i - 1, T.PPU) ~= BLANK_CHR:byte(i) then return false end end
  return true
end

-- The cracks the head takes (duplicated from src/boss.c crack_spot and CRACK_HEAVY_FROM: keep the two in step): the
-- spot of each hit point in order, and the tile the hit draws (0xA6 chips, from hit 5 0xA7 splits).
local HEAD_TILE, CRACK_LIGHT, CRACK_HEAVY = 0xd6, 0xa6, 0xa7
local CRACK_HEAVY_FROM = 5
local CRACK_SPOTS = { {12, 8}, {18, 7}, {15, 11}, {19, 12}, {13, 10}, {17, 18}, {12, 15}, {19, 19}, {14, 19} }
local function crack_tile(hit) return hit >= CRACK_HEAVY_FROM and CRACK_HEAVY or CRACK_LIGHT end
local EYE_MID_COL, EYE_MID_ROW = 15, 15
local TERM_LEFT_COL, TERM_RIGHT_COL, TERM_ROW = 2, 28, 20
local GATE_COL, GATE_ROW = 30, 23

-- The HUD and the briefing, in tiles.
local BOSS_LABEL, BAR_LEN = "BOSS", 8
local YEAR_ROW, YEAR_LEN, YEAR_TEXT = 1, 25, "YEAR 2020"
local BRIEF_COL, BRIEF_ROW, BRIEF_TITLE = 9, 4, "LEVEL 5: BOSS"

-- The room (assets/rooms.txt): x is the left of Geeko's box, y the top; the floor is row 26, the terminals stand on row 22.
local BOSS_EPOCH = 4
local LEFT_TERM_X, RIGHT_TERM_X, TERM_STAND_Y = TERM_LEFT_COL * TILE_PX, TERM_RIGHT_COL * TILE_PX, 160
local LEFT_PLATFORM_X, RIGHT_PLATFORM_X, PLATFORM_Y = 88, 152, 128    -- the high platforms, level with the eye
local FLOOR_LEFT_X = 48       -- on the floor, out of reach of the flame jets
local GATE_X = GATE_COL * TILE_PX

-- Which foes are on (src/boss.c boss_foes()): bit 0-1 the flame jets, bit 3 the floor flames, bit 2 the drone.
local MASK_JETS, MASK_JETS_AND_FLAMES, MASK_ALL, MASK_NONE = 3, 11, 15, 0

-- Sprite tiles: Geeko's top-left and the tongue; the tongue is drawn this many px below the top of Geeko.
local TONGUE_TILE, TONGUE_DY = 0x40, 1

-- Frames to wait.
local TAP_FRAMES = 2              -- a button held long enough to register
local TURN_TAP_FRAMES = 1         -- ... to turn Geeko without walking
local TELEPORT_FRAMES = 2         -- after a teleport, Geeko is in place
local SETTLE_FRAMES = 5
local TURN_FRAMES = 12            -- Geeko has turned and stopped
local LICK_RESOLVE_FRAMES = 30    -- a lick has taken its hit point (or not)
local LICK_MARGIN_FRAMES = 4      -- on top of TONGUE_WAIT_FRAMES
local CRACK_WAIT_FRAMES = 2       -- after the hit, still well inside BOSS_FLASH_FRAMES: no crack yet
local CRACK_MARGIN_FRAMES = 3     -- on top of BOSS_FLASH_FRAMES, for the NMI to flush the crack
local TIMEOUT_MARGIN_FRAMES = 20  -- on top of the game's own timer, before a wait gives up
local BOB_STEP_FRAMES, BOB_PHASES = 11, 5   -- Geeko's hover bob: lick at that many different phases of it
local SPRITE_SAMPLE_FRAMES = 20
local BOSS_MAP_STEPS = 4          -- RIGHT presses from the first map node to the boss's
local MAX_RUN_FRAMES = 6000

local function eye() return T.nt_tile(EYE_MID_COL, EYE_MID_ROW) end
local function boss_bar(hp) return BOSS_LABEL .. " " .. hp .. "/" .. T.tuning("BOSS_HP") end
local function bar() return T.nt_text(HUD_COL, HUD_BAR_ROW, BAR_LEN) end
local function terminals() return T.nt_tile(TERM_LEFT_COL, TERM_ROW) .. "," .. T.nt_tile(TERM_RIGHT_COL, TERM_ROW) end

-- The floor flames, the boss room's laser (assets/rooms.txt row 24, skins[1] in src/room.c): a vent at each end, flames between.
local FLAME_ROW, VENT_LEFT_COL, VENT_RIGHT_COL = 24, 12, 27
local VENT_TILE, FLAME_TILE = 0xa5, 0xff
local FLAME_MID_COL = (VENT_LEFT_COL + VENT_RIGHT_COL) // 2
local FLOOR_CLEAR_X = 130     -- on the floor, clear of both flame jets (columns 10 and 20)
local FLOOR_DROP_Y = 176      -- a short drop above the floor
local FALL_FRAMES = 5         -- Geeko lands this soon after the teleport

local hero
-- Geeko on the high platform at the head's left, facing right, or at its right, facing left (the eye is 4 tiles wide in
-- the middle: the tongue reaches it from either platform, not from the floor).
local function on_platform(side)
  if side == "left" then hero.teleport(LEFT_PLATFORM_X, PLATFORM_Y) else hero.teleport(RIGHT_PLATFORM_X, PLATFORM_Y) end
  wait(TELEPORT_FRAMES)
  press({[side == "left" and "right" or "left"] = true}, TURN_TAP_FRAMES)    -- turn to face the head
  wait(TURN_FRAMES)
end


local function hack(terminal_x)
  hero.teleport(terminal_x, TERM_STAND_Y)
  wait(REACT_FRAMES)
  return T.hold_b_until(function() return eye() == EYE_OPEN end, T.tuning("HACK_FRAMES_BOSS") + TIMEOUT_MARGIN_FRAMES)
end

-- One opening: hack a terminal, then lick the eye `hits` times from a platform.
local function round(terminal_x, side, hits, hp_before)
  local t0 = u16("time_left")
  check(hack(terminal_x), "hacking a terminal opens the eye")
  check(terminals() == TERM_DONE .. "," .. TERM_DONE, "both terminals lock while the eye is open (found " .. terminals() .. ")")
  check(u16("time_left") <= t0, "a hack in the boss room gives no time")
  for k = 1, hits do
    on_platform(side)      -- again before each lick: a flame jet burns these spots and knocks Geeko away
    local was = u8("hp")
    press({b = true}, TAP_FRAMES)
    check(wait_until(function() return u8("hp") == was - 1 end, LICK_RESOLVE_FRAMES), "lick " .. k .. " of this opening takes a hit point (hp " .. u8("hp") .. ")")
    local hit = T.tuning("BOSS_HP") - u8("hp")
    local c, r = CRACK_SPOTS[hit][1], CRACK_SPOTS[hit][2]
    wait(CRACK_WAIT_FRAMES)
    check(u8("flash") > 0, "hit " .. hit .. " is still in the flash")
    check(T.nt_tile(c, r) == HEAD_TILE, "hit " .. hit .. " waits for the flash to end before it cracks the head")
    wait(T.tuning("BOSS_FLASH_FRAMES") + CRACK_MARGIN_FRAMES)
    for j = 1, hit do      -- the new crack and every earlier one; each stays put
      check(T.nt_tile(CRACK_SPOTS[j][1], CRACK_SPOTS[j][2]) == crack_tile(j),
            "crack " .. j .. " of the head is there (expected 0x" .. string.format("%02X", crack_tile(j)) .. ", found 0x" .. string.format("%02X", T.nt_tile(CRACK_SPOTS[j][1], CRACK_SPOTS[j][2])) .. ")")
    end
    wait(T.tuning("TONGUE_WAIT_FRAMES") + LICK_MARGIN_FRAMES)
  end
  check(u8("hp") == hp_before - hits, "this opening took its hit points (hp " .. u8("hp") .. ")")
  check(chr_intact(), "the eye-shut redraw stays inside vblank (CHR-RAM tile 0 is the ROM's)")
end

local function body()
  if not (T.needs("DEV_LEVEL_SELECT", 1) and T.needs("DEV_INVULNERABLE", 0)) then return end
  wait(BOOT_FRAMES)
  local hits = T.tuning("BOSS_HITS_PER_WINDOW")
  local hp = T.tuning("BOSS_HP")

  -- The briefing (SELECT on the boss's map), then the room.
  check(T.open_map(), "open the map")
  for _ = 1, BOSS_MAP_STEPS do press({right = true}, TAP_FRAMES); wait(REACT_FRAMES) end
  press({select = true}, TAP_FRAMES)
  check(wait_until(function() return u8("game_state") == STATE.BRIEF_ROOM end, STATE_FRAMES), "SELECT on the boss map shows the briefing")
  wait(REACT_FRAMES)
  local title = T.nt_text(BRIEF_COL, BRIEF_ROW, #BRIEF_TITLE)
  check(title == BRIEF_TITLE and T.nt_text(HUD_COL, HUD_BAR_ROW, #BOSS_LABEL) == BOSS_LABEL, "the briefing says boss, not room (found '" .. title .. "')")
  check(T.on_screen("HACK A TERMINAL: EYE OPENS") and T.on_screen("THEN TAP B TO LICK THE EYE"), "the briefing explains the fight")
  check(T.on_screen(T.tuning("BOSS_HITS_PER_WINDOW") .. " HITS SHUT THE EYE AGAIN") and T.on_screen(T.tuning("BOSS_HP") .. " HITS BEAT BLACKBOX CORP"), "... with the numbers of tuning.h")
  check(T.blank_glyphs() == "", "every character of the briefing has a glyph (blank: '" .. T.blank_glyphs() .. "')")
  T.shot("brief-boss")
  check(T.start_room(), "A on the briefing starts the boss room")
  wait(SETTLE_FRAMES)
  hero = T.geeko("room_geeko")
  check(u8("epoch") == BOSS_EPOCH and T.nt_text(HUD_COL, YEAR_ROW, YEAR_LEN):find(YEAR_TEXT, 1, true) ~= nil, "the boss room is in 2020")
  check(bar() == boss_bar(hp), "the HUD shows the boss's hit points (found '" .. bar() .. "')")
  check(eye() == EYE_SHUT and T.nt_tile(GATE_COL, GATE_ROW) == GATE_SHUT and terminals() == TERM_IDLE .. "," .. TERM_IDLE, "the eye is shut, the gate shut, both terminals waiting")
  check(u8("foe_mask") == MASK_JETS, "round 1: only the two flame jets are active (mask " .. u8("foe_mask") .. ")")
  T.shot("boss-room")

  -- Away from a terminal B licks; at one it hacks. With the eye shut a lick takes nothing.
  hero.teleport(LEFT_TERM_X, TERM_STAND_Y); wait(REACT_FRAMES)
  press({b = true}, TAP_FRAMES)
  check(u8("tongue") == 0, "B at a terminal hacks, it does not lick")
  wait(SETTLE_FRAMES)
  on_platform("left")
  press({b = true}, TAP_FRAMES)
  check(u8("tongue") > 0, "B away from a terminal licks")
  wait(LICK_RESOLVE_FRAMES)
  check(u8("hp") == hp and bar() == boss_bar(hp), "a lick at a shut eye takes nothing")

  -- The tongue rides the hover bob: at every phase of it, it stays TONGUE_DY px below the top of Geeko's sprite. On the floor, out
  -- of reach of the flame jets (they would knock Geeko away and blink him out).
  wait_until(function() return u8("invuln") == 0 end, T.tuning("INVULN_FRAMES") + TIMEOUT_MARGIN_FRAMES)      -- not blinking after an earlier hit
  hero.teleport(FLOOR_LEFT_X, FLOOR_Y)
  wait(TELEPORT_FRAMES)
  press({right = true}, TURN_TAP_FRAMES)
  wait(TURN_FRAMES)
  local follows, seen, heights = true, {}, {}
  for phase = 0, BOB_PHASES - 1 do
    wait(phase * BOB_STEP_FRAMES)
    press({b = true}, TAP_FRAMES)
    wait(REACT_FRAMES)
    local tongue_i, geeko_i = T.oam_index(TONGUE_TILE), T.oam_index(GEEKO_TILE)
    local d = tongue_i and geeko_i and emu.read(tongue_i * OAM_ENTRY_BYTES, T.OAM) - emu.read(geeko_i * OAM_ENTRY_BYTES, T.OAM)
    seen[#seen + 1] = tostring(d)
    heights[geeko_i and emu.read(geeko_i * OAM_ENTRY_BYTES, T.OAM) or 0] = true
    follows = follows and d == TONGUE_DY
    wait(T.tuning("TONGUE_WAIT_FRAMES"))
  end
  local n = 0
  for _ in pairs(heights) do n = n + 1 end
  check(n > 1, "Geeko really bobs over those phases (" .. n .. " heights)")
  check(follows, "the tongue follows the bob (its offset from Geeko's top, over " .. BOB_PHASES .. " phases: " .. table.concat(seen, " ") .. ")")

  -- Opening 1 (the left terminal, from the left platform): hits 1-3 shut the eye, the terminals come back, the laser joins.
  round(LEFT_TERM_X, "left", hits, hp)
  hp = hp - hits
  check(eye() == EYE_SHUT, "the eye shuts after " .. hits .. " hits")
  check(terminals() == TERM_IDLE .. "," .. TERM_IDLE, "the terminals come back when the eye shuts")
  check(bar() == boss_bar(hp), "the HUD counts down (found '" .. bar() .. "')")
  check(u8("foe_mask") == MASK_JETS_AND_FLAMES, "round 2: the floor flames join the jets (mask " .. u8("foe_mask") .. ")")
  T.shot("boss-eye-shut")

  -- The floor flames: drawn between the vents, and they burn Geeko.
  check(T.nt_tile(VENT_LEFT_COL, FLAME_ROW) == VENT_TILE and T.nt_tile(VENT_RIGHT_COL, FLAME_ROW) == VENT_TILE, "the floor flames have a vent at each end")
  local cycle = T.tuning("ROOM_FOE_CYCLE")
  check(wait_until(function() return T.nt_tile(FLAME_MID_COL, FLAME_ROW) == FLAME_TILE end, cycle + FALL_FRAMES), "the floor flames are drawn between the vents")
  wait_until(function() return u8("invuln") == 0 end, T.tuning("INVULN_FRAMES") + FALL_FRAMES)    -- a jet may have burned Geeko during the licks
  hero.teleport(FLOOR_CLEAR_X, FLOOR_DROP_Y)
  local t0 = u16("time_left")
  wait(T.tuning("FOE_WARN_FRAMES") + FALL_FRAMES)       -- the flames may only blink at first
  local lost = t0 - u16("time_left")
  check(lost >= T.tuning("ROOM_HIT_TIME_PENALTY_S") * FRAMES_PER_S, "the floor flames burn Geeko (time lost: " .. lost .. " frames)")

  -- Opening 2 (the right terminal, from the right platform): the drone joins.
  round(RIGHT_TERM_X, "right", hits, hp)
  hp = hp - hits
  check(eye() == EYE_SHUT and u8("foe_mask") == MASK_ALL, "round 3: the drone joins (mask " .. u8("foe_mask") .. ")")

  -- The eye closes by itself when nobody licks it.
  check(hack(LEFT_TERM_X), "hack again")
  check(wait_until(function() return eye() == EYE_SHUT end, T.tuning("BOSS_OPEN_FRAMES") + TIMEOUT_MARGIN_FRAMES), "an unused opening ends by itself after BOSS_OPEN_FRAMES")
  check(u8("hp") == hp, "nothing was lost meanwhile")

  -- Sprites per scanline with everything on and the tongue out.
  on_platform("left")
  local worst = 0
  press({b = true}, TAP_FRAMES)
  for _ = 1, SPRITE_SAMPLE_FRAMES do worst = math.max(worst, T.max_sprites_per_scanline()); wait(1) end
  print("INFO  boss room, all foes and the tongue: " .. worst .. " sprites on the busiest scanline")
  wait(T.tuning("TONGUE_WAIT_FRAMES"))

  -- Opening 3: the last hits. The boss is beaten: the eye shuts, the foes go, the overload runs (flashes,
  -- three eye cracks, the room shaking under a still HUD), then the gate opens.
  round(LEFT_TERM_X, "left", hits, hp)
  check(bar() == boss_bar(0), "no hit points left (found '" .. bar() .. "')")
  wait(REACT_FRAMES)
  check(u8("foe_mask") == MASK_NONE and eye() == EYE_SHUT, "the foes are off and the eye shuts")
  check(T.nt_tile(GATE_COL, GATE_ROW) == GATE_SHUT, "the gate stays shut during the overload")
  local WHITE = 0x30
  check(wait_until(function() return T.palette(0) == WHITE end, 20), "the overload flashes the backdrop")
  local crack_cols = { {14, 15}, {17, 16}, {16, 17} }
  for k = 1, 3 do
    local c, r = crack_cols[k][1], crack_cols[k][2]
    check(wait_until(function() return T.nt_tile(c, r) == CRACK_HEAVY end, 70), "eye crack " .. k .. " appears during the overload")
  end
  check(wait_until(function() return T.nt_tile(GATE_COL, GATE_ROW) == GATE_OPEN end, T.tuning("BOSS_OVERLOAD_FRAMES") + TIMEOUT_MARGIN_FRAMES), "the gate opens after the overload")
  T.shot("boss-beaten")
  hero.teleport(GATE_X, FLOOR_Y)
  check(wait_until(function() return u8("game_state") == STATE.RESULT end, STATE_FRAMES), "the gate ends the room")

  -- The WIN card: the clock left, the finish bonus and the final score (plan 7.4, D13).
  wait(REACT_FRAMES)
  local secs = u16("time_left") // FRAMES_PER_S
  local bonus = secs * T.tuning("FINISH_POINTS_PER_S")
  check(T.on_screen("BLACKBOX CORP PURGED"), "the WIN card follows the boss")
  check(chr_intact(), "the card's empty background is blank, not CHR-RAM noise")
  check(T.on_screen(string.format("TIME LEFT %d:%02d", secs // 60, secs % 60)), "the WIN card shows the clock left")
  check(T.on_screen(string.format("FINISH BONUS %05d", bonus)), "the WIN card shows the finish bonus (" .. bonus .. ")")
  check(T.blank_glyphs() == "", "every character of the WIN card has a glyph (blank: '" .. T.blank_glyphs() .. "')")
  T.shot("boss-win")
  press({a = true}, TAP_FRAMES)
  check(wait_until(function() return u8("game_state") == STATE.STORY end, STATE_FRAMES), "A on the WIN card shows the ending story")
end

T.run(body, MAX_RUN_FRAMES)
