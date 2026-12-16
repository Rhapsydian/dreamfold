-- Enemy ranks and the rank II tricks (B1 CP2, D33, D158): Combat.Stats, the fight's rank, and
-- each trick's lock, intent and outcome.

local wow = require("wow_stub")
local ns = wow.loadFiles({}, "Core/RNG.lua", "Data/Balance.lua", "Data/Specs/FrostMage.lua", "Data/Monsters.lua",
  "Game/MapGen.lua", "Game/Pathfinding.lua", "Game/FOV.lua", "Game/Combat.lua", "Game/AI.lua", "Game/Turn.lua")
local C, Turn, AI = ns.Combat, ns.Turn, ns.AI

-- Fixed numbers, so tuning Data/Balance.lua never breaks these.
ns.Balance.monsters = {
  brute   = { hp = 24, damage = 9, move = 3, reach = 1 },
  caster  = { hp = 16, damage = 7, move = 3, range = 6 },
  swarmer = { hp = 8,  damage = 3, move = 4, reach = 1 },
  skirmisher = { hp = 16, damage = 5, move = 4, reach = 1, retreat = 2 },
  warden = { hp = 32, damage = 6, move = 2, reach = 1, shield = 6 },
  echo = { hp = 16, damage = 0, move = 3, range = 6, reach = 1, mimic = 0.5 },
  archer = { hp = 10, damage = 5, move = 3, reach = 0, shot = { range = 4, damage = 5 }, prefer = 3 },
  necromancer = { hp = 32, damage = 9, move = 3, range = 6, raiseCap = 2, corpses = 2, skeleton = "swarmer" },
}
ns.Balance.ranks = {
  brute      = { [2] = { hp = 30, damage = 11, charge = { length = 3, damage = 20, cooldown = 4 } },
                 [3] = { hp = 36, damage = 12, charge = { length = 3, damage = 22, cooldown = 4 }, sunder = 2 } },
  caster     = { [2] = { damage = 9, twin = { spread = 3, damage = 8 } },
                 [3] = { damage = 10, twin = { spread = 3, damage = 9 }, ward = { shield = 8 } } },
  swarmer    = { [2] = { damage = 5, hamstring = 1 }, [3] = { damage = 5, rally = 1 } },
  skirmisher = { [2] = { pounce = { range = 3, damage = 9 } }, [3] = { hobble = { cooldown = 3 } } },
  warden     = { [2] = { shot = { range = 3, damage = 6 } }, [3] = { roar = { range = 4, pull = 2, cooldown = 3 } } },
  echo       = { [2] = { copyMove = true }, [3] = { split = true } },
  archer     = { [2] = { disengage = 2 }, [3] = { aimed = { damage = 18, cooldown = 3 } } },
  necromancer = { [2] = { hp = 40, twin = { spread = 3, damage = 8 } }, [3] = { ward = { shield = 8 } } },
}

