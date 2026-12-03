-- The credits screen's sound test: LEFT/RIGHT pick one of the six tracks (MUSIC_*, src/sfx.h) and play it at
-- once, the line names the track; A/START return to the title and its intro track. For Mesen2 (--testRunner).
local T = dofile((os.getenv("ROOT") or ".") .. "/tests/lib.lua")
local u8, check, wait, press, wait_until, STATE = T.import("u8 check wait press wait_until STATE")
local BOOT_FRAMES, REACT_FRAMES, STATE_FRAMES = T.BOOT_FRAMES, T.REACT_FRAMES, T.STATE_FRAMES

-- Frames to wait.
local TAP_FRAMES = 2
local SOUND_FRAMES = 900               -- a switched track makes a sound at last

local INTRO, ROOM, STREET, ROOM2, BOSS, OVER = 0, 1, 2, 3, 4, 5   -- music_playing: MUSIC_* in src/sfx.h
local NAMES = {"INTRO", "ROOM", "STREET", "ROOM2", "BOSS", "OVER"}
-- src/screens.c: the sound test's name, 6 tiles wide, on row 24 between "( " and " )".
local NAME_COL, NAME_ROW, NAME_LEN = 15, 24, 6

-- The credits' inks (src/palettes.h TEXT_*) and the attribute table of nametable A: one byte covers 4x4 tiles.
local PROSE, VALUE, HEAD, ALERT = 0, 1, 2, 3
local ATTR_TABLE, CREDITS_COL = 0x23c0, 1
local function ink(col, row)
  local b = emu.read(ATTR_TABLE + (row // 4) * 8 + (col // 4), T.PPU)
  local shift = ((row // 2) % 2) * 4 + ((col // 2) % 2) * 2
  return (b >> shift) & 3
end
-- Every credit line (src/screens.c credits_text, CREDITS_ROW 3): final row, first words, expected ink. The rows
-- leave gaps so no attribute row-pair (two rows) mixes two inks: the regression this guards.
local LINES = {
  {3, "CREDITS", HEAD}, {4, "MUSIC BY SHIRU8BIT", ALERT},
  {6, "DANGER STREETS", PROSE}, {7, "CAR CHASE", PROSE},
  {8, "MUSIC BY PHILLIP MILLER", ALERT},
  {10, "NES 19 UPBEAT", PROSE}, {11, "THEN LOUD", PROSE},
  {12, "STREET:", VALUE}, {14, "BY GNUDIST", PROSE},
  {16, "FONT:", VALUE}, {18, "BY CODEMAN38", PROSE},
  {19, "ALL FROM OPENGAMEART.ORG", PROSE}, {20, "CC-BY 3.0:", PROSE}, {21, "LICENSES/BY/3.0", PROSE},
}

local function track() return u8("music_playing") end
-- Does the sound test line name track i (0-5)? The name is padded to NAME_LEN.
local function named(i)
  return T.nt_text(NAME_COL, NAME_ROW, NAME_LEN) == (NAMES[i + 1] .. "      "):sub(1, NAME_LEN)
end
-- Each credit line is on its row with its ink: catches a seam whose two rows have different inks in one pair.
local function credits_inks()
  for _, l in ipairs(LINES) do
    local row, text, want = l[1], l[2], l[3]
    check(T.nt_text(CREDITS_COL, row, #text) == text and ink(CREDITS_COL, row) == want,
          "credits row " .. row .. " shows '" .. text .. "' in ink " .. want .. " (got " .. ink(CREDITS_COL, row) .. ")")
  end
  check(ink(CREDITS_COL, 14) ~= ink(CREDITS_COL, 16), "GNUDIST and FONT rows have different attributes")
end
local function tap(button) press({[button] = true}, TAP_FRAMES); wait(REACT_FRAMES) end
local function pick(button, want, msg)
  tap(button)
  check(track() == want, msg .. " plays track " .. want .. " (track " .. track() .. ")")
  check(named(want), msg .. " names " .. NAMES[want + 1] .. " on the sound test line")
end
local function credits_open() return wait_until(function() return u8("game_state") == STATE.CREDITS end, STATE_FRAMES) end

local function body()
  wait(BOOT_FRAMES)
  press({select = true}, TAP_FRAMES)
  check(credits_open(), "SELECT on the title opens the credits")
  wait(REACT_FRAMES)
  check(track() == INTRO and named(INTRO), "the credits start on the intro track, named on the line")
  check(wait_until(function() return T.sounding() ~= "" end, SOUND_FRAMES),
        "the intro track sounds (sounding '" .. T.sounding() .. "')")
  credits_inks()

  -- Switching relies on music_playing and the line (a sounding check cannot tell the new track from the old).
  pick("right", ROOM, "RIGHT")
  pick("right", STREET, "RIGHT again")
  pick("right", ROOM2, "RIGHT")
  pick("right", BOSS, "RIGHT")
  pick("right", OVER, "RIGHT x4 from ROOM")
  pick("right", INTRO, "RIGHT at the last track wraps")
  pick("left", OVER, "LEFT wraps back")

  tap("a")
  check(wait_until(function() return u8("game_state") == STATE.TITLE end, STATE_FRAMES), "A goes back to the title")
  wait(REACT_FRAMES)
  check(track() == INTRO, "the title plays the intro track again (track " .. track() .. ")")

  press({select = true}, TAP_FRAMES)
  check(credits_open(), "SELECT opens the credits again")
  wait(REACT_FRAMES)
  check(track() == INTRO and named(INTRO), "the credits start from the intro track again")
end

T.run(body, 12000)
