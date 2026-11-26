-- Smoke test for the release build: prove the level-select cheat is OFF.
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

local u8, check, wait, press, STATE = T.u8, T.check, T.wait, T.press, T.STATE
local BOOT_FRAMES, REACT_FRAMES, TAP_FRAMES = T.BOOT_FRAMES, T.REACT_FRAMES, 2

-- The map's cheat hint (src/map.c): centred on row 26 of the 32-column screen.
local HINT, HINT_ROW, SCREEN_COLS = "LEFT/RIGHT: PICK A LEVEL", 26, 32
local HINT_COL = (SCREEN_COLS - #HINT) // 2

local function body()
  wait(BOOT_FRAMES)

  check(T.open_map(), "open the map")
  press({right = true}, TAP_FRAMES); wait(REACT_FRAMES)
  check(u8("epoch") == 0, "level select OFF: RIGHT does nothing")
  check(T.nt_text(HINT_COL, HINT_ROW, #HINT) ~= HINT, "level select OFF: no hint on map")
  press({select = true}, TAP_FRAMES); wait(REACT_FRAMES)
  check(u8("game_state") == STATE.MAP, "level select OFF: SELECT does not start a room")
end

T.run(body, 600)
