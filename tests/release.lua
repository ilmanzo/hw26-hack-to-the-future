-- Smoke test for the release build: the level-select cheat is OFF by default; the Konami code on the
-- title turns it on at runtime.
local T = dofile((os.getenv("ROOT") or ".") .. "/tests/lib.lua")

-- Use release symbols if available so RAM addresses match the release binary.
local mlb = io.open(T.ROOT .. "/hacktothefuture-release.mlb")
if mlb then
  for line in mlb:lines() do
    local lo, name = line:match("^R:(%x+)[-%x]*:(%S+)$")
    if lo then T.sym[name] = tonumber(lo, 16) end
  end
  mlb:close()
end

local u8, check, wait, press, STATE = T.import("u8 check wait press STATE")
local BOOT_FRAMES, REACT_FRAMES, TAP_FRAMES = T.BOOT_FRAMES, T.REACT_FRAMES, 2

-- The map's cheat hint (src/map.c): centred on row 26 of the 32-column screen.
local HINT, HINT_ROW, SCREEN_COLS = "LEFT/RIGHT: PICK A LEVEL", 26, 32
local HINT_COL = (SCREEN_COLS - #HINT) // 2
local CODE = {"up", "up", "down", "down", "left", "right", "left", "right", "b", "a"}

-- Press each button of a sequence in turn (a new press each time).
local function type_seq(seq)
  for _, b in ipairs(seq) do
    press({[b] = true}, TAP_FRAMES); wait(REACT_FRAMES)
  end
end

local function to_title()
  T.poke(T.sym.game_state, STATE.TITLE)
  wait(REACT_FRAMES)
end

local function body()
  wait(BOOT_FRAMES)

  check(T.open_map(), "open the map")
  press({right = true}, TAP_FRAMES); wait(REACT_FRAMES)
  check(u8("epoch") == 0, "level select OFF: RIGHT does nothing")
  check(T.nt_text(HINT_COL, HINT_ROW, #HINT) ~= HINT, "level select OFF: no hint on map")
  press({select = true}, TAP_FRAMES); wait(REACT_FRAMES)
  check(u8("game_state") == STATE.MAP, "level select OFF: SELECT does not start a room")

  -- Negative cases first, while the cheat is still off: they show the matcher does not unlock early.
  -- A wrong sequence's A starts the game as usual and leaves the cheat off.
  to_title()
  type_seq({"up", "up", "down", "a"})
  check(T.wait_until(function() return u8("game_state") == STATE.STORY end, T.STATE_FRAMES),
        "wrong sequence: A still starts the game")
  T.skip_story()
  check(T.wait_until(function() return u8("game_state") == STATE.MAP end, T.STATE_FRAMES), "wrong sequence: the story leads to the map")
  check(u8("level_select") == 0, "wrong sequence: level select stays off")

  -- The partial code, ended with START, starts the game and does not unlock either.
  to_title()
  type_seq({"up", "up", "down", "down", "left", "right", "left", "right", "b"})
  press({start = true}, TAP_FRAMES)
  check(T.wait_until(function()
          local s = u8("game_state")
          return s == STATE.MAP or s == STATE.STORY
        end, T.STATE_FRAMES), "partial code + START starts the game")
  check(u8("level_select") == 0, "partial code + START: level select stays off")

  -- The code with one extra leading UP: a stray UP must not lose the two UPs already matched
  -- (players mash UP), so the rest of the code still unlocks.
  to_title()
  type_seq({"up", "up", "up", "down", "down", "left", "right", "left", "right", "b", "a"})
  check(u8("level_select") == 1, "Konami code: level select on")
  check(u8("game_state") == STATE.TITLE, "Konami code: the final A is eaten")

  check(T.open_map(), "open the map after the code")
  press({right = true}, TAP_FRAMES); wait(REACT_FRAMES)
  check(u8("epoch") == 1, "Konami code: RIGHT picks the next era")
  check(T.nt_text(HINT_COL, HINT_ROW, #HINT) == HINT, "Konami code: the hint is shown")
  press({select = true}, TAP_FRAMES)
  check(T.wait_until(function() return u8("game_state") == STATE.BRIEF_ROOM end, T.STATE_FRAMES),
        "Konami code: SELECT starts the room briefing")
end

T.run(body, 1500)
