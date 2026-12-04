-- Which music plays where (src/sfx.h MUSIC_*), that each track really sounds, and that the DPCM samples of the tracks that
-- have some are where their sample tables point. For Mesen2 (--testRunner); needs DEV_LEVEL_SELECT 1 (rooms by era).
local T = dofile((os.getenv("ROOT") or ".") .. "/tests/lib.lua")
local u8, poke, check, wait, press, wait_until, STATE = T.import("u8 poke check wait press wait_until STATE")
local BOOT_FRAMES, STATE_FRAMES = T.BOOT_FRAMES, T.STATE_FRAMES

local INTRO, ROOM, STREET, ROOM2, BOSS, OVER = 0, 1, 2, 3, 4, 5       -- music_playing: MUSIC_* in src/sfx.h
local ROOM_TRACK = { [0] = ROOM, ROOM2, ROOM, ROOM2, BOSS }              -- by era; the boss is the last
local LAST_ERA = #ROOM_TRACK

-- DPCM: the engine writes a sample's address to $4012 as a number of 64-byte steps from $c000.
local DMC_ADDR_REG, DMC_BASE, DMC_STEP = 0x4012, 0xc000, 64

-- Frames to wait.
local TAP_FRAMES = 2                    -- a button held long enough to register
local SKIP_MARGIN = 2                   -- on top of MAP_SKIP_FRAMES, A skips the map
local SOUND_FRAMES = 900                -- a track makes a sound at last
local WARP_FRAMES = 200                 -- the race ends with the warp and its briefing
local DPCM_START_FRAMES = 1800          -- a DPCM track starts a sample
local MAX_RUN_FRAMES = 12000

-- The last DPCM sample address the engine wrote (DMC_ADDR_REG); nil until it starts one.
local dmc_addr
emu.addMemoryCallback(function(_, value) dmc_addr = DMC_BASE + value * DMC_STEP end, emu.callbackType.write, DMC_ADDR_REG)

local function track() return u8("music_playing") end
local function sounds() return wait_until(function() return T.sounding() ~= "" end, SOUND_FRAMES) end

-- The DMC_STEP bytes of the DPCM sample at the address in the CPU's view, and the chunks of a track's .dmc: is it one?
local function in_dmc(role, addr)
  local f = assert(io.open(T.ROOT .. "/assets/audio/music_" .. role .. ".dmc", "rb"))
  local data = f:read("a")
  f:close()
  local mem = {}
  for i = 0, DMC_STEP - 1 do mem[#mem + 1] = string.char(emu.read(addr + i, emu.memType.nesMemory)) end
  mem = table.concat(mem)
  for i = 1, #data - (DMC_STEP - 1), DMC_STEP do
    if data:sub(i, i + DMC_STEP - 1) == mem then return true end
  end
  return false
end

local function body()
  T.needs("DEV_LEVEL_SELECT", 1)
  wait(BOOT_FRAMES)
  check(track() == INTRO and sounds(), "the title screen plays the intro track (track " .. track() .. ", sounding '" .. T.sounding() .. "')")

  -- A game: the map and the briefings play the intro track, the race the street track, the warp ends on the intro track.
  check(T.open_map(), "open the map")
  check(track() == INTRO, "the map plays the intro track (track " .. track() .. ")")
  wait(T.tuning("MAP_SKIP_FRAMES") + SKIP_MARGIN)
  press({a = true}, TAP_FRAMES)
  check(wait_until(function() return u8("game_state") == STATE.BRIEF_RACE end, STATE_FRAMES) and track() == INTRO, "the race briefing keeps the intro track")
  check(T.start_race() and track() == STREET and sounds(), "the street track plays in the race (track " .. track() .. ")")
  poke(T.sym.mph, T.tuning("MPH_WARP"))
  check(wait_until(function() return u8("game_state") == STATE.BRIEF_ROOM end, WARP_FRAMES) and track() == INTRO, "the room briefing after the warp plays the intro track (track " .. track() .. ")")
  check(T.start_room() and track() == ROOM, "the room of the first era plays the room track (track " .. track() .. ")")

  -- Every era's room, and the boss's: the track by era, audible; the tracks with DPCM point at their own samples.
  for era = 0, LAST_ERA do
    check(T.enter_room(era), "enter the room of era " .. era)
    check(track() == ROOM_TRACK[era] and sounds(), "era " .. era .. " plays track " .. ROOM_TRACK[era] .. " (track " .. track() .. ", sounding '" .. T.sounding() .. "')")
    local role = ({ [ROOM2] = "room2", [BOSS] = "boss" })[ROOM_TRACK[era]]
    if role then
      dmc_addr = nil                          -- after the room started: leaving the last room's track wrote its sample
      check(wait_until(function() return dmc_addr ~= nil end, DPCM_START_FRAMES), "track " .. role .. " starts a DPCM sample")
      check(dmc_addr and dmc_addr >= DMC_BASE and in_dmc(role, dmc_addr), "the DPCM sample of " .. role .. " is its own (at $" .. string.format("%x", dmc_addr or 0) .. ")")
    end
  end

  -- The boss is beaten at once (tests/boss.lua plays the fight): the card after it plays the intro track; the end screen has its own.
  check(T.finish_boss() and track() == INTRO, "the result card plays the intro track")
  press({a = true}, TAP_FRAMES)
  check(wait_until(function() return u8("game_state") == STATE.STORY end, STATE_FRAMES), "the boss result shows the ending story")
  T.skip_story()
  check(wait_until(function() return u8("game_state") == STATE.GAMEOVER end, STATE_FRAMES), "the game ends after the boss")
  check(track() == OVER and sounds(), "the end screen plays the game over track (track " .. track() .. ", sounding '" .. T.sounding() .. "')")
end

T.run(body, MAX_RUN_FRAMES)
