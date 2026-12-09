-- Enemy intent and behavior (Game/AI.lua) and outcome previews: M3 CP2.

local wow = require("wow_stub")
local ns = wow.loadFiles({}, "Core/RNG.lua", "Data/Balance.lua", "Data/Specs/FrostMage.lua", "Data/Monsters.lua",
  "Game/MapGen.lua", "Game/Pathfinding.lua", "Game/FOV.lua", "Game/Combat.lua", "Game/AI.lua", "Game/Turn.lua")
local C, Turn = ns.Combat, ns.Turn

-- Rules tests use fixed numbers, so tuning Data/Balance.lua never breaks them.
ns.Balance.monsters = {
  brute   = { hp = 24, damage = 9, move = 3, reach = 1 },
  caster  = { hp = 16, damage = 7, move = 3, range = 6 },
  swarmer = { hp = 8,  damage = 3, move = 4, reach = 1 },
  skirmisher = { hp = 16, damage = 5, move = 4, reach = 1, retreat = 2 },
}

-- A 10x8 arena at (2, 2); the hero at (3, 5) unless opts say otherwise.
local function fight(enemies, opts)
  opts = opts or {}
  local list = {}
  for _, e in ipairs(enemies or {}) do list[#list + 1] = { kind = e[1], x = e[2], y = e[3], tier = e[4] } end
  return C.New({
    arena = { x = 2, y = 2, w = 10, h = 8 }, blocked = opts.blocked, seed = 7,
    heroes = { { spec = "frost", x = opts.hx or 3, y = opts.hy or 5 } },
    enemies = list,
  })
end
local function hero(f) return C.Hero(f) end
local function count(events, typ)
  local n = 0
  for _, e in ipairs(events) do if e.type == typ then n = n + 1 end end
  return n
end

-- Melee ---------------------------------------------------------------------

test("a Brute within Move plus reach intends to hit you; it does", function()
  local f = fight({ { "brute", 7, 5 } })
  local i = f.units[2].intent
  eq(i.kind, "attack"); eq(i.target, 1); eq(i.damage, 9); eq(i.order, 1)
  eq(C.Dist(i.dest.x, i.dest.y, 3, 5), 1)
  Turn.EndTurn(f)
  eq(hero(f).hp, 51)
end)

test("a Brute out of reach intends to move, and shows where it ends", function()
  local f = fight({ { "brute", 8, 5 } })
  local i = f.units[2].intent
  eq(i.kind, "move"); eq(i.dest.x, 5); eq(i.dest.y, 5)
  Turn.EndTurn(f)
  eq(hero(f).hp, 60); eq(f.units[2].x, 5)
end)

test("live intent: a Chilled Brute that can no longer reach you switches to a move", function()
  local f = fight({ { "brute", 7, 5 } })
  local _, ev = C.Use(f, nil, "frostbolt", 2)
  eq(f.units[2].intent.kind, "move")
  ok(count(ev, "intent") == 1, "an intent event")
  Turn.EndTurn(f)
  eq(hero(f).hp, 60)
end)

test("live intent: stepping away from a Brute changes its intent too", function()
  local f = fight({ { "brute", 7, 5 } })
  local _, ev = C.MoveTo(f, nil, 2, 2)
  eq(f.units[2].intent.kind, "move"); eq(count(ev, "intent"), 1)
  C.UndoMove(f)
  eq(f.units[2].intent.kind, "attack")
end)

test("a Frozen enemy is rooted but still hits within reach (D27)", function()
  local f = fight({ { "swarmer", 4, 5 }, { "swarmer", 6, 5 } })
  C.Use(f, nil, "frostnova") -- freezes only the adjacent one
  eq(f.units[2].intent.kind, "attack")
  C.Freeze(f, f.units[3], {}); ns.AI.Refresh(f, {})
  eq(f.units[3].intent.kind, "idle", "rooted and out of reach")
  Turn.EndTurn(f)
  eq(hero(f).hp, 57); eq(f.units[3].x, 6)
end)

test("melee enemies path around each other and around props", function()
  local f = fight({ { "swarmer", 6, 5 }, { "swarmer", 7, 5 } }, { blocked = { { 4, 4 }, { 4, 5 }, { 4, 6 } } })
  eq(f.units[2].intent.kind, "attack"); eq(f.units[3].intent.kind, "attack")
  Turn.EndTurn(f)
  eq(hero(f).hp, 54)
end)

-- Casters (D50) -----------------------------------------------------------------

test("a Caster locks you and your tile when it can see you; 2 tiles off dodges the bolt", function()
  local f = fight({ { "caster", 8, 5 } })
  local i = f.units[2].intent
  eq(i.kind, "bolt"); eq(i.tile.x, 3); eq(i.tile.y, 5); eq(i.damage, 7)
  eq(i.target, 1); eq(i.track, 1)
  C.MoveTo(f, nil, 3, 7)
  eq(f.units[2].intent.tile.y, 5, "the tile stays locked")
  local _, ev = Turn.EndTurn(f)
  eq(hero(f).hp, 60); eq(count(ev, "bolt"), 1)
  for _, e in ipairs(ev) do if e.type == "bolt" then eq(e.hit, false) end end
end)

test("bolt tracking (D85): one tile off the locked tile still takes the bolt", function()
  local f = fight({ { "caster", 8, 5 } })
  C.MoveTo(f, nil, 2, 6) -- diagonal: Chebyshev 1
  local _, ev = Turn.EndTurn(f)
  eq(hero(f).hp, 53)
  for _, e in ipairs(ev) do if e.type == "bolt" then eq(e.hit, true); eq(e.target, 1) end end
end)

test("Blink out of the zone dodges the bolt", function()
  local f = fight({ { "caster", 8, 5 } })
  ok(C.Use(f, nil, "blink", { x = 3, y = 8 }))
  Turn.EndTurn(f)
  eq(hero(f).hp, 60)
end)

test("standing on the marked tile takes the bolt", function()
  local f = fight({ { "caster", 8, 5 } })
  Turn.EndTurn(f)
  eq(hero(f).hp, 53)
end)

test("a bolt hits only its target, never another unit on the locked tile", function()
  local f = fight({ { "caster", 9, 8 }, { "brute", 9, 3 } })
  f.units[2].lock = { x = 9, y = 3, target = 1 } -- your old tile, now the Brute's
  ns.AI.Refresh(f, {})
  eq(f.units[2].intent.order, 1, "the caster fires before the Brute moves off")
  Turn.EndTurn(f)
  eq(f.units[3].hp, 24, "the Brute is untouched")
  eq(hero(f).hp, 60, "you're far from the tile")
end)

test("a monster's own track overrides the spell default", function()
  ns.Balance.monsters.caster.bolt = { track = 2 }
  local f = fight({ { "caster", 8, 5 } })
  eq(f.units[2].intent.track, 2)
  C.MoveTo(f, nil, 3, 7) -- 2 off: inside a track-2 zone
  Turn.EndTurn(f)
  ns.Balance.monsters.caster.bolt = nil
  eq(hero(f).hp, 53)
  eq(ns.AI.SpellStat({ kind = "caster" }, "bolt", "track"), 1, "back to the default")
end)

test("a Caster that can't see you moves to where it can, then locks next round", function()
  local f = fight({ { "caster", 9, 5 } }, { blocked = { { 5, 4 }, { 5, 5 }, { 5, 6 } } })
  local i = f.units[2].intent
  eq(i.kind, "move")
  Turn.EndTurn(f)
  local c = f.units[2]
  ok(C.LOS(f, c.x, c.y, 3, 5), "in sight now")
  eq(c.intent.kind, "bolt")
end)

-- Order, previews, the one judgement --------------------------------------------

test("intents are numbered in acting order, skipping the dead", function()
  local f = fight({ { "swarmer", 8, 5 }, { "brute", 9, 7 }, { "caster", 10, 3 } })
  eq(f.units[2].intent.order, 1); eq(f.units[3].intent.order, 2); eq(f.units[4].intent.order, 3)
  C.Use(f, nil, "frostbolt", 2)
  ok(f.units[2].dead)
  eq(f.units[3].intent.order, 1); eq(f.units[4].intent.order, 2)
end)

test("Preview shows hits, kills and intent changes without touching the fight", function()
  local f = fight({ { "swarmer", 8, 5 }, { "brute", 7, 5 } })
  local okP, p = C.Preview(f, { op = "use", ability = "frostbolt", target = 2 })
  ok(okP); ok(p.kills[2]); eq(p.damage[2], 8)
  ok(not f.units[2].dead); eq(hero(f).mana, 100)
  okP, p = C.Preview(f, { op = "use", ability = "frostbolt", target = 3 })
  ok(p.intents[3], "the Brute's intent changes"); eq(p.fight.units[3].intent.kind, "move")
  local okBad, why = C.Preview(f, { op = "use", ability = "icelance", target = 99 })
  ok(not okBad); eq(why, "target")
end)

test("Preview of End Turn shows the damage you'd take", function()
  local f = fight({ { "brute", 7, 5 }, { "caster", 9, 5 } })
  local _, p = C.Preview(f, { op = "end" })
  eq(p.damage[1], 16)
  eq(hero(f).hp, 60)
end)

test("one judgement: the intents always predict the enemy phase exactly", function()
  local rng = ns.RNG.new(99)
  local kinds = { "brute", "caster", "swarmer", "skirmisher" }
  for trial = 1, 40 do
    local enemies, used = {}, { [C.Key(3, 5)] = true }
    for _ = 1, rng:int(2, 3) do
      local x, y
      repeat x, y = rng:int(2, 11), rng:int(2, 9) until not used[C.Key(x, y)]
      used[C.Key(x, y)] = true
      enemies[#enemies + 1] = { rng:pick(kinds), x, y }
    end
    local f = fight(enemies)
    local expected = 0
    for _, e in ipairs(C.Living(f, "enemy")) do
      local i = e.intent
      if i.kind == "attack" then expected = expected + i.damage end
      if i.kind == "bolt" and i.target == 1 then expected = expected + i.damage end
    end
    local dests = {}
    for _, e in ipairs(C.Living(f, "enemy")) do dests[e.id] = e.intent.dest end
    Turn.EndTurn(f)
    eq(60 - hero(f).hp, expected, "trial " .. trial)
    for id, d in pairs(dests) do
      local e = f.units[id]
      if d and not e.dead then eq(e.x * 1000 + e.y, d.x * 1000 + d.y, "trial " .. trial .. " dest") end
    end
  end
end)

-- Skirmisher (session 09) ----------------------------------------------------

test("a Skirmisher closes, hits, then steps back 2 tiles away from you", function()
  local f = fight({ { "skirmisher", 7, 5 } })
  local i = f.units[2].intent
  eq(i.kind, "attack"); eq(i.damage, 5)
  eq(C.Dist(i.strike.x, i.strike.y, 3, 5), 1)
  eq(#i.retreat, 2)
  eq(C.Dist(i.dest.x, i.dest.y, 3, 5), 3, "ends 3 away")
  local events = Turn.EndTurn(f) or {}
  local e = f.units[2]
  eq(e.x, i.dest.x); eq(e.y, i.dest.y); eq(hero(f).hp, 55)
end)

test("a Skirmisher already next to you hits in place, then retreats", function()
  local f = fight({ { "skirmisher", 4, 5 } })
  local i = f.units[2].intent
  eq(i.kind, "attack"); eq(#i.path, 0); eq(i.strike.x, 4)
  ok(C.Dist(i.dest.x, i.dest.y, 3, 5) >= 2, "never ends adjacent")
end)

test("Chill shortens a Skirmisher's retreat; Frozen stops it", function()
  local f = fight({ { "skirmisher", 4, 5 } })
  local e = f.units[2]
  e.chill = 1; ns.AI.Refresh(f, {})
  eq(#e.intent.retreat, 1)
  e.chill, e.frozen = 0, true; ns.AI.Refresh(f, {})
  eq(e.intent.kind, "attack"); eq(e.intent.retreat, nil)
  eq(e.intent.dest.x, 4); eq(e.intent.dest.y, 5)
end)

test("a Skirmisher out of reach just advances: no hit, no retreat", function()
  local f = fight({ { "skirmisher", 11, 9 } })
  local i = f.units[2].intent
  eq(i.kind, "move"); eq(i.retreat, nil)
end)
