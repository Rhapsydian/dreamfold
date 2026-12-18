-- Arms' 10 items (D212, session 23 CP4): the weapons' Epic effects, Gorehowl, the Diamond Flask,
-- two boss relics and three Reveries, as the fight rules a hero carries (Economy.HeroMods).

local wow = require("wow_stub")
local ns = wow.loadFiles({}, "Core/RNG.lua", "Data/Balance.lua", "Data/Specs/FrostMage.lua", "Data/Specs/ArmsWarrior.lua",
  "Data/Items.lua", "Data/Monsters.lua", "Game/MapGen.lua", "Game/Pathfinding.lua", "Game/FOV.lua", "Game/Combat.lua",
  "Game/AI.lua", "Game/Turn.lua")
local C, Turn, B = ns.Combat, ns.Turn, ns.Balance
-- These tests check Arms' rules with its session-22 numbers, pinned here, so a tuning pass
-- (session 23's runsim, D223) changes Data/Balance.lua without rewriting every sum below.
local function pinArms(B)
  B.heroes.arms.hp, B.heroes.arms.killHeal = 70, 5
  B.abilities.strike.damage, B.abilities.mortalstrike.damage, B.abilities.overpower.damage = 8, 16, 8
  B.abilities.battleshout.damage = 2
end
pinArms(B)
local I = B.items

local function fight(enemies, mods, opts)
  opts = opts or {}
  local list = {}
  for _, e in ipairs(enemies or {}) do list[#list + 1] = { kind = e[1], x = e[2], y = e[3] } end
  return C.New({
    arena = { x = 2, y = 2, w = 10, h = 8 }, seed = 7,
    heroes = { { spec = "arms", x = 3, y = 5, rage = opts.rage, mods = mods } },
    enemies = list,
  })
end
local function has(events, typ)
  for _, e in ipairs(events) do if e.type == typ then return e end end
end
local function strike(f, tid)
  C.Hero(f).action = false
  local ok2, ev = C.Use(f, nil, "strike", tid)
  ok(ok2, "strike")
  return ev
end

test("the Axe: hits on an enemy below half HP deal +3", function()
  local f = fight({ { "brute", 4, 5 } }, { lowHit = I.axe })
  local b = f.units[2]
  b.hp = 20
  strike(f, 2); eq(b.hp, 12, "at 20 of 27: no bonus")
  strike(f, 2); eq(b.hp, 1, "at 12: 8 + 3")
end)

test("the Mace: your first hit on each enemy takes 2 Move on its next turn, once", function()
  local f = fight({ { "brute", 4, 5 } }, { firstSlow = I.mace })
  local b = f.units[2]
  local move = C.MoveOf(b)
  local ev = strike(f, 2)
  ok(has(ev, "slowed").mace); eq(C.MoveOf(b), math.max(0, move - 2))
  Turn.EndTurn(f)
  eq(b.slowed, nil)
  eq(has(strike(f, 2), "slowed"), nil, "only the first hit")
end)

test("the Sword: after you evade an attack, your next hit deals +4, once", function()
  local f = fight({ { "brute", 4, 5 } }, { missHit = I.sword })
  local h, b = C.Hero(f), f.units[2]
  b.hp = 100
  h.missed = true
  local ev = {}
  Turn.StartPlayerPhase(f, ev)
  ok(has(ev, "evadeHit")); eq(h.evadeHit, 4)
  strike(f, 2); eq(b.hp, 100 - 12)
  strike(f, 2); eq(b.hp, 100 - 20, "spent")
end)

test("Gorehowl: Mortal Strike hits every enemy beside you, 1 Rage back for each; it's an axe", function()
  local f = fight({ { "brute", 4, 5 }, { "brute", 4, 6 }, { "brute", 8, 5 } }, { cleave = I.gorehowl, weapon = "gorehowl" })
  local h = C.Hero(f)
  eq(C.WeaponKind(h), "axe")
  h.rage = 5
  local _, ev = C.Use(f, nil, "mortalstrike", 2)
  eq(f.units[2].hp, 27 - 16); eq(f.units[3].hp, 27 - 16); eq(f.units[4].hp, 27, "not beside you")
  ok(has(ev, "cleaved")); eq(h.rage, 2)
end)

test("the Diamond Flask: +4 Rage (6 for a +), cooldown 5, refused at full Rage", function()
  local f = fight({ { "brute", 9, 5 } }, { trinket = { id = "diamondflask", q = 1 } })
  local h = C.Hero(f)
  ok(table.concat(h.abilities, ","):find("diamondflask", 1, true))
  h.rage = 2
  ok(C.Use(f, nil, "diamondflask")); eq(h.rage, 6); eq(h.cd.diamondflask, 5)
  local g = fight({ { "brute", 9, 5 } }, { trinket = { id = "diamondflask", q = 2 } })
  local gh = C.Hero(g)
  ok(C.Use(g, nil, "diamondflask")); eq(gh.rage, 6)
  gh.rage, gh.instant, gh.cd.diamondflask = 10, false, nil
  local okFull, why = C.CanUse(g, nil, "diamondflask")
  ok(not okFull); eq(why, "fullRage")
end)

test("Boiling Blood: start with 5 Rage; an enemy hit costs 1 Rage instead of giving it", function()
  local f = fight({ { "brute", 4, 5 } }, { startRage = 5, hitRage = 1 })
  local h = C.Hero(f)
  eq(h.rage, 5)
  local ev = {}
  C.Damage(f, h, 6, ev, { source = 2 })
  eq(h.rage, 4); ok(has(ev, "rageLost"))
end)

test("Executioner's Creed: Mortal Strike deals +8 and costs 7", function()
  local f = fight({ { "brute", 4, 5 } }, { creed = B.relics.creed })
  local ms = C.Stat(C.Hero(f), "mortalstrike")
  eq(ms.damage, 24); eq(ms.cost, 7)
end)

test("Lingering Rage carries Rage in; Red Harvest: a kill gives 2 Rage", function()
  local f = fight({ { "swarmer", 4, 5 } }, { killRage = 2, startRage = 5 }, { rage = 3 })
  local h = C.Hero(f)
  eq(h.rage, 8, "Boiling Blood's 5 and 3 carried")
  h.rage = 0
  strike(f, 2)
  eq(f.units[2].dead, true); eq(h.rage, 3 + 2)
end)

test("Momentum: a kill that readies Overpower readies Charge too", function()
  local f = fight({ { "swarmer", 4, 5 } }, { killReady = "charge" })
  local h = C.Hero(f)
  h.cd.charge = 3
  local ev = strike(f, 2)
  eq(h.cd.charge, nil); eq(has(ev, "ready").from, "momentum")
end)
