-- What the player can see while exploring (D77). Pure Lua, no WoW API.
--
--   * Line of sight is center to center (D49): a tile is seen if no tile strictly between
--     the two centers blocks sight. Walls and void block; doorways and floors don't.
--   * Corridors (and anything else) reveal within a radius of 4, with line of sight.
--   * Rooms reveal whole only when you stand on one of their doorways or inside them: every
--     tile of that room (interior and wall ring) is seen. So a group is visible from the
--     doorway (D52), literally. From a corridor you see only what's in true line of sight
--     through the door; glimpsing a doorway at an angle reveals nothing behind it.
--   * A wall beside a seen open tile is seen too (session 13). Centre-to-centre lines meet a
--     corridor's side walls at a shallow angle and clip the nearer wall, so the floor ahead
--     showed without the walls beside it. Side by side always; diagonally only at a corner
--     (both tiles between them block), so a seen doorway doesn't light the walls of an unseen
--     corridor past it. This reveals walls only, within the radius.
--   * opts.radius and opts.wholeRooms = false give the Darkness twist (M4): 3, no whole rooms.

local ADDON, ns = ...

local FOV = {}
ns.FOV = FOV
FOV.RADIUS = 4

local function opaque(floor, x, y)
  if x < 1 or y < 1 or x > floor.w or y > floor.h then return true end
  local code = floor.tiles[floor.index(x, y)]
  return code == ns.MapGen.T.WALL or code == ns.MapGen.T.VOID
end

-- True if the straight line between the two tile centers is clear. The line is sampled
-- finely and every tile it passes through (except the two ends) must be see-through.
-- Lines that run exactly through a corner between two tiles pass if either side is open.
-- opaque(x, y) -> bool says which tiles block; fights pass their own (Game/Combat.lua).
function FOV.LineOfSightWith(opaque, x0, y0, x1, y1)
  local dx, dy = x1 - x0, y1 - y0
  local steps = math.max(math.abs(dx), math.abs(dy)) * 4
  if steps == 0 then return true end
  for s = 1, steps - 1 do
    local t = s / steps
    local fx, fy = x0 + dx * t, y0 + dy * t
    -- Tiles whose square the point lies in; on an exact edge, both neighbours qualify.
    local xa, xb = math.floor(fx + 0.5), math.ceil(fx - 0.5)
    local ya, yb = math.floor(fy + 0.5), math.ceil(fy - 0.5)
    local function blocks(x, y)
      if (x == x0 and y == y0) or (x == x1 and y == y1) then return false end
      return opaque(x, y)
    end
    if blocks(xa, ya) and blocks(xb, yb) and blocks(xa, yb) and blocks(xb, ya) then
      return false
    end
  end
  return true
end

function FOV.LineOfSight(floor, x0, y0, x1, y1)
  return FOV.LineOfSightWith(function(x, y) return opaque(floor, x, y) end, x0, y0, x1, y1)
end

-- Every tile of a room: interior plus wall ring, cached on the room.
local function roomTiles(floor, room)
  if not room.tiles then
    room.tiles = {}
    for y = room.y - 1, room.y + room.h do
      for x = room.x - 1, room.x + room.w do
        room.tiles[#room.tiles + 1] = floor.index(x, y)
      end
    end
  end
  return room.tiles
end

-- Returns a set { [tileIndex] = true } of tiles visible from (px, py).
function FOV.Compute(floor, px, py, opts)
  opts = opts or {}
  local radius = opts.radius or FOV.RADIUS
  local whole = opts.wholeRooms ~= false
  local visible = {}

  for y = py - radius, py + radius do
    for x = px - radius, px + radius do
      if x >= 1 and y >= 1 and x <= floor.w and y <= floor.h and FOV.LineOfSight(floor, px, py, x, y) then
        local i = floor.index(x, y)
        if floor.tiles[i] ~= ns.MapGen.T.VOID then visible[i] = true end
      end
    end
  end

  -- Walls beside what you see.
  local T, walls = ns.MapGen.T, {}
  for i in pairs(visible) do
    local code = floor.tiles[i]
    if code ~= T.WALL and code ~= T.VOID then
      local x, y = (i - 1) % floor.w + 1, math.floor((i - 1) / floor.w) + 1
      for ny = y - 1, y + 1 do
        for nx = x - 1, x + 1 do
          if nx >= 1 and ny >= 1 and nx <= floor.w and ny <= floor.h
            and math.abs(nx - px) <= radius and math.abs(ny - py) <= radius -- still within reach
            and (nx == x or ny == y or (opaque(floor, nx, y) and opaque(floor, x, ny))) then
            local j = floor.index(nx, ny)
            if floor.tiles[j] == T.WALL then walls[j] = true end
          end
        end
      end
    end
  end
  for j in pairs(walls) do visible[j] = true end

  -- The room you stand in, or whose doorway you stand on, is seen whole (roomAt covers
  -- interiors and wall rings, and a doorway is cut in its own room's ring).
  local here = floor.roomAt[floor.index(px, py)]
  if whole and here then
    for _, i in ipairs(roomTiles(floor, floor.rooms[here])) do visible[i] = true end
  end
  return visible
end