-- A 10x8 arena at (2, 2); the hero at (3, 5) unless opts say otherwise.
local function fight(enemies, opts)
  opts = opts or {}
  local list = {}
  for _, e in ipairs(enemies or {}) do list[#list + 1] = { kind = e[1], x = e[2], y = e[3] } end
  return C.New({
    arena = { x = 2, y = 2, w = 10, h = 8 }, blocked = opts.blocked, seed = 7, rank = opts.rank or 2,
    heroes = { { spec = "frost", x = opts.hx or 3, y = opts.hy or 5 } },
    enemies = list,
  })
end
local function hero(f) return C.Hero(f) end

-- The rank layer -------------------------------------------------------------

test("Combat.Stats: rank I is the monsters entry; rank II lays its overrides over it", function()
  eq(C.Stats({ kind = "brute" }), ns.Balance.monsters.brute)
  local s = C.Stats({ kind = "brute", rank = 2 })
  eq(s.hp, 30); eq(s.damage, 11); eq(s.move, 3); eq(s.charge.length, 3)
  local s3 = C.Stats({ kind = "brute", rank = 3 })
  eq(s3.damage, 12, "rank III laid over rank II"); eq(s3.sunder, 2); eq(s3.move, 3, "rank I's Move still under it")
  eq(C.Stats({ kind = "echo", rank = 3 }).copyMove, true, "rank II's tricks carry up")
  eq(C.Stats({ kind = "guest", rank = 2 }), ns.Balance.monsters.guest, "a type with no ranks")
  eq(AI.Stats, C.Stats)
end)

test("a fight's enemies join at its rank; elites one higher, capped at III; summons at the fight's", function()
  local f = fight({ { "brute", 8, 5 }, { "necromancer", 9, 7 } })
  eq(f.units[2].rank, 2); eq(f.units[2].maxHp, 30)
  eq(f.units[3].rank, 3); eq(f.units[3].maxHp, 40, "rank III falls back to rank II's table")
  local s = C.AddEnemy(f, { kind = "swarmer", x = 10, y = 3, summoned = true })
  eq(s.rank, 2)
  local f1 = fight({ { "brute", 8, 5 }, { "necromancer", 9, 7 } }, { rank = 1 })
  eq(f1.units[2].rank, nil, "act 1: rank I, stored as nil"); eq(f1.units[2].maxHp, 24)
  eq(f1.rank, nil)
  eq(f1.units[3].rank, nil, "act 1's elites stay rank I"); eq(f1.units[3].maxHp, 32)
  local f3 = fight({ { "necromancer", 9, 7 } }, { rank = 3 })
  eq(f3.units[2].rank, 3, "capped at III (D62)")
end)

test("rank I enemies don't use the tricks", function()
  local f = fight({ { "brute", 6, 5 } }, { rank = 1 })
  eq(f.units[2].intent.kind, "attack"); eq(f.units[2].intent.damage, 9)
end)

-- Brute: Charge --------------------------------------------------------------

test("a rank II Brute in line 2-3 tiles away locks a charge line and hits you down it", function()
  local f = fight({ { "brute", 6, 5 } })
  local i = f.units[2].intent
  eq(i.kind, "charge"); eq(#i.tiles, 3); eq(i.tiles[1].x, 5); eq(i.tiles[3].x, 3)
  ok(i.hit); eq(i.damage, 20); eq(i.dest.x, 4)
  Turn.EndTurn(f)
  eq(hero(f).hp, 40); eq(f.units[2].x, 4)
end)

test("the Charge follows you as you move: lined up again from wherever you go (D177)", function()
  for _, at in ipairs({ { 3, 6 }, { 4, 7 }, { 2, 4 } }) do
    local f = fight({ { "brute", 6, 5 } })
    ok(C.Do(f, { op = "move", x = at[1], y = at[2] }))
    local i = f.units[2].intent
    eq(i.kind, "charge"); eq(i.hit, true); eq(i.damage, 20)
    local last = i.tiles[#i.tiles]
    eq(last.x, at[1]); eq(last.y, at[2], "the line ends on you")
    eq(C.Dist(i.dest.x, i.dest.y, at[1], at[2]), 1)
    Turn.EndTurn(f)
    eq(hero(f).hp, 40); eq(f.units[2].x, i.dest.x); eq(f.units[2].y, i.dest.y)
  end
end)

test("out of its reach, or with something in the way, there's no Charge and it's kept (D177)", function()
  local f = fight({ { "brute", 8, 5 } }) -- 5 away: 3 to walk, 3 to rush
  eq(f.units[2].intent.kind, "charge")
  local far = fight({ { "brute", 11, 9 } }, { hx = 2, hy = 2 })
  ok(far.units[2].intent.kind ~= "charge")
  Turn.EndTurn(far)
  eq(far.units[2].chargeAt, nil, "not spent")
  -- A wall of pillars between you, wider than it can walk round to a clear line.
  local pillars = {}
  for y = 2, 9 do pillars[#pillars + 1] = { x = 5, y = y } end
  local walled = fight({ { "brute", 6, 5 } }, { blocked = pillars })
  ok(walled.units[2].intent.kind ~= "charge")
end)

test("out of line, it walks to line you up, then charges down the line (session 18)", function()
  local f = fight({ { "brute", 7, 6 } }) -- 4 away and off any line
  local i = f.units[2].intent
  eq(i.kind, "charge"); ok(i.hit); eq(i.damage, 20)
  eq(i.path[1].x, 6); eq(i.path[1].y, 5, "one step to line up")
  eq(i.tiles[1].x, 5); eq(i.tiles[1].y, 5)
  local _, ev = Turn.EndTurn(f)
  eq(hero(f).hp, 40); eq(f.units[2].x, 4); eq(f.units[2].y, 5)
  local moves = {}
  for _, e in ipairs(ev) do if e.type == "move" and e.unit == 2 then moves[#moves + 1] = e end end
  eq(#moves, 2, "the walk, then the rush"); eq(moves[1].charge, nil); eq(moves[2].charge, true)
end)

test("the Charge comes every 4 rounds; between, the Brute fights as at rank I", function()
  local f = fight({ { "brute", 6, 5 } })
  local b = f.units[2]
  eq(b.intent.kind, "charge")
  b.chargeAt = f.round
  AI.Announce(f, {})
  ok(b.intent.kind ~= "charge", "just used")
  b.chargeAt = f.round - 3
  AI.Announce(f, {})
  ok(b.intent.kind ~= "charge", "3 rounds on: not yet")
  b.chargeAt = f.round - 4
  AI.Announce(f, {})
  eq(b.intent.kind, "charge", "4 rounds on: ready")
  Turn.EndTurn(f)
  eq(b.chargeAt, f.round - 1, "the cooldown starts when it goes off")
end)

test("beside you, it just hits and keeps the Charge", function()
  local f = fight({ { "brute", 4, 5 } })
  eq(f.units[2].intent.kind, "attack")
  Turn.EndTurn(f)
  eq(f.units[2].chargeAt, nil)
end)

test("no charge when no line is within its Move; a unit in the way: it lines up a clear one", function()
  local f = fight({ { "brute", 11, 9 } })
  ok(f.units[2].intent.kind ~= "charge")
  local f2 = fight({ { "brute", 6, 5 }, { "swarmer", 5, 5 } })
  local i = f2.units[2].intent
  if i.kind == "charge" then
    for _, t in ipairs(i.tiles) do ok(not (t.x == 5 and t.y == 5), "never through the Swarmer") end
  end
end)

test("a unit stepping onto its line-up tile: it finds another line (D177)", function()
  local f = fight({ { "brute", 7, 6 } })
  local b = f.units[2]
  eq(b.intent.kind, "charge")
  C.AddEnemy(f, { kind = "swarmer", x = 6, y = 5 })
  AI.Refresh(f, {})
  eq(b.intent.kind, "charge")
  for _, t in ipairs(b.intent.path) do ok(not (t.x == 6 and t.y == 5), "not through it") end
end)

test("a Frozen Brute's charge is stopped", function()
  local f = fight({ { "brute", 6, 5 } })
  C.Freeze(f, f.units[2], {})
  AI.Refresh(f, {})
  eq(f.units[2].intent.kind, "idle")
  ok(C.Stopped(f.units[2], "charge"))
end)

-- Skirmisher: Pounce ---------------------------------------------------------

test("a rank II Skirmisher out of reach marks a pounce tile beside you, leaps there and hits", function()
  local f = fight({ { "skirmisher", 7, 5 } })
  local i = f.units[2].intent
  eq(i.kind, "pounce"); eq(i.tile.x, 4); eq(i.tile.y, 4); ok(i.hit); eq(i.damage, 9)
  ok(i.retreat ~= nil, "then steps back, as at rank I")
  Turn.EndTurn(f)
  eq(hero(f).hp, 51)
end)

test("the pounce follows you as you move, like a melee hit", function()
  local f = fight({ { "skirmisher", 7, 5 } })
  ok(C.Do(f, { op = "move", x = 3, y = 7 }))
  local i = f.units[2].intent
  eq(i.kind, "pounce"); ok(i.hit); eq(C.Dist(i.tile.x, i.tile.y, 3, 7), 1)
  Turn.EndTurn(f)
  eq(hero(f).hp, 51)
end)

test("beyond its leap it walks in as at rank I; a taken tile picks another", function()
  local f = fight({ { "skirmisher", 10, 5 } })
  ok(f.units[2].intent.kind ~= "pounce")
  local f2 = fight({ { "skirmisher", 7, 5 } })
  local tile = f2.units[2].intent.tile
  C.AddEnemy(f2, { kind = "swarmer", x = tile.x, y = tile.y })
  AI.Refresh(f2, {})
  local i = f2.units[2].intent
  eq(i.kind, "pounce"); ok(i.tile.x ~= tile.x or i.tile.y ~= tile.y)
end)

test("a Frozen Skirmisher can't pounce", function()
  local f = fight({ { "skirmisher", 7, 5 } })
  C.Freeze(f, f.units[2], {})
  AI.Refresh(f, {})
  ok(f.units[2].intent.kind ~= "pounce")
end)

-- Caster: two marked tiles ---------------------------------------------------

test("a rank II Caster marks a second tile 3 from yours; each bolt is tracked on its own", function()
  local f = fight({ { "caster", 9, 5 } })
  local i = f.units[2].intent
  eq(i.kind, "bolt"); eq(i.tile.x, 3); ok(i.tile2 ~= nil); eq(i.damage, 8)
  eq(C.Dist(i.tile2.x, i.tile2.y, 3, 5), 3)
  Turn.EndTurn(f)
  eq(hero(f).hp, 52, "one zone hits")
end)

test("fleeing into the second zone still gets you bolted", function()
  local f = fight({ { "caster", 9, 5 } })
  local t2 = f.units[2].intent.tile2
  ok(C.Do(f, { op = "move", x = t2.x, y = t2.y }))
  Turn.EndTurn(f)
  eq(hero(f).hp, 52)
end)

-- Swarmer: Hamstring------------------------------------------------------------

test("a rank II Swarmer's hit costs you 1 Move next turn; two Swarmers don't stack it", function()
  local f = fight({ { "swarmer", 4, 4 }, { "swarmer", 4, 6 } })
  eq(f.units[2].intent.hamstring, 1)
  local move = hero(f).moveLeft
  local _, ev = Turn.EndTurn(f)
  eq(hero(f).hp, 50, "both bites land"); eq(hero(f).moveLeft, move - 1, "but only 1 Move lost"); eq(hero(f).hamstrung, nil)
  local hams = 0
  for _, e in ipairs(ev) do if e.type == "hamstring" then hams = hams + 1 end end
  eq(hams, 1, "logged once")
  local f1 = fight({ { "swarmer", 4, 4 } }, { rank = 1 })
  eq(f1.units[2].intent.hamstring, nil)
  Turn.EndTurn(f1)
  eq(hero(f1).moveLeft, move)
end)

-- Necromancer: bolts like a Caster of its rank ---------------------------------

test("an act 2 Necromancer (rank III as an elite) marks two tiles on its bolt turns", function()
  local f = fight({ { "necromancer", 9, 5 } })
  eq(f.units[2].rank, 3)
  local i = f.units[2].intent
  eq(i.kind, "bolt"); ok(i.tile2 ~= nil); eq(i.damage, 8)
end)

-- Warden: a short ranged attack ----------------------------------------------

test("a rank II Warden out of melee shoots you within 3", function()
  local f = fight({ { "warden", 7, 5 } })
  local i = f.units[2].intent
  eq(i.kind, "attack"); ok(i.ranged); eq(i.damage, 6); eq(i.range, 3)
  Turn.EndTurn(f)
  eq(hero(f).hp, 54)
  local f1 = fight({ { "warden", 7, 5 } }, { rank = 1 })
  eq(f1.units[2].intent.kind, "move")
end)

test("a rank II Warden guarding a Caster shoots from beside its ward", function()
  local f = fight({ { "warden", 8, 5 }, { "caster", 7, 5 } })
  local i = f.units[2].intent
  eq(i.kind, "attack"); ok(i.ranged); eq(i.ward, 3)
end)

test("out of its shot's range a rank II Warden still shows the shot, and whiffs", function()
  local f = fight({ { "warden", 10, 5 } })
  local i = f.units[2].intent
  eq(i.kind, "attack"); ok(i.ranged); eq(i.damage, nil); eq(i.shot, 6); eq(i.hit, nil)
  local _, ev = Turn.EndTurn(f)
  eq(hero(f).hp, 60)
  local whiff = false
  for _, e in ipairs(ev) do if e.type == "shotMiss" then whiff = true end end
  ok(whiff)
end)

test("walking into its range turns the whiff into a hit, live", function()
  local f = fight({ { "warden", 10, 5 } })
  ok(C.Do(f, { op = "move", x = 6, y = 5 }))
  eq(f.units[2].intent.damage, 6)
end)

-- Echo: copies your movement ability ------------------------------------------

test("a rank II Echo copies your Blink: it may jump to a tile in sight within Blink's range", function()
  -- Chilled to a standstill (not rooted), so only a copied Blink gets it into position.
  local f = fight({ { "echo", 11, 5 } })
  f.units[2].chill = 3
  ok(C.Use(f, nil, "blink", { x = 2, y = 2 }))
  eq(f.lastInstant, "blink")
  eq(f.units[2].intent.blink, nil, "not this phase: it copies what you'd used when the phase began")
  Turn.EndTurn(f)
  f.units[2].chill = 3
  AI.Announce(f, {})
  local sx, sy = f.units[2].x, f.units[2].y
  local i = f.units[2].intent
  eq(i.blink, "blink"); ok(C.Dist(i.dest.x, i.dest.y, sx, sy) <= ns.Balance.abilities.blink.range)
  Turn.EndTurn(f)
  eq(f.units[2].x, i.dest.x); eq(f.units[2].y, i.dest.y)
  eq(f.units[2].blinkCd, nil, "no cooldown on its copies (D166)")
end)

test("a rank I Echo doesn't copy movement", function()
  local f = fight({ { "echo", 11, 5 } }, { rank = 1 })
  f.units[2].chill = 3
  ok(C.Use(f, nil, "blink", { x = 2, y = 2 }))
  eq(f.units[2].intent.blink, nil)
end)

test("the combo: a rank II Echo copies your Blink to get in range of your copied Frost Nova", function()
  -- 5 tiles away, Chilled to Move 1: walking it can't reach a spot whose ring covers you.
  local f = fight({ { "echo", 8, 5 } })
  local e = f.units[2]
  e.chill = 2
  f.lastAction = "frostnova"
  AI.Announce(f, {})
  eq(e.intent.kind, "area"); ok(e.intent.short, "without a copied Blink it falls short"); eq(e.intent.blink, nil)
  f.lastInstant = "blink"
  AI.Announce(f, {})
  local i = e.intent
  eq(i.kind, "area"); eq(i.blink, "blink"); eq(i.short, nil, "it jumps into range")
  local covered = false
  for _, t in ipairs(i.tiles) do if t.x == 3 and t.y == 5 then covered = true end end
  ok(covered, "its copied Nova covers you")
  Turn.EndTurn(f)
  ok(hero(f).hp < 60, "and lands")
end)

test("the real combo: you Nova it (it's Frozen), Blink and walk away; it thaws, Blinks, walks and copies the Nova", function()
  local f = fight({ { "echo", 4, 5 } })
  local e = f.units[2]
  ok(C.Use(f, nil, "frostnova")); ok(e.frozen, "the Nova froze it")
  ok(C.Use(f, nil, "blink", { x = 7, y = 8 }))
  ok(C.Do(f, { op = "move", x = 10, y = 8 }))
  Turn.EndTurn(f)
  ok(e.frozen, "still Frozen at the start of your phase; it thaws before it acts")
  local i = e.intent
  eq(i.kind, "area"); eq(i.blink, "blink"); eq(i.short, nil, "Blink plus Move gets it in range")
  ok(i.blinkAt ~= nil and (i.blinkAt.x ~= i.dest.x or i.blinkAt.y ~= i.dest.y), "it jumps, then walks on")
  Turn.EndTurn(f)
  ok(hero(f).hp < 60, "its copied Nova lands")
end)

test("an Instant you use this phase doesn't replace the one it copies until your next phase", function()
  local f = fight({ { "echo", 8, 5 } })
  local e = f.units[2]
  e.chill = 2
  f.lastAction, f.lastInstant = "frostnova", "blink"
  AI.Announce(f, {})
  eq(e.intent.blink, "blink")
  f.lastInstant = "icebarrier"; AI.Refresh(f, {}) -- as using it mid-phase does
  eq(e.intent.blink, "blink", "Ice Barrier waits for the next phase")
  AI.Announce(f, {})
  eq(e.intent.blink, nil, "next phase: Ice Barrier has nothing to copy")
end)

test("a copied Blink is only used when it helps, and never by a rooted Echo", function()
  local f = fight({ { "echo", 6, 5 } })
  f.lastAction, f.lastInstant = "frostnova", "blink"
  AI.Announce(f, {})
  eq(f.units[2].intent.blink, nil, "walking reaches its spot")
  local f2 = fight({ { "echo", 8, 5 } })
  f2.lastAction, f2.lastInstant = "frostnova", "blink"
  C.Freeze(f2, f2.units[2], {})
  AI.Announce(f2, {})
  eq(f2.units[2].intent.blink, nil)
end)

test("a rank II Echo copies a self Instant onto itself: Ice Barrier shields it at half (D167)", function()
  local f = fight({ { "echo", 8, 5 } })
  local e = f.units[2]
  f.lastAction, f.lastInstant = "frostnova", "icebarrier"
  AI.Announce(f, {})
  local shield = math.floor(ns.Balance.abilities.icebarrier.shield * 0.5 + 0.5)
  eq(e.intent.selfCopy, "icebarrier"); eq(e.intent.selfShield, shield)
  eq(e.intent.blink, nil, "no movement Instant to copy")
  local ev = Turn.EndTurn(f)
  eq(e.shield, shield, "it shields itself on its turn, through your next one")
  local f1 = fight({ { "echo", 8, 5 } }, { rank = 1 })
  f1.lastAction, f1.lastInstant = "frostnova", "icebarrier"
  AI.Announce(f1, {})
  eq(f1.units[2].intent.selfCopy, nil, "rank I copies only your Action")
end)

-- Rank III (CP3) ----------------------------------------------------------------

test("a rank III Brute's hit Sunders you: +2 on every enemy hit until your next turn ends", function()
  local f = fight({ { "brute", 4, 5 } }, { rank = 3 })
  local b = f.units[2]
  local i = b.intent
  eq(i.kind, "attack"); eq(i.sunder, 2); eq(i.damage, 12, "not Sundered yet")
  Turn.EndTurn(f)
  eq(hero(f).hp, 48); eq(C.SunderBonus(f, hero(f)), 2, "still on you through your turn")
  eq(b.intent.damage, 14, "its next hit shows the bonus")
  Turn.EndTurn(f)
  eq(hero(f).hp, 34)
  b.dead = true -- nothing renews it now
  Turn.EndTurn(f); Turn.EndTurn(f)
  eq(C.SunderBonus(f, hero(f)), 0, "worn off"); eq(hero(f).sundered, nil)
end)

test("a rank III Skirmisher's hit roots you for your next turn, every 3 rounds", function()
  local f = fight({ { "skirmisher", 4, 5 } }, { rank = 3 })
  local sk = f.units[2]
  eq(sk.intent.hobble, true)
  Turn.EndTurn(f)
  eq(C.WalkLeft(hero(f)), 0, "rooted this turn"); eq(hero(f).moveLeft, 4, "but it can still cast (D173)"); ok(hero(f).frozen); eq(hero(f).rootedBy, "hobble", "shown as Rooted, not Frozen")
  sk.x, sk.y = 4, 5; AI.Refresh(f, {})
  eq(sk.intent.hobble, nil, "on cooldown")
end)

test("a rank III Caster Wards a hurt ally instead of bolting, and the Ward is gone when it dies", function()
  local f = fight({ { "caster", 8, 5 }, { "swarmer", 11, 9 } }, { rank = 3 })
  local c, s = f.units[2], f.units[3]
  s.hp = 3
  AI.Announce(f, {})
  eq(c.intent.kind, "ward"); eq(c.intent.ward, s.id); eq(c.intent.shield, 8)
  Turn.EndTurn(f)
  eq(hero(f).hp, 60, "no bolt"); eq(s.shield, 8)
  C.Damage(f, c, 999, {})
  eq(s.shield, 0, "its Ward goes with it")
end)

test("a rank III Necromancer Wards too", function()
  local f = fight({ { "necromancer", 8, 5 }, { "swarmer", 11, 9 } }, { rank = 3 })
  f.units[3].hp = 3
  f.units[2].boltNext = true -- a bolt turn, not a raise
  AI.Announce(f, {})
  eq(f.units[2].intent.kind, "ward")
end)

test("rank III Swarmers Rally: each one that dies gives the rest +1 damage for the fight", function()
  local f = fight({ { "swarmer", 4, 5 }, { "swarmer", 11, 9 }, { "swarmer", 11, 8 } }, { rank = 3 })
  local a, b, c = f.units[2], f.units[3], f.units[4]
  local base = C.Stats(a).damage
  local ev = {}
  C.Damage(f, b, 999, ev)
  local rallied = false
  for _, e in ipairs(ev) do if e.type == "rally" then rallied = true end end
  ok(rallied); AI.Refresh(f, {})
  eq(a.intent.damage, base + 1)
  C.Damage(f, c, 999, {}); AI.Refresh(f, {})
  eq(a.intent.damage, base + 2, "it stacks")
  Turn.EndTurn(f); Turn.EndTurn(f)
  eq(a.intent.damage, base + 2, "and lasts the fight")
end)

test("a rank III Warden's Taunting Roar pulls you 2 tiles toward it, then waits 3 rounds", function()
  local f = fight({ { "warden", 7, 5 } }, { rank = 3 })
  local w = f.units[2]
  local i = w.intent
  eq(i.kind, "roar"); eq(i.pull, 2); eq(i.tiles[1].x, 4); eq(i.tiles[2].x, 5)
  ok(C.Do(f, { op = "move", x = 3, y = 6 }))
  eq(w.intent.kind, "roar", "it tracks you")
  eq(C.Dist(w.intent.tiles[1].x, w.intent.tiles[1].y, 3, 6), 1, "the pull starts from where you stand now")
  local land = w.intent.tiles[2]
  Turn.EndTurn(f)
  eq(hero(f).x, land.x); eq(hero(f).y, land.y)
  ok(w.intent.kind ~= "roar", "on cooldown")
end)

test("a rank III Echo Splits the first time a hit leaves it below half HP; a killing blow doesn't (CP3)", function()
  local f = fight({ { "echo", 8, 5 } }, { rank = 3 })
  local e = f.units[2]
  local ev = {}
  C.Damage(f, e, 5, ev)
  eq(#f.units, 2, "still above half")
  C.Damage(f, e, e.hp - 2, ev)
  eq(#f.units, 3); local s = f.units[3]
  eq(s.kind, "echo"); eq(s.rank, 2, "it copies Instants too (D180)"); eq(s.maxHp, math.floor(e.maxHp / 2)); ok(s.summoned)
  eq(C.Dist(s.x, s.y, e.x, e.y), 1, "beside it")
  local split = false
  for _, x in ipairs(ev) do if x.type == "summon" and x.split then split = true end end
  ok(split)
  C.Damage(f, e, 1, {})
  eq(#f.units, 3, "only once")
  C.Damage(f, s, s.maxHp - 1, {})
  eq(#f.units, 3, "a split never splits")
  local f2 = fight({ { "echo", 8, 5 } }, { rank = 3 })
  C.Damage(f2, f2.units[2], 999, {})
  eq(#f2.units, 2, "killed outright: no split")
end)

-- The Archer (CP3b) ---------------------------------------------------------------

test("a rank I Archer holds its tile when it can shoot you, even beside you", function()
  local f = fight({ { "archer", 4, 5 } }, { rank = 1 })
  local i = f.units[2].intent
  eq(i.kind, "attack"); ok(i.ranged); eq(i.damage, 5); eq(i.dest.x, 4); eq(i.dest.y, 5)
  Turn.EndTurn(f)
  eq(hero(f).hp, 55); eq(f.units[2].x, 4, "no fleeing at rank I")
end)

test("a rank I Archer out of range walks to a tile 3 from you and shoots", function()
  local f = fight({ { "archer", 9, 5 } }, { rank = 1 })
  local i = f.units[2].intent
  eq(C.Dist(i.dest.x, i.dest.y, 3, 5), 3); eq(i.damage, 5)
end)

test("a rank II Archer beside you Disengages to a marked tile, then shoots", function()
  local f = fight({ { "archer", 4, 5 } }, { rank = 2 })
  local a = f.units[2]
  local i = a.intent
  ok(i.disengage); ok(C.Dist(i.dest.x, i.dest.y, 3, 5) > 1); eq(i.damage, 5)
  Turn.EndTurn(f)
  eq(a.x, i.dest.x); eq(a.y, i.dest.y); eq(hero(f).hp, 55)
end)

test("a rank III Archer aims a turn, fires an Aimed Shot the next, then waits", function()
  local f = fight({ { "archer", 6, 5 } }, { rank = 3 })
  local a = f.units[2]
  eq(a.intent.kind, "aim"); eq(a.intent.damage, nil); eq(a.intent.shot, 18)
  Turn.EndTurn(f)
  eq(hero(f).hp, 60, "aiming hits no one"); ok(a.aiming)
  eq(a.intent.kind, "attack"); ok(a.intent.aimed); eq(a.intent.damage, 18)
  Turn.EndTurn(f)
  eq(hero(f).hp, 42); eq(a.aiming, nil)
  eq(a.intent.kind, "attack"); eq(a.intent.aimed, nil, "on cooldown"); eq(a.intent.damage, 5)
end)

test("a root doesn't stop an Archer aiming or firing its Aimed Shot (D178)", function()
  local f = fight({ { "archer", 6, 5 } }, { rank = 3 })
  local a = f.units[2]
  C.Freeze(f, a, {}); AI.Refresh(f, {})
  eq(a.intent.kind, "aim", "it starts aiming while Frozen")
  Turn.EndTurn(f)
  C.Freeze(f, a, {}); AI.Refresh(f, {})
  eq(a.intent.kind, "attack"); ok(a.intent.aimed)
  Turn.EndTurn(f)
  eq(hero(f).hp, 42)
end)

test("an interrupt, a stun or displacement spoils an Aimed Shot; a root doesn't (D178)", function()
  local stops = ns.EnemyAbilities.aim.stoppedBy
  ok(stops.interrupt and stops.stun and stops.displace); eq(stops.root, nil)
  local f = fight({ { "archer", 6, 5 } }, { rank = 3 })
  local a = f.units[2]
  Turn.EndTurn(f)
  local on = C.ControlOn
  C.ControlOn = function() return { stun = true } end -- no spec has one yet
  Turn.EndTurn(f)
  C.ControlOn = on
  eq(hero(f).hp, 60, "lost"); eq(a.aiming, nil)
end)

test("an extra bolt keeps its 3x3 on open floor when it can; one aimed at you doesn't care (D179)", function()
  for _, at in ipairs({ { 2, 2 }, { 2, 5 }, { 3, 9 }, { 6, 5 } }) do
    local f = fight({ { "caster", 8, 5 } }, { hx = at[1], hy = at[2] }) -- rank II: a twin bolt
    local i = f.units[2].intent
    eq(i.tile.x, at[1]); eq(i.tile.y, at[2], "the first is on you, wall or not")
    for y = i.tile2.y - 1, i.tile2.y + 1 do
      for x = i.tile2.x - 1, i.tile2.x + 1 do ok(C.Open(f, x, y), ("off the floor at %d,%d"):format(x, y)) end
    end
  end
  -- A room 2 tiles high: no 3x3 fits, and it still marks its second tile.
  local f = C.New({ arena = { x = 2, y = 2, w = 10, h = 2 }, seed = 7, rank = 2,
    heroes = { { spec = "frost", x = 3, y = 2 } }, enemies = { { kind = "caster", x = 8, y = 2 } } })
  ok(f.units[2].intent.tile2)
end)

test("a Shard copies your Instant as well as your Action, like its parent (D180)", function()
  local f = fight({ { "echo", 8, 5 } }, { rank = 3 })
  local e = f.units[2]
  C.Damage(f, e, e.maxHp - 2, {})
  local s = f.units[3]
  f.lastAction, f.lastInstant = "frostbolt", "icebarrier"
  AI.Announce(f, {})
  eq(e.intent.selfCopy, "icebarrier"); eq(s.intent.selfCopy, "icebarrier")
  eq(s.intent.mimic, e.intent.mimic)
end)

test("two Casters never mark the same place: the second bolt is offset 3 from you (session 18)", function()
  local f = fight({ { "caster", 8, 5 }, { "caster", 8, 7 } }, { rank = 1 })
  local a, b = f.units[2].intent, f.units[3].intent
  eq(a.tile.x, 3); eq(a.tile.y, 5, "the first marks you")
  eq(C.Dist(b.tile.x, b.tile.y, 3, 5), 3, "the second, 3 off")
  ok(C.Dist(a.tile.x, a.tile.y, b.tile.x, b.tile.y) > 2, "their areas don't overlap")
end)

test("with two twin Casters, every extra bolt lands 3 from you, none overlapping (D182)", function()
  for _, at in ipairs({ { 6, 5 }, { 5, 4 }, { 6, 8 }, { 10, 3 } }) do
    local f = fight({ { "caster", 9, 4 }, { "caster", 8, 7 } }, { hx = at[1], hy = at[2] })
    local marks = {}
    for id = 2, 3 do
      local i = f.units[id].intent
      marks[#marks + 1] = i.tile; marks[#marks + 1] = i.tile2
    end
    eq(#marks, 4)
    eq(C.Dist(marks[1].x, marks[1].y, at[1], at[2]), 0, "the first is on you")
    for n = 2, 4 do eq(C.Dist(marks[n].x, marks[n].y, at[1], at[2]), 3, ("mark %d at %d,%d"):format(n, at[1], at[2])) end
    for a = 1, 4 do for b = a + 1, 4 do ok(C.Dist(marks[a].x, marks[a].y, marks[b].x, marks[b].y) > 2, "overlap") end end
  end
end)

test("an extra bolt covers the most floor you can still walk to (D182)", function()
  -- Pillars wall you off from everything above: the floor below is where you could go.
  local blocked = {}
  for x = 2, 11 do blocked[#blocked + 1] = { x = x, y = 4 } end
  local f = fight({ { "caster", 9, 6 } }, { hx = 5, hy = 6, blocked = blocked })
  local t = f.units[2].intent.tile2
  ok(t.y >= 6, "not behind the wall")
  local walk, n = {}, 0
  for _, r in ipairs(AI.Reachable(f, hero(f), C.WalkLeft(hero(f)))) do walk[r.y * 100 + r.x] = true end
  for y = t.y - 1, t.y + 1 do for x = t.x - 1, t.x + 1 do if walk[y * 100 + x] then n = n + 1 end end end
  ok(n >= 6, n .. " tiles cut off")
end)

test("a Shard copies from the moment it tears off: its parent's Action and Instant (D180)", function()
  local f = fight({ { "echo", 8, 5 } }, { rank = 3 })
  local e = f.units[2]
  f.lastAction, f.lastInstant = "frostbolt", "icebarrier"
  AI.Announce(f, {})
  f.lastAction = "icelance" -- what you use this turn is for the next round, for both
  C.Damage(f, e, e.maxHp - 2, {})
  AI.Refresh(f, {})
  local s = f.units[3]
  eq(s.intent.kind, "bolt"); eq(s.intent.mimic, "frostbolt"); eq(s.intent.selfCopy, "icebarrier")
  ok(C.Dist(s.intent.tile.x, s.intent.tile.y, e.intent.tile.x, e.intent.tile.y) > 2, "its bolt doesn't overlap its parent's")
  local _, ev = Turn.EndTurn(f)
  local fired
  for _, x in ipairs(ev) do if x.type == "bolt" and x.unit == s.id then fired = true end end
  ok(fired, "it acts on the round it appears")
  eq(s.intent.mimic, "icelance")
end)
