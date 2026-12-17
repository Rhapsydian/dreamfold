-- Boss relics, the Heart Ember and the Legendaries (session 22, D205, D207).

local wow = require("wow_stub")
wow.install()
local ns = wow.loadAddon()
local C, State, B, E = ns.Combat, ns.State, ns.Balance, ns.Economy
local RL = B.relics

local function has(events, typ, unit)
  for _, e in ipairs(events or {}) do if e.type == typ and (not unit or e.unit == unit) then return e end end
end
local function count(events, typ)
  local n = 0
  for _, e in ipairs(events) do if e.type == typ then n = n + 1 end end
  return n
end

local function newRun(o)
  local run = State.NewRun("relics")
  for k, v in pairs(o or {}) do run[k] = v end
  return run
end

-- A fight in a 12x9 arena, the hero at (4, 6) with this run's things. enemies: { kind, x, y, hp }.
local function fight(run, enemies, kind)
  local list = {}
  for _, e in ipairs(enemies) do list[#list + 1] = { kind = e[1], x = e[2], y = e[3] } end
  local f = C.New({ kind = kind, arena = { x = 2, y = 2, w = 12, h = 9 }, seed = 11, enemies = list,
    heroes = { { spec = "frost", x = 4, y = 6, maxHp = State.MaxHp(run), mods = E.HeroMods(run) } } })
  for i, e in ipairs(enemies) do if e[4] then f.units[i + 1].hp = e[4] end end
  return f, f.units[1], f.units[2], f.units[3]
end
local function use(f, id, target)
  local okU, ev = C.Do(f, { op = "use", ability = id, target = target })
  ok(okU, tostring(ev))
  return ev
end
local function endTurn(f)
  local okU, ev = C.Do(f, { op = "end" })
  ok(okU, tostring(ev))
  return ev
end

-- The pick -------------------------------------------------------------------------

test("every relic has a name, an icon, a gain and a drawback with its numbers; the Ember has no drawback", function()
  for _, id in ipairs({ "slippers", "signet", "watch", "urn", "vial", "crystal", "ember" }) do
    local gain, cost = ns.Gear.RelicText(id)
    ok(ns.L.relicNames[id] and ns.AssetData[ns.Relics[id].icon], id)
    ok(not gain:find("%%%a"), gain); eq(cost ~= nil, id ~= "ember", id)
    ok(not (cost and cost:find("%%%a")), tostring(cost))
  end
end)

test("a pick is 3 relics the run can use and doesn't hold; about 1 in 5 has an Ember, until you take one", function()
  local embers, held = 0, 0
  for i = 1, 400 do
    local run = newRun({ relics = { "watch" } })
    local ids, seen = E.RollRelics(run, ns.RNG.new("pick" .. i), 3), {}
    eq(#ids, 3)
    for _, id in ipairs(ids) do
      ok(not seen[id] and id ~= "watch", id); seen[id] = true
      if id == "ember" then embers = embers + 1 end
    end
    run.emberTaken = true
    for _, id in ipairs(E.RollRelics(run, ns.RNG.new("pick" .. i), 3)) do if id == "ember" then held = held + 1 end end
  end
  ok(embers > 50 and embers < 115, embers); eq(held, 0)
  local crystal = ns.Relics.crystal.spec
  ns.Relics.crystal.spec = "arms"
  for i = 1, 60 do
    for _, id in ipairs(E.RollRelics(newRun(), ns.RNG.new("who" .. i), 3)) do ok(id ~= "crystal") end
  end
  ns.Relics.crystal.spec = crystal
end)

-- A game whose Heart just fell, with these offered.
local function offered(...)
  local run = newRun()
  State.SkipTalents(run)
  run.stage, run.offer = "actDone", { ids = { ... }, source = "heart", relics = true }
  return State.Load(run)
end

test("the pick blocks the next act; a relic, the Ember or the gold settles it", function()
  local g = offered("slippers", "vial", "ember")
  eq(select(2, g:NextAct()), "pending")
  eq(select(2, g:PickReverie("slippers")), "noOffer"); eq(select(2, g:PickRelic("urn")), "option")
  local okP, ev = g:PickRelic("slippers")
  ok(okP); eq(has(ev, "relic").id, "slippers"); eq(g.run.relics[1], "slippers")
  eq(State.MaxHp(g.run), 60 + RL.slippers.hp); ok(g:NextAct()); eq(g.run.hp, State.MaxHp(g.run))
  eq(select(2, g:LeaveRelics()), "noOffer")
  g = offered("slippers", "vial", "ember")
  ok(g:PickRelic("ember")); eq(g.run.ember, true); eq(g.run.emberTaken, true); eq(#g.run.relics, 0)
  g = offered("slippers", "vial", "ember")
  ok(g:LeaveRelics()); eq(g.run.gold, B.economy.relicLeave); ok(g:NextAct())
end)

test("a save from before relics loads without any", function()
  local run = newRun(); run.relics = nil
  eq(#State.Load(run).run.relics, 0)
end)

-- What they do ----------------------------------------------------------------------

test("Ruby Slippers: more Move every turn", function()
  local f, h = fight(newRun({ relics = { "slippers" } }), { { "brute", 13, 2 } })
  eq(h.moveLeft, B.move + RL.slippers.move); eq(h.maxHp, 48)
  endTurn(f); eq(h.moveLeft, B.move + RL.slippers.move)
end)

test("The Violet Signet: your hits and theirs both do more, and the intent says so", function()
  local f, h, e = fight(newRun({ relics = { "signet" } }), { { "brute", 5, 6 } })
  eq(e.intent.damage, B.monsters.brute.damage + RL.signet.taken)
  eq(has(use(f, "frostbolt", 2), "damage", 2).amount, B.abilities.frostbolt.damage + RL.signet.damage)
  eq(has(endTurn(f), "damage", 1).amount, B.monsters.brute.damage + RL.signet.taken)
end)

test("The Pocket Watch: two Actions on turn 1, no Instants (or trinket) until turn 3", function()
  local run = newRun({ relics = { "watch" } })
  run.gear.trinket = E.NewItem("wardingcharm", 1)
  local f, h = fight(run, { { "brute", 13, 2, 500 } })
  eq(C.ActionsLeft(h), 2)
  for round = 1, 3 do
    eq(f.round, round)
    local okR, why = C.Ready(f, nil, "blink")
    eq(okR, round == 3); if round < 3 then eq(why, "noInstants"); ok(ns.L.fightRefused[why]) end
    eq((C.Ready(f, nil, "wardingcharm")), round == 3)
    if round > 1 then eq(C.ActionsLeft(h), 1) end
    endTurn(f)
  end
end)

test("Bottomless Vial: half Mana at the start, 2 more back each turn; with Clearwater, half of that pool", function()
  local f, h = fight(newRun({ relics = { "vial" } }), { { "brute", 13, 2 } })
  eq(h.mana, 5); eq(h.maxMana, 10)
  h.mana = 0; endTurn(f); eq(h.mana, B.heroes.frost.regen + RL.vial.regen)
  f, h = fight(newRun({ relics = { "vial" }, reveries = { "clearwater" } }), { { "brute", 13, 2 } })
  eq(h.mana, 6); eq(h.maxMana, 13)
end)

test("Unmelting Crystal: elites and bosses freeze a Chill sooner, a boss in every phase; Blink waits longer", function()
  local f, h, n, b = fight(newRun({ relics = { "crystal" } }), { { "necromancer", 10, 6 }, { "brute", 13, 2 } }, "elite")
  eq(C.FreezeAt(n), B.resolve.elite - RL.crystal.resolve); eq(C.FreezeAt(b), B.freezeAt, "normal enemies as ever")
  use(f, "blink", { x = 4, y = 4 })
  eq(h.cd.blink, B.abilities.blink.cooldown + RL.crystal.cooldown)
  n.chill = C.FreezeAt(n) - 1 -- each freeze still adds one, but it's always one less than without
  C.AddChill(f, n, 1, {})
  ok(n.frozen); eq(C.FreezeAt(n), B.resolve.elite + 1 - RL.crystal.resolve)
  local boss
  f, h, boss = fight(newRun({ relics = { "crystal" } }), { { "moroes", 9, 5 } }, "boss")
  eq(C.FreezeAt(boss), B.resolve.boss - 1)
  boss.hp = 1; endTurn(f)
  eq(C.FreezeAt(boss), B.resolve.boss - 1, "still, after the phase resets his resolve")
end)

test("The Blackened Urn: no Rest; Temper and Forage both, in either order, then the site closes", function()
  local function site(rations)
    local run = newRun({ relics = { "urn" }, stage = "rest" })
    State.SkipTalents(run)
    run.rations = rations
    return State.Load(run), run
  end
  local g, run = site({})
  eq(select(2, g:RestChoice("rest")), "noRest")
  local cards = ns.Act.RestCards(run)
  eq(cards[1].enabled, false); eq(cards[2].enabled, true); eq(cards[3].enabled, true)
  ok(cards[2].text:find(ns.L.restUrnBoth, 1, true))
  ok(g:RestChoice("forage")); eq(#run.rations, 1); eq(run.stage, "rest", "Temper is still to come")
  eq(select(2, g:RestChoice("forage")), "urnDone"); eq(#run.rations, 1)
  cards = ns.Act.RestCards(run)
  eq(cards[2].enabled, false); eq(cards[2].text, ns.L.restUrnDone); eq(cards[3].enabled, true)
  ok(g:RestChoice("temper", "weapon")); eq(run.gear.weapon.q, 2); eq(run.stage, "bossDoor"); eq(run.urnDone, nil)
  g, run = site({})
  ok(g:RestChoice("temper", "armor")); eq(run.stage, "rest")
  eq(select(2, g:RestChoice("temper", "weapon")), "urnDone"); eq(run.gear.weapon.q, 1)
  eq(ns.Act.RestCards(run)[3].enabled, false)
  ok(g:RestChoice("forage")); eq(#run.rations, 1); eq(run.stage, "bossDoor")
end)

test("The Blackened Urn never leaves you stuck: full rations, nothing to temper, or an upgrade in between", function()
  local full = { "normal", "normal", "normal" }
  local run = newRun({ relics = { "urn" }, stage = "rest", rations = C.Clone(full) })
  State.SkipTalents(run)
  local g = State.Load(run)
  eq(ns.Act.RestCards(run)[2].enabled, false, "full")
  ok(g:RestChoice("temper", "weapon")); eq(run.stage, "bossDoor", "no room to forage, so that's all")
  run.stage = "rest"
  run.gear.weapon.q, run.gear.armor.q = 4, 4
  eq(ns.Act.RestCards(run)[2].text, ns.L.restUrnMoveOn)
  ok(g:RestChoice("forage")); eq(run.stage, "bossDoor"); eq(#run.rations, 3)
  run.stage, run.rations, run.gear.weapon.q = "rest", {}, 3
  ok(g:RestChoice("forage")); eq(run.stage, "rest")
  run.gear.weapon.q = 4 -- merged meanwhile
  eq(ns.Act.RestCards(run)[2].enabled, true)
  ok(g:RestChoice("forage")); eq(#run.rations, 1, "no second ration"); eq(run.stage, "bossDoor")
end)

-- The Ember and the Legendaries -------------------------------------------------------

test("the Heart Ember: a Temper makes a worn Epic the slot's Legendary, and is spent", function()
  local run = newRun({ ember = true, stage = "rest" })
  State.SkipTalents(run)
  run.gear.weapon, run.gear.armor = E.NewItem("wand", 4), E.NewItem("garb", 3)
  local g = State.Load(run)
  eq(E.Kindles(run, "armor"), nil, "not an Epic yet")
  local card = ns.Act.RestCards(run)[3]
  eq(card.enabled, true); ok(card.name:find("Atiesh", 1, true)); ok(not card.text:find("%%%a"))
  local okT, ev = g:RestChoice("temper", "weapon")
  ok(okT); eq(has(ev, "kindled").item.base, "atiesh"); eq(run.ember, nil)
  eq(run.gear.weapon.base, "atiesh"); eq(run.gear.weapon.q, 5)
  eq(E.GearDamage(run), B.economy.quality[4].damage)
  local mods = E.HeroMods(run)
  ok(mods.empower and mods.longReach); eq(mods.killMana, nil, "the Wand's effect is gone")
  eq(E.CanTemper(run, "weapon"), false); eq(E.Match(run, E.NewLegendary("atiesh")), nil)
  run.ember = true
  eq(E.CanTemper(run, "weapon"), false, "a Legendary goes no further")
end)

test("no Legendary is ever found", function()
  for _, slot in ipairs(ns.Items.slots) do
    for _, base in ipairs(E.Bases({ spec = "frost" }, slot)) do ok(not ns.Items.bases[base].legendary) end
  end
end)

local function atiesh(enemies, o)
  local run = newRun(o)
  run.gear.weapon = E.NewLegendary("atiesh")
  return fight(run, enemies)
end

test("Atiesh: after Blink the next spell costs nothing and is cast twice; the one after is normal", function()
  local f, h, e = atiesh({ { "brute", 9, 6, 500 } }, { reveries = { "quickened" } })
  eq(C.Stat(h, "frostbolt").cost, 4)
  ok(has(use(f, "blink", { x = 4, y = 4 }), "empowered"))
  h.mana, h.moveLeft = 0, 0
  local ev = use(f, "frostbolt", 2)
  eq(count(ev, "damage"), 2); eq(count(ev, "use"), 2); eq(h.mana, 0); eq(h.moveLeft, 0)
  eq(h.freeCastUsed, nil, "Quickened Dream waits for a spell that needs it")
  eq(h.empowered, nil); eq(C.Stat(h, "frostbolt").cost, 4)
  f, h = atiesh({ { "brute", 13, 2, 500 } })
  use(f, "blink", { x = 4, y = 4 }); endTurn(f)
  eq(h.empowered, nil, "that turn only")
end)

test("Atiesh: if the first bolt kills, the second finds the nearest in reach, or is lost", function()
  local f, h, a, b = atiesh({ { "brute", 9, 6, 1 }, { "brute", 10, 6, 500 }, { "brute", 13, 10, 500 } })
  use(f, "blink", { x = 5, y = 6 })
  local ev = use(f, "frostbolt", 2)
  ok(a.dead); ok(b.hp < 500); eq(has(ev, "damage", 4), nil)
  f = atiesh({ { "brute", 9, 6, 1 }, { "brute", 13, 2, 500 } })
  use(f, "blink", { x = 4, y = 7 })
  eq(count(use(f, "icelance", 2), "use"), 1)
  f = atiesh({ { "brute", 9, 6, 1 } })
  use(f, "blink", { x = 5, y = 6 })
  ev = use(f, "frostbolt", 2)
  eq(f.phase, "won"); eq(count(ev, "won"), 1); eq(count(ev, "use"), 1)
end)

local function shroud(enemies, hp, o)
  local run = newRun(o)
  run.gear.armor = E.NewLegendary("shroud")
  local f, h, a, b = fight(run, enemies)
  h.hp = hp
  return f, h, a, b, run
end

test("the Shroud: a killing blow leaves 1 HP, the rest of the enemies lose their turn, and it's yours", function()
  local f, h = shroud({ { "brute", 5, 6 }, { "brute", 3, 6 } }, 5)
  h.action = true
  local ev = endTurn(f)
  ok(has(ev, "lastStand")); eq(count(ev, "attack"), 1); eq(count(ev, "missed"), 0)
  eq(h.hp, 1); eq(f.phase, "player"); eq(f.round, 2); eq(h.action, false); eq(f.graced, nil)
  endTurn(f)
  eq(f.phase, "lost", "once")
end)

test("the Shroud: nothing else that phase hurts you, and a hit you'd survive doesn't use it", function()
  local f, h = shroud({ { "brute", 5, 6 } }, 30)
  endTurn(f)
  eq(h.lastStandUsed, nil)
  f, h = shroud({ { "moroes", 9, 5 }, { "brute", 5, 6 } }, 5)
  f.chimes = { { axis = "row", at = 6, half = 1 } }
  f.units[2].x, f.units[2].y = 12, 2
  local ev = endTurn(f)
  ok(has(ev, "chime")); eq(h.hp, 1); eq(f.phase, "player")
end)

test("the Shroud: once an act, over its fights", function()
  local run = newRun()
  State.SkipTalents(run)
  run.gear.armor = E.NewLegendary("shroud")
  local g = State.Load(run)
  g.realFights = true
  local r = g.floor.rooms[2]
  run.player = { x = r.x, y = r.y }
  local f = g:StartFight(2)
  local h = C.Hero(f)
  ok(h.mods.lastStand)
  C.Damage(f, h, 999, {})
  eq(h.hp, 1)
  for _, u in ipairs(C.Living(f, "enemy")) do C.Damage(f, u, 999, {}) end
  eq(f.phase, "won"); g:EndFight({})
  eq(run.graceUsed, true); eq(E.HeroMods(run).lastStand, nil)
  run.stage = "actDone"; ok(g:NextAct())
  ok(E.HeroMods(run).lastStand, "ready again in the next act")
end)

test("their events play and are logged", function()
  local f, h = shroud({ { "brute", 5, 6 }, { "brute", 3, 6 } }, 5)
  local before = ns.Fight.Snapshot(f)
  local ev = endTurn(f)
  local found
  for _, b in ipairs(ns.Fight.Beats(f, ev, before, false)) do
    for _, fx in ipairs(b.fx) do found = found or fx.text == ns.L.floatLastStand end
  end
  ok(found); ns.Fight.Report(f, ev)
  f, h = atiesh({ { "brute", 9, 6, 500 } })
  ev = use(f, "blink", { x = 4, y = 4 }); ns.Fight.Report(f, ev)
  local ids = {}
  for _, s in ipairs(ns.FightPanels.Statuses(f, h)) do ids[s.id] = s.text; ok(ns.L.statusNames[s.id]) end
  ok(ids.empowered)
  before = ns.Fight.Snapshot(f)
  ev = use(f, "frostbolt", 2)
  local bolts = 0
  for _, b in ipairs(ns.Fight.Beats(f, ev, before, true)) do
    for _, fx in ipairs(b.fx) do if fx.kind == "missile" then bolts = bolts + 1 end end
  end
  eq(bolts, 2); ns.Fight.Report(f, ev)
  f, h = fight(newRun({ relics = { "watch" } }), { { "brute", 9, 6 } })
  eq(ns.FightPanels.Statuses(f, h)[1].id, "held")
end)
