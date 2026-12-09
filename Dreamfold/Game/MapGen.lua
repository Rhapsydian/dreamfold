-- Floor generation (DESIGN.md §5.1, D37, D52, D67). Pure Lua, no WoW API.
--
-- A floor is a required path, left to right:
--   entry -> fight -> fight -> exit
-- with 1-3 optional side rooms hanging above or below the path rooms, every room joined
-- by short corridors. Each room has explicit doorway tiles on its wall ring, because
-- D52 starts a fight when the player crosses a fight room's threshold.
--
-- floor = {
--   w, h, seed,
--   tiles[i]  = T.VOID | T.WALL | T.FLOOR | T.CORRIDOR | T.DOOR | T.EXIT   (i = (y-1)*w + x)
--   roomAt[i] = room id for a room's interior AND its wall ring (D77 reveals both)
--   doors[i]  = { room = id }   (the room whose wall the doorway is cut in)
--   rooms[id] = { id, kind = "entry"|"fight"|"exit"|"side", x, y, w, h (interior),
--                 icon (side rooms: D37 kind), spots = { {x,y}... } (fight rooms), path = bool }
--   entry = {x,y}, exit = {x,y}
-- }

local ADDON, ns = ...

local MapGen = {}
ns.MapGen = MapGen

-- PROP: a Vault furnishing on a fight room's floor (Restless Furnishings, session 09):
-- not walkable, blocks sight; in a fight it can slide (Game/Furnishings.lua).
local T = { VOID = 0, WALL = 1, FLOOR = 2, CORRIDOR = 3, DOOR = 4, EXIT = 5, PROP = 6 }
MapGen.T = T

local function walkable(code)
  return code == T.FLOOR or code == T.CORRIDOR or code == T.DOOR or code == T.EXIT
end
MapGen.walkable = walkable

-- Room sizes are interiors; the wall ring adds 1 on each side. Fight rooms stay within
-- 15x11 (D67) so a whole fight always fits on screen.
MapGen.SIZES = {
  entry = { 5, 7, 5, 7 },     -- wMin, wMax, hMin, hMax
  fight = { 8, 13, 6, 9 },
  exit  = { 5, 7, 5, 7 },
  side  = { 5, 8, 4, 6 },
}
MapGen.SIDE_ICONS = { "fight", "elite", "chest", "shrine", "vendor", "event" } -- D37

---------------------------------------------------------------------------
-- Layout in free coordinates (can go negative), normalized to the grid at the end.
---------------------------------------------------------------------------

local function newRoom(rng, kind)
  local s = MapGen.SIZES[kind]
  return { kind = kind, w = rng:int(s[1], s[2]), h = rng:int(s[3], s[4]) }
end

-- Rectangle including the wall ring plus `margin` free tiles around it.
local function rectOf(room, margin)
  margin = margin or 0
  return room.x - 1 - margin, room.y - 1 - margin, room.x + room.w + margin, room.y + room.h + margin
end

local function overlaps(a, b)
  return not (a[3] < b[1] or b[3] < a[1] or a[4] < b[2] or b[4] < a[2])
end

-- Places the path rooms in a row and joins neighbours with corridors.
-- Returns rooms, corridor segments ({x1,y1,x2,y2} straight lines) and door list.
local function placePath(rng)
  local rooms, corridors, doors = {}, {}, {}
  local kinds = { "entry", "fight", "fight", "exit" }
  local cursor, baseline = 0, 0
  for i, kind in ipairs(kinds) do
    local r = newRoom(rng, kind)
    r.path = true
    r.x = cursor
    r.y = baseline - math.floor(r.h / 2) + rng:int(-2, 2)
    rooms[i] = r
    cursor = r.x + r.w + 1 + rng:int(3, 5) -- wall, corridor of 2-4 tiles, wall
  end
  for i = 1, #rooms - 1 do
    local a, b = rooms[i], rooms[i + 1]
    -- Door rows: somewhere on the facing walls, kept off the corners.
    local ay = rng:int(a.y, a.y + a.h - 1)
    local by = rng:int(b.y, b.y + b.h - 1)
    local ax, bx = a.x + a.w, b.x - 1 -- wall columns
    table.insert(doors, { x = ax, y = ay, room = i })
    table.insert(doors, { x = bx, y = by, room = i + 1 })
    -- L-shaped corridor: across to a bend column, up or down, then across.
    local bend = rng:int(ax + 1, bx - 1)
    table.insert(corridors, { ax + 1, ay, bend, ay })
    table.insert(corridors, { bend, ay, bend, by })
    table.insert(corridors, { bend, by, bx - 1, by })
  end
  return rooms, corridors, doors
