-- Which music plays where (src/sfx.h MUSIC_*), that each track really sounds, and that the DPCM samples of the tracks that
-- have some are where their sample tables point. For Mesen2 (--testRunner); needs DEV_LEVEL_SELECT 1 (rooms by era).
local T = dofile((os.getenv("ROOT") or ".") .. "/tests/lib.lua")
local u8, poke, check, wait, press, wait_until, STATE = T.u8, T.poke, T.check, T.wait, T.press, T.wait_until, T.STATE

local INTRO, ROOM, STREET, ROOM2, BOSS, OVER = 0, 1, 2, 3, 4, 5       -- music_playing: MUSIC_* in src/sfx.h
local ROOM_TRACK = { [0] = ROOM, ROOM2, ROOM, ROOM2, BOSS }              -- by era; the boss is era 4

-- The last DPCM sample address the engine wrote ($4012: $c000 + 64 * value); nil until it starts one.
local dmc_addr
emu.addMemoryCallback(function(_, value) dmc_addr = 0xc000 + value * 64 end, emu.callbackType.write, 0x4012)

local function track() return u8("music_playing") end
local function sounds() return wait_until(function() return T.sounding() ~= "" end, 900) end

-- The 64 bytes of the DPCM sample at the address in the CPU's view, and the 64-byte chunks of a track's .dmc: is it one?
local function in_dmc(role, addr)
  local f = assert(io.open(T.ROOT .. "/assets/audio/music_" .. role .. ".dmc", "rb"))
  local data = f:read("a")
  f:close()
  local mem = {}
  for i = 0, 63 do mem[#mem + 1] = string.char(emu.read(addr + i, emu.memType.nesMemory)) end
  mem = table.concat(mem)
  for i = 1, #data - 63, 64 do
    if data:sub(i, i + 63) == mem then return true end
  end
  return false
end

local function body()
  T.needs("DEV_LEVEL_SELECT", 1)
  wait(30)
  check(track() == INTRO and sounds(), "the title screen plays the intro track (track " .. track() .. ", sounding '" .. T.sounding() .. "')")

  -- A game: the map and the briefings play the intro track, the race the street track, the warp ends on the intro track.
  check(T.open_map(), "open the map")
  check(track() == INTRO, "the map plays the intro track (track " .. track() .. ")")
  wait(T.tuning("MAP_SKIP_FRAMES") + 2)
  press({a = true}, 2)
  check(wait_until(function() return u8("game_state") == STATE.BRIEF_RACE end, 10) and track() == INTRO, "the race briefing keeps the intro track")
  check(T.start_race() and track() == STREET and sounds(), "the street track plays in the race (track " .. track() .. ")")
  poke(T.sym.mph, T.tuning("MPH_WARP"))
  check(wait_until(function() return u8("game_state") == STATE.BRIEF_ROOM end, 200) and track() == INTRO, "the room briefing after the warp plays the intro track (track " .. track() .. ")")
  check(T.start_room() and track() == ROOM, "the room of the first era plays the room track (track " .. track() .. ")")

  -- Every era's room, and the boss's: the track by era, audible; the tracks with DPCM point at their own samples.
  for era = 0, 4 do
    dmc_addr = nil
    check(T.enter_room(era), "enter the room of era " .. era)
    check(track() == ROOM_TRACK[era] and sounds(), "era " .. era .. " plays track " .. ROOM_TRACK[era] .. " (track " .. track() .. ", sounding '" .. T.sounding() .. "')")
    local role = ({ [ROOM2] = "room2", [BOSS] = "boss" })[ROOM_TRACK[era]]
    if role then
      check(wait_until(function() return dmc_addr ~= nil end, 1800), "track " .. role .. " starts a DPCM sample")
      check(dmc_addr and dmc_addr >= 0xc000 and in_dmc(role, dmc_addr), "the DPCM sample of " .. role .. " is its own (at $" .. string.format("%x", dmc_addr or 0) .. ")")
    end
  end

  -- The boss is beaten at once (tests/boss.lua plays the fight): the card after it plays the intro track; the end screen has its own.
  check(T.finish_boss() and track() == INTRO, "the result card plays the intro track")
  press({a = true}, 2)
  check(wait_until(function() return u8("game_state") == STATE.GAMEOVER end, 10), "the game ends after the boss")
  check(track() == OVER and sounds(), "the end screen plays the game over track (track " .. track() .. ", sounding '" .. T.sounding() .. "')")
end

T.run(body, 12000)
