-- Pathfinding (D49), sight (D77) and the exploring state (Game/State.lua).

local wow = require("wow_stub")
local ns = wow.loadFiles({}, "Core/RNG.lua", "Game/MapGen.lua", "Game/Pathfinding.lua", "Game/FOV.lua", "Game/State.lua")
local T, PF, FOV = ns.MapGen.T, ns.Pathfinding, ns.FOV

-- Builds a floor from rows of text: '#' wall, '.' floor, ' ' void, '+' door, '>' exit.
-- rooms: optional list of { x, y, w, h } interiors (their rings get roomAt too).
local CODES = { ["#"] = T.WALL, ["."] = T.FLOOR, [" "] = T.VOID, ["+"] = T.DOOR, [">"] = T.EXIT, [","] = T.CORRIDOR }
local function ascii(rows, rooms)
  local f = { w = #rows[1], h = #rows, tiles = {}, roomAt = {}, doors = {}, rooms = {} }
  f.index = function(x, y) return (y - 1) * f.w + x end
  for y, row in ipairs(rows) do
    for x = 1, #row do f.tiles[f.index(x, y)] = CODES[row:sub(x, x)] end
  end
  for id, r in ipairs(rooms or {}) do
    f.rooms[id] = { id = id, kind = "side", x = r[1], y = r[2], w = r[3], h = r[4] }
    for y = r[2] - 1, r[2] + r[4] do
      for x = r[1] - 1, r[1] + r[3] do f.roomAt[f.index(x, y)] = id end
    end
  end
  return f
end

local function passableOf(f)
  return function(x, y)
    if x < 1 or y < 1 or x > f.w or y > f.h then return false end
    return ns.MapGen.walkable(f.tiles[f.index(x, y)])
  end
end

-- Pathfinding --------------------------------------------------------------

test("an open-floor path is as long as the Chebyshev distance", function()
  local f = ascii({ "..........", "..........", "..........", ".........." })
  local path = PF.Find(passableOf(f), f.w, 1, 1, 8, 4)
  eq(#path, 7)
  eq(path[#path].x, 8); eq(path[#path].y, 4)
end)

test("no corner clipping: a diagonal needs both sides open (D109)", function()
  local f = ascii({ ".#", "#." })
  eq(PF.Find(passableOf(f), f.w, 1, 1, 2, 2), nil)
  local g = ascii({ "..", "#." }) -- one side blocked: walk around the corner
  eq(#PF.Find(passableOf(g), g.w, 1, 1, 2, 2), 2)
  ok(not PF.CanStep(passableOf(g), 1, 1, 1, 1))
  local h = ascii({ "..", ".." })
  eq(#PF.Find(passableOf(h), h.w, 1, 1, 2, 2), 1)
end)

test("blocked targets, unreachable targets and the start itself", function()
  local f = ascii({ "..#..", "..#..", "..#.." })
  eq(PF.Find(passableOf(f), f.w, 1, 1, 3, 1), nil, "target is a wall")
  eq(PF.Find(passableOf(f), f.w, 1, 1, 5, 1), nil, "other side of a wall")
  eq(#PF.Find(passableOf(f), f.w, 1, 1, 1, 1), 0, "already there")
end)

-- Breadth-first step count with the same rules, to check A* is optimal.
local function bfs(f, sx, sy, tx, ty)
  local pass = passableOf(f)
  local dist = { [f.index(sx, sy)] = 0 }
  local q, head = { { sx, sy } }, 1
  while q[head] do
    local x, y = q[head][1], q[head][2]; head = head + 1
    if x == tx and y == ty then return dist[f.index(x, y)] end
    for _, d in ipairs(PF.DIRS) do
      local nx, ny = x + d[1], y + d[2]
      if PF.CanStep(pass, x, y, d[1], d[2]) and not dist[f.index(nx, ny)] then
        dist[f.index(nx, ny)] = dist[f.index(x, y)] + 1
        q[#q + 1] = { nx, ny }
      end
    end
  end
end

test("A* finds a shortest entry-to-exit path on 50 generated floors", function()
  for seed = 1, 50 do
    local f = ns.MapGen.Generate(seed)
    local pass = passableOf(f)
    local path = PF.Find(pass, f.w, f.entry.x, f.entry.y, f.exit.x, f.exit.y)
    ok(path, "path exists, seed " .. seed)
    eq(#path, bfs(f, f.entry.x, f.entry.y, f.exit.x, f.exit.y), "optimal, seed " .. seed)
    local x, y = f.entry.x, f.entry.y
    for _, s in ipairs(path) do
      ok(PF.CanStep(pass, x, y, s.x - x, s.y - y), "each step legal, seed " .. seed)
      x, y = s.x, s.y
    end
  end
end)

-- Sight --------------------------------------------------------------------

test("line of sight: open floor is clear, a wall between blocks it", function()
  local f = ascii({ ".....", "..#..", "....." })
  ok(FOV.LineOfSight(f, 1, 1, 5, 1))
  ok(not FOV.LineOfSight(f, 1, 2, 5, 2))
  ok(FOV.LineOfSight(f, 1, 2, 3, 2), "the blocking tile itself is seen")
end)

test("corridors reveal within radius 4 only", function()
  local f = ascii({ "############", "#,,,,,,,,,,#", "############" })
  local v = FOV.Compute(f, 2, 2)
  ok(v[f.index(6, 2)], "4 tiles away is seen")
  ok(not v[f.index(7, 2)], "5 tiles away is not")
end)

-- A room (interior 5..9 x 2..4) beside a corridor on row 7; door at (7,5) opens downward.
local roomRows = {
  "              ",
  "   #######    ",
  "   #.....#    ",
  "   #.....#    ",
  "   #.....#    ",
  "   ###+###    ",
  "  ####,#####  ",
  "  #,,,,,,,,#  ",
  "  ##########  ",
}

test("from the corridor, only tiles in true line of sight through the door show", function()
  local f = ascii(roomRows, { { 5, 3, 5, 3 } })
  local v = FOV.Compute(f, 7, 8) -- in the corridor, below the door
  ok(v[f.index(7, 5)] and v[f.index(7, 4)], "straight through the door is seen")
  ok(not v[f.index(5, 3)], "the corner behind the wall is not")
  ok(not v[f.index(4, 2)], "nor the far wall ring")
end)

test("standing on a doorway reveals the whole room (D77, D52)", function()
  local f = ascii(roomRows, { { 5, 3, 5, 3 } })
  local v = FOV.Compute(f, 7, 6) -- on the door
  ok(v[f.index(5, 3)] and v[f.index(9, 5)], "far interior corners revealed")
  ok(v[f.index(4, 2)], "the wall ring too")
end)

test("glimpsing a doorway at an angle reveals nothing behind it (regression)", function()
  -- The corridor climbs diagonally to a door on the room's left wall (the in-client case).
  local rows = {
    "    ####### ",
    "    #.....# ",
    "  ###.....# ",
    "  #,+.....# ",
    "  #,#.....# ",
    "  #,#.....# ",
    " #,######## ",
    " ###        ",
  }
  local f = ascii(rows, { { 6, 2, 5, 5 } })
  local v = FOV.Compute(f, 3, 7)
  ok(v[f.index(5, 4)], "the doorway itself is in sight")
  ok(not v[f.index(10, 6)], "the room's far corner is not")
  ok(not v[f.index(6, 6)], "nor the tile behind the wall beside the door")
end)

test("walking past a room's outer wall doesn't reveal its inside", function()
  local rows = {
    "#########",
    "#.......#",
    "#.......#",
    "#########",
    "#,,,,,,,#",
    "#########",
  }
  local f = ascii(rows, { { 2, 2, 7, 2 } })
  local v = FOV.Compute(f, 5, 5)
  ok(v[f.index(5, 4)], "the shared wall is seen")
  ok(not v[f.index(5, 2)], "the room behind it is not")
end)

test("a corridor's side walls are seen with the floor beside them, out to the radius", function()
  local rows = {
    "#############",
    "#,,,,,,,,,,,#",
    "#############",
  }
  local f = ascii(rows, {})
  local v = FOV.Compute(f, 6, 2)
  for x = 3, 9 do
    ok(v[f.index(x, 2)], "corridor " .. x)
    ok(v[f.index(x, 1)] and v[f.index(x, 3)], "the walls beside corridor tile " .. x)
  end
  ok(v[f.index(10, 1)] and v[f.index(10, 3)], "4 away: still in reach")
  ok(not v[f.index(11, 1)], "5 away is past the radius")
end)

test("walls beside a corridor you can't see stay dark, even next to a seen doorway", function()
  local rows = {
    "           ",
    " ######### ",
    " #.......# ",
    " +.......# ",
    " #.......# ",
    " #####+### ",
    "     #,#   ",
    "     #,#   ",
  }
  local f = ascii(rows, { { 3, 3, 7, 3 } })
  local v = FOV.Compute(f, 4, 3)
  ok(FOV.LineOfSight(f, 4, 3, 7, 6), "the far doorway is in line of sight")
  ok(not v[f.index(7, 7)], "the corridor past it isn't")
  ok(not v[f.index(6, 7)], "nor is the wall beside that corridor")
end)

test("a corridor bend's corner wall is seen", function()
  local rows = {
    "#######",
    "#,,,,,#",
    "#####,#",
    "    #,#",
  }
  local f = ascii(rows, {})
  local v = FOV.Compute(f, 3, 2)
  ok(v[f.index(7, 1)], "the outer corner beyond the bend")
end)

test("Darkness: radius 3 and no whole-room reveal", function()
  local f = ascii(roomRows, { { 5, 3, 5, 3 } })
  -- On the doorway: (4,2) is 4 tiles away, so only the whole-room reveal shows it.
  local normal = FOV.Compute(f, 7, 6)
  local dark = FOV.Compute(f, 7, 6, { radius = 3, wholeRooms = false })
  ok(normal[f.index(4, 2)], "normally the whole room shows")
  ok(not dark[f.index(4, 2)], "in Darkness it stays dark")
  ok(dark[f.index(7, 3)], "tiles within 3 in line of sight are still seen")
  local corridor = FOV.Compute(f, 7, 8, { radius = 3, wholeRooms = false })
  ok(not corridor[f.index(7, 4)], "4 tiles away is past the Darkness radius")
end)

-- Exploring state ------------------------------------------------------------

-- Walks with full knowledge of the floor (tests only), collecting every event.
local function walkTo(game, x, y)
  local p = game.run.player
  local path = PF.Find(function(px, py) return game:IsWalkable(px, py) end, game.floor.w, p.x, p.y, x, y)
  assert(path, "no path")
  local all = {}
  for _, s in ipairs(path) do
    local okStep, events = game:StepTo(s.x, s.y)
    assert(okStep, "step refused")
    for _, e in ipairs(events) do all[#all + 1] = e end
    if events[1] and events[1].type == "floor" then break end
  end
  return all
end

test("a new run starts at the entry with the entry room explored", function()
  local game = ns.State.Load(ns.State.NewRun(77))
  eq(game.run.player.x, game.floor.entry.x)
  eq(game.run.floorIndex, 1)
  local r = game.floor.rooms[1]
  ok(game:IsExplored(r.x, r.y) and game:IsExplored(r.x + r.w - 1, r.y + r.h - 1))
  ok(game:IsVisible(r.x, r.y))
end)

test("steps into walls are refused", function()
  local game = ns.State.Load(ns.State.NewRun(77))
  local r = game.floor.rooms[1]
  game.run.player.x, game.run.player.y = r.x, r.y -- top-left interior corner
  local okStep = game:Step(-1, 0)
  eq(okStep, false)
  eq(game.run.player.x, r.x)
end)

test("click-to-move only paths over explored tiles", function()
  local game = ns.State.Load(ns.State.NewRun(77))
  eq(game:PathTo(game.floor.exit.x, game.floor.exit.y), nil)
end)

test("entering each path fight clears it once; then the exit leads to floor 2", function()
  local game = ns.State.Load(ns.State.NewRun(77))
  eq(#game:Enemies() > 0, true)
  local events = walkTo(game, game.floor.exit.x, game.floor.exit.y)
  local stubs, floors = 0, 0
  for _, e in ipairs(events) do
    if e.type == "fightStub" then stubs = stubs + 1 end
    if e.type == "floor" then floors = floors + 1 end
  end
  eq(stubs, 2, "two fight rooms cleared")
  eq(floors, 1, "took the exit")
  eq(game.run.floorIndex, 2)
  eq(game.run.player.x, game.floor.entry.x, "placed at the new entry")
  eq(next(game.run.cleared), nil, "cleared rooms reset")
  eq(#game:Enemies() > 0, true, "new enemies")
end)

test("the exit stays locked until both path fights are cleared", function()
  local game = ns.State.Load(ns.State.NewRun(77))
  local ex = game.floor.exit
  game.run.player.x, game.run.player.y = ex.x - 1, ex.y
  local _, events = game:Step(1, 0)
  eq(events[1].type, "exitLocked")
  eq(game.run.floorIndex, 1)
  game.run.cleared[2], game.run.cleared[3] = true, true
  game:Step(-1, 0)
  _, events = game:Step(1, 0)
  eq(events[1].type, "floor")
end)

test("any of the gate's four tiles takes you on", function()
  local game = ns.State.Load(ns.State.NewRun(77))
  local ex = game.floor.exit
  game.run.cleared[2], game.run.cleared[3] = true, true
  -- From below the gate's bottom-right tile, step up onto it.
  game.run.player.x, game.run.player.y = ex.x + 1, ex.y + 2
  local _, events = game:Step(0, -1)
  eq(events[1].type, "floor")
end)

-- Round-trips through a plain copy, like SavedVariables does.
local function copy(t)
  if type(t) ~= "table" then return t end
  local c = {}
  for k, v in pairs(t) do c[k] = copy(v) end
  return c
end

test("a saved run resumes on the same floor, tile and sight (D2)", function()
  local game = ns.State.Load(ns.State.NewRun("resume-me"))
  local r2 = game.floor.rooms[2]
  walkTo(game, r2.x, r2.y)
  local saved = copy(game.run)
  local again = ns.State.Load(saved)
  eq(again.run.player.x, game.run.player.x); eq(again.run.player.y, game.run.player.y)
  eq(again.floor.w, game.floor.w); eq(again.floor.h, game.floor.h)
  for i = 1, game.floor.w * game.floor.h do
    eq(again.floor.tiles[i], game.floor.tiles[i])
    eq(again.visible[i], game.visible[i])
    eq(again.run.explored[i], game.run.explored[i])
  end
  eq(again.run.cleared[2], true)
end)