end

local function corridorRects(corridors)
  local list = {}
  for _, c in ipairs(corridors) do
    list[#list + 1] = { math.min(c[1], c[3]) - 1, math.min(c[2], c[4]) - 1, math.max(c[1], c[3]) + 1, math.max(c[2], c[4]) + 1 }
  end
  return list
end

-- Tries to hang one side room above or below a host path room. Returns true if placed.
local function placeSide(rng, rooms, corridors, doors, hostIndex, above, icon)
  local host = rooms[hostIndex]
  local r = newRoom(rng, "side")
  r.icon = icon
  local len = rng:int(2, 3) -- corridor tiles between the two walls
  local dx = rng:int(host.x, host.x + host.w - 1)               -- door column on the host
  r.x = dx - rng:int(0, r.w - 1)                                -- side room spans that column somewhere
  local sx = math.max(r.x, math.min(dx, r.x + r.w - 1))         -- its own door column
  local hostWall, sideWall
  if above then
    hostWall = host.y - 1
    r.y = hostWall - len - 1 - r.h                              -- its bottom wall is len tiles above
    sideWall = r.y + r.h
  else
    hostWall = host.y + host.h
    r.y = hostWall + len + 1 + 1
    sideWall = r.y - 1
  end

  -- The corridor runs from just outside the host wall to just outside the side wall,
  -- with a jog if the two door columns differ.
  local step = above and -1 or 1
  local y1, y2 = hostWall + step, sideWall - step
  local mid = above and math.max(y1, y2) or math.min(y1, y2)
  local segs = {
    { dx, y1, dx, mid },
    { dx, mid, sx, mid },
    { sx, mid, sx, y2 },
  }

  -- Reject overlaps with other rooms (1 tile apart) and with other corridors.
  local box = { rectOf(r, 1) }
  for _, other in ipairs(rooms) do
    if overlaps(box, { rectOf(other, 0) }) then return false end
  end
  for _, cr in ipairs(corridorRects(corridors)) do
    if overlaps({ rectOf(r, 0) }, cr) then return false end
  end
  for _, s in ipairs(segs) do
    local sr = { math.min(s[1], s[3]), math.min(s[2], s[4]), math.max(s[1], s[3]), math.max(s[2], s[4]) }
    for i, other in ipairs(rooms) do
      if i ~= hostIndex and overlaps(sr, { rectOf(other, 1) }) then return false end
    end
    for _, cr in ipairs(corridorRects(corridors)) do
      if overlaps(sr, cr) then return false end
    end
  end

  rooms[#rooms + 1] = r
  local id = #rooms
  table.insert(doors, { x = dx, y = hostWall, room = hostIndex })
  table.insert(doors, { x = sx, y = sideWall, room = id })
  for _, s in ipairs(segs) do table.insert(corridors, s) end
  host.sides = host.sides or {}
  host.sides[above and "up" or "down"] = true
  return true
end

---------------------------------------------------------------------------
-- Rasterize onto the grid.
---------------------------------------------------------------------------

local function rasterize(rooms, corridors, doors)
  -- Bounds over every room's wall ring and every corridor, plus a 1-tile void margin.
  local minX, minY, maxX, maxY = math.huge, math.huge, -math.huge, -math.huge
  local function grow(x1, y1, x2, y2)
    minX, minY = math.min(minX, x1, x2), math.min(minY, y1, y2)
    maxX, maxY = math.max(maxX, x1, x2), math.max(maxY, y1, y2)
  end
  for _, r in ipairs(rooms) do grow(rectOf(r, 0)) end
  for _, c in ipairs(corridors) do grow(c[1], c[2], c[3], c[4]) end
  local ox, oy = 2 - minX, 2 - minY -- shift so the wall ring starts at 2
  local w, h = maxX - minX + 3, maxY - minY + 3

  local floor = { w = w, h = h, tiles = {}, roomAt = {}, doors = {}, rooms = rooms }
  for i = 1, w * h do floor.tiles[i] = T.VOID end
  local function idx(x, y) return (y - 1) * w + x end
  floor.index = idx

  for id, r in ipairs(rooms) do
    r.id = id
    r.x, r.y = r.x + ox, r.y + oy
    for y = r.y - 1, r.y + r.h do
      for x = r.x - 1, r.x + r.w do
        local inside = x >= r.x and x < r.x + r.w and y >= r.y and y < r.y + r.h
        floor.tiles[idx(x, y)] = inside and T.FLOOR or T.WALL
        floor.roomAt[idx(x, y)] = id
      end
    end
  end
  for _, c in ipairs(corridors) do
    local x1, y1, x2, y2 = c[1] + ox, c[2] + oy, c[3] + ox, c[4] + oy
    for y = math.min(y1, y2), math.max(y1, y2) do
      for x = math.min(x1, x2), math.max(x1, x2) do
        local i = idx(x, y)
        if floor.tiles[i] == T.VOID then floor.tiles[i] = T.CORRIDOR end
      end
    end
  end
  for _, d in ipairs(doors) do
    local i = idx(d.x + ox, d.y + oy)
    floor.tiles[i] = T.DOOR
    floor.doors[i] = { room = d.room }
  end
  -- Corridor walls: any void tile touching a corridor (8 neighbours) becomes wall.
  for y = 1, h do
    for x = 1, w do
      if floor.tiles[idx(x, y)] == T.CORRIDOR then
        for ny = y - 1, y + 1 do
          for nx = x - 1, x + 1 do
            if nx >= 1 and ny >= 1 and nx <= w and ny <= h and floor.tiles[idx(nx, ny)] == T.VOID then
              floor.tiles[idx(nx, ny)] = T.WALL
            end
          end
        end
      end
    end
  end
  return floor
end

-- Enemy spots for a path fight: 2-4 interior tiles, none next to a doorway (D52: the group
-- waits inside; crossing the threshold starts the fight).
local function placeSpots(rng, floor, r)
  local candidates = {}
  for y = r.y, r.y + r.h - 1 do
    for x = r.x, r.x + r.w - 1 do
      local nearDoor = false
      for ny = y - 2, y + 2 do
        for nx = x - 2, x + 2 do
          if nx >= 1 and ny >= 1 and nx <= floor.w and ny <= floor.h and floor.tiles[floor.index(nx, ny)] == T.DOOR then
            nearDoor = true
          end
        end
      end
      if not nearDoor then candidates[#candidates + 1] = { x = x, y = y } end
    end
  end
  rng:shuffle(candidates)
  r.spots = {}
  for i = 1, math.min(rng:int(2, 4), #candidates) do r.spots[i] = candidates[i] end
end

---------------------------------------------------------------------------

-- Generates a floor from a seed (a number or string) or an existing RNG.
-- Restless Furnishings (enemies.md, session 09): 2-4 props in a fight room. Never on an
-- enemy spot, never within 2 of a doorway, never touching another prop, and never cutting
-- the room's floor in two (every free interior tile stays reachable from every other).
-- Drawn from their own stream (seeded by the room's place), so no other layout shifts.
MapGen.PROP_KINDS = { "bookcase", "chair", "candelabra" }

local function nearDoor(floor, x, y)
  for ny = y - 2, y + 2 do
    for nx = x - 2, x + 2 do
      if nx >= 1 and ny >= 1 and nx <= floor.w and ny <= floor.h and floor.tiles[floor.index(nx, ny)] == T.DOOR then
        return true
      end
    end
  end
  return false
end

-- Is every FLOOR tile of room r reachable from every other (8-way, no corner cutting)?
local function roomConnected(floor, r)
  local open = function(x, y)
    return x >= r.x and y >= r.y and x < r.x + r.w and y < r.y + r.h and floor.tiles[floor.index(x, y)] == T.FLOOR
  end
  local start, total = nil, 0
  for y = r.y, r.y + r.h - 1 do
    for x = r.x, r.x + r.w - 1 do
      if open(x, y) then total = total + 1; start = start or { x, y } end
    end
  end
  if not start then return true end
  local seen, queue, head = { [start[2] * 1000 + start[1]] = true }, { start }, 1
  while head <= #queue do
    local x, y = queue[head][1], queue[head][2]
    head = head + 1
    for dy = -1, 1 do for dx = -1, 1 do
      local nx, ny = x + dx, y + dy
      -- 8-way, but a diagonal never cuts a corner (as Game/Pathfinding.lua's CanStep)
      local can = (dx ~= 0 or dy ~= 0) and open(nx, ny) and (dx == 0 or dy == 0 or (open(x + dx, y) and open(x, y + dy)))
      if not seen[ny * 1000 + nx] and can then
        seen[ny * 1000 + nx] = true
        queue[#queue + 1] = { nx, ny }
      end
    end end
  end
  return #queue == total
end

local function placeProps(floor, r)
  local rng = ns.RNG.new(("props/%d,%d/%dx%d"):format(r.x, r.y, floor.w, floor.h))
  local spot = {}
  for _, s in ipairs(r.spots or {}) do spot[s.y * 1000 + s.x] = true end
  local candidates = {}
  for y = r.y, r.y + r.h - 1 do
    for x = r.x, r.x + r.w - 1 do
      if not spot[y * 1000 + x] and not nearDoor(floor, x, y) then candidates[#candidates + 1] = { x = x, y = y } end
    end
  end
  rng:shuffle(candidates)
  r.props = {}
  local want = rng:int(2, 4)
  for _, c in ipairs(candidates) do
    if #r.props >= want then break end
    local touching = false
    for _, p in ipairs(r.props) do
      if math.max(math.abs(p.x - c.x), math.abs(p.y - c.y)) <= 1 then touching = true end
    end
    if not touching then
      local i = floor.index(c.x, c.y)
      floor.tiles[i] = T.PROP
      if roomConnected(floor, r) then
        r.props[#r.props + 1] = { x = c.x, y = c.y, kind = MapGen.PROP_KINDS[rng:int(1, #MapGen.PROP_KINDS)] }
      else
        floor.tiles[i] = T.FLOOR
      end
    end
  end
end

function MapGen.Generate(seedOrRng, opts)
  opts = opts or {}
  local rng = type(seedOrRng) == "table" and seedOrRng or ns.RNG.new(seedOrRng)

  for _ = 1, 50 do
    local rooms, corridors, doors = placePath(rng)
    local want = opts.sides or rng:int(1, 3)
    local icons = rng:shuffle({ unpack(MapGen.SIDE_ICONS) })
    local placed, tries = 0, 0
    while placed < want and tries < 40 do
      tries = tries + 1
      local host = rng:int(1, 3)               -- entry or a path fight, never the exit
      local above = rng:chance(0.5)
      local taken = rooms[host].sides and rooms[host].sides[above and "up" or "down"]
      if not taken and placeSide(rng, rooms, corridors, doors, host, above, icons[placed + 1]) then
        placed = placed + 1
      end
    end
    if placed >= 1 then
      local floor = rasterize(rooms, corridors, doors)
      for _, r in ipairs(floor.rooms) do
        if r.kind == "fight" then placeSpots(rng, floor, r) end
      end
      if opts.furnishings ~= false then
        for _, r in ipairs(floor.rooms) do
          if r.kind == "fight" then placeProps(floor, r) end
        end
      end
      local e, x = floor.rooms[1], floor.rooms[4]
      floor.entry = { x = e.x + math.floor(e.w / 2), y = e.y + math.floor(e.h / 2) }
      floor.exit = { x = x.x + math.floor(x.w / 2), y = x.y + math.floor(x.h / 2) }
      floor.tiles[floor.index(floor.exit.x, floor.exit.y)] = T.EXIT
      return floor
    end
  end
  error("MapGen: no floor after 50 attempts")
end
