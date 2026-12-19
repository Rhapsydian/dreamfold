-- Tiers 5 and 6 (session 25): Brain Freeze, Dream-Rime, Deep Wounds, Anger Management, and the
-- mastery tier's upgrades, in the fight engine and on screen.

local wow = require("wow_stub")
wow.install()
local ns = wow.loadAddon()
local C, Turn, State, B, E = ns.Combat, ns.Turn, ns.State, ns.Balance, ns.Economy
local AB, TB = B.abilities, B.talents
local SHATTER = AB.icelance.damage * AB.icelance.shatter

-- spec's hero at (4, 6) in a 12x9 arena; enemies as { kind, x, y, tier }, with 500 HP.
local function fight(spec, talents, enemies, mods, rage)
  local list = {}
  for _, e in ipairs(enemies or {}) do list[#list + 1] = { kind = e[1], x = e[2], y = e[3], tier = e[4], rank = e[5] } end
  local f = C.New({ arena = { x = 2, y = 2, w = 12, h = 9 }, seed = 11, enemies = list,
    heroes = { { spec = spec, x = 4, y = 6, hp = 500, maxHp = 500, talents = talents, mods = mods, rage = rage } } })
  for _, u in ipairs(f.units) do if u.side == "enemy" then u.hp, u.maxHp = 500, 500 end end
  return f, f.units[1], f.units[2], f.units[3], f.units[4]
end
local function has(events, typ, unit)
  for _, e in ipairs(events or {}) do if e.type == typ and (not unit or e.unit == unit) then return e end end
end
local function use(f, id, target)
  local okU, ev = C.Use(f, nil, id, target)
  ok(okU, id .. ": " .. tostring(ev))
  return ev
end
local function pass(f) -- a turn in which no enemy acts
  for _, e in ipairs(C.Living(f, "enemy")) do e.simIgnore = true end
  local okE, ev = Turn.EndTurn(f)
  ok(okE)
  return ev
end

-- The picks ---------------------------------------------------------------------

test("T5 and T6 come on act 3's floors 2 and 3; T6 shows your capstone's upgrades and the shared one", function()
  local game = State.Load(State.NewRun("t56"))
  game.run.talents = { "iceshards", "coneofcold", "fingersoffrost", "blizzard" }
  game.run.act, game.run.floorIndex = 3, 2
  eq(game:DueTier(), 5); ok(game:PickTalent("brainfreeze")); eq(game:DueTier(), nil)
  game.run.floorIndex = 3
  eq(game:DueTier(), 6)
  local ids = {}
  for _, o in ipairs(State.TalentOptions(game.run, 6)) do ok(o.available); ids[#ids + 1] = o.id end
  eq(table.concat(ids, ","), "deepfreeze,movingstorm,arcticmastery")
  local _, why = game:PickTalent("veinsofice"); eq(why, "option")
  ok(game:PickTalent("deepfreeze"))
  eq(#State.TalentList(game.run), 6)
end)

test("every capstone you can take has two upgrades, and every T6 pick fits the cards", function()
  for _, spec in pairs(ns.Specs) do
    for _, cap in ipairs(spec.talents[4].options) do
      if ns.Talents[cap].star then
        local run = { spec = spec.id, talents = { [4] = cap } }
        eq(#State.TalentOptions(run, 6), 3, cap)
      end
    end
  end
end)

-- Brain Freeze --------------------------------------------------------------------

test("Brain Freeze: a Shatter makes the next Frostbolt an Instant with no Move cost, at its usual Mana", function()
  local f, h, a = fight("frost", { "brainfreeze" }, { { "brute", 8, 6, "boss" } })
  C.Freeze(f, a, {})
  ok(has(use(f, "icelance", 2), "brainFreeze")); eq(h.action, true)
  local move, mana = h.moveLeft, h.mana
  ok(C.Ready(f, nil, "frostbolt")); eq(C.SlotOf(h, "frostbolt"), "instant")
  use(f, "frostbolt", 2)
  eq(h.instant, true); eq(h.moveLeft, move); eq(h.mana, mana - AB.frostbolt.cost); eq(h.brainReady, nil)
  eq(f.lastAction, "icelance", "an Echo still copies your Action"); eq(f.lastInstant, nil)
  eq(select(2, C.CanUse(f, nil, "frostbolt", 2)), "slot")
end)

test("Brain Freeze waits while your Instant is used: a Frostbolt is then a plain Action", function()
  local f, h, a = fight("frost", { "brainfreeze" }, { { "brute", 8, 6, "boss" } })
  h.brainReady, h.instant = true, true
  local move = h.moveLeft
  use(f, "frostbolt", 2)
  eq(h.action, true); eq(h.moveLeft, move - AB.frostbolt.moveCost); eq(h.brainReady, true, "kept")
  pass(f)
  use(f, "frostbolt", 2); eq(h.instant, true); eq(h.action, false, "the Action is still there")
end)

test("the Pocket Watch holds Brain Freeze back with your other Instants", function()
  local f, h = fight("frost", { "brainfreeze" }, { { "brute", 8, 6, "boss" } }, { holdInstants = 2, startActions = 1 })
  h.brainReady = true
  eq(C.SlotOf(h, "frostbolt"), "action")
  use(f, "frostbolt", 2); eq(h.action, true); eq(h.brainReady, true)
  pass(f); eq(C.SlotOf(h, "frostbolt"), "action")
  pass(f); eq(C.SlotOf(h, "frostbolt"), "instant")
end)

test("Quickened Dream isn't spent on Brain Freeze's free Frostbolt", function()
  local f, h = fight("frost", { "brainfreeze" }, { { "brute", 8, 6, "boss" } }, { freeCast = true })
  h.brainReady = true
  use(f, "frostbolt", 2); eq(h.freeCastUsed, nil)
end)

-- Shatters ------------------------------------------------------------------------

test("Dream-Rime adds 2 to a Shatter for each Reverie, up to 8, and nothing to a plain Ice Lance", function()
  for _, case in ipairs({ { 0, 0 }, { 3, 6 }, { 4, 8 }, { 9, 8 } }) do
    local f, h, a = fight("frost", { "dreamrime" }, { { "brute", 8, 6 } }, { reveries = case[1] })
    use(f, "icelance", 2); eq(a.hp, 500 - AB.icelance.damage)
    h.action, a.hp = false, 500
    C.Freeze(f, a, {})
    use(f, "icelance", 2); eq(a.hp, 500 - SHATTER - case[2], case[1] .. " Reveries")
  end
end)

test("Arctic Mastery: 1 more on Ice Lance's own number, which a Shatter multiplies, before gear", function()
  local f, h, a = fight("frost", { "dreamrime", "arcticmastery" }, { { "brute", 8, 6 } }, { reveries = 1, damage = 3 })
  local lance = AB.icelance.damage + ns.Balance.talents.arcticmastery.damage
  use(f, "icelance", 2)
  eq(a.hp, 500 - (lance + 3), "a plain one too")
  h.action, a.hp = false, 500
  C.Freeze(f, a, {})
  use(f, "icelance", 2)
  eq(a.hp, 500 - (lance * AB.icelance.shatter + 2 + 3))
end)

test("the run's Reveries reach the fight", function()
  local run = State.NewRun("rev")
  run.reveries = { "opening", "bloom" }
  eq(E.HeroMods(run).reveries, 2)
end)

-- Icy Veins' upgrades ---------------------------------------------------------------

test("Veins of Ice: during Icy Veins a Chilled target Shatters for its Chill; a Fingers charge is kept", function()
  local f, h, a = fight("frost", { "fingersoffrost", "icyveins", "veinsofice" }, { { "brute", 8, 6, "boss" } })
  a.chill = 1
  eq(C.WouldShatter(h, a, C.Stat(h, "icelance")), false, "not before Icy Veins")
  use(f, "icyveins")
  h.fingersReady = true
  eq(C.DefaultCommand(f, 2).ability, "icelance")
  local ev = use(f, "icelance", 2)
  ok(has(ev, "shatter").veins); eq(a.chill, 0); eq(h.fingersReady, true)
  h.action, h.fingersReady = false, nil
  eq(has(use(f, "icelance", 2), "shatter"), nil, "no Chill left")
end)

test("Lasting Veins and Lasting Recklessness last 5 turns", function()
  local f, h = fight("frost", { "icyveins", "lastingveins" }, { { "brute", 9, 6 } })
  use(f, "icyveins"); eq(C.BuffLeft(f, h, "veinsUntil"), 5)
  local g, gh = fight("arms", { "recklessness", "lastingrecklessness" }, { { "brute", 9, 6 } })
  use(g, "recklessness")
  for _ = 1, 4 do pass(g) end
  eq(C.BuffLeft(g, gh, "recklessUntil"), 1)
  pass(g); eq(gh.recklessUntil, nil)
end)

-- Blizzard's upgrades -----------------------------------------------------------------

test("Deep Freeze: the cast only chills; the next strike freezes outright, a boss takes 2 Chill", function()
  local f, h, a, b = fight("frost", { "blizzard", "deepfreeze" }, { { "brute", 8, 6 }, { "brute", 8, 7, "boss" } })
  b.resolveAdd = 50
  use(f, "blizzard", { x = 8, y = 6 })
  eq(a.frozen, false); eq(a.chill, 1); eq(b.chill, 1)
  pass(f)
  eq(a.frozen, true); eq(b.chill, 1 + B.novaResolveChill); eq(b.frozen, false)
  eq(a.hp, 500 - 2 * AB.blizzard.damage, "and still hits")
  local move = C.MoveOf(a); eq(move, 0, "rooted for the enemy turn to come")
end)

test("Moving Storm: 3 strikes, drifting up to 2 tiles onto the most enemies before each later one", function()
  local f, h, a, b, c = fight("frost", { "blizzard", "movingstorm" }, { { "brute", 7, 6, "boss" }, { "brute", 9, 9, "boss" }, { "brute", 10, 8, "boss" } })
  for _, e in ipairs({ a, b, c }) do e.resolveAdd = 50 end
  use(f, "blizzard", { x = 7, y = 6 })
  eq(f.storms[1].left, 2)
  local x, y = C.DriftTile(f, f.storms[1], TB.movingstorm.drift)
  local ev = pass(f)
  eq(has(ev, "drift").to.x, x); eq(f.storms[1].x, x); eq(f.storms[1].y, y)
  ok(C.Dist(x, y, 7, 6) <= 2)
  eq(b.hp, 500 - AB.blizzard.damage); eq(c.hp, 500 - AB.blizzard.damage); eq(a.hp, 500 - AB.blizzard.damage, "left behind")
  ev = pass(f)
  eq(has(ev, "drift"), nil, "already on both"); eq(b.hp, 500 - 2 * AB.blizzard.damage); eq(f.storms, nil)
end)

test("Moving Storm heads for the nearest enemy when it can reach none, never onto a wall", function()
  local f = fight("frost", { "blizzard", "movingstorm" }, { { "brute", 12, 6 } })
  local x = C.DriftTile(f, { x = 6, y = 6 }, 2)
  eq(x, 8)
  f.blocked[C.Key(8, 6)] = true
  local bx, by = C.DriftTile(f, { x = 6, y = 6 }, 2)
  ok(not (bx == 8 and by == 6)); ok(C.Open(f, bx, by))
end)

-- Arms ------------------------------------------------------------------------------

test("Deep Wounds: half of Mortal Strike over 2 turns, beside Rend's bleed, no gear bonus", function()
  local f, h, a = fight("arms", { "rend", "deepwounds" }, { { "brute", 5, 6 } }, { damage = 5 })
  use(f, "strike", 2); h.action, h.rage = false, 5
  use(f, "mortalstrike", 2)
  local half = math.floor(AB.mortalstrike.damage * TB.deepwounds.share + 0.5)
  eq(a.wounds.left, half); eq(a.bleed.turns, 3, "Rend's is untouched")
  local hp = a.hp
  pass(f)
  eq(a.hp, hp - TB.rend.damage - math.ceil(half / 2))
  pass(f)
  eq(a.hp, hp - 2 * TB.rend.damage - half); eq(a.wounds, nil); ok(a.bleed)
end)

test("a bleed that kills stops the other one, and wins the fight", function()
  local f, h, a = fight("arms", { "rend", "deepwounds" }, { { "brute", 5, 6 } })
  a.bleed, a.wounds, a.hp = { damage = 2, turns = 3, source = 1 }, { left = 7, turns = 2, source = 1 }, 1
  local n = 0
  for _, e in ipairs(pass(f)) do if e.type == "damage" then n = n + 1 end end
  eq(n, 1); eq(f.phase, "won")
end)

test("a fight saved with only Rend's bleed still ticks", function()
  local f, h, a = fight("arms", {}, { { "brute", 5, 6 } })
  a.bleed = { damage = 2, turns = 1, source = 1 }
  pass(f); eq(a.hp, 498); eq(a.bleed, nil)
end)

test("Anger Management: 1 Rage for each Reverie, up to 5, on top of what you'd start with", function()
  local function start(n, mods, rage)
    mods = mods or {}; mods.reveries = n
    local _, h = fight("arms", { "angermanagement" }, { { "brute", 9, 6 } }, mods, rage)
    return h.rage
  end
  eq(start(0), 0); eq(start(3), 3); eq(start(9), 5); eq(start(3, nil, 2), 5, "Lingering Rage's 2")
  eq(start(9, { startRage = 8 }), B.heroes.arms.rage, "never past the pool")
end)

test("Sudden Death opens Execute at half HP", function()
  local f, h, a = fight("arms", { "execute", "suddendeath" }, { { "brute", 5, 6 } })
  a.hp = 250; eq(select(2, C.CanUse(f, nil, "execute", 2)), "healthy")
  a.hp = 249; ok(C.CanUse(f, nil, "execute", 2))
end)

test("Headsman: a kill gives back half the Rage spent, rounded down; a hit gives nothing", function()
  local f, h, a, b = fight("arms", { "execute", "headsman" }, { { "brute", 5, 6 }, { "brute", 5, 7 } })
  a.hp, b.hp, h.rage = 100, 20, 7
  use(f, "execute", 2); eq(h.rage, 0)
  h.action, h.rage = false, 7
  use(f, "execute", 3); ok(b.dead); eq(h.rage, 3)
end)

test("Reckless Abandon: Mortal Strike costs 2 while Recklessness is on, the Creed's price included", function()
  local f, h = fight("arms", { "recklessness", "recklessabandon" }, { { "brute", 5, 6 } }, { creed = B.relics.creed })
  eq(C.Stat(h, "mortalstrike").cost, B.relics.creed.cost)
  use(f, "recklessness"); eq(C.Stat(h, "mortalstrike").cost, TB.recklessabandon.cost)
  h.rage = 2; use(f, "mortalstrike", 2); eq(h.rage, 0)
end)

test("Arms Mastery: a quarter more on Mortal Strike's own number, and Deep Wounds bleeds for half of that", function()
  local f, h, a = fight("arms", { "deepwounds", "armsmastery" }, { { "brute", 5, 6 } }, { damage = 2 })
  h.rage = 5
  use(f, "mortalstrike", 2)
  local own = AB.mortalstrike.damage + math.floor(AB.mortalstrike.damage * 0.25 + 0.5)
  eq(a.hp, 500 - own - 2); eq(a.wounds.left, math.floor(own / 2 + 0.5))
  eq(C.Stat(h, "strike").damage, AB.strike.damage)
end)

test("all the timed and stored pieces survive a save mid-fight", function()
  local f, h, a = fight("frost", { "brainfreeze", "blizzard", "movingstorm" }, { { "brute", 8, 6, "boss" } })
  use(f, "blizzard", { x = 8, y = 6 }); h.brainReady = true; h.veinsUntil = 3
  local copy = C.Clone(f)
  pass(f); pass(copy)
  eq(copy.units[2].hp, f.units[2].hp); eq(copy.units[1].brainReady, true); eq(#copy.storms, #f.storms)
end)

-- The screen ------------------------------------------------------------------------

-- A fight on screen for spec and talents, its enemies at 500 HP.
local function uiBoot(spec, talents, reveries)
  wow.install()
  DreamfoldDB, DreamfoldRunDB, DreamfoldDevDB = nil, nil, nil
  local ns = wow.loadAddon()
  wow.fire("ADDON_LOADED", "Dreamfold")
  ns.db.settings.hints = false
  wow.slash("")
  ns.GridRenderer.viewport:SetSize(600, 440)
  ns.GridRenderer.Rebuild()
  ns.db.meta.spec = spec
  ns.Explore.StartRun("mastery")
  local game = ns.Explore.GetGame()
  game.run.talents, game.run.reveries = talents, reveries or {}
  local r = game.floor.rooms[2]
  game.run.player.x, game.run.player.y = r.x, r.y
  game:StartFight(2); ns.Fight.Begin()
  local f = game:Fight()
  for _, e in ipairs(ns.Combat.Living(f, "enemy")) do e.hp, e.maxHp = 500, 500 end
  ns.FightPanels.Update()
  return ns, f, ns.Combat.Hero(f)
end
local function tip(ns, id)
  ns.FightPanels.AbilityTooltip(UIParent, id, 1)
  local text = table.concat(GameTooltip._lines, "\n")
  ok(not text:find("%%[%a%d]"), id .. ": " .. text)
  return text
end

test("Frostbolt's tooltip says Instant while Brain Freeze is ready, and that it waits when it can't", function()
  local ns, f, h = uiBoot("frost", { "iceshards", "icebarrier", "fingersoffrost", "icyveins", "brainfreeze", "veinsofice" })
  ok(tip(ns, "frostbolt"):find("\nAction\n", 1, true), tip(ns, "frostbolt")); ok(tip(ns, "frostbolt"):find(ns.L.talentRider.brainfreeze, 1, true))
  h.brainReady = true
  local t = tip(ns, "frostbolt")
  ok(t:find("\nInstant\n", 1, true), t); ok(t:find(ns.L.talentRider.brainNow, 1, true)); ok(not t:find("2 Move", 1, true), t)
  h.instant = true
  ok(tip(ns, "frostbolt"):find(ns.L.talentRider.brainWaits, 1, true))
  ok(tip(ns, "icelance"):find(ns.L.talentRider.veinsofice, 1, true))
end)

test("the T5 and T6 riders name their numbers", function()
  local ns, f, h = uiBoot("arms", { "rend", "hamstring", "bloodthrill", "recklessness", "deepwounds", "armsmastery" })
  local t = tip(ns, "mortalstrike")
  ok(t:find("Deals 18 damage", 1, true), t); ok(t:find("+4 Arms Mastery", 1, true), t); ok(t:find("a bleed for 9 damage over 2 turns", 1, true), t)
  local ns2 = uiBoot("frost", { "iceshards", "icebarrier", "fingersoffrost", "blizzard", "dreamrime", "movingstorm" }, { "opening", "bloom" })
  ok(tip(ns2, "icelance"):find("Shatter: 25 damage  ·  16 base (4 x4)  ·  +4 Dream-Rime (Reveries held: 2)  ·  +5 Opening Strike", 1, true), tip(ns2, "icelance"))
  local ns3, f3, h3 = uiBoot("frost", { "iceshards", "icebarrier", "fingersoffrost", "icyveins", "dreamrime", "arcticmastery" }, { "opening" })
  ok(tip(ns3, "icelance"):find("20 base (5 x4)  ·  +2 Dream-Rime", 1, true), tip(ns3, "icelance"))
  ok(tip(ns3, "icelance"):find("4 base  ·  +1 Arctic Mastery", 1, true), tip(ns3, "icelance"))
  eq(ns3.TalentsUI.Desc("arcticmastery"), "Ice Lance's base damage is 5 instead of 4.")
  ok(not tip(ns, "mortalstrike"):find("also leaves", 1, true))
  ok(tip(ns2, "blizzard"):find("two turns begin", 1, true)); ok(tip(ns2, "blizzard"):find("up to 2 tiles", 1, true))
end)

test("the cards that count Reveries say what they're worth now", function()
  local run = { reveries = { "a", "b", "c" }, gear = {} }
  ok(ns.TalentsUI.CardText("dreamrime", run):find("3, so +6", 1, true))
  ok(ns.TalentsUI.CardText("angermanagement", run):find("3, so 3 Rage", 1, true))
  eq(ns.TalentsUI.CardText("brainfreeze", run), ns.TalentsUI.Desc("brainfreeze"))
end)

test("Moving Storm draws where it would drift, dashed, and a still storm draws one outline", function()
  local ns, f, h = uiBoot("frost", { "iceshards", "icebarrier", "fingersoffrost", "blizzard", "dreamrime", "movingstorm" })
  local GR, C = ns.GridRenderer, ns.Combat
  local e = C.Living(f, "enemy")[1]
  f.storms = { { x = e.x, y = e.y, left = 2, source = h.id } }
  for i, o in ipairs(C.Living(f, "enemy")) do if i > 1 then C.Damage(f, o, 9999, {}) end end
  GR.DrawStorms(f)
  local still = GR.stormLinesShown
  local a = f.arena
  f.storms[1].x = e.x > a.x + a.w / 2 and e.x - 3 or e.x + 3
  GR.DrawStorms(f)
  ok(GR.stormLinesShown > still); eq(GR.stormBadgesShown, 1)
end)

test("a crowded YOU row keeps to one line: passives that never light up go first", function()
  local ns, f, h = uiBoot("arms", { "weaponmaster", "hamstring", "bloodthrill", "recklessness", "deepwounds", "armsmastery" })
  h.shout, h.recklessUntil, h.evadeHit = 1, f.round + 2, 2
  local list, ids = ns.FightPanels.Statuses(f, h), {}
  eq(#list, ns.FightPanels.STATUS_MAX)
  for _, st in ipairs(list) do ids[st.id] = true end
  ok(ids.victoryrush and ids.bloodthrill and ids.reckless and ids.shout); eq(ids.armsmastery, nil); eq(ids.deepwounds, nil)
  eq(#ns.Gear.Passives("arms", h.talents), 5, "the Gear strip keeps them all")
end)

test("TARGET shows both bleeds", function()
  local ns, f, h = uiBoot("arms", { "rend", "hamstring", "bloodthrill", "execute", "deepwounds" })
  local e = ns.Combat.Living(f, "enemy")[1]
  e.bleed, e.wounds = { damage = 2, turns = 3, source = h.id }, { left = 7, turns = 2, source = h.id }
  local ids = {}
  for _, st in ipairs(ns.FightPanels.Statuses(f, e)) do ids[st.id] = st.text end
  ok(ids.bleed); ok(ids.wounds:find("4", 1, true))
end)

-- The user's notes on it (session 25) ------------------------------------------------

test("a storm stays on the board while the enemies act, and drifts as the playback gets there", function()
  local ns, f, h = uiBoot("frost", { "iceshards", "icebarrier", "fingersoffrost", "blizzard", "dreamrime", "movingstorm" })
  local GR, C, Fight = ns.GridRenderer, ns.Combat, ns.Fight
  local e = C.Living(f, "enemy")[1]
  f.storms = { { x = h.x, y = h.y, left = 2, source = h.id } }
  local before = Fight.Snapshot(f)
  local beats = Fight.Beats(f, {
    { type = "move", unit = e.id, path = { { x = e.x, y = e.y } } },
    { type = "drift", unit = h.id, from = { x = h.x, y = h.y }, to = { x = h.x + 1, y = h.y } },
    { type = "storm", unit = h.id, x = h.x + 1, y = h.y, tiles = {}, left = 1, later = true },
  }, before)
  local lists = {}
  for _, b in ipairs(beats) do for _, fx in ipairs(b.fx) do if fx.kind == "storms" then lists[#lists + 1] = fx.list end end end
  eq(#lists, 2); eq(lists[1][1].x, h.x + 1); eq(lists[1][1].left, 2); eq(lists[2][1].left, 1); eq(#lists[2], 1)
  -- On screen: still drawn while something plays, from the playback's own list.
  GR.playing, GR.playStorms = true, before.storms
  f.storms = nil
  GR.DrawStorms(f)
  eq(GR.stormSnowShown, #C.StormTiles(f, h.x, h.y)); eq(GR.stormBadges[1].text:GetText(), "2")
  GR.playing, GR.playStorms = false, nil
  GR.DrawStorms(f); eq(GR.stormSnowShown, 0)
end)

test("a storm shows on the hero's own token: the snow, and the sides of its outline there", function()
  local ns, f, h = uiBoot("frost", { "iceshards", "icebarrier", "fingersoffrost", "blizzard" })
  local GR = ns.GridRenderer
  local a = f.arena
  h.x, h.y = a.x + 1, a.y + 1
  f.storms = { { x = h.x + 1, y = h.y, left = 1, source = h.id } }
  GR.Refresh()
  local at = GR.stormAt[h.x + h.y * 1000]
  ok(at.on); eq(at.W, "solid"); eq(at.N, nil); eq(at.E, nil)
  local shown = 0
  for i = 1, GR.unitsShown do
    local c = GR.HeroCoversOf(GR.units[i])
    if c and c.storm:IsShown() then shown = shown + 1; ok(c.stormEdges.W:IsShown()); ok(not c.stormEdges.E:IsShown()) end
  end
  eq(shown, 1)
  f.storms = nil; GR.Refresh()
  eq(GR.stormAt[h.x + h.y * 1000], nil)
end)

test("a shockwave's flash rolls out from the Heart and fades behind; a hit lands as it arrives, and its number stays", function()
  local ns, f, h = uiBoot("frost", { "iceshards" })
  local e = ns.Combat.Living(f, "enemy")[1]
  local tiles = {}
  for out = 1, 4 do for dy = 0, 1 do tiles[#tiles + 1] = { x = e.x + out, y = e.y + dy } end end
  local n = e.size; e.size = 1
  local beats = ns.Fight.Beats(f, { { type = "wave", unit = e.id, tiles = tiles },
    { type = "damage", unit = h.id, source = e.id, amount = 5, hp = h.hp - 5 } }, (function()
      local s = ns.Fight.Snapshot(f)
      s[h.id].x, s[h.id].y = e.x + 2, e.y -- in its second row
      return s
    end)())
  e.size = n
  local fronts, hitAt = {}, nil
  for i, b in ipairs(beats) do
    for _, fx in ipairs(b.fx) do
      if fx.kind == "flash" then fronts[i] = (fronts[i] or "") .. (fx.tiles[1].x - e.x) .. "@" .. fx.color .. " " end
      if fx.kind == "hp" then hitAt = i end
    end
  end
  eq(fronts[2], "1@1 "); eq(fronts[3], "2@1 1@0.6 "); eq(fronts[5], "4@1 3@0.6 2@0.32 1@0.14 "); eq(fronts[8], "4@0.14 ")
  eq(hitAt, 3); eq(#beats, 9); ok(beats[4].wave and beats[9].wave, "the number stays up")
end)

test("Quickened Dream is found only by a spec whose kit has a cast that costs Move", function()
  local q = ns.Reveries.quickened
  eq(E.Fits({ spec = "frost" }, q), true); eq(E.Fits({ spec = "arms" }, q), false)
  for i = 1, 30 do
    local run = State.NewRun("q" .. i, { spec = "arms" })
    for _, id in ipairs(E.RollReveries(run, ns.RNG.new("q" .. i), 3)) do ok(id ~= "quickened") end
  end
end)

test("melee armor is on a tooltip only while you face an elite or a boss", function()
  local ns, f, h = uiBoot("arms", { "rend" })
  local e = ns.Combat.Living(f, "enemy")[1]
  for _, o in ipairs(ns.Combat.Living(f, "enemy")) do o.tier = "normal" end
  ok(not tip(ns, "strike"):find("melee armor", 1, true))
  e.tier = "elite"
  local t = tip(ns, "strike")
  ok(t:find("2 less on elites", 1, true), t); ok(not t:find("bosses", 1, true), t)
  e.tier = "boss"; ok(tip(ns, "strike"):find("4 less on bosses", 1, true))
end)

test("the Gate's figure has its hands emptied after the model loads, a few times at most", function()
  local ns = uiBoot("arms", { "rend" })
  local m = CreateFrame("DressUpModel")
  ns.Gate.DressModel(m, "arms")
  local n = m._bared[16]
  ok(n >= 1); ok(m._bared[17])
  local you = DreamfoldGateYou
  you.bareLeft = ns.Gate.BARE_TIMES; you._bared = {}
  for _ = 1, 10 do you:GetScript("OnModelLoaded")(you) end
  eq(you._bared[16], ns.Gate.BARE_TIMES, "never a loop")
end)

test("a panel's border is a whole number of screen pixels", function()
  local UI = ns.UI
  local f = { GetEffectiveScale = function() return 0.64 end }
  local old = GetPhysicalScreenSize
  for _, high in ipairs({ 1080, 1440, 2160 }) do
    GetPhysicalScreenSize = function() return 1920, high end
    local px = UI.Pixel(f) * 0.64 * high / 768
    ok(math.abs(px - math.floor(px + 0.5)) < 1e-6 and px > 0.99, high .. ": " .. px)
  end
  GetPhysicalScreenSize = old
end)
