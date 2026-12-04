-- Headless smoke test of the race for Mesen2 (--testRunner). Run with `make test`.
-- Helpers live in tests/lib.lua; balance numbers come from src/tuning.h.
local T = dofile((os.getenv("ROOT") or ".") .. "/tests/lib.lua")
local OAM_SPRITES, OAM_ENTRY_BYTES, OAM_Y_HIDDEN, OAM_X, BYTE_MAX, GEEKO_X, GEEKO_TILE, HUD_COL, BUG_H, BOOT_FRAMES, REACT_FRAMES, MAX_SPRITES_PER_LINE = T.import("OAM_SPRITES OAM_ENTRY_BYTES OAM_Y_HIDDEN OAM_X BYTE_MAX GEEKO_X GEEKO_TILE HUD_COL BUG_H BOOT_FRAMES REACT_FRAMES MAX_SPRITES_PER_LINE")
local sym, u8, u16, poke, check = T.import("sym u8 u16 poke check")
local wait, press, wait_until, tuning, STATE = T.import("wait press wait_until tuning STATE")

local FPS = 60                        -- time_left counts frames
local PENALTY = tuning("HIT_TIME_PENALTY_S") * FPS      -- frames
local OBS_SIZE, OBS_BUG, OBS_DRONE = T.import("OBS_SIZE OBS_BUG OBS_DRONE")
local start_game, set_obstacle, plant = T.import("start_game set_obstacle plant")

-- Screen, OAM and fixed point.
local PPUSCROLL = 0x2005
local SCREEN_LINES = 240              -- the first line below the picture; a sprite with y >= this is off screen
local OAM_ENTRY = 4     -- sprites in OAM, bytes per sprite, offset of its x
local FIXED = 256                     -- positions are 8.8 fixed point
local SPLIT_LINE = 31                 -- the HUD occupies scanlines 8..23 (tile rows 1-2), its rule 31; the scroll split lands on 31 (sprite 0 hit)

-- Sprite tiles (OAM) and background colours.
local BUG_TILE, SHADOW_TILE = 0x10, 0x22     -- Geeko's top-left, a bug's, the jump shadow
local BLACK, SKY_BLUE, SKY_ENTRY = 0x0f, 0x21, 7                -- the race: black street, blue sky (palette entry 7)

-- HUD and screens, in tiles (nametable A).
local HUD_TOP_ROW, HUD_LOWER_ROW = 1, 2
local HUD_TOP_LEN, HUD_LOWER_LEN = 25, 29                       -- clock, year and multiplier; speed, score and hi score
local HUD_LABEL_LEN, HUD_CLOCK_COL, HUD_CLOCK_LEN, HUD_MULT_COL = 5, 6, 5, 25     -- "TIME ", "08:00", the digit after "X"
local TITLE_ART_COL, TITLE_ART_ROW = 20, 2
local OVER_ART_ROW = 4
local OVER_COL, OVER_ROW, OVER_TEXT = 1, 6, "GAME OVER"
local SCORE_COL, SCORE_ROW = 1, 8
local RANK_COL, RANK_ROW, RANK_TEXT = 1, 9, "RANK SYSADMIN     "
local RESTART_COL, RESTART_ROW, RESTART_TEXT = 5, 20, "PRESS START TO RESTART"
local BRIEF_COL, BRIEF_ROW, BRIEF_TITLE = 9, 4, "LEVEL 1: ROOM"
local BRIEF_HINT_COL, BRIEF_HINT_ROW, BRIEF_HINT = 2, 7, "HACK ALL TERMINALS"
local ROOM_HACK_LABEL, ROOM_HACK_TEXT = "HACK ", "HACK 0/2"     -- the HUD's lower row in room 1: two terminals to hack

-- Obstacle layout (struct Obstacle in obstacles.c): byte offsets, slots, sizes.
local OBS_X, OBS_Y, OBS_TYPE, OBS_ACTIVE, OBS_LANE, OBS_PHASE = 0, 1, 4, 5, 8, 9
local OBS_SLOTS = 2
local DRONE_H = 10         -- box heights
local GROUND_LIFT, DRONE_LIFT = 1, 8  -- a ground thing is drawn this many px above its lane, a drone this many (T.set_obstacle)
local GEEKO_BOX_X = 46                -- an obstacle x that overlaps Geeko (as T.plant)
local NO_SPAWNS = 255                 -- spawn_timer value: nothing spawns meanwhile
local INVULN_MAX = 255                -- invuln value: never runs out within a test

-- Tolerances.
local CLOCK_SLACK_FRAMES = 4          -- the clock runs a little while a test plants an obstacle
local DRONE_SPAWN_SLACK_FRAMES = 70   -- ... and while it waits for a random drone
local START_SLACK_FRAMES = 20         -- the clock counts down a little before the first check
local SCORE_SLACK = 8                 -- points the score gains from the frames that pass
local MPH_TOL = 1                     -- MPH, the speed steps at frame boundaries
local RACE_TOL_FRAMES = 60

-- Jumps (px): a held jump rises this far +-JUMP_TOL_PX; a tap rises more than HOP_MIN_PX and less than HOP_MAX_PX.
local JUMP_HELD_PX, JUMP_TOL_PX = 49, 2
local HOP_MIN_PX, HOP_MAX_PX = 2, 24
local CLEAR_JUMP_PX = 30              -- high enough to pass over a ground obstacle

-- Lanes (px).
local LANE_STEP_FRAMES, LANE_STEP_TOL = 10, 1     -- hold Down this long: Geeko moves that many frames' worth of LANE_SPEED, +-1
local LANE_MISS_DY, LANE_HIT_DY = 40, 8           -- an obstacle this far off Geeko's lane misses, this near still hits
local DRAW_GEEKO_LANE, DRAW_NEAR_LANE, DRAW_FAR_LANE = 180, 200, 160    -- the draw-order test: Geeko, a nearer and a farther lane
local DRAW_OBS_X, LANE_OBS_X = 100, 120           -- obstacle x clear of Geeko
local OFF_LANE_DY = 60                            -- a lane Geeko is not on
local SAMPLE_X = 200                              -- where a sampled foe is held

