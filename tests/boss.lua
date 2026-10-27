-- THE MAINFRAME (src/boss.c, arena in assets/rooms.txt), for Mesen2 (--testRunner): the arena and the HUD, a terminal opening
-- the eye, the tongue taking hit points (and not away from the eye), the eye shutting after BOSS_HITS_PER_WINDOW hits and
-- the terminals coming back, the foes ramping up, the death and the gate. Needs DEV_LEVEL_SELECT 1 and DEV_INVULNERABLE 0.
local T = dofile((os.getenv("ROOT") or ".") .. "/tests/lib.lua")
local u8, u16, check, wait, press, wait_until, STATE = T.u8, T.u16, T.check, T.wait, T.press, T.wait_until, T.STATE

-- Background tiles (src/boss.c, src/room.c): the middle of the eye at (15, 15), a terminal's top-left at (2, 20) and
-- (28, 20), the gate's top-left at (30, 23).
local EYE_SHUT, EYE_OPEN, TERM_IDLE, TERM_DONE, GATE_SHUT, GATE_OPEN = 0xce, 0xd2, 0xeb, 0xef, 0x98, 0x9e   -- the boss has the 2020 terminals
local function eye() return T.nt_tile(15, 15) end
local function bar() return T.nt_text(1, 2, 8) end
local function terminals() return T.nt_tile(2, 20) .. "," .. T.nt_tile(28, 20) end

local hero
-- Geeko on the high platform at the head's left, facing right, or at its right, facing left (the eye is 4 tiles wide in
-- the middle: the tongue reaches it from either platform, not from the floor).
local function on_platform(side)
  if side == "left" then hero.teleport(88, 128) else hero.teleport(152, 128) end
  wait(2)
  press({[side == "left" and "right" or "left"] = true}, 1)    -- turn to face the head
  wait(12)
end

local function lick()
  press({b = true}, 2)
  wait(T.tuning("TONGUE_WAIT_FRAMES") + 4)
end

local function hack(terminal_x)
  hero.teleport(terminal_x, 160)
  wait(3)
  return T.hold_b_until(function() return eye() == EYE_OPEN end, T.tuning("HACK_FRAMES_BOSS") + 20)
end

-- One opening: hack a terminal, then lick the eye `hits` times from a platform.
local function round(terminal_x, side, hits, hp_before)
  local t0 = u16("time_left")
  check(hack(terminal_x), "hacking a terminal opens the eye")
  check(terminals() == TERM_DONE .. "," .. TERM_DONE, "both terminals lock while the eye is open (found " .. terminals() .. ")")
  check(u16("time_left") <= t0, "a hack in the boss room gives no time")
  for k = 1, hits do
    on_platform(side)      -- again before each lick: a flame jet burns these spots and knocks Geeko away
    lick()
    check(u8("hp") == hp_before - k, "lick " .. k .. " of this opening takes a hit point (hp " .. u8("hp") .. ")")
  end
end

