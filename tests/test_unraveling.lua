-- The Unraveling (Game/Unraveling.lua, D47, D56, D81): M3 CP3.

local wow = require("wow_stub")
local ns = wow.loadFiles({}, "Core/RNG.lua", "Data/Balance.lua", "Data/Specs/FrostMage.lua", "Data/Monsters.lua",
  "Game/MapGen.lua", "Game/Pathfinding.lua", "Game/FOV.lua", "Game/Combat.lua", "Game/AI.lua", "Game/Turn.lua",
  "Game/Unraveling.lua")
local C, Turn, U = ns.Combat, ns.Turn, ns.Unraveling
ns.Balance.unraveling = true -- set aside in play (D156); these tests keep it working

-- A sturdy hero (so stalling is possible) and one far, boxed-in Swarmer that can't reach.
local function fight(kind, seed)
  return C.New({
    kind = kind or "normal", seed = seed or "unravel",
    arena = { x = 2, y = 2, w = 12, h = 9 },
    blocked = { { 12, 2 }, { 12, 3 }, { 13, 3 } },
    heroes = { { spec = "frost", x = 4, y = 6, hp = 1000, maxHp = 1000 } },
    enemies = { { kind = "swarmer", x = 13, y = 2 } },
  })
end
local function endTurns(f, n)
  local all = {}
  for _ = 1, n do
    local _, ev = Turn.EndTurn(f)
    for _, e in ipairs(ev) do all[#all + 1] = e end
  end
  return all
end
local function has(events, typ)
  for _, e in ipairs(events) do if e.type == typ then return e end end
end

test("calm rounds count down from 6; nothing is marked during the calm", function()
  local f = fight()
  eq(U.CalmLeft(f), 6)
  local ev = endTurns(f, 5)
  eq(f.round, 6); eq(U.CalmLeft(f), 1)
  ok(not has(ev, "unravelMark")); eq(f.unravel, nil)
end)

test("round 7 marks one tile near the hero; it collapses to void at the round's end", function()
  local f = fight()
  local ev = endTurns(f, 6)
  eq(f.round, 7); eq(U.CalmLeft(f), 0)
  ok(has(ev, "unravelMark"))
  local p = f.unravel.pending
  eq(p.kind, "collapse"); eq(#p.tiles, 1)
  local t = p.tiles[1]
  ok(C.Dist(t.x, t.y, 4, 6) <= 2, "near the hero")
  C.MoveTo(f, nil, 7, 8) -- step clear, wherever it is
  ev = endTurns(f, 1)
  ok(has(ev, "collapse")); ok(not C.Open(f, t.x, t.y), "void now")
end)

test("the effects alternate and grow: collapse 1, echo, collapse 2, echo, collapse 3", function()
  local f = fight()
  endTurns(f, 6)
  local seen = {}
  for _ = 1, 5 do
    local p = f.unravel.pending
    seen[#seen + 1] = p.kind == "collapse" and ("c" .. #p.tiles) or "echo"
    endTurns(f, 1)
  end
  eq(table.concat(seen, " "), "c1 echo c2 echo c3")
  eq(f.unravel.fired, 5)
end)

test("an echo is a Swarmer-strength enemy that appears on its marked tile", function()
  local f = fight()
  endTurns(f, 7)
  local p = f.unravel.pending
  eq(p.kind, "echo")
  ok(C.Dist(p.tile.x, p.tile.y, C.Hero(f).x, C.Hero(f).y) >= 3, "away from the hero")
  local before = #C.Living(f, "enemy")
  local ev = endTurns(f, 1)
  ok(has(ev, "summon"))
  local e = f.units[#f.units]
  eq(e.kind, "swarmer"); ok(e.summoned); eq(#C.Living(f, "enemy"), before + 1)
  ok(e.intent, "it gets an intent next round")
end)

test("a unit caught on a collapsing tile takes 25% of its max HP and is shunted", function()
  local f = fight()
  endTurns(f, 6)
  local h = C.Hero(f)
  f.unravel.pending.tiles = { { x = h.x, y = h.y } }
  local ev = endTurns(f, 1)
  eq(h.hp, 750)
  ok(has(ev, "shunt")); ok(C.Open(f, h.x, h.y), "moved to solid ground")
end)

test("void blocks walking but not sight", function()
  local f = fight()
  f.void[C.Key(5, 6)] = true
  ok(C.LOS(f, 4, 6, 6, 6), "sight passes over the void")
  local okMove, why = C.MoveTo(f, nil, 5, 6)
  ok(not okMove); eq(why, "blocked")
end)

test("elites get 8 calm rounds; bosses have no Unraveling at all", function()
  eq(U.CalmLeft(fight("elite")), 8)
  local b = fight("boss")
  eq(U.CalmLeft(b), nil)
  endTurns(b, 12)
  eq(b.unravel, nil)
end)

test("the marks come from the fight's seed: same seed, same tiles", function()
  local a, b = fight("normal", "s1"), fight("normal", "s1")
  endTurns(a, 6); endTurns(b, 6)
  deepEq(a.unravel, b.unravel)
  local differ = false
  for i = 2, 8 do
    local c = fight("normal", "s" .. i)
    endTurns(c, 6)
    local t1, t2 = a.unravel.pending.tiles[1], c.unravel.pending.tiles[1]
    if t1.x ~= t2.x or t1.y ~= t2.y then differ = true end
  end
  ok(differ, "other seeds mark other tiles")
end)

test("Preview of End Turn includes the collapse", function()
  local f = fight()
  endTurns(f, 6)
  local h = C.Hero(f)
  f.unravel.pending.tiles = { { x = h.x, y = h.y } }
  local _, p = C.Preview(f, { op = "end" })
  eq(p.damage[1], 250); eq(h.hp, 1000)
end)

test("set aside (D156): with the flag off a normal fight has no calm and marks nothing", function()
  ns.Balance.unraveling = false
  local f = fight()
  eq(U.Calm(f), nil); eq(U.CalmLeft(f), nil)
  local ev = endTurns(f, 12)
  ok(not has(ev, "unravelMark")); ok(not has(ev, "collapse")); eq(f.unravel, nil)
  ns.Balance.unraveling = true
end)
