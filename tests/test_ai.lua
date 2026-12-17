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
  warden = { hp = 32, damage = 6, move = 2, reach = 1, shield = 6 },
  echo = { hp = 16, damage = 0, move = 3, range = 6, reach = 1, mimic = 0.5 },
  necromancer = { hp = 32, damage = 9, move = 3, range = 6, raiseCap = 2, corpses = 2, skeleton = "swarmer" },
}

-- A 10x8 arena at (2, 2); the hero at (3, 5) unless opts say otherwise.
local function fight(enemies, opts)
  opts = opts or {}
  local list = {}
  for _, e in ipairs(enemies or {}) do list[#list + 1] = { kind = e[1], x = e[2], y = e[3], tier = e[4] } end
  return C.New({
    arena = { x = 2, y = 2, w = 10, h = 8 }, blocked = opts.blocked, seed = 7,
    kind = opts.kind, corpses = opts.corpses,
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
  local f = fight({ { "swarmer", 6, 5 }, { "swarmer", 7, 5 } }, { blocked = { { 4, 5 } } })
  eq(f.units[2].intent.kind, "attack"); eq(f.units[3].intent.kind, "attack")
  Turn.EndTurn(f)
  eq(hero(f).hp, 54)
  -- A wider wall holds them off this turn: they can't clip its corners (D109).
  local g = fight({ { "swarmer", 6, 5 }, { "swarmer", 7, 5 } }, { blocked = { { 4, 4 }, { 4, 5 }, { 4, 6 } } })
  eq(g.units[2].intent.kind, "move"); eq(g.units[3].intent.kind, "move")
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

test("a Caster that can't see you walks its Move less the cast's 2, then bolts the tile nearest you (D166)", function()
  local f = fight({ { "caster", 9, 5 } }, { blocked = { { 5, 4 }, { 5, 5 }, { 5, 6 } } })
  local c = f.units[2]
  local i = c.intent
  eq(i.kind, "bolt", "no dead turn")
  ok(#i.path >= 1 and #i.path <= ns.Balance.monsters.caster.move - 2, "walks at most Move - 2")
  ok(C.LOS(f, i.dest.x, i.dest.y, i.tile.x, i.tile.y, c), "the marked tile is in sight of where it stops")
  ok(not (i.tile.x == 3 and i.tile.y == 5), "your tile is hidden, so it marks the nearest it can")
  Turn.EndTurn(f)
  eq(c.x, i.dest.x); eq(c.y, i.dest.y)
end)

test("out of range, a Caster marks the straight tile toward you, not a diagonal corner (session 18)", function()
  local f = fight({ { "caster", 2, 5 } }, { hx = 11, hy = 5 })
  local i = f.units[2].intent
  eq(i.kind, "bolt")
  eq(i.tile.x, 9, "2 short of you, as far as it reaches"); eq(i.tile.y, 5, "in your row, not 2 above it")
end)

test("in range and in sight, a Caster stands and casts", function()
  local f = fight({ { "caster", 8, 5 } })
  eq(#f.units[2].intent.path, 0)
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
  ok(not f.units[2].dead); eq(hero(f).action, false)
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
  local kinds = { "brute", "caster", "swarmer", "skirmisher", "warden", "echo" }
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
      if i.kind == "bolt" and i.target == 1 then -- each marked tile you stand within `track` of (an offset bolt may not be yours)
        for _, t in ipairs({ i.tile, i.tile2 }) do
          if C.Dist(t.x, t.y, 3, 5) <= i.track then expected = expected + i.damage end
        end
      end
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
  e.chill = 0; C.Freeze(f, e, {}); ns.AI.Refresh(f, {})
  eq(e.intent.kind, "attack"); eq(e.intent.retreat, nil)
  eq(e.intent.dest.x, 4); eq(e.intent.dest.y, 5)
end)

test("a Skirmisher out of reach just advances: no hit, no retreat", function()
  local f = fight({ { "skirmisher", 11, 9 } })
  local i = f.units[2].intent
  eq(i.kind, "move"); eq(i.retreat, nil)
end)

test("a Frozen enemy is rooted on its next turn and thaws the round after (Shatter window)", function()
  local f = fight({ { "brute", 7, 5 } })
  local e = f.units[2]
  C.Freeze(f, e, {}); ns.AI.Refresh(f, {})
  eq(e.intent.kind, "idle", "rooted, you out of reach")
  Turn.EndTurn(f)
  eq(e.x, 7); ok(e.frozen, "still Frozen on your turn")
  ok(e.intent.kind == "attack", "its intent already counts the thaw")
  Turn.EndTurn(f)
  ok(not e.frozen); ok(e.x < 7)
end)

-- Warden (session 09) --------------------------------------------------------

test("a Warden guards a Caster before anyone nearer", function()
  local f = fight({ { "warden", 8, 5 }, { "brute", 9, 5 }, { "caster", 11, 8 } })
  local i = f.units[2].intent
  eq(i.ward, 4)
  ok(C.Dist(i.dest.x, i.dest.y, 11, 8) <= 1, "stays by its ward")
end)

test("a Warden without a Caster guards the nearest ally and stays within 1", function()
  local f = fight({ { "warden", 8, 5 }, { "swarmer", 11, 9 }, { "brute", 9, 6 } })
  local w = f.units[2]
  eq(w.intent.ward, 4)
  ok(C.Dist(w.intent.dest.x, w.intent.dest.y, 9, 6) <= 1)
end)

test("a Warden hits you only from beside its ward", function()
  -- Ward Caster at (5, 5); you at (3, 5): the Warden can stand at (4, 5) and hit.
  local f = fight({ { "warden", 6, 6 }, { "caster", 5, 5 } })
  local i = f.units[2].intent
  eq(i.kind, "attack"); eq(i.damage, 6)
  ok(C.Dist(i.dest.x, i.dest.y, 5, 5) <= 1)
  -- Far from the ward, it won't chase you.
  local g = fight({ { "warden", 10, 8 }, { "caster", 11, 9 } }, { hx = 3, hy = 3 })
  eq(g.units[2].intent.kind == "attack", false)
end)

test("a Warden keeps its ward until it dies, then re-picks", function()
  local f = fight({ { "warden", 8, 5 }, { "caster", 9, 5 }, { "caster", 6, 8 } })
  local w = f.units[2]
  local first = w.intent.ward
  f.units[first].hp, f.units[first].dead = 0, true
  ns.AI.Refresh(f, {})
  ok(w.intent.ward ~= nil and w.intent.ward ~= first)
end)

test("the last enemy standing, a Warden fights like a Brute", function()
  local f = fight({ { "warden", 6, 5 } })
  local i = f.units[2].intent
  eq(i.ward, nil); eq(i.kind, "attack")
end)

test("with an objective, a Warden never leaves 2 tiles of it", function()
  local f = C.New({ arena = { x = 2, y = 2, w = 10, h = 8 }, seed = 7, objective = { x = 10, y = 5 },
    heroes = { { spec = "frost", x = 3, y = 5 } },
    enemies = { { kind = "warden", x = 10, y = 6 }, { kind = "caster", x = 4, y = 8 } } })
  for _ = 1, 4 do
    local i = f.units[2].intent
    ok(i.guard); eq(i.ward, nil)
    ok(C.Dist(i.dest.x, i.dest.y, 10, 5) <= 2)
    Turn.EndTurn(f)
  end
end)

test("a Warden shields its ward from round 1, wherever it stands, topped up each of your turns", function()
  local f = fight({ { "warden", 3, 9 }, { "caster", 10, 6 } }, { hx = 3, hy = 3 })
  local w, c = f.units[2], f.units[3]
  eq(w.intent.shield, 6); eq(c.shield, 6, "shielded as the fight begins, far from its Warden")
  Turn.EndTurn(f)
  eq(c.shield, 6)
  C.Damage(f, c, 4, {})
  eq(c.shield, 2); eq(c.hp, 16)
  Turn.EndTurn(f)
  eq(c.shield, 6, "topped up, not stacked")
  Turn.EndTurn(f)
  eq(c.shield, 6)
  local ev = {}
  C.Damage(f, w, 99, ev)
  eq(c.shield, 0)
  local lost = false
  for _, e in ipairs(ev) do if e.type == "shieldLost" and e.unit == c.id then lost = true end end
  ok(lost, "shieldLost event")
end)

test("shield layers drain soonest-to-expire first and expire on their own rules", function()
  local f = fight({ { "brute", 10, 9 } })
  local h = hero(f)
  C.AddShield(f, h, 5, "fight")
  C.AddShield(f, h, 4, "source", 2)
  C.AddShield(f, h, 3, "round")
  eq(h.shield, 12)
  C.DrainShields(h, 4)
  eq(h.shield, 8)
  eq(h.shields[1].lifetime, "source"); eq(h.shields[1].amount, 3)
  eq(C.AddShield(f, h, 4, "source", 2), 1, "a giver tops its own layer up")
  C.AddShield(f, h, 2, "round")
  local ev = {}
  f.round = f.round + 1
  C.ExpireShields(f, "friend", ev)
  eq(h.shield, 9, "round layer gone, fight and source kept")
end)

-- Echo (session 09) -----------------------------------------------------------

test("an Echo opens with your basic attack, then copies your last Action a round ahead (D181)", function()
  local f = fight({ { "echo", 8, 5 }, { "brute", 10, 9 } })
  local e = f.units[2]
  eq(ns.AI.BasicAttack(hero(f)), "frostbolt")
  eq(e.lock.ability, "frostbolt"); eq(e.intent.kind, "bolt"); eq(e.intent.mimic, "frostbolt")
  eq(e.intent.damage, 4); eq(e.intent.tile.x, 3); eq(e.intent.tile.y, 5)
  ok(C.Use(f, nil, "icelance", 2)) -- this turn's Action: the Echo fires it next round
  eq(e.intent.mimic, "frostbolt", "not this round")
  Turn.EndTurn(f)
  eq(e.lock.ability, "icelance"); eq(e.intent.mimic, "icelance"); eq(e.intent.damage, 2)
end)

test("a copied Frostbolt hits for 4 and Chills you for one turn", function()
  local f = fight({ { "echo", 8, 5 }, { "brute", 11, 9 } })
  local h = hero(f)
  C.Use(f, nil, "frostbolt", 2)
  Turn.EndTurn(f)
  local hp = h.hp
  Turn.EndTurn(f) -- you stand still: it lands
  eq(hp - h.hp >= 4, true); eq(h.chill, 1)
  eq(h.moveLeft, ns.Balance.move - 1, "-1 Move this turn")
  local _, ev = Turn.EndTurn(f)
  eq(ev[2].type, "chillEnd", "cleared as the next enemy phase began (it may Chill you again)")
end)

test("stepping out of the tracked zone dodges a copied bolt", function()
  local f = fight({ { "echo", 8, 5 }, { "brute", 11, 9 } })
  local h = hero(f)
  C.Use(f, nil, "frostbolt", 2)
  Turn.EndTurn(f)
  h.chill, h.chillRound, h.moveLeft = 0, nil, ns.Balance.move -- its opener landed
  ok(C.Do(f, { op = "move", x = 3, y = 8 }))
  local _, p = C.Preview(f, { op = "end" })
  eq(h.chill or 0, 0)
  Turn.EndTurn(f)
  eq(h.chill or 0, 0, "missed: no Chill")
end)

test("a copied Ice Lance is plain damage: 2, no Shatter, no Chill", function()
  local f = fight({ { "echo", 8, 5 }, { "brute", 11, 9 } })
  local h = hero(f)
  C.Use(f, nil, "icelance", 2)
  Turn.EndTurn(f)
  eq(f.units[2].intent.damage, 2)
  C.Freeze(f, h, {})
  local hp = h.hp
  Turn.EndTurn(f)
  eq(h.chill or 0, 0)
end)

local function covers(tiles, x, y)
  for _, t in ipairs(tiles or {}) do if t.x == x and t.y == y then return true end end
  return false
end

test("a copied Frost Nova is telegraphed: its route, and the ring at its spot, which covers you", function()
  local f = fight({ { "echo", 6, 5 }, { "brute", 11, 9 } })
  local h, e = hero(f), f.units[2]
  ok(C.Use(f, nil, "frostnova"))
  Turn.EndTurn(f)
  e.x, e.y = 6, 5; ns.AI.Announce(f, {}) -- put it back within Move of you
  eq(e.lock.ability, "frostnova"); eq(e.lock.delivery, "area")
  eq(e.intent.kind, "area"); eq(e.intent.mimic, "frostnova"); eq(e.intent.damage, 2)
  eq(C.Dist(e.intent.dest.x, e.intent.dest.y, h.x, h.y), 1, "it ends beside you")
  ok(#e.intent.path > 0, "a route to draw"); eq(#e.intent.tiles <= 8, true)
  ok(covers(e.intent.tiles, h.x, h.y), "the ring covers you")
  ok(not covers(e.intent.tiles, e.intent.dest.x, e.intent.dest.y), "not its own tile")
end)

test("a copied Frost Nova hits for 2 and roots you for your next turn", function()
  local f = fight({ { "echo", 6, 5 }, { "brute", 11, 9 } })
  local h, e = hero(f), f.units[2]
  ok(C.Use(f, nil, "frostnova"))
  Turn.EndTurn(f)
  e.x, e.y = 6, 5; ns.AI.Announce(f, {})
  local hp = h.hp
  Turn.EndTurn(f)
  eq(hp - h.hp, 2)
  ok(h.frozen, "rooted"); eq(C.WalkLeft(h), 0); eq(h.moveLeft, 4, "Move kept for casting (D173)")
  local fx, fy = C.NearestFree(f, h.x, h.y)
  local no, why = C.Do(f, { op = "move", x = fx, y = fy }); eq(no, false); eq(why, "rooted")
  ok(C.Use(f, nil, "blink", { x = 3, y = 8 }) ~= nil, "Blink still works while rooted")
  local _, ev = Turn.EndTurn(f)
  local thawed = false
  for _, x in ipairs(ev) do if x.type == "thaw" and x.unit == h.id then thawed = true end end
  ok(thawed, "thawed as the next enemy phase began")
end)

test("a copied Nova follows you (D166): getting beyond its reach is what dodges it", function()
  local f = fight({ { "echo", 6, 5 }, { "brute", 11, 9 } })
  local h, e = hero(f), f.units[2]
  ok(C.Use(f, nil, "frostnova"))
  Turn.EndTurn(f)
  e.x, e.y = 6, 5; ns.AI.Announce(f, {})
  local ring, spot = e.intent.tiles, e.intent.dest
  local dest, far -- off the ring, as far from its spot as you can get
  for _, t in ipairs(ns.AI.Reachable(f, h, h.moveLeft)) do
    local d = C.Dist(t.x, t.y, spot.x, spot.y)
    if t.steps > 0 and not covers(ring, t.x, t.y) and (not far or d > far) then dest, far = t, d end
  end
  ok(far >= 3)
  ok(C.MoveTo(f, nil, dest.x, dest.y))
  local i = e.intent
  if i.short then
    local hp = h.hp
    Turn.EndTurn(f)
    eq(h.hp, hp, "beyond its reach: it falls short")
  else
    ok(covers(i.tiles, h.x, h.y), "its ring moved to cover you")
  end
end)

test("a rooted Echo can't walk to its spot but still casts the copy from where it stands", function()
  local f = fight({ { "echo", 6, 5 }, { "brute", 11, 9 } })
  local h, e = hero(f), f.units[2]
  ok(C.Use(f, nil, "frostnova"))
  Turn.EndTurn(f)
  e.x, e.y = 6, 5; ns.AI.Announce(f, {})
  C.Freeze(f, e, {}); e.frozenRound = f.round; ns.AI.Refresh(f, {})
  eq(e.intent.kind, "area", "it still casts"); eq(e.intent.dest.x, 6); eq(e.intent.dest.y, 5)
  eq(e.intent.short, true, "from here the ring misses you")
  ok(covers(e.intent.tiles, 5, 5), "a ring round where it stands")
  local hp = h.hp
  Turn.EndTurn(f)
  eq(h.hp, hp)
end)

-- Bone Choir Necromancer (session 10) ------------------------------------------

local function raisedCount(f)
  local n = 0
  for _, u in ipairs(f.units) do if not u.dead and u.raisedBy then n = n + 1 end end
  return n
end

test("the Necromancer is an elite: Resolve 3 to freeze, from its type", function()
  local f = fight({ { "necromancer", 10, 5 } }, { kind = "elite", corpses = {} })
  eq(f.units[2].tier, "elite")
  eq(C.FreezeAt(f.units[2]), 3)
end)

test("it marks the free corpse nearest you a round ahead; a skeleton rises there", function()
  local f = fight({ { "necromancer", 10, 5 } }, { kind = "elite", corpses = { { 9, 8 }, { 5, 5 } } })
  local i = f.units[2].intent
  eq(i.kind, "raise"); eq(i.tile.x, 5); eq(i.tile.y, 5)
  local _, ev = Turn.EndTurn(f)
  eq(count(ev, "summon"), 1)
  local s = C.UnitAt(f, 5, 5)
  ok(s and s.kind == "swarmer" and s.summoned and s.raisedBy == 2, "a raised Swarmer-stat skeleton")
  ok(not f.corpses[C.Key(5, 5)], "the corpse is used up")
end)

test("its turns alternate: after a raise it casts, then raises again", function()
  local f = fight({ { "necromancer", 10, 5 } }, { kind = "elite", corpses = { { 9, 8 }, { 6, 7 } } })
  eq(f.units[2].intent.kind, "raise")
  Turn.EndTurn(f)
  ok(f.units[2].intent.kind ~= "raise", "the turn after a raise is not a raise")
  Turn.EndTurn(f)
  eq(f.units[2].intent.kind, "raise")
end)

test("standing on the marked corpse blocks the raise; the corpse stays", function()
  local f = fight({ { "necromancer", 10, 5 } }, { kind = "elite", corpses = { { 4, 5 } } })
  eq(f.units[2].intent.kind, "raise")
  ok(C.Do(f, { op = "move", x = 4, y = 5 }))
  local _, ev = Turn.EndTurn(f)
  eq(count(ev, "raiseBlocked"), 1); eq(count(ev, "summon"), 0)
  ok(f.corpses[C.Key(4, 5)], "the corpse is still there")
  eq(raisedCount(f), 0)
end)

test("no free corpse, or its cap reached: it casts instead", function()
  local f = fight({ { "necromancer", 10, 5 } }, { kind = "elite", corpses = {} })
  ok(f.units[2].intent.kind ~= "raise", "nothing to raise")
  local g = fight({ { "necromancer", 10, 5 }, { "swarmer", 10, 3 }, { "swarmer", 10, 7 } },
    { kind = "elite", corpses = { { 6, 6 } } })
  g.units[3].raisedBy, g.units[4].raisedBy = 2, 2
  C.Do(g, { op = "move", x = 4, y = 5 }) -- any command refreshes intents
  ns.AI.Announce(g, {})
  ok(g.units[2].intent.kind ~= "raise", "two raised skeletons alive is the cap")
end)

test("a fallen enemy leaves a corpse where a Necromancer fights; a raised one doesn't", function()
  local f = fight({ { "necromancer", 10, 5 }, { "swarmer", 5, 5 } }, { kind = "elite", corpses = {} })
  local ev = {}
  C.Damage(f, f.units[3], 99, ev)
  ok(f.corpses[C.Key(5, 5)], "a corpse where it fell"); eq(count(ev, "corpse"), 1)
  local s = C.AddEnemy(f, { kind = "swarmer", x = 6, y = 6, summoned = true, raisedBy = 2 })
  C.Damage(f, s, 99, {})
  ok(not f.corpses[C.Key(6, 6)], "summoned dead leave nothing")
  local n = fight({ { "swarmer", 5, 5 } })
  C.Damage(n, n.units[2], 99, {})
  ok(n.corpses == nil, "normal fights keep no corpses")
end)

test("a Warden guards the Necromancer, a Caster", function()
  local f = fight({ { "warden", 8, 5 }, { "necromancer", 10, 5 } }, { kind = "elite", corpses = {} })
  eq(f.units[2].intent.ward, 3)
end)
