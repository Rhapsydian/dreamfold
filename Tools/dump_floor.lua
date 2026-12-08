-- Prints generated floors as ASCII, for eyeballing MapGen.
-- Run from the repository root:  Tools\lua\lua5.1.exe Tools\dump_floor.lua <seed> [seed...]
--
--   #  wall       .  room floor   ,  corridor   +  doorway   >  exit (locked until cleared)
--   @  entry      e  enemy spot   F E C S V ?  side-room door: fight, elite, chest,
--                                              shrine, vendor, event (D37)

local ns = {}
for _, f in ipairs({ "Core/RNG.lua", "Game/MapGen.lua" }) do
  assert(loadfile("Dreamfold/" .. f))("Dreamfold", ns)
end
local T = ns.MapGen.T
local ICON = { fight = "F", elite = "E", chest = "C", shrine = "S", vendor = "V", event = "?" }
local CH = { [T.VOID] = " ", [T.WALL] = "#", [T.FLOOR] = ".", [T.CORRIDOR] = ",", [T.DOOR] = "+", [T.EXIT] = ">" }

local seeds = { ... }
if #seeds == 0 then seeds = { "1" } end
for _, seed in ipairs(seeds) do
  local floor = ns.MapGen.Generate(tonumber(seed) or seed)
  local marks = {}
  marks[floor.index(floor.entry.x, floor.entry.y)] = "@"
  for _, r in ipairs(floor.rooms) do
    for _, s in ipairs(r.spots or {}) do marks[floor.index(s.x, s.y)] = "e" end
  end
  for i, d in pairs(floor.doors) do
    local r = floor.rooms[d.room]
    if r.kind == "side" then marks[i] = ICON[r.icon] end
  end
  local sides = #floor.rooms - 4
  print(("seed %s: %dx%d, %d side room(s)"):format(seed, floor.w, floor.h, sides))
  for y = 1, floor.h do
    local row = {}
    for x = 1, floor.w do
      local i = floor.index(x, y)
      row[x] = marks[i] or CH[floor.tiles[i]]
    end
    print(table.concat(row))
  end
  print()
end
