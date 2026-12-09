-- Restless Furnishings (Game/Furnishings.lua, MapGen props): session 09.

local wow = require("wow_stub")
local ns = wow.loadFiles({}, "Core/RNG.lua", "Data/Balance.lua", "Data/Specs/FrostMage.lua", "Data/Monsters.lua",
  "Game/MapGen.lua", "Game/Pathfinding.lua", "Game/FOV.lua", "Game/Combat.lua", "Game/AI.lua",
  "Game/Furnishings.lua", "Game/Turn.lua")
local C, Turn, F = ns.Combat, ns.Turn, ns.Furnishings
local T = ns.MapGen.T

ns.Balance.monsters = {
  brute   = { hp = 24, damage = 9, move = 3, reach = 1 },
  swarmer = { hp = 8,  damage = 3, move = 4, reach = 1 },
}
ns.Balance.furnishings = { damage = 6, length = 2 }

-- A 10x8 arena at (2, 2); hero at (3, 5) unless opts say otherwise.
local function fight(enemies, props, opts)
  opts = opts or {}
  local list = {}
  for _, e in ipairs(enemies or {}) do list[#list + 1] = { kind = e[1], x = e[2], y = e[3] } end
  local pl = {}
  for i, p in ipairs(props or {}) do pl[i] = { x = p[1], y = p[2], kind = "bookcase" } end
  return C.New({
    arena = { x = 2, y = 2, w = 10, h = 8 }, seed = 7, props = pl,
    heroes = { { spec = "frost", x = opts.hx or 3, y = opts.hy or 5 } },
    enemies = list,
  })
end

-- MapGen ---------------------------------------------------------------------

test("fight rooms get 2-4 props that never touch, sit on a spot, or block a doorway", function()
  for s = 1, 30 do
    local floor = ns.MapGen.Generate("props" .. s)
    for _, r in ipairs(floor.rooms) do
      if r.kind == "fight" then
        ok(#r.props >= 1 and #r.props <= 4, "seed " .. s)
        for i, p in ipairs(r.props) do
          eq(floor.tiles[floor.index(p.x, p.y)], T.PROP)
          for _, sp in ipairs(r.spots) do ok(not (sp.x == p.x and sp.y == p.y), "not on a spot") end
          for j, q in ipairs(r.props) do
            if i ~= j then ok(math.max(math.abs(p.x - q.x), math.abs(p.y - q.y)) > 1, "not touching") end
          end
          for ny = p.y - 2, p.y + 2 do
            for nx = p.x - 2, p.x + 2 do
              if nx >= 1 and ny >= 1 and nx <= floor.w and ny <= floor.h then
                ok(floor.tiles[floor.index(nx, ny)] ~= T.DOOR, "clear of doorways")
              end
            end
          end
        end
      else
        eq(r.props, nil, "only fight rooms")
      end
    end
  end
end)

test("props never split a fight room's floor", function()
  for s = 1, 30 do
    local floor = ns.MapGen.Generate("split" .. s)
    for _, r in ipairs(floor.rooms) do
      if r.kind == "fight" then
        local open = function(x, y)
          return x >= r.x and y >= r.y and x < r.x + r.w and y < r.y + r.h and floor.tiles[floor.index(x, y)] == T.FLOOR
        end
        local total, start = 0, nil
        for y = r.y, r.y + r.h - 1 do
          for x = r.x, r.x + r.w - 1 do
            if open(x, y) then total = total + 1; start = start or { x = x, y = y } end
          end
        end
        local seen, q, n = { [start.y * 1000 + start.x] = true }, { start }, 1
        local head = 1
        while head <= #q do
          local c = q[head]; head = head + 1
          for _, d in ipairs(ns.Pathfinding.DIRS) do
            local nx, ny = c.x + d[1], c.y + d[2]
            if not seen[ny * 1000 + nx] and ns.Pathfinding.CanStep(open, c.x, c.y, d[1], d[2]) then
              seen[ny * 1000 + nx] = true; q[#q + 1] = { x = nx, y = ny }; n = n + 1
            end
          end
        end
        eq(n, total, "seed " .. s)
      end
    end
  end
end)

test("props don't shift the rest of the layout", function()
  local a = ns.MapGen.Generate("same", { furnishings = false })
  local b = ns.MapGen.Generate("same")
  eq(#a.rooms, #b.rooms)
  for i, r in ipairs(a.rooms) do eq(r.x, b.rooms[i].x); eq(r.y, b.rooms[i].y); eq(r.w, b.rooms[i].w) end
end)

-- Marking ---------------------------------------------------------------------

test("props block movement and sight in a fight", function()
  local f = fight({ { "brute", 10, 9 } }, { { 5, 5 } })
  ok(not C.Open(f, 5, 5))
  ok(not C.LOS(f, 3, 5, 7, 5))
end)

test("the marked slide is the line that passes closest to you", function()
  -- Prop A at (6, 5) can slide left onto (5, 5) and (4, 5), right beside you at (3, 5).
  -- Prop B at (10, 8) is far away.
  local f = fight({ { "brute", 11, 9 } }, { { 6, 5 }, { 10, 8 } })
  local s = f.slide
  ok(s, "something is marked")
  eq(s.prop, 1); eq(s.dx, -1); eq(s.dy, 0)
  eq(#s.line, 2); eq(s.line[2].x, 4)
end)

test("the line stops short of walls and other props", function()
  local f = fight({ { "brute", 11, 9 } }, { { 3, 3 } }, { hx = 3, hy = 2 })
  -- At (3, 3) next to the top wall (y = 2 is inside; y = 1 is the wall): up has 1 tile.
  local up = F.LineFrom(f, 3, 3, 0, -1)
  eq(#up, 1)
  local g = fight({ { "brute", 11, 9 } }, { { 5, 5 }, { 7, 5 } })
  eq(#F.LineFrom(g, 5, 5, 1, 0), 1, "stops before the other prop")
end)

-- Sliding ---------------------------------------------------------------------

test("a prop you don't dodge slides into you for 6 and stops beside you", function()
  local f = fight({ { "brute", 11, 9 } }, { { 5, 5 } }) -- its line: (4, 5), then you at (3, 5)
  local h = C.Hero(f)
  local hp = h.hp
  local ok2, ev = Turn.EndTurn(f)
  local slid
  for _, e in ipairs(ev) do if e.type == "slide" then slid = e end end
  ok(slid, "slid"); eq(slid.hit, h.id)
  eq(f.props[1].x, 4, "stops on the tile before you")
  ok(hp - h.hp >= 6)
  ok(not C.Open(f, 4, 5)); ok(C.Open(f, 5, 5), "its old tile is free")
end)

test("step out of the line and it slides the full 2", function()
  local f = fight({ { "brute", 11, 9 } }, { { 6, 5 } })
  local h = C.Hero(f)
  ok(C.Do(f, { op = "move", x = 3, y = 8 }))
  local hp = h.hp
  Turn.EndTurn(f)
  eq(f.props[1].x, 4); eq(h.hp, hp)
end)

test("it hits enemies too: lure one into the line", function()
  local f = fight({ { "swarmer", 5, 5 } }, { { 7, 5 } }, { hx = 3, hy = 8 })
  f.units[2].hp = 6
  f.slide = { prop = 1, dx = -1, dy = 0, line = F.LineFrom(f, 7, 5, -1, 0) }
  -- Skip the enemy phase's own moves: resolve the slide alone.
  local ev = {}
  F.Resolve(f, ev)
  ok(f.units[2].dead, "the swarmer is crushed")
  eq(f.props[1].x, 6)
end)

test("a fight with props replays the same from its seed", function()
  local a = fight({ { "brute", 10, 8 } }, { { 6, 5 }, { 8, 7 } })
  local b = fight({ { "brute", 10, 8 } }, { { 6, 5 }, { 8, 7 } })
  for _ = 1, 4 do Turn.EndTurn(a); Turn.EndTurn(b) end
  for i, p in ipairs(a.props) do eq(p.x, b.props[i].x); eq(p.y, b.props[i].y) end
  eq(C.Hero(a).hp, C.Hero(b).hp)
end)