local function body()
  if not (T.needs("DEV_LEVEL_SELECT", 1) and T.needs("DEV_INVULNERABLE", 0)) then return end
  wait(30)
  local hits = T.tuning("BOSS_HITS_PER_WINDOW")
  local hp = T.tuning("BOSS_HP")

  -- The briefing (SELECT on the boss's map), then the room.
  check(T.open_map(), "open the map")
  for _ = 1, 4 do press({right = true}, 2); wait(3) end
  press({select = true}, 2)
  check(wait_until(function() return u8("game_state") == STATE.BRIEF_ROOM end, 10), "SELECT on the boss map shows the briefing")
  wait(3)
  check(T.nt_text(9, 4, 13) == "LEVEL 5: BOSS" and T.nt_text(1, 2, 4) == "BOSS", "the briefing says boss, not room (found '" .. T.nt_text(9, 4, 13) .. "')")
  check(T.on_screen("HACK A TERMINAL: EYE OPENS") and T.on_screen("THEN TAP B TO LICK THE EYE"), "the briefing explains the fight")
  check(T.on_screen(T.tuning("BOSS_HITS_PER_WINDOW") .. " HITS SHUT THE EYE AGAIN") and T.on_screen(T.tuning("BOSS_HP") .. " HITS BEAT THE MAINFRAME"), "... with the numbers of tuning.h")
  check(T.blank_glyphs() == "", "every character of the briefing has a glyph (blank: '" .. T.blank_glyphs() .. "')")
  T.shot("brief-boss")
  check(T.start_room(), "A on the briefing starts the boss room")
  wait(5)
  hero = T.geeko("hero")
  check(u8("epoch") == 4 and T.nt_text(1, 1, 25):find("YEAR 2020", 1, true) ~= nil, "the boss room is in 2020")
  check(bar() == "BOSS " .. hp .. "/" .. hp, "the HUD shows the boss's hit points (found '" .. bar() .. "')")
  check(eye() == EYE_SHUT and T.nt_tile(30, 23) == GATE_SHUT and terminals() == TERM_IDLE .. "," .. TERM_IDLE, "the eye is shut, the gate shut, both terminals waiting")
  check(u8("foe_mask") == 3, "round 1: only the two flame jets are active (mask " .. u8("foe_mask") .. ")")
  T.shot("boss-room")

  -- Away from a terminal B licks; at one it hacks. With the eye shut a lick takes nothing.
  hero.teleport(16, 160); wait(3)
  press({b = true}, 2)
  check(u8("tongue") == 0, "B at a terminal hacks, it does not lick")
  wait(5)
  on_platform("left")
  press({b = true}, 2)
  check(u8("tongue") > 0, "B away from a terminal licks")
  wait(30)
  check(u8("hp") == hp and bar() == "BOSS " .. hp .. "/" .. hp, "a lick at a shut eye takes nothing")

  -- The tongue rides the hover bob: at every phase of it, it stays 1 px below the top of Geeko's sprite. On the floor, out
  -- of reach of the flame jets (they would knock Geeko away and blink him out).
  wait_until(function() return u8("invuln") == 0 end, 200)      -- not blinking after an earlier hit
  hero.teleport(48, 192)
  wait(2)
  press({right = true}, 1)
  wait(12)
  local follows, seen, heights = true, {}, {}
  for _, delay in ipairs({0, 11, 22, 33, 44}) do
    wait(delay)
    press({b = true}, 2)
    wait(3)
    local tongue_i, geeko_i = T.oam_index(0x40), T.oam_index(0x00)
    local d = tongue_i and geeko_i and emu.read(tongue_i * 4, T.OAM) - emu.read(geeko_i * 4, T.OAM)
    seen[#seen + 1] = tostring(d)
    heights[geeko_i and emu.read(geeko_i * 4, T.OAM) or 0] = true
    follows = follows and d == 1
    wait(T.tuning("TONGUE_WAIT_FRAMES"))
  end
  local n = 0
  for _ in pairs(heights) do n = n + 1 end
  check(n > 1, "Geeko really bobs over those phases (" .. n .. " heights)")
  check(follows, "the tongue follows the bob (its offset from Geeko's top, over 5 phases: " .. table.concat(seen, " ") .. ")")

  -- Opening 1 (the left terminal, from the left platform): hits 1-3 shut the eye, the terminals come back, the laser joins.
  round(16, "left", hits, hp)
  hp = hp - hits
  check(eye() == EYE_SHUT, "the eye shuts after " .. hits .. " hits")
  check(terminals() == TERM_IDLE .. "," .. TERM_IDLE, "the terminals come back when the eye shuts")
  check(bar() == "BOSS " .. hp .. "/" .. T.tuning("BOSS_HP"), "the HUD counts down (found '" .. bar() .. "')")
  check(u8("foe_mask") == 11, "round 2: the floor flames join the jets (mask " .. u8("foe_mask") .. ")")
  T.shot("boss-eye-shut")

  -- Opening 2 (the right terminal, from the right platform): the drone joins.
  round(224, "right", hits, hp)
  hp = hp - hits
  check(eye() == EYE_SHUT and u8("foe_mask") == 15, "round 3: the drone joins (mask " .. u8("foe_mask") .. ")")

  -- The eye closes by itself when nobody licks it.
  check(hack(16), "hack again")
  check(wait_until(function() return eye() == EYE_SHUT end, T.tuning("BOSS_OPEN_FRAMES") + 20), "an unused opening ends by itself after BOSS_OPEN_FRAMES")
  check(u8("hp") == hp, "nothing was lost meanwhile")

  -- Sprites per scanline with everything on and the tongue out.
  on_platform("left")
  local worst = 0
  press({b = true}, 2)
  for _ = 1, 20 do worst = math.max(worst, T.max_sprites_per_scanline()); wait(1) end
  print("INFO  boss room, all foes and the tongue: " .. worst .. " sprites on the busiest scanline")
  wait(T.tuning("TONGUE_WAIT_FRAMES"))

  -- Opening 3: the last hits. The boss is beaten: the eye shuts, the foes go, the gate opens after the death flashes.
  round(16, "left", hits, hp)
  check(bar() == "BOSS 0/" .. T.tuning("BOSS_HP"), "no hit points left (found '" .. bar() .. "')")
  wait(3)
  check(u8("foe_mask") == 0 and eye() == EYE_SHUT, "the foes are off and the eye shuts")
  check(T.nt_tile(30, 23) == GATE_SHUT, "the gate stays shut while the boss dies")
  check(wait_until(function() return T.nt_tile(30, 23) == GATE_OPEN end, T.tuning("BOSS_DEATH_FRAMES") + 20), "the gate opens after the death flashes")
  T.shot("boss-beaten")
  hero.teleport(240, 192)
  check(wait_until(function() return u8("game_state") == STATE.RESULT end, 10), "the gate ends the room")
end

T.run(body, 6000)
