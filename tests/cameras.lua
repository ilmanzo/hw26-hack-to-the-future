-- Headless test of the ceiling cameras every room carries (assets/rooms.txt 'v', drawn by src/room.c
-- draw_cams()): decorative sprites, two tiles wide, whose recording light blinks. Needs DEV_LEVEL_SELECT 1.
local T = dofile((os.getenv("ROOT") or ".") .. "/tests/lib.lua")
local check, wait, OAM_ENTRY_BYTES, OAM_TILE, OAM_X, OAM_Y_HIDDEN, TILE_PX, BOOT_FRAMES, REACT_FRAMES =
      T.import("check wait OAM_ENTRY_BYTES OAM_TILE OAM_X OAM_Y_HIDDEN TILE_PX BOOT_FRAMES REACT_FRAMES")

local ROOT = os.getenv("ROOT") or "."
local rooms_h = assert(io.open(ROOT .. "/assets/rooms.h")):read("a")
local N_ROOMS = tonumber(rooms_h:match("#define N_ROOMS (%d+)"))
assert(N_ROOMS, "assets/rooms.h: no N_ROOMS")

-- The camera's tiles (src/sprites.h, tools/build_chr.py): the left tile, then the right one off and on.
local CAM_LEFT, CAM_RIGHT_OFF, CAM_RIGHT_ON = 0x0C, 0x0D, 0x0E
local BLINK = T.tuning("CAM_BLINK_FRAMES")
local MAX_RUN_FRAMES = 4000

-- (row, left column) pairs of room n, from the generated header.
local function cams_of(n)
  local s = assert(rooms_h:match("room" .. n .. "_cams%[%] = { ([^}]*) }"), "no room" .. n .. "_cams")
  local l = {}
  for r, c in s:gmatch("(%d+), (%d+)") do l[#l + 1] = {tonumber(r), tonumber(c)} end
  return l
end

-- The camera at pixel (x, y) in OAM: nil if its two tiles are not both there, else "on" or "off" (its light).
local function cam_at(x, y)
  local left, right = false, nil
  for i = 0, T.OAM_SPRITES - 1 do
    local a = i * OAM_ENTRY_BYTES
    local sy = emu.read(a, T.OAM)
    if sy < OAM_Y_HIDDEN then
      local tile, sx = emu.read(a + OAM_TILE, T.OAM), emu.read(a + OAM_X, T.OAM)
      if sy == y and sx == x and tile == CAM_LEFT then left = true end
      if sy == y and sx == x + 8 then
        if tile == CAM_RIGHT_OFF then right = "off" elseif tile == CAM_RIGHT_ON then right = "on" end
      end
    end
  end
  return left and right
end

local function body()
  if not T.needs("DEV_LEVEL_SELECT", 1) then return end
  wait(BOOT_FRAMES)
  for n = 0, N_ROOMS - 1 do
    local cams = cams_of(n)
    local name = "room " .. (n + 1)
    check(#cams > 0, name .. " has ceiling cameras in assets/rooms.txt")
    check(T.enter_room(n), "the level-select cheat starts " .. name)
    wait(REACT_FRAMES)
    for _, cam in ipairs(cams) do
      local seen = cam_at(cam[2] * TILE_PX, cam[1] * TILE_PX)
      check(seen ~= nil, name .. ": a camera is drawn at row " .. cam[1] .. " col " .. cam[2])
    end
    -- The light blinks: both states show within two periods.
    local off, on = false, false
    for _ = 1, 2 * BLINK + 4 do
      local seen = cam_at(cams[1][2] * TILE_PX, cams[1][1] * TILE_PX)
      if seen == "off" then off = true elseif seen == "on" then on = true end
      wait(1)
    end
    check(off and on, name .. ": the camera's recording light blinks (" .. BLINK .. " frames on, then off)")
  end
  T.shot("cameras-done")
end

T.run(body, MAX_RUN_FRAMES)
