-- Arms Warrior (D200-D202, D210, D220, D221): Rage, the kit, Overpower's light, Charge, Victory
-- Rush, Battle Shout and the Echo's melee copy. Real Balance numbers, so these read like the spec.

local wow = require("wow_stub")
local ns = wow.loadFiles({}, "Core/RNG.lua", "Data/Balance.lua", "Data/Specs/FrostMage.lua", "Data/Specs/ArmsWarrior.lua",
  "Data/Monsters.lua", "Game/MapGen.lua", "Game/Pathfinding.lua", "Game/FOV.lua", "Game/Combat.lua", "Game/AI.lua", "Game/Turn.lua")
local C, Turn, B = ns.Combat, ns.Turn, ns.Balance

-- A 10x8 arena at (2, 2); enemies as { kind, x, y }.
local function fight(enemies, opts)
  opts = opts or {}
  local list = {}
  for _, e in ipairs(enemies or {}) do list[#list + 1] = { kind = e[1], x = e[2], y = e[3] } end
  return C.New({
    arena = { x = 2, y = 2, w = 10, h = 8 }, blocked = opts.blocked, seed = 7,
    heroes = { { spec = "arms", x = opts.hx or 3, y = opts.hy or 5, hp = opts.hp, shout = opts.shout } },
    enemies = list,
  })
end
local function has(events, typ)
  for _, e in ipairs(events) do if e.type == typ then return e end end
end

test("an Arms hero: 70 HP, Rage 0 of 10, no Mana, the four-ability bar", function()
  local f = fight({ { "brute", 9, 5 } })
  local h = C.Hero(f)
  eq(h.maxHp, 70); eq(h.rage, 0); eq(h.maxRage, 10); eq(h.mana, nil)
  eq(table.concat(h.abilities, ","), "strike,mortalstrike,overpower,charge")
  eq(h.shoutReady, true)
end)

test("Strike: 8 to an adjacent enemy and +3 Rage; out of reach it's refused", function()
  local f = fight({ { "brute", 4, 5 }, { "swarmer", 6, 5 } })
  local h = C.Hero(f)
  local okFar, why = C.CanUse(f, nil, "strike", 3)
  ok(not okFar); eq(why, "range")
  local okUse, ev = C.Use(f, nil, "strike", 2)
  ok(okUse)
  eq(f.units[2].hp, 27 - 8); eq(h.rage, 3)
  ok(has(ev, "rage"))
end)

test("Strike reaches a diagonal neighbour, and Mortal Strike costs 5 Rage for 16", function()
  local f = fight({ { "brute", 4, 6 } })
  local h = C.Hero(f)
  local okMs, why = C.CanUse(f, nil, "mortalstrike", 2)
  ok(not okMs); eq(why, "rage")
  h.rage = 6
  ok(C.Use(f, nil, "mortalstrike", 2))
  eq(f.units[2].hp, 27 - 16); eq(h.rage, 1)
end)

test("Rage holds at most 10", function()
  local f = fight({ { "brute", 4, 5 } })
  local h = C.Hero(f)
  h.rage = 9
  ok(C.Use(f, nil, "strike", 2))
  eq(h.rage, 10)
end)

test("being hit gives 1 Rage, even when a shield takes it", function()
  local f = fight({ { "brute", 4, 5 } })
  local h = C.Hero(f)
  Turn.EndTurn(f)
  ok(h.hp < 70, "the Brute hit"); eq(h.rage, 1)
  C.AddShield(f, h, 50, "fight")
  Turn.EndTurn(f)
  eq(h.rage, 2, "a soaked hit still counts")
end)

test("D224: a kill readies Overpower, on any enemy beside you, as your Instant", function()
  local f = fight({ { "swarmer", 4, 5 }, { "brute", 4, 4 } })
  local h, s, b = C.Hero(f), f.units[2], f.units[3]
  local okEarly, whyEarly = C.Ready(f, nil, "overpower")
  ok(not okEarly); eq(whyEarly, "notLit")
  s.hp = 1
  local _, ev = C.Use(f, nil, "strike", 2)
  ok(s.dead); ok(has(ev, "lit"))
  ok(C.Ready(f, nil, "overpower"))
  local hp = b.hp
  ok(C.Use(f, nil, "overpower", 3))
  eq(b.hp, hp - 8); eq(h.instant, true)
  eq(h.litUntil, nil, "spent")
end)

test("D224: Overpower stays ready through your next turn, then goes; a miss readies nothing", function()
  local f = fight({ { "swarmer", 4, 5 }, { "brute", 9, 5 } }, { hx = 3 })
  local h = C.Hero(f)
  f.units[2].hp = 1
  ok(C.Use(f, nil, "strike", 2))
  h.instant = true -- no Instant left this turn
  Turn.EndTurn(f)
  ok(C.Ready(f, nil, "overpower"), "still ready next turn")
  Turn.EndTurn(f)
  local okLate, why = C.Ready(f, nil, "overpower")
  ok(not okLate); eq(why, "notLit")
  -- Walking out of a hit no longer lights it.
  local g = fight({ { "brute", 9, 5 } }, { hx = 6 })
  ok(C.MoveTo(g, nil, 2, 5))
  local _, ev = Turn.EndTurn(g)
  ok(has(ev, "missed")); ok(not has(ev, "lit"))
  ok(not C.Ready(g, nil, "overpower"))
end)

test("Charge: to the tile beside an enemy 2-5 away, +3 Rage, cooldown 3; no Move spent", function()
  local f = fight({ { "swarmer", 7, 5 }, { "brute", 4, 4 } })
  local h = C.Hero(f)
  local okNear, why = C.CanUse(f, nil, "charge", 3)
  ok(not okNear); eq(why, "range", "beside you already")
  local _, ev = C.Use(f, nil, "charge", 2)
  ok(has(ev, "heroCharge"))
  eq(C.UnitGap(h, f.units[2]), 1); eq(h.moveLeft, 4)
  eq(h.rage, 3); eq(h.cd.charge, 3)
  eq(h.instant, true)
end)

test("Charge needs a target within 5 and a clear path", function()
  local f = fight({ { "swarmer", 10, 5 } }, { hx = 3 })
  local okFar, why = C.CanUse(f, nil, "charge", 2)
  ok(not okFar); eq(why, "range")
  -- Walled in: props all around the hero.
  local walls = {}
  for _, d in ipairs({ { -1, -1 }, { 0, -1 }, { 1, -1 }, { -1, 0 }, { 1, 0 }, { -1, 1 }, { 0, 1 }, { 1, 1 } }) do
    walls[#walls + 1] = { 5 + d[1], 5 + d[2] }
  end
  local g = fight({ { "swarmer", 8, 5 } }, { hx = 5, blocked = walls })
  local okBlocked, whyB = C.CanUse(g, nil, "charge", 2)
  ok(not okBlocked); eq(whyB, "blocked")
end)

test("D222: walking up to Strike takes the fewest steps, then the tile straight toward it", function()
  local f = fight({ { "swarmer", 5, 5 } }, { hx = 5, hy = 8 })
  local cmd = C.WalkUseCommand(f, "strike", 2)
  eq(cmd.op, "walkUse"); eq(cmd.x, 5); eq(cmd.y, 6)
  local g = fight({ { "swarmer", 5, 5 } }, { hx = 8, hy = 7 }) -- a slant: up-right of it is no use
  local c2 = C.WalkUseCommand(g, "strike", 2)
  eq(c2.x, 6); eq(c2.y, 6)
end)

test("Charge lands on your side, on the straight line, and rushes straight there", function()
  -- Straight across: lands on the tile facing you, a plain row.
  local f = fight({ { "swarmer", 8, 5 } }, { hx = 3 })
  local tile, path = C.ChargeTile(f, C.Hero(f), f.units[2], 5)
  eq(tile.x, 7); eq(tile.y, 5)
  for _, st in ipairs(path) do eq(st.y, 5, "no wandering off the row") end
  -- A slant (4 across, 1 down): the tile nearest the line, not one off to the side.
  local g = fight({ { "swarmer", 7, 6 } }, { hx = 3, hy = 5 })
  local t2, p2 = C.ChargeTile(g, C.Hero(g), g.units[2], 5)
  eq(t2.x, 6); eq(t2.y, 6)
  eq(#p2, 3)
  -- The line blocked: still lands beside it, by a path round.
  local h = fight({ { "swarmer", 8, 5 } }, { hx = 3, blocked = { { 6, 5 } } })
  local t3 = C.ChargeTile(h, C.Hero(h), h.units[2], 5)
  ok(t3 and C.UnitGap({ x = t3.x, y = t3.y }, h.units[2]) == 1)
end)

test("D226: Victory Rush: a kill readies a heal of 5 on your next melee hit, only HP lost this fight (D54)", function()
  local f = fight({ { "swarmer", 4, 5 }, { "brute", 4, 4 } }, { hp = 60 })
  local h = C.Hero(f)
  h.hp = 50
  f.units[2].hp = 1
  local _, ev = C.Use(f, nil, "strike", 2)
  eq(h.hp, 50, "the kill itself heals nothing"); ok(not has(ev, "heal"))
  ok(h.rushUntil)
  local _, ev2 = C.Use(f, nil, "overpower", 3) -- the kill readied it too (D224)
  eq(h.hp, 55); ok(has(ev2, "heal").victoryRush)
  eq(h.rushUntil, nil, "spent")
  -- At the ceiling the hit still spends it, healing nothing.
  local g = fight({ { "swarmer", 4, 5 }, { "brute", 4, 4 } }, { hp = 60 })
  g.units[2].hp = 1
  C.Use(g, nil, "strike", 2)
  local _, ev3 = C.Use(g, nil, "overpower", 3)
  eq(C.Hero(g).hp, 60); ok(not has(ev3, "heal")); eq(C.Hero(g).rushUntil, nil)
end)

test("D226: the heal waits through your next turn, then goes; a hit that kills readies the next", function()
  local f = fight({ { "swarmer", 4, 5 }, { "brute", 9, 5 } }, { hp = 60 })
  local h = C.Hero(f)
  f.units[2].hp = 1
  C.Use(f, nil, "strike", 2)
  Turn.EndTurn(f)
  ok(h.rushUntil, "still waiting next turn")
  Turn.EndTurn(f)
  eq(h.rushUntil, nil, "gone after that")
  -- A rushing hit that kills: heals, and readies the next.
  local g = fight({ { "swarmer", 4, 5 }, { "swarmer", 4, 4 }, { "brute", 9, 5 } }, { hp = 60 })
  local gh = C.Hero(g)
  gh.hp = 40
  g.units[2].hp, g.units[3].hp = 1, 1
  C.Use(g, nil, "strike", 2)
  C.Use(g, nil, "overpower", 3)
  eq(gh.hp, 45); ok(gh.rushUntil, "the second kill readies another")
end)

test("Battle Shout: turn 1 before your Action, +2 on every hit this fight, free of the Instant", function()
  local f = fight({ { "brute", 4, 5 } })
  local h = C.Hero(f)
  ok(not h.abilities[5], "not on the bar")
  ok(C.Use(f, nil, "battleshout"))
  eq(h.shouted, true); eq(h.instant, false)
  ok(not C.CanUse(f, nil, "battleshout"), "once")
  ok(C.Use(f, nil, "strike", 2))
  eq(f.units[2].hp, 27 - 10)
end)

test("Battle Shout is refused after your first Action, on turn 2, and once the act's is spent", function()
  local f = fight({ { "brute", 4, 5 } })
  C.Use(f, nil, "strike", 2)
  local okLate, why = C.CanUse(f, nil, "battleshout")
  ok(not okLate); eq(why, "opening")
  local g = fight({ { "brute", 9, 5 } })
  Turn.EndTurn(g)
  ok(not C.CanUse(g, nil, "battleshout"), "turn 2")
  local s = fight({ { "brute", 9, 5 } }, { shout = false })
  ok(not C.CanUse(s, nil, "battleshout"), "spent this act")
end)

test("D220: an Echo opens by copying Strike as a walk-up melee hit at half", function()
  local f = fight({ { "echo", 7, 5 } })
  local e = f.units[2]
  eq(e.lock.delivery, "melee")
  eq(e.intent.kind, "attack"); eq(e.intent.damage, math.floor(B.abilities.strike.damage * 0.5 + 0.5))
  local _, ev = Turn.EndTurn(f)
  local a = has(ev, "attack")
  ok(a and a.ability == "strike")
  eq(C.Hero(f).hp, 70 - 4)
end)

test("D220: Charge and Overpower are never copied", function()
  eq(ns.AI.EchoDelivery("charge"), nil)
  eq(ns.AI.EchoDelivery("mortalstrike"), "melee")
end)
