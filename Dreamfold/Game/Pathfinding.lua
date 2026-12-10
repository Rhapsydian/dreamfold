-- A* on the grid (D49): 8 directions, every step costs 1 (Chebyshev), and no corner
-- clipping (D109): a diagonal step needs BOTH orthogonal tiles beside it to be open ground.
-- Only terrain clips (walls, props, void); units beside a diagonal never block it.
-- Pure Lua, no WoW API.

local ADDON, ns = ...

local Pathfinding = {}
ns.Pathfinding = Pathfinding

-- Diagonals cost a hair more, only as a tie-breaker, so paths prefer straight lines
-- when the step count is equal (they look less zig-zaggy). Step counts are unchanged.
local DIAG = 1.001

local DIRS = {
  { 1, 0 }, { -1, 0 }, { 0, 1 }, { 0, -1 },
  { 1, 1 }, { 1, -1 }, { -1, 1 }, { -1, -1 },
}
Pathfinding.DIRS = DIRS

-- True if a step from (x, y) by (dx, dy) is allowed. passable(x, y) -> bool says where a
-- unit may stand; open(x, y) -> bool is the terrain alone, for the corners. Fights pass both,
-- since units make a tile impassable but don't clip corners. open defaults to passable.
function Pathfinding.CanStep(passable, x, y, dx, dy, open)
  if dx == 0 and dy == 0 then return false end
  if math.abs(dx) > 1 or math.abs(dy) > 1 then return false end
  if not passable(x + dx, y + dy) then return false end
  if dx ~= 0 and dy ~= 0 then
    open = open or passable
    if not open(x + dx, y) or not open(x, y + dy) then return false end
  end
  return true
end

-- Binary min-heap of { f, key, x, y }.
local function push(heap, node)
  heap[#heap + 1] = node
  local i = #heap
  while i > 1 do
    local p = math.floor(i / 2)
    if heap[p][1] <= heap[i][1] then break end
    heap[p], heap[i] = heap[i], heap[p]
    i = p
  end
end

local function pop(heap)
  local top = heap[1]
  local last = table.remove(heap)
  if #heap > 0 then
    heap[1] = last
    local i, n = 1, #heap
    while true do
      local l, r, s = 2 * i, 2 * i + 1, i
      if l <= n and heap[l][1] < heap[s][1] then s = l end
      if r <= n and heap[r][1] < heap[s][1] then s = r end
      if s == i then break end
      heap[s], heap[i] = heap[i], heap[s]
      i = s
    end
  end
  return top
end

-- Returns the list of steps { {x,y}, ... } from (sx, sy) to (tx, ty), excluding the start,
-- or nil if there's no path. width is used to build integer keys; terrain is CanStep's open.
function Pathfinding.Find(passable, width, sx, sy, tx, ty, maxNodes, terrain)
  if sx == tx and sy == ty then return {} end
  if not passable(tx, ty) then return nil end
  maxNodes = maxNodes or 5000

  local function key(x, y) return y * (width + 2) + x end
  local function h(x, y) return math.max(math.abs(tx - x), math.abs(ty - y)) end

  local g, came = {}, {}
  local open = {}
  local startKey = key(sx, sy)
  g[startKey] = 0
  push(open, { h(sx, sy), startKey, sx, sy })
  local closed, expanded = {}, 0

  while #open > 0 do
    local node = pop(open)
    local k, x, y = node[2], node[3], node[4]
    if not closed[k] then
      closed[k] = true
      expanded = expanded + 1
      if expanded > maxNodes then return nil end
      if x == tx and y == ty then
        local path = {}
        while k ~= startKey do
          local step = came[k]
          table.insert(path, 1, { x = step[2], y = step[3] })
          k = step[1]
        end
        return path
      end
      for _, d in ipairs(DIRS) do
        local nx, ny = x + d[1], y + d[2]
        if Pathfinding.CanStep(passable, x, y, d[1], d[2], terrain) then
          local nk = key(nx, ny)
          local cost = g[k] + ((d[1] ~= 0 and d[2] ~= 0) and DIAG or 1)
          if not closed[nk] and (g[nk] == nil or cost < g[nk]) then
            g[nk] = cost
            came[nk] = { k, nx, ny }
            push(open, { cost + h(nx, ny), nk, nx, ny })
          end
        end
      end
    end
  end
  return nil
end