-- Frames to wait.
local SPLIT_WATCH_FRAMES = 20
local DUCK_FRAMES = 5                 -- B held: Geeko has ducked
local STAND_FRAMES = 2                -- B released: Geeko has stood up
local TAP_FRAMES = 1                  -- A tapped
local CREDITS_FRAMES = 60            -- a key has switched between the title and the credits
local SETTLE_FRAMES = 2               -- the game has reacted to a poked value
local AIRBORNE_FRAMES = 5             -- after a jump starts, Geeko is in the air
local SHADOW_FRAMES = 8               -- ... and the shadow is drawn
local EARLY_RELEASE_FRAMES = 2        -- A released early: a short jump
local LAND_FRAMES = 120               -- a jump has landed
local BOB_SAMPLE_FRAMES = 70          -- the hover bob is seen over this many frames
local JUMP_SAMPLE_FRAMES, HOP_SAMPLE_FRAMES = 70, 40
local SCORE_FRAMES = 40               -- the score has gone up
local MUSIC_FRAMES = 120              -- the music sounds
local LANE_TOP_FRAMES, LANE_BOTTOM_FRAMES = 100, 120   -- long enough to run from the other end of the road to this one
local INVULN_FRAMES = 200             -- the invulnerability is over
local AIM_TRIES = 4                   -- spawns watched for the lane aim
local SPAWN_FRAMES = 2                -- a forced spawn has happened
local BOB_CYCLE_FRAMES = 90           -- longer than a foe's 64-frame cycle
local MPH_STEP_FRAMES = 120           -- the speed ticks up
local SCROLL_FRAMES = 30              -- the scroll is measured over this many frames
local CLEAR_JUMP_FRAMES = 30          -- Geeko is high over the road
local DRONE_TRIES = 600               -- frames spent waiting for the game to roll a drone
local SHAKE_EXTRA_FRAMES = 12         -- watched after SHAKE_FRAMES
local SHAKE_SHOT_FRAME = 5            -- a screenshot in the middle of the shake
local CLOCK_OUT_FRAMES = 130          -- the clock reaches 0 (it is poked to 120)
local OVER_TRACK_FRAMES = 300         -- the game over track sounds
local WARP_FRAMES = 120               -- the warp ends
local BRIEF_WAIT_FRAMES = 120         -- the briefing stands still this long
local CLEAN_RACE_MAX_FRAMES = 4500
local WATCHDOG_FRAMES = 16000

-- Shake: the frames (counted back from SHAKE_FRAMES) where it is already small; the frames after SHAKE_FRAMES where it must be over.
local SHAKE_LATE_FROM, SHAKE_LATE_TO, SHAKE_OVER_AFTER = 12, 3, 6
local SHAKE_LATE_PX = 1               -- the shake shrinks to this before it ends
local SHAKE_GLUED_MIN = 8             -- frames in which the sprites are seen shaken

-- Race model.
local MULT_STREAK = 2                 -- the multiplier after three dodges in a row
local CRASH_TEST_MPH_ABOVE = 30       -- a test crash starts this far above MPH_START: a crash never takes the speed below it
local THROTTLE_MPH = 4                -- the speed climbs this many MPH in 4 * RACE_FRAMES_PER_MPH frames
local AIM_MIN_SPAWNS = 2
local DRONE_BOB_SLACK_PX, BUG_HOP_SLACK_PX = 2, 4   -- a foe must rise to within this of its full bob / hop
local GAMEOVER_TRACK, INTRO_TRACK = 5, 0            -- music_playing
local GAMEOVER_TEST_SCORE, GAMEOVER_TEST_LEFT = 14000, 120   -- the clock left (frames) when the game-over test starts
local RACE_S, RACE_NOMINAL_TOL_FRAMES = 30, 100       -- a clean race takes about RACE_S seconds, +- this many frames
local MIN_CLEAN_DODGES = 21                           -- era 0 is the easiest: measured ~26 dodges (was ~33 before difficulty scaling), with a ~20% margin

