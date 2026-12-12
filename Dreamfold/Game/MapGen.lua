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
--               | T.COUNTER | T.KEEPER (a vendor room's counter, and the tiles behind it: the
--               goblin's and the shelves'; not walkable, see-through)
--   roomAt[i] = room id for a room's interior AND its wall ring (D77 reveals both)
--   doors[i]  = { room = id }   (the room whose wall the doorway is cut in)
--   rooms[id] = { id, kind = "entry"|"fight"|"exit"|"side", x, y, w, h (interior),
--                 icon (side rooms: D37 kind), spots = { {x,y}... } (fight rooms and elite
--                 side rooms), corpses = { {x,y}... } (the same rooms: bone piles a
--                 Necromancer raises from, used only if the room holds an elite fight),
--                 path = bool }
--   entry = {x,y}, exit = {x,y} (the top-left of the 2x2 floor gate)
-- }
-- The act boss has a floor of its own (MapGen.BossFloor): kinds "entry" and "boss", no exit.

local ADDON, ns = ...

local MapGen = {}
ns.MapGen = MapGen

local T = { VOID = 0, WALL = 1, FLOOR = 2, CORRIDOR = 3, DOOR = 4, EXIT = 5, COUNTER = 6, KEEPER = 7 }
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
  exit  = { 6, 6, 6, 6 },     -- always 6x6: two tiles of floor all round the 2x2 gate (session 14)
  side  = { 5, 8, 4, 6 },
  -- Fight and elite side rooms (session 13 refinement): roomier than chests and vendors, so
  -- a side fight has space to kite. Still well inside D67's 15x11.
  sideFight = { 7, 10, 5, 7 },
  -- A vendor room has one shape (session 13 refinement): the goblin against the far wall in
  -- a U of counter, with open floor between it and the door.
  sideShop = { 7, 7, 5, 5 },
}
MapGen.SIDE_ICONS = { "fight", "elite", "chest", "shrine", "vendor", "event" } -- D37
-- The icons M4 places (session 13, D140): shrines are M5 and events M6. The full list is still
-- shuffled, so floor layouts didn't change when they left; only the rooms' icons did.
MapGen.SIDE_IN_USE = { fight = true, elite = true, chest = true, vendor = true }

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
  local size = (icon == "fight" or icon == "elite") and "sideFight" or icon == "vendor" and "sideShop" or "side"
  local r = newRoom(rng, size)
  r.kind = "side"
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
-- Interior tiles at least `gap` + 1 from every doorway.
local function awayFromDoors(floor, r, gap)
  local candidates = {}
  for y = r.y, r.y + r.h - 1 do
    for x = r.x, r.x + r.w - 1 do
      local nearDoor = false
      for ny = y - gap, y + gap do
        for nx = x - gap, x + gap do
          if nx >= 1 and ny >= 1 and nx <= floor.w and ny <= floor.h and floor.tiles[floor.index(nx, ny)] == T.DOOR then
            nearDoor = true
          end
        end
      end
      if not nearDoor then candidates[#candidates + 1] = { x = x, y = y } end
    end
  end
  return candidates
end

MapGen.AwayFromDoors = awayFromDoors

local function placeSpots(rng, floor, r)
  local candidates = awayFromDoors(floor, r, 2)
  rng:shuffle(candidates)
  r.spots = {}
  local n = ns.Balance and ns.Balance.encounters.spots or 4
  for i = 1, math.min(n, #candidates) do r.spots[i] = candidates[i] end
end

-- An elite side room (session 10, D107): 2 spots, relaxed to 1 tile from the doorway when
-- the small room has too few tiles 2 away.
local function placeEliteSpots(rng, floor, r, n)
  n = n or 2
  local candidates = awayFromDoors(floor, r, 2)
  if #candidates < n then candidates = awayFromDoors(floor, r, 1) end
  rng:shuffle(candidates)
  r.spots = {}
  for i = 1, math.min(n, #candidates) do r.spots[i] = candidates[i] end
end

-- Bone piles for an elite fight (session 10): free of spots, not beside a doorway.
local function placeCorpses(rng, floor, r)
  local n = ns.Balance and ns.Balance.monsters.necromancer and ns.Balance.monsters.necromancer.corpses or 2
  local spot = {}
  for _, s in ipairs(r.spots or {}) do spot[s.y * 1000 + s.x] = true end
  local candidates = {}
  for _, c in ipairs(awayFromDoors(floor, r, 1)) do
    if not spot[c.y * 1000 + c.x] then candidates[#candidates + 1] = c end
  end
  rng:shuffle(candidates)
  r.corpses = {}
  for i = 1, math.min(n, #candidates) do r.corpses[i] = candidates[i] end
end

-- A vendor room's goblin and counter (session 13 refinement). The counter is a U, 5 wide and
-- 3 deep, against the wall facing the doorway; the goblin stands in it one row out from that
-- wall, with shelves (s) around him that show the stock:
--   #.=sss=.#
--   #.=sGs=.#
--   #.=====.#
--   #.......#
--   #.......#
-- Sets r.keeper = {x,y}, r.counter and r.shelf (lists of {x,y}), r.facing (+1/-1: the step
-- from the far wall toward the door).
function MapGen.BuildShop(floor, r, id)
  local doorY
  for i, d in pairs(floor.doors) do
    if d.room == id then doorY = math.floor((i - 1) / floor.w) + 1 end
  end
  local back = (doorY and doorY < r.y) and (r.y + r.h - 1) or r.y -- the far row
  local front = back == r.y and 1 or -1                          -- toward the door
  local gx = r.x + math.floor(r.w / 2)
  local function set(list, x, y, code)
    floor.tiles[floor.index(x, y)] = code
    if list then list[#list + 1] = { x = x, y = y } end
  end
  r.facing = front
  r.keeper = { x = gx, y = back + front }
  set(nil, gx, back + front, T.KEEPER)
  r.shelf = {}
  for _, c in ipairs({ { gx - 1, back }, { gx, back }, { gx + 1, back }, { gx - 1, back + front }, { gx + 1, back + front } }) do
    set(r.shelf, c[1], c[2], T.KEEPER)
  end
  r.counter = {}
  for d = 0, 2 do -- the sides
    set(r.counter, gx - 2, back + d * front, T.COUNTER)
    set(r.counter, gx + 2, back + d * front, T.COUNTER)
  end
  for x = gx - 1, gx + 1 do set(r.counter, x, back + 2 * front, T.COUNTER) end -- the front
end

---------------------------------------------------------------------------

-- Generates a floor from a seed (a number or string) or an existing RNG.
function MapGen.Generate(seedOrRng, opts)
  opts = opts or {}
  local rng = type(seedOrRng) == "table" and seedOrRng or ns.RNG.new(seedOrRng)

  for _ = 1, 50 do
    local rooms, corridors, doors = placePath(rng)
    local want = opts.sides or rng:int(1, 3)
    local icons = {}
    for _, icon in ipairs(rng:shuffle({ unpack(MapGen.SIDE_ICONS) })) do
      if MapGen.SIDE_IN_USE[icon] then icons[#icons + 1] = icon end
    end
    if opts.sideIcons then icons = opts.sideIcons end -- the teaching floor's one chest (D71)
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
      -- Session 10 (D107), after the path's spots so path fights keep their layouts.
      for _, r in ipairs(floor.rooms) do
        if r.kind == "side" and r.icon == "elite" then placeEliteSpots(rng, floor, r) end
      end
      for _, r in ipairs(floor.rooms) do
        if r.kind == "fight" or (r.kind == "side" and r.icon == "elite") then placeCorpses(rng, floor, r) end
      end
      -- A plain fight side room (session 13, D140): up to 3 spots, placed last so every other
      -- room keeps its layout.
      for _, r in ipairs(floor.rooms) do
        if r.kind == "side" and r.icon == "fight" then placeEliteSpots(rng, floor, r, 3) end
      end
      -- A chest room's find lies on one tile (session 13 refinement), not beside a doorway.
      for _, r in ipairs(floor.rooms) do
        if r.kind == "side" and r.icon == "chest" then
          local c = awayFromDoors(floor, r, 1)
          r.lootAt = c[rng:int(1, #c)]
        end
      end
      for id, r in ipairs(floor.rooms) do
        if r.kind == "side" and r.icon == "vendor" then MapGen.BuildShop(floor, r, id) end
      end
      local e, x = floor.rooms[1], floor.rooms[4]
      floor.entry = { x = e.x + math.floor(e.w / 2), y = e.y + math.floor(e.h / 2) }
      -- The floor gate is 2x2 in the middle of the exit room (session 14); floor.exit is its
      -- top-left tile, and stepping on any of the four uses it.
      floor.exit = { x = x.x + math.floor((x.w - 2) / 2), y = x.y + math.floor((x.h - 2) / 2) }
      for dy = 0, 1 do
        for dx = 0, 1 do floor.tiles[floor.index(floor.exit.x + dx, floor.exit.y + dy)] = T.EXIT end
      end
      return floor
    end
  end
  error("MapGen: no floor after 50 attempts")
end

-- The act boss's floor (session 11): a small antechamber, a short corridor and a bare 13x9
-- hall, the same every time. Room 2 is the hall (kind "boss"); its one spot is the top-left
-- tile of the 2x2 boss, across from the doorway. No exit: winning ends the act.
function MapGen.BossFloor()
  local rooms = {
    { kind = "entry", path = true, x = 0, y = 2, w = 5, h = 5 },
    { kind = "boss", path = true, x = 10, y = 0, w = 13, h = 9 },
  }
  local doors = { { x = 5, y = 4, room = 1 }, { x = 9, y = 4, room = 2 } }
  local floor = rasterize(rooms, { { 6, 4, 8, 4 } }, doors)
  local e, b = floor.rooms[1], floor.rooms[2]
  b.spots = { { x = b.x + 9, y = b.y + 3 } }
  floor.entry = { x = e.x + 2, y = e.y + 2 }
  return floor
end
