-- Refactor safety net: plays a fixed input script and writes one hash of the rendered frame per
-- frame to $TRACE_OUT. Run it on two ROMs (before/after a refactor) and diff the outputs:
-- identical lines = identical video for the whole run. Not part of `make test`: any intended
-- change in art or gameplay changes the hashes.
local OUT = os.getenv("TRACE_OUT") or "trace.txt"
local FRAMES = 900
local f = 0
local out = assert(io.open(OUT, "w"))

-- The input script, by frame number.
local TAP_FRAMES = 3                                        -- Start or A held this long
local START_FRAME = 30                                      -- start the game
local JUMP_FRAMES = {100, 180, 260, 340, 420, 500}          -- one-frame jumps
local DUCK_FIRST, DUCK_END = 200, 230                       -- duck from the first up to (not including) the end
local RESTART_FRAME = 600                                   -- restart after game over
local RESTART_JUMP_FRAME = 640                              -- jump after the restart

-- frame -> buttons held on that frame
local function buttons(n)
  if n >= START_FRAME and n < START_FRAME + TAP_FRAMES then return {start = true} end
  for _, j in ipairs(JUMP_FRAMES) do
    if n == j then return {a = true} end
  end
  if n >= DUCK_FIRST and n < DUCK_END then return {down = true} end
  if n >= RESTART_FRAME and n < RESTART_FRAME + TAP_FRAMES then return {start = true} end
  if n >= RESTART_JUMP_FRAME and n < RESTART_JUMP_FRAME + TAP_FRAMES then return {a = true} end
  return {}
end

-- djb2 over the screenshot bytes, kept to 32 bits.
local HASH_SEED, HASH_MULT, HASH_MOD = 5381, 33, 4294967296
local function hash(s)
  local h = HASH_SEED
  for i = 1, #s do h = (h * HASH_MULT + s:byte(i)) % HASH_MOD end
  return h
end

emu.addEventCallback(function() emu.setInput(buttons(f), 0) end, emu.eventType.inputPolled)
emu.addEventCallback(function()
  f = f + 1
  out:write(f, " ", hash(emu.takeScreenshot()), "\n")
  if f == FRAMES then out:close(); emu.stop(0) end
end, emu.eventType.endFrame)
