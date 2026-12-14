-- 2x2 units (D34, D49, D66; session 11): footprint, distance, sight, spells and walking.

local wow = require("wow_stub")
local ns = wow.loadFiles({}, "Core/RNG.lua", "Data/Balance.lua", "Data/Specs/FrostMage.lua", "Data/Monsters.lua",
  "Game/MapGen.lua", "Game/Pathfinding.lua", "Game/FOV.lua", "Game/Combat.lua", "Game/AI.lua", "Game/Turn.lua")
local C, AI = ns.Combat, ns.AI

-- Fixed numbers, so tuning Data/Balance.lua never breaks these.
ns.Balance.monsters = {
  brute   = { hp = 100, damage = 9, move = 3, reach = 1 },
  caster  = { hp = 16, damage = 7, move = 3, range = 6 },
  swarmer = { hp = 8,  damage = 3, move = 4, reach = 1 },
}

-- A 12x9 arena at (1, 1). Enemies: { kind, x, y, size }. A big Brute stands in for a boss.
local function fight(enemies, opts)
  opts = opts or {}
  local list = {}
  for _, e in ipairs(enemies) do list[#list + 1] = { kind = e[1], x = e[2], y = e[3], size = e[4] } end
  return C.New({ arena = { x = 1, y = 1, w = opts.w or 12, h = opts.h or 9 }, blocked = opts.blocked, seed = 7,
    heroes = { { spec = "frost", x = opts.hx or 2, y = opts.hy or 5 } }, enemies = list })
end

-- A wall down column x, open only on the rows in `gaps`.
local function wall(x, gaps)
  local list = {}
  for y = 1, 9 do if not gaps[y] then list[#list + 1] = { x, y } end end
  return list
end

test("a 2x2 unit stands on all 4 of its tiles, and none of them is free", function()
  local f = fight({ { "brute", 8, 4, 2 } })
  for _, t in ipairs({ { 8, 4 }, { 9, 4 }, { 8, 5 }, { 9, 5 } }) do
    eq(C.UnitAt(f, t[1], t[2]), f.units[2]); ok(not C.Free(f, t[1], t[2]))
  end
  for _, t in ipairs({ { 7, 4 }, { 10, 4 }, { 8, 3 }, { 9, 6 }, { 10, 6 } }) do
    eq(C.UnitAt(f, t[1], t[2]), nil); ok(C.Free(f, t[1], t[2]))
  end
end)

test("distance counts from its nearest tile, on every side", function()
  local u = { x = 8, y = 4, size = 2 }
  eq(C.DistTo(u, 8, 4), 0); eq(C.DistTo(u, 9, 5), 0)
  eq(C.DistTo(u, 7, 3), 1); eq(C.DistTo(u, 10, 6), 1); eq(C.DistTo(u, 10, 4), 1); eq(C.DistTo(u, 9, 6), 1)
  eq(C.DistTo(u, 12, 5), 3); eq(C.DistTo(u, 2, 5), 6)
end)

test("for a 1-tile unit, DistTo is plain distance", function()
  for x = 1, 9 do for y = 1, 9 do eq(C.DistTo({ x = 4, y = 6 }, x, y), C.Dist(4, 6, x, y)) end end
end)

test("the big unit's size comes from its monster type, and clones with the fight", function()
  ns.Monsters.brute.size = 2
  local f = fight({ { "brute", 8, 4 } })
  ns.Monsters.brute.size = nil
  eq(f.units[2].size, 2); eq(C.Clone(f).units[2].size, 2)
end)

test("Frostbolt's range counts to its nearest tile", function()
  local f = fight({ { "brute", 7, 4, 2 } }, { hx = 9, hy = 9 })
  ok(C.CanUse(f, nil, "frostbolt", 2))
  f = fight({ { "brute", 2, 1, 2 } }, { hx = 9, hy = 1 }) -- 6 from its right column, 7 from x
  ok(C.CanUse(f, nil, "frostbolt", 2))
  f = fight({ { "brute", 2, 1, 2 } }, { hx = 10, hy = 1 })
  local can, why = C.CanUse(f, nil, "frostbolt", 2)
  eq(can, false); eq(why, "range")
end)

test("you can target it when any of its tiles is in sight", function()
  -- A wall with its gap on row 5: only the lower half of the unit shows through.
  local f = fight({ { "brute", 6, 4, 2 } }, { hx = 2, hy = 5, blocked = wall(4, { [5] = true }) })
  ok(not C.LOS(f, 2, 5, 6, 4), "its top-left tile is hidden")
  ok(C.CanUse(f, nil, "frostbolt", 2))
  f = fight({ { "brute", 6, 4, 2 } }, { hx = 2, hy = 5, blocked = wall(4, {}) })
  local can, why = C.CanUse(f, nil, "frostbolt", 2)
  eq(can, false); eq(why, "los")
end)

test("a living 2x2 unit blocks sight to what's behind it; a 1-tile unit doesn't (D49)", function()
  local f = fight({ { "brute", 4, 5, 2 }, { "caster", 7, 5 } })
  local can, why = C.CanUse(f, nil, "frostbolt", 3)
  eq(can, false); eq(why, "los")
  ok(C.CanUse(f, nil, "frostbolt", 2), "it never hides itself")
  f.units[2].dead = true
  ok(C.CanUse(f, nil, "frostbolt", 3), "dead, it hides nothing")
  f = fight({ { "brute", 4, 5 }, { "caster", 7, 5 } })
  ok(C.CanUse(f, nil, "frostbolt", 3))
end)

test("it hides you from a Caster too, so the Caster has to walk before it can mark you", function()
  local f = fight({ { "brute", 4, 5, 2 }, { "caster", 7, 5 } })
  local i = f.units[3].intent
  eq(i.kind, "bolt"); ok(#i.path > 0, "it walks for a clear shot first (D166)")
  f = fight({ { "brute", 4, 5 }, { "caster", 7, 5 } })
  eq(f.units[3].intent.kind, "bolt")
end)

test("Frost Nova hits it from beside any of its tiles, once", function()
  local f = fight({ { "brute", 3, 3, 2 } }, { hx = 5, hy = 5 }) -- diagonal to its far corner
  ok(C.Do(f, { op = "use", ability = "frostnova" }))
  eq(f.units[2].hp, 100 - ns.Balance.abilities.frostnova.damage)
  f = fight({ { "brute", 2, 3, 2 } }, { hx = 5, hy = 5 })
  C.Do(f, { op = "use", ability = "frostnova" })
  eq(f.units[2].hp, 100, "2 tiles away")
end)

test("it hits you from beside any of its tiles without moving", function()
  local f = fight({ { "brute", 5, 5, 2 } }, { hx = 7, hy = 7 })
  local i = f.units[2].intent
  eq(i.kind, "attack"); eq(#i.path, 0)
  C.Do(f, { op = "end" })
  eq(C.Hero(f).hp, C.Hero(f).maxHp - 9); eq(f.units[2].x, 5)
end)

test("walking up to you, it stops beside you and never on you", function()
  for hx = 1, 12 do
    for hy = 1, 9 do
      local f = fight({ { "brute", 6, 4, 2 } }, { hx = hx == 6 and 1 or hx == 7 and 12 or hx, hy = hy })
      local h, e = C.Hero(f), f.units[2]
      local before = C.DistTo(e, h.x, h.y)
      C.Do(f, { op = "end" })
      local d = C.DistTo(e, h.x, h.y)
      ok(d >= 1, "not on the hero")
      eq(d, math.max(1, before - 3), ("hero at %d,%d"):format(h.x, h.y))
      ok(C.OpenFor(f, e, e.x, e.y), "inside the room")
    end
  end
end)

test("it can't use a 1-wide gap but fits a 2-wide one", function()
  local f = fight({ { "brute", 7, 4, 2 } }, { blocked = wall(5, { [5] = true }) })
  for _, t in ipairs(AI.Reachable(f, f.units[2], 20)) do ok(t.x > 5, "stays on its side") end
  f = fight({ { "brute", 7, 4, 2 } }, { blocked = wall(5, { [4] = true, [5] = true }) })
  local through = false
  for _, t in ipairs(AI.Reachable(f, f.units[2], 20)) do
    through = through or t.x < 4
    ok(C.OpenFor(f, f.units[2], t.x, t.y), "every tile it stands on is open")
  end
  ok(through)
end)

test("no part of it clips a corner on a diagonal (D109)", function()
  -- Moving down-right from (4, 4) sweeps past (6, 4) and (4, 6).
  for _, b in ipairs({ { 6, 4 }, { 4, 6 } }) do
    local f = fight({ { "brute", 4, 4, 2 } }, { hx = 12, hy = 9, blocked = { b } })
    for _, t in ipairs(AI.Reachable(f, f.units[2], 1)) do ok(not (t.x == 5 and t.y == 5), "clipped a corner") end
  end
  local f = fight({ { "brute", 4, 4, 2 } }, { hx = 12, hy = 9 })
  local found = false
  for _, t in ipairs(AI.Reachable(f, f.units[2], 1)) do found = found or (t.x == 5 and t.y == 5) end
  ok(found, "open ground: the diagonal is fine")
end)

test("other units block it, and it blocks them", function()
  local f = fight({ { "brute", 4, 4, 2 }, { "swarmer", 6, 5 } }, { hx = 12, hy = 9 })
  ok(not C.FreeFor(f, f.units[2], 5, 4), "the Swarmer is in the way")
  ok(C.FreeFor(f, f.units[2], 4, 3), "its own tiles don't block it")
  for _, t in ipairs(AI.Reachable(f, f.units[3], 4)) do
    ok(t.steps == 0 or not C.Covers(f.units[2], t.x, t.y), "walked through it")
  end
end)

test("a hero in a 1-wide nook: it comes as close as it fits", function()
  -- The hero at (1, 5), boxed into row 5 as far as column 3.
  local blocked = {}
  for x = 1, 3 do blocked[#blocked + 1] = { x, 4 }; blocked[#blocked + 1] = { x, 6 } end
  local f = fight({ { "brute", 8, 5, 2 } }, { hx = 1, hy = 5, blocked = blocked })
  for _ = 1, 4 do C.Do(f, { op = "end" }) end
  -- 2 away, on the far side of the nook's wall: nearer than its mouth, which is 3 away.
  eq(C.DistTo(f.units[2], 1, 5), 2); eq(C.Hero(f).hp, C.Hero(f).maxHp)
end)

test("its shown intent is what it does", function()
  for hy = 1, 9 do
    local f = fight({ { "brute", 8, 4, 2 }, { "swarmer", 11, 2 } }, { hy = hy, blocked = { { 5, 4 }, { 6, 7 } } })
    for _ = 1, 4 do
      local d = f.units[2].intent.dest
      local x, y = d.x, d.y
      C.Do(f, { op = "end" })
      eq(f.units[2].x, x); eq(f.units[2].y, y)
    end
  end
end)
