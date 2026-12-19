-- The capstones (T4, session 25): Icy Veins, Blizzard, Execute, Recklessness, in the fight engine and
-- on the bar, the grid and the cards.

local wow = require("wow_stub")
wow.install()
local ns = wow.loadAddon()
local C, Turn, State, B, AI = ns.Combat, ns.Turn, ns.State, ns.Balance, ns.AI
local AB, TB = B.abilities, B.talents

-- spec's hero at (4, 6) in a 12x9 arena; enemies as { kind, x, y, tier }, with 500 HP unless hp says.
local function fight(spec, talents, enemies, opts)
  opts = opts or {}
  local list = {}
  for _, e in ipairs(enemies or {}) do list[#list + 1] = { kind = e[1], x = e[2], y = e[3], tier = e[4], rank = e[5] } end
  local f = C.New({ arena = { x = 2, y = 2, w = 12, h = 9 }, seed = 11, enemies = list, blocked = opts.blocked,
    heroes = { { spec = spec, x = 4, y = 6, hp = 500, maxHp = 500, talents = talents, mods = opts.mods } } })
  for _, u in ipairs(f.units) do if u.side == "enemy" then u.hp, u.maxHp = opts.hp or 500, opts.hp or 500 end end
  return f, f.units[1], f.units[2], f.units[3]
end
local function has(events, typ, unit)
  for _, e in ipairs(events or {}) do if e.type == typ and (not unit or e.unit == unit) then return e end end
end
local function use(f, id, target)
  local okU, ev = C.Use(f, nil, id, target)
  ok(okU, id .. ": " .. tostring(ev))
  return ev
end
local function refused(f, id, target, why)
  local okU, got = C.CanUse(f, nil, id, target)
  eq(okU, false, id); eq(got, why)
end
-- Enemies far from you and stunned for good, so a turn ends with nothing but what's being tested.
local function pass(f)
  for _, e in ipairs(C.Living(f, "enemy")) do e.simIgnore = true end
  local okE, ev = Turn.EndTurn(f)
  ok(okE)
  return ev
end

test("T4 is due at act 3's start, and teaches its ability", function()
  local game = State.Load(State.NewRun("t4"))
  game.run.talents = { "iceshards", "coneofcold", "fingersoffrost" }
  game.run.act, game.run.floorIndex = 2, 2
  eq(game:DueTier(), nil)
  game.run.act, game.run.floorIndex = 3, 1
  eq(game:DueTier(), 4)
  local _, why = game:PickTalent("coldsnap"); eq(why, "option", "not built: locked")
  ok(game:PickTalent("blizzard"))
  local f, h = fight("frost", State.TalentList(game.run), { { "brute", 9, 6 } })
  ok(C.HasAbility(h, "blizzard"))
end)

-- Icy Veins ---------------------------------------------------------------------

test("Icy Veins: 3 turns, this one counted, of Frostbolts that cost no Move and add 2 Chill; once a fight", function()
  local f, h, a = fight("frost", { "icyveins" }, { { "brute", 9, 6, "boss" } })
  a.resolveAdd = 50
  use(f, "icyveins")
  eq(h.instant, true); eq(h.action, false)
  local move = h.moveLeft
  for turn = 1, 3 do
    eq(C.BuffLeft(f, h, "veinsUntil"), 4 - turn)
    local chill = a.chill
    move = h.moveLeft
    use(f, "frostbolt", 2)
    eq(h.moveLeft, move, "no Move"); eq(a.chill, chill + AB.icyveins.chill)
    refused(f, "icyveins", nil, turn == 1 and "slot" or "spent")
    pass(f)
  end
  eq(h.veinsUntil, nil)
  eq(C.Stat(h, "frostbolt").chill, AB.frostbolt.chill); eq(C.Stat(h, "frostbolt").moveCost, AB.frostbolt.moveCost)
end)

test("Icy Veins leaves Quickened Dream's free cast for later, and changes no other spell", function()
  local f, h = fight("frost", { "icyveins", "coneofcold" }, { { "brute", 5, 6 } }, { mods = { freeCast = true } })
  use(f, "icyveins"); use(f, "frostbolt", 2)
  eq(h.freeCastUsed, nil)
  eq(C.Stat(h, "coneofcold").chill, AB.coneofcold.chill)
end)

-- Blizzard ----------------------------------------------------------------------

test("Blizzard strikes 3x3 when cast and once more as your next turn begins", function()
  local f, h, a, b = fight("frost", { "blizzard" }, { { "brute", 8, 6, "boss" }, { "brute", 10, 6, "boss" } })
  a.resolveAdd, b.resolveAdd = 50, 50
  local mana, move = h.mana, h.moveLeft
  local ev = use(f, "blizzard", { x = 8, y = 7 })
  eq(#has(ev, "storm").tiles, 9); eq(has(ev, "storm").later, nil)
  eq(a.hp, 500 - AB.blizzard.damage); eq(a.chill, 1); eq(b.hp, 500, "outside it")
  eq(h.mana, mana - AB.blizzard.cost); eq(h.moveLeft, move - AB.blizzard.moveCost)
  eq(#f.storms, 1); eq(f.storms[1].left, 1); eq(h.cd.blizzard, AB.blizzard.cooldown)
  ev = pass(f)
  ok(has(ev, "storm").later); eq(has(ev, "storm").left, 0)
  eq(a.hp, 500 - 2 * AB.blizzard.damage); eq(a.chill, 2)
  eq(f.storms, nil, "spent")
  eq(has(pass(f), "storm"), nil)
end)

test("Blizzard goes where you can see, on an enemy too, and not on a wall or out of range", function()
  local f, h = fight("frost", { "blizzard" }, { { "brute", 8, 6 } }, { blocked = { { 6, 6 }, { 5, 5 } } })
  refused(f, "blizzard", { x = 6, y = 6 }, "target")
  refused(f, "blizzard", { x = 8, y = 6 }, "los")
  refused(f, "blizzard", { x = 12, y = 9 }, "range")
  refused(f, "blizzard", 2, "target")
  local g, gh = fight("frost", { "blizzard" }, { { "brute", 8, 6 } }, { blocked = { { 7, 7 } } })
  eq(#has(use(g, "blizzard", { x = 8, y = 6 }), "storm").tiles, 8, "the prop's tile is left out")
end)

test("Blizzard's second strike can win the fight: it ends there, with no new enemy plans", function()
  local f, h, a = fight("frost", { "blizzard" }, { { "brute", 8, 6 } })
  use(f, "blizzard", { x = 8, y = 6 })
  a.hp = 1
  local ev = pass(f)
  eq(f.phase, "won"); ok(has(ev, "won")); ok(a.dead)
  eq(has(ev, "round"), nil); eq(has(ev, "intent"), nil)
end)

test("a kill by the first storm stops the second one's strike", function()
  local f, h, a = fight("frost", { "blizzard" }, { { "brute", 8, 6 } })
  f.storms = { { x = 8, y = 6, left = 1, source = 1 }, { x = 8, y = 6, left = 1, source = 1 } }
  a.hp = 1
  local n = 0
  for _, e in ipairs(pass(f)) do if e.type == "storm" then n = n + 1 end end
  eq(n, 1); eq(f.phase, "won")
end)

test("Blizzard strikes a 2x2 Heart once, and the enemies plan after the second strike", function()
  local f, h, a = fight("frost", { "blizzard" }, { { "heartBrute", 8, 6 } })
  a.resolveAdd = 50
  local ev = use(f, "blizzard", { x = 8, y = 6 })
  eq(a.hp, 500 - AB.blizzard.damage)
  -- A normal enemy chilled to the freeze by the second strike: its intent already knows.
  local g, gh, e = fight("frost", { "blizzard" }, { { "brute", 8, 6 } })
  use(g, "blizzard", { x = 8, y = 6 })
  eq(e.frozen, false)
  pass(g)
  eq(e.frozen, true); eq(#e.intent.path, 0, "rooted in its plan")
end)

test("a storm saves and clones as plain data, and a preview of your end of turn strikes with it", function()
  local f, h, a = fight("frost", { "blizzard" }, { { "brute", 8, 6, "boss" } })
  use(f, "blizzard", { x = 8, y = 6 })
  local copy = C.Clone(f)
  local okP, p = C.Preview(f, { op = "end" })
  ok(okP); eq(f.storms[1].left, 1, "the real one is untouched")
  pass(copy)
  eq(copy.units[2].hp, 500 - 2 * AB.blizzard.damage); eq(a.hp, 500 - AB.blizzard.damage)
end)

test("Atiesh casts Blizzard twice: two storms, both striking again", function()
  local f, h, a = fight("frost", { "blizzard" }, { { "brute", 8, 6, "boss" } }, { mods = { empower = { casts = 2 } } })
  a.resolveAdd = 50
  local mana = h.mana
  use(f, "blink", { x = 5, y = 6 })
  use(f, "blizzard", { x = 8, y = 6 })
  eq(h.mana, mana, "free"); eq(#f.storms, 2); eq(a.hp, 500 - 2 * AB.blizzard.damage)
  pass(f)
  eq(a.hp, 500 - 4 * AB.blizzard.damage); eq(f.storms, nil)
end)

test("Blizzard's later strike counts for Fingers of Frost", function()
  local f, h, a = fight("frost", { "fingersoffrost", "blizzard" }, { { "brute", 8, 6, "boss" } })
  a.resolveAdd = 50
  use(f, "blizzard", { x = 8, y = 6 }); eq(h.fingers, 1)
  pass(f); eq(h.fingers, 2)
end)

-- Execute -----------------------------------------------------------------------

test("Execute: only below 35% HP, at any Rage, spending it all for 3 damage each", function()
  local f, h, a, b = fight("arms", { "execute" }, { { "brute", 5, 6 }, { "brute", 5, 7 } })
  refused(f, "execute", 2, "healthy")
  eq(select(2, C.Ready(f, nil, "execute")), "healthy", "nobody is low: the button is grey")
  a.hp = 175
  refused(f, "execute", 2, "healthy") -- exactly 35%
  a.hp = 174
  ok(C.Ready(f, nil, "execute")); refused(f, "execute", 3, "healthy")
  use(f, "execute", 2)
  eq(a.hp, 174 - AB.execute.damage, "no Rage: the base"); eq(h.rage, 0)
  h.action, h.rage = false, 7
  use(f, "execute", 2)
  eq(a.hp, 174 - 2 * AB.execute.damage - 7 * AB.execute.perRage); eq(h.rage, 0)
end)

test("Execute takes melee armor and gear like any hit; Sweeping Strikes carries it to a healthy enemy", function()
  local f, h, a, b = fight("arms", { "sweepingstrikes", "execute" }, { { "brute", 5, 6, "boss" }, { "brute", 5, 7 } }, { mods = { damage = 2 } })
  h.rage = 4
  use(f, "sweepingstrikes"); eq(h.rage, 1)
  a.hp = 100
  local n = AB.execute.damage + AB.execute.perRage + 2
  use(f, "execute", 2)
  eq(a.hp, 100 - (n - B.meleeArmor.boss)); eq(b.hp, 500 - n)
end)

test("Gorehowl's cleave belongs to Mortal Strike: Execute hits one enemy", function()
  local f, h, a, b = fight("arms", { "execute" }, { { "brute", 5, 6 }, { "brute", 5, 7 } }, { mods = { cleave = { rage = 2 } } })
  a.hp = 100
  use(f, "execute", 2)
  eq(b.hp, 500); eq(h.rage, 0)
end)

-- Recklessness ------------------------------------------------------------------

test("Recklessness: your hits deal half more after flat bonuses and before melee armor, for 3 turns", function()
  local f, h, a, b = fight("arms", { "recklessness" }, { { "brute", 5, 6 }, { "brute", 5, 7, "boss" } }, { mods = { damage = 1 } })
  use(f, "recklessness")
  use(f, "strike", 2)
  local n = math.floor((AB.strike.damage + 1) * 1.5 + 0.5)
  eq(a.hp, 500 - n)
  h.action = false
  use(f, "strike", 3); eq(b.hp, 500 - (n - B.meleeArmor.boss))
  pass(f); pass(f); ok(h.recklessUntil)
  pass(f); eq(h.recklessUntil, nil)
  refused(f, "recklessness", nil, "spent")
end)

test("Recklessness: enemy hits land a quarter harder, Sunder and the Signet included, and their intents say so", function()
  local f, h, a = fight("arms", { "recklessness" }, { { "brute", 5, 6 } }, { mods = { taken = 2 } })
  local plain = a.intent.damage
  local ev = use(f, "recklessness")
  local told = a.intent.damage
  eq(told, plain + math.floor(plain * 0.25 + 0.5)); ok(has(ev, "intent", 2), "its number changed")
  local _, after = Turn.EndTurn(f)
  eq(has(after, "damage", 1).amount, told)
end)

test("Recklessness: the boss's Vanish says what it will do", function()
  local f, h = fight("arms", { "recklessness" }, { { "moroes", 5, 6 } })
  local m = f.units[2]
  for _ = 1, 4 do
    if m.intent.kind == "vanish" then break end
    Turn.EndTurn(f)
  end
  eq(m.intent.kind, "vanish")
  local before = m.intent.damage
  use(f, "recklessness")
  eq(m.intent.damage, before + math.floor(before * 0.25 + 0.5))
end)

test("Recklessness leaves bleeds alone", function()
  local f, h, a = fight("arms", { "rend", "recklessness" }, { { "brute", 5, 6 } })
  use(f, "recklessness"); use(f, "strike", 2)
  local tick
  for _, e in ipairs(pass(f)) do if e.type == "damage" and e.bleed then tick = e end end
  eq(tick.amount, TB.rend.damage)
end)

-- Echoes ------------------------------------------------------------------------

test("an Echo copies Blizzard as one bolt and Execute as a melee hit, never Icy Veins or Recklessness", function()
  eq(AI.EchoDelivery("blizzard"), "bolt"); eq(AI.EchoDelivery("execute"), "melee")
  local f, h, e = fight("frost", { "icyveins", "blizzard" }, { { "echo", 9, 6, nil, 2 } })
  use(f, "icyveins"); eq(f.lastInstant, nil)
  use(f, "blizzard", { x = 9, y = 8 })
  Turn.EndTurn(f)
  eq(e.intent.mimic, "blizzard"); eq(e.intent.kind, "bolt"); eq(e.intent.damage, math.floor(AB.blizzard.damage * 0.5 + 0.5))
  eq(e.intent.selfCopy, nil)
  local g, gh, ge = fight("arms", { "recklessness" }, { { "echo", 6, 6, nil, 2 } })
  use(g, "charge", 2) -- an Instant it can't copy either
  gh.instant = false
  use(g, "recklessness"); eq(g.lastInstant, "charge")
end)

-- The screen ----------------------------------------------------------------------

-- The window at its smallest, with a fight on for spec and talents; its enemies have 500 HP.
local function uiBoot(spec, talents, trinket)
  wow.install()
  DreamfoldDB, DreamfoldRunDB, DreamfoldDevDB = nil, nil, nil
  local ns = wow.loadAddon()
  wow.fire("ADDON_LOADED", "Dreamfold")
  ns.db.settings.hints = false
  wow.slash("")
  ns.GridRenderer.viewport:SetSize(600, 440)
  ns.GridRenderer.Rebuild()
  ns.db.meta.spec = spec
  ns.Explore.StartRun("capstones")
  local game = ns.Explore.GetGame()
  game.run.talents = talents
  if trinket then game.run.gear.trinket = ns.Economy.NewItem(trinket, 1) end
  local r = game.floor.rooms[2]
  game.run.player.x, game.run.player.y = r.x, r.y
  game:StartFight(2); ns.Fight.Begin()
  local f = game:Fight()
  for _, e in ipairs(ns.Combat.Living(f, "enemy")) do e.hp, e.maxHp = 500, 500 end
  ns.FightPanels.Update()
  return ns, f, ns.Combat.Hero(f)
end
local function settle(ns)
  for _ = 1, 800 do
    if not ns.Fight.IsPlaying() then return end
    wow.tick()
  end
  error("playback never ended")
end
local function tip(ns, id)
  ns.FightPanels.AbilityTooltip(UIParent, id, 1)
  local text = table.concat(GameTooltip._lines, "\n")
  ok(not text:find("%%[%a%d]"), id .. ": " .. text)
  return text
end
local function count(t) local n = 0; for _ in pairs(t) do n = n + 1 end return n end

test("a full bar has 6 abilities, key 6 works, and it all fits the smallest window", function()
  local ns, f = uiBoot("frost", { "iceshards", "icebarrier", "fingersoffrost", "blizzard" }, "wardingcharm")
  local FP = ns.FightPanels
  ns.UI.blocks.bar:SetWidth(480); FP.Update() -- the smallest window
  eq(table.concat(FP.BarIds(f), ","), "frostbolt,icelance,frostnova,blizzard,blink,icebarrier")
  eq(#FP.abilities, 6); ok(FP.abilities[6]:IsShown()); ok(FP.trinket:IsShown())
  ok(FP.barWidth <= 352, "as wide as " .. FP.barWidth); eq(FP.abilities[1]:GetWidth(), FP.BUTTON)
  eq(ns.Input.ACTION_KEYS["6"], "ability6")
  ns.Input.onAction("ability6"); eq(ns.Fight.targeting, "icebarrier")
  local ns2, f2 = uiBoot("arms", { "rend", "hamstring", "bloodthrill", "execute" }, "wardingcharm")
  local FP2 = ns2.FightPanels
  ns2.UI.blocks.bar:SetWidth(480); FP2.Update()
  ok(FP2.opening:IsShown(), "Battle Shout too")
  ok(FP2.barWidth <= 352, "as wide as " .. FP2.barWidth); eq(FP2.abilities[1]:GetWidth(), FP2.BUTTON, "full size")
  ns2.UI.blocks.bar:SetWidth(800); FP2.Update() -- with room, the usual gaps
  eq(FP2.barWidth, 10 + 8 * FP2.BUTTON + 7 * 8 + 14 + 6)
end)

test("placing Blizzard: where it can go, the hovered 3x3, the click, its marks and badge", function()
  local ns, f, h = uiBoot("frost", { "iceshards", "icebarrier", "fingersoffrost", "blizzard" })
  local C, GR = ns.Combat, ns.GridRenderer
  local e = C.Living(f, "enemy")[1]
  for dx = 2, 5 do if C.Free(f, e.x + dx, e.y) and C.LOS(f, e.x + dx, e.y, e.x, e.y) then h.x, h.y = e.x + dx, e.y break end end
  ns.Fight.Select("blizzard")
  eq(ns.Act.Instruction(), ns.L.targetGround:format("Blizzard"))
  ok(count(GR.FightMarks(f).stormRange) > 9)
  ns.FightHover.Set(e.x, e.y, false, true)
  eq(count(GR.FightMarks(f).area), #C.StormTiles(f, e.x, e.y))
  ok(ns.FightHover.UnitPreview(e.id).damage, "an enemy in it shows its damage")
  ns.Fight.Click(e.x, e.y, "LeftButton"); settle(ns)
  eq(#f.storms, 1); eq(h.action, true)
  eq(GR.stormSnowShown, #C.StormTiles(f, e.x, e.y))
  eq(GR.stormBadgesShown, 1); eq(GR.stormBadges[1].text:GetText(), "1"); ok(GR.stormLinesShown >= 8)
  -- The later strike plays and is logged; then nothing is left on the grid.
  local logged = {}
  local log = ns.UI.Log
  ns.UI.Log = function(t) logged[#logged + 1] = t end
  ns.Fight.Send({ op = "end" }); settle(ns)
  ns.UI.Log = log
  ok(table.concat(logged, "\n"):find(ns.L.logStormLast, 1, true))
  eq(GR.stormBadgesShown, 0); eq(GR.stormLinesShown, 0); eq(GR.stormSnowShown, 0)
end)

test("clicking too far for Blizzard says why and keeps it picked", function()
  local ns, f, h = uiBoot("frost", { "iceshards", "icebarrier", "fingersoffrost", "blizzard" })
  ns.Fight.Select("blizzard")
  ns.Fight.Click(h.x + 30, h.y, "LeftButton")
  eq(f.storms, nil); eq(ns.Fight.targeting, "blizzard")
end)

test("the capstones' tooltips: Execute at your Rage, Recklessness in the numbers, why Execute is grey", function()
  local ns, f, h = uiBoot("arms", { "rend", "hamstring", "bloodthrill", "execute" })
  local a = ns.Balance.abilities.execute
  local t = tip(ns, "execute")
  ok(t:find("Deals 10 damage", 1, true), t); ok(t:find(ns.L.fightRefused.healthy, 1, true), t)
  h.rage = 4
  ns.Combat.Living(f, "enemy")[1].hp = 10
  t = tip(ns, "execute")
  ok(t:find("Deals 22 damage", 1, true), t); ok(t:find("+12 from 4 Rage", 1, true), t); ok(t:find("4 Rage", 1, true))
  ok(not t:find(ns.L.fightRefused.healthy, 1, true))
  h.recklessUntil = f.round + 2
  t = tip(ns, "execute")
  ok(t:find("33|r damage", 1, true), t); ok(t:find("+11 Recklessness", 1, true), t)
  tip(ns, "recklessness")
  local ns2 = uiBoot("frost", { "iceshards", "icebarrier", "fingersoffrost", "icyveins" })
  ok(tip(ns2, "icyveins"):find("adds 2 Chill", 1, true)); ok(tip(ns2, "blizzard"):find("next turn begins", 1, true))
end)

test("YOU shows the turns left on Icy Veins and Recklessness", function()
  local ns, f, h = uiBoot("frost", { "iceshards", "icebarrier", "fingersoffrost", "icyveins" })
  ns.Fight.Send({ op = "use", ability = "icyveins" }); settle(ns)
  local found
  for _, b in ipairs(ns.UI.blocks.you.debuffs.icons) do if b:IsShown() and b.status.id == "veins" then found = b end end
  ok(found); eq(found.count:GetText(), "3"); ok(found.status.text:find("2 Chill", 1, true))
  h.recklessUntil = f.round
  local ids = {}
  for _, st in ipairs(ns.FightPanels.Statuses(f, h)) do ids[st.id] = st end
  eq(ids.reckless.count, 1); ok(ids.reckless.text:find("50%", 1, true), ids.reckless.text)
end)
