-- Seeded RNG and floor generation (Core/RNG.lua, Game/MapGen.lua).

local wow = require("wow_stub")

local function load()
  return wow.loadFiles({}, "Core/RNG.lua", "Game/MapGen.lua")
end

local ns = load()
local T = ns.MapGen.T

-- RNG --------------------------------------------------------------------

test("same seed, same sequence; different seeds differ", function()
  local a, b, c = ns.RNG.new(42), ns.RNG.new(42), ns.RNG.new(43)
  local same, differ = true, false
  for _ = 1, 100 do
    local x, y, z = a:next(), b:next(), c:next()
    if x ~= y then same = false end
    if x ~= z then differ = true end
  end
  ok(same, "same seed matches"); ok(differ, "different seed differs")
end)

test("a saved state resumes the exact sequence", function()
  local a = ns.RNG.new("DF1-8F3A")
  for _ = 1, 17 do a:next() end
  local b = ns.RNG.fromState(a:state())
  for _ = 1, 50 do eq(b:next(), a:next()) end
end)

test("int stays in range and hits both ends", function()
  local r = ns.RNG.new(7)
  local seen = {}
  for _ = 1, 2000 do
    local v = r:int(3, 6)
    ok(v >= 3 and v <= 6, "in range")
    seen[v] = true
  end
  ok(seen[3] and seen[4] and seen[5] and seen[6], "every value appears")
end)

test("float is in [0, 1) and roughly uniform", function()
  local r = ns.RNG.new(99)
  local low, n = 0, 10000
  for _ = 1, n do
    local f = r:float()
    ok(f >= 0 and f < 1)
    if f < 0.5 then low = low + 1 end
  end
  ok(math.abs(low / n - 0.5) < 0.03, "about half below 0.5: " .. low)
end)

-- MapGen -----------------------------------------------------------------

local function floorSignature(f)
  local parts = { f.w, f.h }
  for i = 1, f.w * f.h do parts[#parts + 1] = f.tiles[i] end
  return table.concat(parts, ",")
end

test("the same seed makes the same floor", function()
  eq(floorSignature(ns.MapGen.Generate(1234)), floorSignature(ns.MapGen.Generate(1234)))
  ok(floorSignature(ns.MapGen.Generate(1234)) ~= floorSignature(ns.MapGen.Generate(1235)))
end)

-- Flood fill over walkable tiles from the entry.
local function reachable(f)
  local seen, queue = {}, { { f.entry.x, f.entry.y } }
  seen[f.index(f.entry.x, f.entry.y)] = true
  local head = 1
  while queue[head] do
    local x, y = queue[head][1], queue[head][2]
    head = head + 1
    for dy = -1, 1 do
      for dx = -1, 1 do
        local nx, ny = x + dx, y + dy
        if nx >= 1 and ny >= 1 and nx <= f.w and ny <= f.h then
          local i = f.index(nx, ny)
          if not seen[i] and ns.MapGen.walkable(f.tiles[i]) then
            seen[i] = true
            queue[#queue + 1] = { nx, ny }
          end
        end
      end
    end
  end
  return seen
end

local function checkFloor(seed)
  local f = ns.MapGen.Generate(seed)
  local where = " (seed " .. seed .. ")"

  -- Shape: entry, 2 path fights, exit, then 1-3 side rooms.
  local kinds = {}
  for i, r in ipairs(f.rooms) do kinds[i] = r.kind end
  eq(kinds[1], "entry", where); eq(kinds[2], "fight", where); eq(kinds[3], "fight", where); eq(kinds[4], "exit", where)
  local sides = #f.rooms - 4
  ok(sides >= 1 and sides <= 3, "1-3 side rooms" .. where)
  for i = 5, #f.rooms do
    eq(f.rooms[i].kind, "side", where)
    ok(f.rooms[i].icon, "side room has an icon" .. where)
  end

  -- Fight rooms fit the 15x11 cap (D67), and have 4 enemy spots on their floor.
  for _, r in ipairs(f.rooms) do
    if r.kind == "fight" then
      ok(r.w <= 15 and r.h <= 11, "fight room within 15x11" .. where)
      eq(#r.spots, 4, "4 spots" .. where)
      for _, s in ipairs(r.spots) do eq(f.tiles[f.index(s.x, s.y)], T.FLOOR, "spot on floor" .. where) end
    end
  end

  -- Every walkable tile is reachable from the entry, including the exit.
  local seen = reachable(f)
  for i = 1, f.w * f.h do
    if ns.MapGen.walkable(f.tiles[i]) then ok(seen[i], "tile " .. i .. " reachable" .. where) end
  end
  eq(f.tiles[f.index(f.exit.x, f.exit.y)], T.EXIT, where)
  -- The floor gate is a 2x2 block inside the exit room (session 14), and nothing else is EXIT.
  local exits, xr = 0, f.rooms[4]
  for i = 1, f.w * f.h do if f.tiles[i] == T.EXIT then exits = exits + 1 end end
  eq(exits, 4, "four gate tiles" .. where)
  eq(xr.w, 6, "exit room 6 wide" .. where); eq(xr.h, 6, "exit room 6 deep" .. where)
  eq(f.exit.x - xr.x, 2, "two tiles left of the gate" .. where)
  eq(f.exit.y - xr.y, 2, "two tiles above the gate" .. where)
  for dy = 0, 1 do
    for dx = 0, 1 do
      local gx, gy = f.exit.x + dx, f.exit.y + dy
      eq(f.tiles[f.index(gx, gy)], T.EXIT, "gate block" .. where)
      ok(gx >= xr.x and gx < xr.x + xr.w and gy >= xr.y and gy < xr.y + xr.h, "gate in the exit room" .. where)
    end
  end

  -- Doorways sit on their own room's wall ring, never on a corner.
  local doorsPerRoom = {}
  for i, d in pairs(f.doors) do
    local r = f.rooms[d.room]
    local x, y = (i - 1) % f.w + 1, math.floor((i - 1) / f.w) + 1
    local onSide = (x == r.x - 1 or x == r.x + r.w) and y >= r.y and y < r.y + r.h
    local onTop = (y == r.y - 1 or y == r.y + r.h) and x >= r.x and x < r.x + r.w
    ok(onSide or onTop, "door on its room's wall, not a corner" .. where)
    doorsPerRoom[d.room] = (doorsPerRoom[d.room] or 0) + 1
  end
  for id, r in ipairs(f.rooms) do
    ok((doorsPerRoom[id] or 0) >= 1, "room " .. id .. " has a door" .. where)
  end
  eq(doorsPerRoom[2] >= 2 and doorsPerRoom[3] >= 2, true, "path fights have a way in and out" .. where)

  -- The floor never touches the grid edge (a void margin for the renderer).
  for x = 1, f.w do
    eq(f.tiles[f.index(x, 1)], T.VOID, where); eq(f.tiles[f.index(x, f.h)], T.VOID, where)
  end
  return f
end

test("floor shape, caps, reachability and doors hold for 200 seeds", function()
  local maxW, maxH = 0, 0
  for seed = 1, 200 do
    local f = checkFloor(seed)
    maxW, maxH = math.max(maxW, f.w), math.max(maxH, f.h)
  end
  ok(maxW <= 80 and maxH <= 50, ("floors stay compact: max %dx%d"):format(maxW, maxH))
end)

test("string seeds work", function()
  checkFloor("DF1-8F3A")
end)
