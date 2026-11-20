-- Headless frame-time test for Mesen2 (--testRunner). Run with `make test`.
-- The game must finish its work inside a video frame: a frame that runs long makes the main loop miss an NMI, and
-- the game then advances one step for two video frames. So while the bot plays every room and the race, the game's
-- own frame counter (foe_tick in a room, race_frames in the race) must step by exactly 1 on every video frame.
-- The worst case today is room 2 (10 solid rectangles), which dropped about one frame in seven before room_solid()
-- read a bitmap.
local T = dofile((os.getenv("ROOT") or ".") .. "/tests/lib.lua")
local check, wait = T.check, T.wait

local PLAY_FRAMES = 400           -- per scene
local SETTLE_FRAMES = 20          -- after the scene starts: loading and the first draw are not game frames
local INPUT_EVERY = 8             -- the bot changes buttons this often (rooms); the race every RACE_INPUT_EVERY
local RACE_INPUT_EVERY = 6
local ROOM_ERAS = 5               -- eras 0-3 and the boss room (4)
local LCG_MUL, LCG_ADD, LCG_MOD, LCG_SHIFT, LCG_MASK = 1103515245, 12345, 2147483648, 16, 0x7fff
local COUNTER_WRAP = 256          -- foe_tick is a byte

local seed = 12345
local function rnd() seed = (seed * LCG_MUL + LCG_ADD) % LCG_MOD; return (seed >> LCG_SHIFT) & LCG_MASK end

-- Plays `frames` video frames with random buttons from `pick(r)` and returns how many of them did not advance `counter`
-- (a function returning the game's frame number, wrapping at `wrap`) by exactly 1.
local function dropped(counter, wrap, every, pick, frames)
  local missed, last = 0, counter()
  for i = 1, frames do
    if i % every == 1 then T.hold(pick(rnd())) end
    wait(1)
    local now = counter()
    if (now - last) % wrap ~= 1 then missed = missed + 1 end
    last = now
  end
  T.hold({})
  return missed
end

local function room_buttons(r)
  return {left = r % 5 == 0, right = r % 5 == 1 or r % 5 == 2, a = (r >> 3) % 4 == 0, b = (r >> 5) % 3 == 0}
end

local function race_buttons(r)
  return {right = r % 3 ~= 0, a = (r >> 2) % 5 == 0, b = (r >> 4) % 4 == 0, up = (r >> 6) % 7 == 0, down = (r >> 9) % 7 == 0}
end

T.run(function()
  T.needs("DEV_LEVEL_SELECT", 1)
  wait(T.BOOT_FRAMES)
  for epoch = 0, ROOM_ERAS - 1 do
    assert(T.enter_room(epoch), "could not enter the room of era " .. epoch)
    wait(SETTLE_FRAMES)
    local missed = dropped(function() return T.u8("foe_tick") end, COUNTER_WRAP, INPUT_EVERY, room_buttons, PLAY_FRAMES)
    check(missed == 0, string.format("room of era %d: no dropped frame in %d (dropped %d)", epoch, PLAY_FRAMES, missed))
  end

  assert(T.open_map())
  assert(T.wait_until(function() return T.u8("game_state") == T.STATE.BRIEF_RACE end, T.tuning("MAP_FRAMES") + T.STATE_FRAMES))
  assert(T.start_race())
  wait(SETTLE_FRAMES)
  local missed = dropped(function() return T.u16("race_frames") end, 0x10000, RACE_INPUT_EVERY, race_buttons, PLAY_FRAMES)
  check(missed == 0, string.format("race: no dropped frame in %d (dropped %d)", PLAY_FRAMES, missed))
end, 6000)