-- Model of a flawless game: races, the 12 terminals of the four rooms (the boss's two give no points or
-- time), 5 clean rooms (the boss's too), the boss's hit points and the clock left at the end times
-- FINISH_POINTS_PER_S. Room and boss times are guesses until the rooms are measured; the target is 25,000.
local MODEL_RACES, MODEL_TERMINALS, MODEL_CLEAN_ROOMS = 4, 12, 5
local MODEL_ROOMS_S, MODEL_BOSS_S = 25 + 35 + 40 + 50, 60
local MODEL_TARGET_POINTS, MODEL_TOL_POINTS = 25000, 500

-- The 8-sprites-per-scanline worst case: both obstacle slots at Geeko's height.
local WORST_X, WORST_X_STEP = 130, 40
local WORST_SAMPLE_FRAMES = 8         -- the trail's second flame flickers

-- Scanlines (< SCREEN_LINES) on which the game writes PPUSCROLL mid-frame, i.e. where split() lands.
local split_lines = {}
emu.addMemoryCallback(function()
  local line = emu.getState()["ppu.scanline"]
  if line < SCREEN_LINES then split_lines[line] = true end
end, emu.callbackType.write, PPUSCROLL, PPUSCROLL)

local function hex(v) return string.format("%02x", v) end
local function px(fixed) return fixed / FIXED end
local function hud_top() return T.nt_text(HUD_COL, HUD_TOP_ROW, HUD_TOP_LEN) end
local function hud_row() return T.nt_text(HUD_COL, HUD_LOWER_ROW, HUD_LOWER_LEN) end
local function shows(col, row, text) return T.nt_text(col, row, #text) == text end
-- The top HUD row rebuilt from its own pieces for a year: the layout, whatever the clock and multiplier say.
local ROOM_1_YEAR = 1990     -- the first room is in 1990
local function hud_top_for(year)
  return T.nt_text(HUD_COL, HUD_TOP_ROW, HUD_LABEL_LEN) .. T.nt_text(HUD_CLOCK_COL, HUD_TOP_ROW, HUD_CLOCK_LEN)
         .. "  YEAR " .. year .. "  X" .. T.nt_text(HUD_MULT_COL, HUD_TOP_ROW, 1)
end

local function no_spawns() poke(sym.spawn_timer, NO_SPAWNS) end
local function spawn_now() poke(sym.spawn_timer, 0) end
local function slot_addr(slot) return sym.obstacles + slot * OBS_SIZE end
local function deactivate(slot) poke(slot_addr(slot) + OBS_ACTIVE, 0) end
-- A bug on a lane, as the game places it.
local function put_bug(slot, x, lane) set_obstacle(slot, x, lane - GROUND_LIFT, BUG_H, OBS_BUG) end
local function plant_bug(lane) plant(OBS_BUG, lane - GROUND_LIFT, BUG_H) end

-- Let the game spawn a drone itself (the type is random) and drop it onto the player's lane, keeping
-- the height the game gives a drone above its lane. Other types are discarded.
-- 1990 has no drones, so temporarily set epoch to 1 around the spawn.
local function plant_spawned_drone(lane)
  local old_epoch = u8("epoch")
  poke(sym.epoch, 1)
  for _ = 1, DRONE_TRIES do
    spawn_now()
    wait(1)
    for slot = 0, OBS_SLOTS - 1 do
      local o = slot_addr(slot)
      if emu.read(o + OBS_ACTIVE, T.RAM) == 1 then
        if emu.read(o + OBS_TYPE, T.RAM) == OBS_DRONE then
          poke(sym.epoch, old_epoch)
          no_spawns()
          poke(o + OBS_X, GEEKO_BOX_X)    -- on Geeko: x, his lane, the lowest point of the bob
          poke(o + OBS_LANE, lane)
          poke(o + OBS_PHASE, 0)
          wait(SETTLE_FRAMES)
          return true
        end
        deactivate(slot)
      end
    end
  end
  poke(sym.epoch, old_epoch)
  return false
end

local player = T.geeko("race_geeko")

local function wait_vulnerable() wait_until(function() return u8("invuln") == 0 end, INVULN_FRAMES) end

local function body()
  if not T.needs("DEV_INVULNERABLE", 0) then return end
  wait(BOOT_FRAMES)
  check(u8("game_state") == STATE.TITLE, "boots to title screen")
  check(u8("music_playing") == INTRO_TRACK, "the title screen plays the intro track (track " .. u8("music_playing") .. ")")
  local blank = T.blank_glyphs()
  check(blank == "", "every character on the title screen has a glyph (blank: '" .. blank .. "')")
  check(T.bg_hi_tile_from("assets/title.chr", 0) and T.nt_tile(TITLE_ART_COL, TITLE_ART_ROW + 1) ~= 0, "the title switches in the CHR banks of its picture and draws it")
  T.shot("title")

  T.section("credits")
  -- The credits (SELECT on the title): every CC-BY 3.0 track of the README's credits is named, with the
  -- license; A leads back to the title.
  check(T.on_screen("SELECT: CREDITS"), "the title announces the credits")
  press({select = true}, TAP_FRAMES)
  check(wait_until(function() return u8("game_state") == STATE.CREDITS end, CREDITS_FRAMES), "SELECT on the title shows the credits")
  wait(REACT_FRAMES)
  check(T.bg_hi_tile_from("assets/graphics.chr", 0x800), "leaving the title puts the game's CHR banks back")
  local readme = assert(io.open((os.getenv("ROOT") or ".") .. "/README.md")):read("a")
  local by_count = 0
  for title in readme:gmatch('"([^"]+)" by [^,\n]+, CC%-BY 3%.0') do
    by_count = by_count + 1
    check(T.on_screen(title:upper()), "the credits name the CC-BY track " .. title)
  end
  check(by_count > 0 and T.on_screen("CC-BY 3.0") and T.on_screen("CREATIVECOMMONS.ORG/") and T.on_screen("LICENSES/BY/3.0"), "the credits give the CC-BY 3.0 license (" .. by_count .. " tracks in the README)")
  check(T.blank_glyphs() == "", "every character of the credits has a glyph (blank: '" .. T.blank_glyphs() .. "')")
  T.shot("credits")
  wait(CREDITS_FRAMES)
  check(u8("game_state") == STATE.CREDITS, "the credits wait for a key")
  press({a = true}, TAP_FRAMES)
  check(wait_until(function() return u8("game_state") == STATE.TITLE end, CREDITS_FRAMES) and T.on_screen("PRESS START OR A"), "A leads back to the title")

  check(start_game(), "Start begins the game")
  check(u8("mph") == tuning("MPH_START"), "starts at " .. tuning("MPH_START") .. " MPH")
  local full = tuning("GAME_TIME_S") * FPS
  check(u16("time_left") > full - START_SLACK_FRAMES and u16("time_left") <= full, "the clock starts full")
  check(hud_top() == T.full_clock() .. "  YEAR 1985  X1", "HUD row 1 shows the clock, year and multiplier (found '" .. hud_top() .. "')")
  check(T.palette(0) == BLACK and T.palette(SKY_ENTRY) == SKY_BLUE, "the race is a black-backed street with a blue sky colour (background " .. hex(T.palette(0)) .. ", sky " .. hex(T.palette(SKY_ENTRY)) .. ")")
  no_spawns()

  T.section("clock blink")
  -- In its last CLOCK_WARN_S seconds the clock blinks (hud.c): digits, then blank, for 8 frames each.
  -- Read the PPU each frame of a watch, as the clock is drawn on the top row.
  local BLINK_WATCH_FRAMES, BLANK_CLOCK = 32, string.rep(" ", HUD_CLOCK_LEN)
  local function watch_clock()
    local digits, blank, other = false, false, false
    for _ = 1, BLINK_WATCH_FRAMES do
      wait(1)
      local text = T.nt_text(HUD_CLOCK_COL, HUD_TOP_ROW, HUD_CLOCK_LEN)
      if text:match("^%d%d:%d%d$") then digits = true
      elseif text == BLANK_CLOCK then blank = true
      else other = true end
    end
    return digits, blank, other
  end
  local warn, saved_left = tuning("CLOCK_WARN_S"), u16("time_left")
  T.poke16("time_left", (warn + 10) * FPS)
  local digits, blank, other = watch_clock()
  check(digits and not blank and not other, "the clock shows its digits above CLOCK_WARN_S (digits " .. tostring(digits) .. ", blank " .. tostring(blank) .. ")")
  T.poke16("time_left", (warn - 10) * FPS)
  digits, blank, other = watch_clock()
  check(digits and blank and not other, "the clock blinks in its last CLOCK_WARN_S seconds (digits " .. tostring(digits) .. ", blank " .. tostring(blank) .. ")")
  T.poke16("time_left", saved_left)
  digits, blank, other = watch_clock()
  check(digits and not blank and not other, "the clock stops blinking above CLOCK_WARN_S again")

  T.section("scroll split")
  -- The scroll split must land on SPLIT_LINE so the playfield scrolls from the line below.
  -- A hit earlier scrolls the bottom strokes of the HUD text.
  split_lines = {}
  wait(SPLIT_WATCH_FRAMES)
  local lines = {}
  for line in pairs(split_lines) do lines[#lines + 1] = line end
  check(#lines == 1 and lines[1] == SPLIT_LINE, "scroll split lands on scanline " .. SPLIT_LINE .. " (found: " .. table.concat(lines, ",") .. ")")

  press({b = true}, DUCK_FRAMES)
  check(u8("race_geeko_ducking") == 1, "B ducks")
  wait(STAND_FRAMES)
  check(u8("race_geeko_ducking") == 0, "releasing B stands up")

  local ground = player.y()
  local lane0 = math.floor(px(ground))       -- the start lane
  T.section("hoverboard")
  -- The hoverboard floats: standing in his lane, Geeko is drawn up to GEEKO_BOB_PX px above it and never below.
  local blo, bhi = BYTE_MAX, 0
  for _ = 1, BOB_SAMPLE_FRAMES do
    no_spawns()
    wait(1)
    local i = T.oam_index(GEEKO_TILE)
    if i then local y = emu.read(i * OAM_ENTRY, T.OAM); blo, bhi = math.min(blo, y), math.max(bhi, y) end
  end
  check(bhi == lane0 and bhi - blo == tuning("GEEKO_BOB_PX"), "Geeko bobs on the hoverboard (drawn at y " .. blo .. ".." .. bhi .. ", his lane is " .. lane0 .. ")")
  press({a = true}, TAP_FRAMES)
  wait(AIRBORNE_FRAMES)
  check(player.grounded() == 0 and player.y() < ground, "A jumps")
  check(wait_until(function() return player.grounded() == 1 end, LAND_FRAMES)
        and player.y() == ground, "lands back on the ground")

  T.section("jump")
  -- The jump is the code shared with the rooms (geeko.c): a held jump rises 49 px, a tap hops less.
  local top = ground
  T.hold({a = true})
  for _ = 1, JUMP_SAMPLE_FRAMES do wait(1); top = math.min(top, player.y()) end
  T.hold({})
  check(px(ground - top) >= JUMP_HELD_PX - JUMP_TOL_PX and px(ground - top) <= JUMP_HELD_PX + JUMP_TOL_PX, "a held jump rises about " .. JUMP_HELD_PX .. " px, as in the rooms (" .. string.format("%.1f", px(ground - top)) .. ")")
  wait_until(function() return player.grounded() == 1 end, LAND_FRAMES)
  wait(REACT_FRAMES)
  top = ground
  press({a = true}, EARLY_RELEASE_FRAMES)
  for _ = 1, HOP_SAMPLE_FRAMES do wait(1); top = math.min(top, player.y()) end
  check(px(ground - top) > HOP_MIN_PX and px(ground - top) < HOP_MAX_PX, "letting go of A early gives a shorter jump (" .. string.format("%.1f", px(ground - top)) .. " px)")
  wait_until(function() return player.grounded() == 1 end, LAND_FRAMES)
  wait(REACT_FRAMES)

  wait(SCORE_FRAMES)
  check(u16("score") > 0, "score increases while playing")
  check(wait_until(function() return T.sounding():find("square1") ~= nil end, MUSIC_FRAMES), "music plays while playing (Pulse 1 sounds)")
  T.shot("playing")

  T.section("lanes")
  -- Lanes: Up and Down move Geeko across the road (LANE_SPEED px a frame, between LANE_TOP_Y and
  -- LANE_BOTTOM_Y); A still jumps and Up does not; a jump lands in its lane; obstacles hit by box
  -- overlap, so one on a far lane misses, one a few px off still hits; nearer ones are drawn over Geeko.
  local TOP, BOTTOM, SPEED = tuning("LANE_TOP_Y"), tuning("LANE_BOTTOM_Y"), tuning("LANE_SPEED")
  local function lane() return math.floor(px(player.y())) end
  local function quiet(n) no_spawns(); wait(n) end   -- no random spawns meanwhile
  T.hold({down = true}); quiet(LANE_STEP_FRAMES); T.hold({})
  check(lane() - lane0 >= (LANE_STEP_FRAMES - LANE_STEP_TOL) * SPEED and lane() - lane0 <= (LANE_STEP_FRAMES + LANE_STEP_TOL) * SPEED, "Down moves Geeko down the road " .. SPEED .. " px a frame (lane " .. lane() .. ")")
  T.hold({up = true}); quiet(REACT_FRAMES)
  check(player.grounded() == 1, "Up alone does not jump")
  quiet(LANE_TOP_FRAMES); T.hold({})
  check(lane() == TOP, "the farthest lane stops at " .. TOP .. " (lane " .. lane() .. ")")
  T.hold({down = true}); quiet(LANE_BOTTOM_FRAMES); T.hold({})
  check(lane() == BOTTOM, "the nearest lane stops at " .. BOTTOM .. " (lane " .. lane() .. ")")
  local function visible(what)
    check(T.lowest_sprite_line() <= T.VISIBLE_BOTTOM, what .. " stays above the hidden bottom lines (lowest sprite pixel on line " ..
          T.lowest_sprite_line() .. ", visible down to " .. T.VISIBLE_BOTTOM .. ")")
  end
  visible("Geeko in the nearest lane")
  put_bug(0, LANE_OBS_X, BOTTOM); wait(SETTLE_FRAMES)
  visible("an obstacle in the nearest lane")
  deactivate(0)
  wait(REACT_FRAMES)
  press({a = true}, TAP_FRAMES)
  wait(SHADOW_FRAMES)
  check(player.grounded() == 0 and T.oam_index(SHADOW_TILE) ~= nil, "a jump shows the shadow on the lane")
  visible("the shadow in the nearest lane")
  check(wait_until(function() return player.grounded() == 1 end, LAND_FRAMES) and lane() == BOTTOM, "a jump lands in the lane it started from")
  wait(SETTLE_FRAMES)
  check(T.oam_index(SHADOW_TILE) == nil, "no shadow on the ground")
  local t0 = u16("time_left")
  plant_bug(BOTTOM - LANE_MISS_DY)
  check(u8("invuln") == 0 and t0 - u16("time_left") <= CLOCK_SLACK_FRAMES, "an obstacle on a lane " .. LANE_MISS_DY .. " px away misses Geeko")
  plant_bug(BOTTOM - LANE_HIT_DY)
  check(u8("invuln") > 0, "an obstacle " .. LANE_HIT_DY .. " px off Geeko's lane still hits him")
  wait_vulnerable()
  T.set_lane(DRAW_GEEKO_LANE)
  deactivate(1)                                         -- slot 1 empty: the first bug in OAM is slot 0's
  put_bug(0, DRAW_OBS_X, DRAW_NEAR_LANE)                -- a lane nearer than Geeko's: drawn first
  wait(REACT_FRAMES)
  check(T.oam_index(BUG_TILE) < T.oam_index(GEEKO_TILE), "an obstacle nearer than Geeko is drawn over him")
  put_bug(0, DRAW_OBS_X, DRAW_FAR_LANE)                 -- a lane farther: drawn after him
  wait(REACT_FRAMES)
  check(T.oam_index(BUG_TILE) > T.oam_index(GEEKO_TILE), "an obstacle farther than Geeko is drawn behind him")
  set_obstacle(0, 0, 0, BUG_H, OBS_BUG); deactivate(0)
  T.set_lane(lane0)
  wait(REACT_FRAMES)

  T.section("throttle")
  -- Right is the throttle: holding it makes the MPH climb BOOST_MULT times faster.
  local MULT = tuning("BOOST_MULT")
  local m0, f0 = u8("mph"), THROTTLE_MPH * tuning("RACE_FRAMES_PER_MPH")
  T.hold({right = true}); quiet(f0); T.hold({})
  local gained = u8("mph") - m0
  check(gained >= THROTTLE_MPH * MULT - MPH_TOL and gained <= THROTTLE_MPH * MULT + MPH_TOL, "holding Right climbs " .. MULT .. "x faster: " .. gained .. " MPH in " .. f0 .. " frames, " .. THROTTLE_MPH .. " without")
  m0 = u8("mph")
  quiet(f0)
  check(u8("mph") - m0 >= THROTTLE_MPH - MPH_TOL and u8("mph") - m0 <= THROTTLE_MPH + MPH_TOL, "without Right the climb is the normal one (" .. (u8("mph") - m0) .. " MPH in " .. f0 .. " frames)")

  T.section("obstacle aim")
  -- The game aims its obstacles at Geeko's lane: every spawn is within LANE_AIM of it.
  local AIM = tuning("LANE_AIM")
  for slot = 0, OBS_SLOTS - 1 do deactivate(slot) end      -- clear stale ones
  local aimed, spawns = true, 0
  for _ = 1, AIM_TRIES do
    spawn_now()
    wait(SPAWN_FRAMES)
    for slot = 0, OBS_SLOTS - 1 do
      local o = slot_addr(slot)
      if emu.read(o + OBS_ACTIVE, T.RAM) == 1 then
        spawns = spawns + 1
        if math.abs(emu.read(o + OBS_LANE, T.RAM) - lane0) > AIM then aimed = false end
        deactivate(slot)
      end
    end
  end
  check(spawns >= AIM_MIN_SPAWNS and aimed, "obstacles spawn within " .. AIM .. " px of Geeko's lane (" .. spawns .. " spawns)")
  no_spawns()

  -- Foes move up and down. The drone only rises above its flying line (never into a ducking Geeko); the
  -- bug sits on the ground for half of its 64-frame cycle, then hops up by BUG_HOP_PX.
  local function sample_y(typ, y, h, n)
    set_obstacle(0, SAMPLE_X, y, h, typ)
    local lo, hi = BYTE_MAX, 0
    for _ = 1, n do
      poke(sym.obstacles + OBS_X, SAMPLE_X)              -- hold it in place: it would scroll off the screen
      wait(1)
      local v = emu.read(sym.obstacles + OBS_Y, T.RAM)
      lo, hi = math.min(lo, v), math.max(hi, v)
    end
    deactivate(0)
    return lo, hi
  end
  local far = lane0 + OFF_LANE_DY                        -- a lane Geeko is not on
  local drone_y, bug_y = far - DRONE_LIFT, far - GROUND_LIFT
  local lo, hi = sample_y(OBS_DRONE, drone_y, DRONE_H, BOB_CYCLE_FRAMES)
  check(hi == drone_y and lo <= drone_y - (tuning("DRONE_BOB_PX") - DRONE_BOB_SLACK_PX), "a drone bobs up from its flying line and never below it (y " .. lo .. ".." .. hi .. ")")
  lo, hi = sample_y(OBS_BUG, bug_y, BUG_H, BOB_CYCLE_FRAMES)
  check(hi == bug_y and lo <= bug_y - (tuning("BUG_HOP_PX") - BUG_HOP_SLACK_PX), "a bug hops up from the ground and lands again (y " .. lo .. ".." .. hi .. ")")

  -- One main-loop iteration per video frame: scroll advances exactly speed_px every frame.
  -- (A frame that overruns vblank would skip an NMI and the HUD/scroll would stutter.)
  no_spawns()
  local m0 = u8("mph")                       -- start just after an mph step: speed_px cannot change in the window
  wait_until(function() return u8("mph") ~= m0 end, MPH_STEP_FRAMES)
  wait(REACT_FRAMES)
  local scroll0, speed = u16("scroll_x"), u8("speed_px")
  wait(SCROLL_FRAMES)
  check(u16("scroll_x") - scroll0 == speed * SCROLL_FRAMES, "main loop keeps up with 60 fps (no dropped frames; scrolled " .. (u16("scroll_x") - scroll0) .. ", speed " .. speed .. " x " .. SCROLL_FRAMES .. ", mph " .. u8("mph") .. ")")

  -- jumping clears a ground obstacle: no hit, no time lost beyond the frames that passed
  T.hold({a = true})                         -- hold A: a full jump
  wait_until(function() return player.y() < ground - CLEAR_JUMP_PX * FIXED end, CLEAR_JUMP_FRAMES)
  local t0 = u16("time_left")
  plant_bug(lane0)
  T.hold({})
  check(u8("game_state") == STATE.RACE and t0 - u16("time_left") <= CLOCK_SLACK_FRAMES, "jumping clears a ground obstacle")
  wait_until(function() return player.grounded() == 1 end, LAND_FRAMES)

  -- A hit slows Geeko, costs time, starts the invulnerability; it does not end the game. Start well above
  -- MPH_START: a crash never takes the speed below it.
  local M0 = tuning("MPH_START") + CRASH_TEST_MPH_ABOVE
  poke(sym.mph, M0)
  t0 = u16("time_left")
  plant_bug(lane0)
  check(u8("game_state") == STATE.RACE, "a crash does not end the game")
  check(u8("mph") == M0 - tuning("CRASH_MPH_LOSS"), "a crash costs " .. tuning("CRASH_MPH_LOSS") .. " MPH (now " .. u8("mph") .. ")")
  local lost = t0 - u16("time_left")
  check(lost >= PENALTY and lost <= PENALTY + CLOCK_SLACK_FRAMES, "a crash costs " .. tuning("HIT_TIME_PENALTY_S") .. " s of clock (lost " .. lost .. " frames)")
  check(u8("invuln") > 0, "a crash starts the invulnerability")

  -- The screen shakes for the first SHAKE_FRAMES of it: the scroll the NMI writes, and the sprites with it.
  -- Then it stops while the invulnerability goes on.
  local SP, SF, GX = tuning("SHAKE_PX"), tuning("SHAKE_FRAMES"), GEEKO_X
  local maxx, maxy, late_max, end_max, glued, unglued = 0, 0, 0, 0, 0, 0
  for f = 1, SF + SHAKE_EXTRA_FRAMES do
    wait(1)
    local x, y = T.vblank_scroll()
    maxx, maxy = math.max(maxx, x), math.max(maxy, y)
    if f >= SF - SHAKE_LATE_FROM and f <= SF - SHAKE_LATE_TO then late_max = math.max(late_max, x, y) end
    if f >= SF + SHAKE_OVER_AFTER then end_max = math.max(end_max, x, y) end
    local sx = u8("shake_x")
    if f == SHAKE_SHOT_FRAME then T.shot("shake") end
    if sx > 0 then
      local at_shaken, at_home = false, false
      for i = 0, OAM_SPRITES - 1 do
        local oy, ox = emu.read(sym.OAM_BUF + i * OAM_ENTRY, T.RAM), emu.read(sym.OAM_BUF + i * OAM_ENTRY + OAM_X, T.RAM)
        if oy < SCREEN_LINES and ox == GX - sx then at_shaken = true end
        if oy < SCREEN_LINES and ox == GX then at_home = true end
      end
      if at_shaken then glued = glued + 1 end
      if at_home then unglued = unglued + 1 end
    end
  end
  check(maxx == SP and maxy == SP, "the scroll shakes by up to " .. SP .. " px in x and y after a hit (found " .. maxx .. ", " .. maxy .. ")")
  check(late_max <= SHAKE_LATE_PX, "the shake shrinks to " .. SHAKE_LATE_PX .. " px before it ends (found " .. late_max .. ")")
  check(end_max == 0 and u8("invuln") > 0, "no shake after SHAKE_FRAMES, while the invulnerability goes on (found " .. end_max .. ", invuln " .. u8("invuln") .. ")")
  check(glued >= SHAKE_GLUED_MIN and unglued == 0, "Geeko's sprites shake with the screen (moved in " .. glued .. " frames, left in place in " .. unglued .. ")")
  t0 = u16("time_left")
  local m1 = u8("mph")                                   -- the speed climbs while we waited: compare with it
  plant_bug(lane0)
  check(u8("mph") >= m1 and t0 - u16("time_left") <= CLOCK_SLACK_FRAMES, "no second hit while invulnerable")
  wait_vulnerable()
  m1 = u8("mph")
  plant_bug(lane0)
  check(u8("mph") <= m1 - tuning("CRASH_MPH_LOSS") + MPH_TOL, "hit again once the invulnerability is over (mph " .. m1 .. " -> " .. u8("mph") .. ")")
  T.shot("crash")

  -- Dodges: an obstacle that passes Geeko untouched gives points times the multiplier.
  wait_vulnerable()
  local DODGE = tuning("DODGE_POINTS")
  local DODGE_X = 21                                 -- just left of Geeko, already past
  local function dodge()
    local s0, d0 = u16("score"), u16("dodges")
    put_bug(0, DODGE_X, lane0)
    wait(SETTLE_FRAMES)
    return u16("score") - s0, u16("dodges") - d0
  end
  local gain, count = dodge()
  check(count == 1 and gain >= DODGE and gain <= DODGE + SCORE_SLACK, "a dodge scores " .. DODGE .. " x1 (gained " .. gain .. ")")
  dodge(); dodge()
  check(u8("mult") == MULT_STREAK, "three dodges in a row raise the multiplier to " .. MULT_STREAK .. " (mult " .. u8("mult") .. ")")
  gain = dodge()
  check(gain >= MULT_STREAK * DODGE and gain <= MULT_STREAK * DODGE + SCORE_SLACK, "the next dodge scores x" .. MULT_STREAK .. " (gained " .. gain .. ")")
  plant_bug(lane0)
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
  wait(REACT_FRAMES)
  poke(sym.mph, M0)
  t0 = u16("time_left")
  check(plant_spawned_drone(lane0), "the game spawns another drone")
  check(u8("mph") == M0 and t0 - u16("time_left") <= DRONE_SPAWN_SLACK_FRAMES, "ducking player passes under a drone")
  T.hold({})

  -- The clock running out is the only game over; the screen shows score and rank, and it keeps the pad to
  -- itself for GAMEOVER_LOCK_FRAMES so it can be read. Then only Start restarts.
  poke(sym.invuln, INVULN_MAX)
  T.poke16("score", GAMEOVER_TEST_SCORE)
  T.poke16("time_left", GAMEOVER_TEST_LEFT)
  check(wait_until(function() return u8("game_state") == STATE.GAMEOVER end, CLOCK_OUT_FRAMES), "the game ends when the clock reaches 0")
  local lock = tuning("GAMEOVER_LOCK_FRAMES")
  press({start = true}, TAP_FRAMES)     -- too early: part of the lock
  wait(REACT_FRAMES)
  check(u8("game_state") == STATE.GAMEOVER, "Start in the first seconds of the game over screen is ignored")
  press({a = true}, TAP_FRAMES)
  wait(REACT_FRAMES)
  check(u8("game_state") == STATE.GAMEOVER, "A never restarts the game")
  wait(REACT_FRAMES + 1)   -- the text reaches the PPU through the VRAM buffer, one NMI later
  local shown = 0
  for i = 0, OAM_SPRITES - 1 do
    if emu.read(i * OAM_ENTRY_BYTES, T.OAM) < OAM_Y_HIDDEN then shown = shown + 1 end
  end
  check(shown == 0, "game over screen has no sprites (" .. shown .. " on screen)")
  check(shows(OVER_COL, OVER_ROW, OVER_TEXT) and shows(RESTART_COL, RESTART_ROW, RESTART_TEXT),
        "game over screen says GAME OVER / PRESS START TO RESTART")
  local score_text = string.format("SCORE %05d", u16("score"))
  check(shows(SCORE_COL, SCORE_ROW, score_text), "game over screen shows the score")
  check(shows(RANK_COL, RANK_ROW, RANK_TEXT), "game over screen shows the rank (found '" .. T.nt_text(RANK_COL, RANK_ROW, #RANK_TEXT) .. "')")
  local want = string.format("SPD:%02dMPH  SCR:%05d HI:%05d", u8("mph"), u16("score"), u16("hi_score"))
  check(hud_row() == want, "HUD shows the real numbers (screen '" .. hud_row() .. "', want '" .. want .. "')")
  check(wait_until(function() return shows(HUD_CLOCK_COL, HUD_TOP_ROW, "00:00") end, REACT_FRAMES), "the HUD clock shows 00:00")
  check(T.bg_hi_tile_from("assets/title.chr", 0) and T.nt_tile(TITLE_ART_COL, OVER_ART_ROW + 1) ~= 0, "the game over screen shows the surfing Geeko picture")
  wait(REACT_FRAMES)
  T.shot("gameover")

  check(u8("music_playing") == GAMEOVER_TRACK and wait_until(function() return T.sounding() ~= "" end, OVER_TRACK_FRAMES), "the game over screen plays its own track (track " .. u8("music_playing") .. ", sounding '" .. T.sounding() .. "')")
  wait(lock)      -- the pad is accepted again only now
  check(start_game("start") and u16("score") == 0, "Start after the game over pause restarts with score 0")
  check(u16("time_left") > full - START_SLACK_FRAMES, "restart refills the clock")

  -- A clean race: with the invulnerability held up (no hits), 88 MPH takes about 30 s, and the points
  -- of that race feed the model of a flawless run below.
  local frames = 0
  local reached = wait_until(function()
    poke(sym.invuln, INVULN_MAX)
    frames = frames + 1
    return u8("mph") >= tuning("MPH_WARP")
  end, CLEAN_RACE_MAX_FRAMES)
  local expected = (tuning("MPH_WARP") - tuning("MPH_START")) * tuning("RACE_FRAMES_PER_MPH")
  check(reached and frames >= expected - RACE_TOL_FRAMES and frames <= expected + RACE_TOL_FRAMES
        and frames >= (RACE_S * FPS - RACE_NOMINAL_TOL_FRAMES) and frames <= (RACE_S * FPS + RACE_NOMINAL_TOL_FRAMES),
        "a clean race reaches 88 MPH in about " .. RACE_S .. " s (" .. frames .. " frames, expected " .. expected .. ")")
  local race_score_1990, race_dodges_1990 = u16("score"), u16("dodges")
  print(string.format("INFO  clean race 1990: %d points, %d dodges, multiplier %d", race_score_1990, race_dodges_1990, u8("mult")))
  check(race_dodges_1990 >= MIN_CLEAN_DODGES, "a clean race passes at least " .. MIN_CLEAN_DODGES .. " obstacles (" .. race_dodges_1990 .. ")")
  check(u16("time_left") >= full - frames - RACE_TOL_FRAMES, "no time lost in the clean race")

  -- 88 MPH starts the time warp; for its first half second the race scene is frozen, with the fire trail.
  check(u8("game_state") == STATE.WARP, "88 MPH starts the warp")

  -- Worst case for the 8-sprites-per-scanline limit: both obstacle slots at Geeko's height plus
  -- the 88 MPH fire trail (frozen in the warp's first frames).
  for slot = 0, OBS_SLOTS - 1 do put_bug(slot, WORST_X + WORST_X_STEP * slot, lane0) end
  local function worst(n)   -- the trail's second flame flickers, so look at several frames
    local m = 0
    for _ = 1, n do m = math.max(m, T.max_sprites_per_scanline()); wait(1) end
    return m
  end
  wait(REACT_FRAMES)
  local most = worst(WORST_SAMPLE_FRAMES)
  check(most <= MAX_SPRITES_PER_LINE, "at most " .. MAX_SPRITES_PER_LINE .. " sprites per scanline at 88 MPH (found " .. most .. ")")

  -- The warp ends on the room's briefing, A starts the room (1990).
  check(wait_until(function() return u8("game_state") == STATE.BRIEF_ROOM end, WARP_FRAMES), "the warp ends on the room briefing")
  wait(REACT_FRAMES)
  check(shows(BRIEF_COL, BRIEF_ROW, BRIEF_TITLE) and shows(BRIEF_HINT_COL, BRIEF_HINT_ROW, BRIEF_HINT), "the room briefing is up (found '" .. T.nt_text(BRIEF_COL, BRIEF_ROW, #BRIEF_TITLE) .. "')")
  check(hud_top() == hud_top_for(ROOM_1_YEAR) and shows(HUD_COL, HUD_LOWER_ROW, ROOM_HACK_LABEL),
        "the HUD on the briefing is the room's, in 1990 (found '" .. hud_top() .. "' / '" .. T.nt_text(HUD_COL, HUD_LOWER_ROW, #ROOM_HACK_TEXT) .. "')")
  check(T.palette(0) == T.SCREEN_BACKDROP, "the briefing has the Hack Week teal background")
  local left = u16("time_left")
  wait(BRIEF_WAIT_FRAMES)
  check(u8("game_state") == STATE.BRIEF_ROOM and u16("time_left") == left, "the room briefing waits and the clock stands still")
  check(T.start_room(), "A on the room briefing starts the room")
  wait(REACT_FRAMES)
  check(T.palette(0) == BLACK, "a room has a black background (background colour " .. hex(T.palette(0)) .. ")")
  check(hud_top() == hud_top_for(ROOM_1_YEAR),
        "the HUD shows the room's year, 1990 (found '" .. hud_top() .. "')")
  check(shows(HUD_COL, HUD_LOWER_ROW, ROOM_HACK_TEXT), "the HUD shows the terminals to hack")
  T.shot("warp-room")

  local function start_era_race(era)
    check(T.open_map(), "open map for era " .. era)
    for _ = 1, era do press({right = true}, 2); wait(2) end
    wait(tuning("MAP_SKIP_FRAMES") + REACT_FRAMES)
    press({a = true}, 2)
    check(T.start_race(), "start era " .. era .. " race")
    wait(REACT_FRAMES)
    check(u8("epoch") == era, "race is in era " .. era)
  end

  local function run_clean_race()
    local s0 = u16("score")
    local d0 = u16("dodges")
    local f = 0
    local reached_race = wait_until(function()
      poke(sym.invuln, INVULN_MAX)
      f = f + 1
      return u8("mph") >= tuning("MPH_WARP")
    end, CLEAN_RACE_MAX_FRAMES)
    return reached_race, u16("score") - s0, u16("dodges") - d0, f
  end

  start_era_race(1)
  local reached_2000, score_2000, dodges_2000 = run_clean_race()
  check(reached_2000, "clean race 2000 reaches 88 MPH")
  print(string.format("INFO  clean race 2000: %d points, %d dodges", score_2000, dodges_2000))

  start_era_race(2)
  local reached_2010, score_2010, dodges_2010 = run_clean_race()
  check(reached_2010, "clean race 2010 reaches 88 MPH")
  print(string.format("INFO  clean race 2010: %d points, %d dodges", score_2010, dodges_2010))

  start_era_race(3)
  local reached_2020, score_2020, dodges_2020 = run_clean_race()
  check(reached_2020, "clean race 2020 reaches 88 MPH")
  print(string.format("INFO  clean race 2020: %d points, %d dodges", score_2020, dodges_2020))

  local race_scores_sum = race_score_1990 + score_2000 + score_2010 + score_2020

  -- Model of a flawless game: 4 clean races (sum of all 4 eras), the 12 terminals of the rooms, 5 clean
  -- rooms (the boss's too), the boss's hit points, and the clock left at the end times FINISH_POINTS_PER_S.
  -- Room and boss times are guesses until the rooms are measured; the target is 25,000.
  local boss_points = tuning("BOSS_HP") * tuning("BOSS_HIT_POINTS")
  local spent = MODEL_RACES * frames // FPS + MODEL_ROOMS_S + MODEL_BOSS_S - MODEL_TERMINALS * tuning("HACK_TIME_BONUS_S")
  local left_s = math.min(tuning("GAME_TIME_S") - spent, tuning("TIME_MAX_S"))
  local perfect = race_scores_sum + MODEL_TERMINALS * tuning("TERMINAL_POINTS") + MODEL_CLEAN_ROOMS * tuning("CLEAN_ROOM_POINTS")
                  + boss_points + left_s * tuning("FINISH_POINTS_PER_S")
  print(string.format("INFO  flawless game model: %d points (races %d [1990: %d, 2000: %d, 2010: %d, 2020: %d], terminals %d, clean rooms %d, boss %d, finish %d)",
        perfect, race_scores_sum, race_score_1990, score_2000, score_2010, score_2020,
        MODEL_TERMINALS * tuning("TERMINAL_POINTS"), MODEL_CLEAN_ROOMS * tuning("CLEAN_ROOM_POINTS"), boss_points,
        left_s * tuning("FINISH_POINTS_PER_S")))
  check(math.abs(perfect - MODEL_TARGET_POINTS) <= MODEL_TOL_POINTS, "a flawless game is worth about 25,000 points (model: " .. perfect .. ")")

  T.section("race difficulty by era")
  local EASY = tuning("OBS_GAP_EASY_FRAMES")
  local STEP = tuning("OBS_GAP_HARD_STEP_FRAMES")
  local MIN_GAP = tuning("OBS_GAP_MIN_FRAMES")
  local MIN_1990 = MIN_GAP + EASY
  local MIN_2020 = MIN_GAP - 2 * STEP

  -- In a 1990 race sampled at high speed (poke mph to 85 before each spawn so speed_px is at maximum
  -- and warp never triggers): over 100 spawns, no OBS_DRONE, every gap >= OBS_GAP_MIN_FRAMES + EASY,
  -- and at least one gap == that minimum (proves the clamp uses the ease).
  -- spawn_timer is read right after wait(1), in the exact frame spawn() assigned it, before any decrement.
  check(T.open_map(), "open map for 1990 difficulty check")
  wait(tuning("MAP_SKIP_FRAMES") + REACT_FRAMES)
  press({a = true}, 2)
  check(T.start_race(), "start 1990 race")
  wait(REACT_FRAMES)
  check(u8("epoch") == 0, "race is in era 0 (1990)")

  for slot = 0, OBS_SLOTS - 1 do deactivate(slot) end
  local saw_drone_1990, all_gaps_ge_min_1990, saw_clamp_min_1990, spawns_1990 = false, true, false, 0
  for _ = 1, 100 do
    poke(sym.mph, 85)
    poke(sym.speed_px, 5)
    spawn_now()
    wait(1)
    -- Read in the same frame spawn() assigned it; obstacles_update only decrements when spawn_timer > 0.
    local gap = u8("spawn_timer")
    if gap < MIN_1990 then all_gaps_ge_min_1990 = false end
    if gap == MIN_1990 then saw_clamp_min_1990 = true end
    for slot = 0, OBS_SLOTS - 1 do
      local o = slot_addr(slot)
      if emu.read(o + OBS_ACTIVE, T.RAM) == 1 then
        spawns_1990 = spawns_1990 + 1
        if emu.read(o + OBS_TYPE, T.RAM) == OBS_DRONE then saw_drone_1990 = true end
        deactivate(slot)
      end
    end
  end
  check(spawns_1990 >= 90 and not saw_drone_1990 and all_gaps_ge_min_1990 and saw_clamp_min_1990,
        "in a 1990 race at high speed, no OBS_DRONE, all gaps >= OBS_GAP_MIN+EASY, and at least one == MIN+EASY")

  -- In a 2020 race sampled at high speed (level-select cheat: map RIGHTx3, A):
  -- over 100 spawns, every gap >= OBS_GAP_MIN_FRAMES - 2*STEP, at least one == that minimum,
  -- at least one gap < OBS_GAP_MIN_FRAMES, and a drone appears.
  -- spawn_timer is read in the same frame spawn() assigned it, before any decrement.
  check(T.open_map(), "open map for 2020 difficulty check")
  for _ = 1, 3 do press({right = true}, 2); wait(2) end
  wait(tuning("MAP_SKIP_FRAMES") + REACT_FRAMES)
  press({a = true}, 2)
  check(T.start_race(), "start 2020 race")
  wait(REACT_FRAMES)
  check(u8("epoch") == 3, "race is in era 3 (2020)")

  for slot = 0, OBS_SLOTS - 1 do deactivate(slot) end
  local saw_drone_2020, saw_short_gap, all_gaps_ge_min_2020, saw_clamp_min_2020, spawns_2020 = false, false, true, false, 0
  for _ = 1, 100 do
    poke(sym.mph, 85)
    poke(sym.speed_px, 5)
    spawn_now()
    wait(1)
    -- Read in the same frame spawn() assigned it; obstacles_update only decrements when spawn_timer > 0.
    local gap = u8("spawn_timer")
    if gap < MIN_GAP then saw_short_gap = true end
    if gap < MIN_2020 then all_gaps_ge_min_2020 = false end
    if gap == MIN_2020 then saw_clamp_min_2020 = true end
    for slot = 0, OBS_SLOTS - 1 do
      local o = slot_addr(slot)
      if emu.read(o + OBS_ACTIVE, T.RAM) == 1 then
        spawns_2020 = spawns_2020 + 1
        if emu.read(o + OBS_TYPE, T.RAM) == OBS_DRONE then saw_drone_2020 = true end
        deactivate(slot)
      end
    end
  end
  check(spawns_2020 >= 90 and saw_short_gap and all_gaps_ge_min_2020 and saw_clamp_min_2020 and saw_drone_2020,
        "in a 2020 race at high speed, all gaps >= MIN-2*STEP, at least one == MIN-2*STEP, and a drone appears")
end

T.run(body, WATCHDOG_FRAMES)
