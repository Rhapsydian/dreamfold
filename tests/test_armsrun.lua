-- An Arms run (D201, D221): the Gate's pick sets the spec before the run's defaults, and Battle
-- Shout is spent for the act.

local wow = require("wow_stub")

-- These tests check Arms' rules with its session-22 numbers, pinned here, so a tuning pass
-- (session 23's runsim, D223) changes Data/Balance.lua without rewriting every sum below.
local function pinArms(B)
  B.heroes.arms.hp, B.heroes.arms.killHeal = 70, 5
  B.abilities.strike.damage, B.abilities.mortalstrike.damage, B.abilities.overpower.damage = 8, 16, 8
  B.abilities.battleshout.damage = 2
end

local function boot()
  wow.install()
  DreamfoldDB, DreamfoldRunDB, DreamfoldDevDB = nil, nil, nil
  local ns = wow.loadAddon()
  pinArms(ns.Balance)
  wow.fire("ADDON_LOADED", "Dreamfold")
  wow.slash("")
  ns.db.meta.spec = "arms"
  ns.Explore.StartRun("77")
  local game = ns.Explore.GetGame()
  local function enter()
    game.run.fight = nil
    local r = game.floor.rooms[2]
    game.run.player.x, game.run.player.y = r.x, r.y
    game:StartFight(2)
    return game:Fight(), ns.Combat.Hero(game:Fight())
  end
  return ns, game, enter
end

test("an Arms run starts with 70 HP, a white Axe and a white Breastplate", function()
  local ns, game = boot()
  local run = game.run
  eq(run.spec, "arms"); eq(run.hp, 70)
  eq(run.gear.weapon.base, "axe"); eq(run.gear.weapon.q, 1)
  eq(run.gear.armor.base, "breastplate")
end)

test("Battle Shout is the act's: spent in one fight, gone in the next, back in the next act", function()
  local ns, game, enter = boot()
  local f, h = enter()
  eq(h.rage, 0); ok(h.shoutReady)
  ok(ns.Combat.Use(f, nil, "battleshout"))
  for _, e in ipairs(ns.Combat.Living(f, "enemy")) do e.hp = 1 end
  for _, e in ipairs(ns.Combat.Living(f, "enemy")) do ns.Combat.Damage(f, e, 5, {}, { source = h.id }) end
  game:EndFight({})
  eq(game.run.shouted, true)
  local _, h2 = enter()
  eq(h2.shoutReady, nil)
  game.run.fight, game.run.stage = nil, "actDone"
  ok(game:NextAct())
  eq(game.run.shouted, nil)
end)

---------------------------------------------------------------------------
-- The fight UI for Arms (open questions §8, D221, D222)
---------------------------------------------------------------------------

local function uiBoot()
  wow.install()
  DreamfoldDB, DreamfoldRunDB, DreamfoldDevDB = nil, nil, nil
  local ns = wow.loadAddon()
  pinArms(ns.Balance)
  wow.fire("ADDON_LOADED", "Dreamfold")
  ns.db.settings.hints = false
  wow.slash("")
  ns.GridRenderer.viewport:SetSize(600, 440)
  ns.GridRenderer.Rebuild()
  ns.db.meta.spec = "arms"
  ns.Explore.StartRun("armsui")
  local game = ns.Explore.GetGame()
  local r = game.floor.rooms[2]
  game.run.player.x, game.run.player.y = r.x, r.y
  game:StartFight(2); ns.Fight.Begin()
  ns.FightPanels.Update()
  return ns, game, game:Fight()
end

local function settle(ns)
  for _ = 1, 500 do
    if not ns.Fight.IsPlaying() then return end
    wow.tick()
  end
  error("playback never ended")
end

test("Arms' bar, Rage bar, Battle Shout button and tooltips", function()
  local ns, game, f = uiBoot()
  eq(table.concat(ns.FightPanels.BarIds(f), ","), "strike,mortalstrike,overpower,charge")
  local you = ns.UI.blocks.you
  eq(you.mana:IsShown(), true); eq(you.mana.text:GetText(), "0 / 10")
  eq(ns.FightPanels.opening:IsShown(), true)
  for _, id in ipairs({ "strike", "mortalstrike", "overpower", "charge", "battleshout" }) do
    ns.FightPanels.AbilityTooltip(UIParent, id, 1)
    local text = table.concat(GameTooltip._lines, "\n")
    ok(not text:find("%%%a"), id .. ": " .. text)
    ok(not text:find("Mana"), id .. " says nothing of Mana")
  end
  ns.FightPanels.AbilityTooltip(UIParent, "mortalstrike", 2)
  ok(table.concat(GameTooltip._lines, "\n"):find("Needs 5 Rage", 1, true))
end)

test("D225: Victory Rush shows as a passive, ahead of your statuses and first in the Gear strip", function()
  local ns, game, f = uiBoot()
  local row = ns.UI.blocks.you.debuffs
  local icon = row.icons[1]
  eq(icon:IsShown(), true); eq(icon.status.id, "victoryrush"); eq(icon.status.dim, true, "dim until a kill")
  eq(rawget(_G, "DreamfoldPassive1"), nil, "no passive on the bar")
  icon:GetScript("OnEnter")(icon)
  local text = table.concat(GameTooltip._lines, "\n")
  ok(text:find("Victory Rush", 1, true)); ok(text:find("heals you 5 HP", 1, true), text)
  ok(not text:find("Ready:", 1, true), "nothing waiting yet")
  ns.Combat.Hero(f).rushUntil = f.round + 1
  ns.FightPanels.Update()
  eq(row.icons[1].status.dim, false, "lit after a kill")
  icon:GetScript("OnEnter")(icon)
  ok(table.concat(GameTooltip._lines, "\n"):find("Ready:", 1, true), "waiting after a kill")
  game.run.relics = { "urn" }
  ns.Gear.Toggle()
  eq(DreamfoldGearReverie1.id, "victoryrush"); eq(DreamfoldGearReverie2.id, "urn")
  DreamfoldGearReverie1:GetScript("OnEnter")(DreamfoldGearReverie1)
  ok(table.concat(GameTooltip._lines, "\n"):find("Passive", 1, true))
  DreamfoldGearReverie2:GetScript("OnEnter")(DreamfoldGearReverie2)
  ok(not table.concat(GameTooltip._lines, "\n"):find("Passive", 1, true), "the relic's own tooltip")
end)

test("A sharpening talent is a passive too: Weaponmaster lights for the sword's double", function()
  local ns, game = uiBoot()
  game.run.talents = { "weaponmaster", "hamstring" }
  game.run.gear.weapon = { base = "sword", q = 1 }
  game.run.fight = nil
  local r = game.floor.rooms[2]
  game.run.player.x, game.run.player.y = r.x, r.y
  game:StartFight(2)
  local f = game:Fight(); local h = ns.Combat.Hero(f)
  ns.FightPanels.Update()
  local ids = {}
  for _, st in ipairs(ns.FightPanels.Statuses(f, h)) do ids[#ids + 1] = st.id end
  eq(table.concat(ids, ","), "victoryrush,weaponmaster", "hamstring is on the bar, not here")
  local wm = ns.UI.blocks.you.debuffs.icons[2]
  eq(wm.status.dim, true)
  wm:GetScript("OnEnter")(wm)
  local text = table.concat(GameTooltip._lines, "\n")
  ok(text:find("Talent", 1, true)); ok(text:find("With your sword: your next Strike is 1 of 4.", 1, true), text)
  h.strikes = 3
  ns.FightPanels.Update()
  eq(ns.UI.blocks.you.debuffs.icons[2].status.dim, false, "the 4th Strike is next")
  wm:GetScript("OnEnter")(wm)
  ok(table.concat(GameTooltip._lines, "\n"):find("hits twice", 1, true))
  ns.Gear.Toggle()
  eq(DreamfoldGearReverie2.id, "weaponmaster")
end)

test("S shouts: +2 to your hits, and the button goes", function()
  local ns, game, f = uiBoot()
  ns.Input.onAction("opening")
  settle(ns)
  local h = ns.Combat.Hero(f)
  eq(h.shout, 2); eq(ns.FightPanels.opening:IsShown(), false)
end)

test("D222: clicking an enemy out of reach walks up and Strikes it; the hover shows the route", function()
  local ns, game, f = uiBoot()
  local C = ns.Combat
  local h = C.Hero(f)
  local target = C.Living(f, "enemy")[1]
  -- Stand the hero 3 tiles from it, where a walk reaches it.
  for y = target.y - 3, target.y + 3 do
    for x = target.x - 3, target.x + 3 do
      if C.Dist(x, y, target.x, target.y) == 3 and C.Free(f, x, y) and not h.placed then
        h.x, h.y = x, y
        if C.DefaultCommand(f, target.id) and C.DefaultCommand(f, target.id).op == "walkUse" then h.placed = true end
      end
    end
  end
  h.placed = nil
  ns.AI.Refresh(f, {})
  ns.FightHover.Invalidate()
  eq(C.DefaultCommand(f, target.id).op, "walkUse", "an enemy within a walk")
  ns.FightHover.Set(target.x, target.y, false, true)
  eq(ns.FightHover.state.cmd.op, "walkUse")
  local marks = ns.GridRenderer.FightMarks(f)
  ok(next(marks.walkTo), "the tile it ends on is marked")
  local hp = target.hp
  ns.Fight.Click(target.x, target.y, "LeftButton")
  settle(ns)
  eq(C.UnitGap(h, target), 1)
  ok(target.hp < hp or target.dead, "struck")
  eq(h.rage, 3); eq(h.action, true)
end)

test("D222: key 1 picks Strike, and clicking an enemy out of reach walks up and Strikes it too", function()
  local ns, game, f = uiBoot()
  local C = ns.Combat
  local h = C.Hero(f)
  local target = C.Living(f, "enemy")[1]
  -- Stand the hero 3 tiles from it, where a walk reaches it.
  for y = target.y - 3, target.y + 3 do
    for x = target.x - 3, target.x + 3 do
      if C.Dist(x, y, target.x, target.y) == 3 and C.Free(f, x, y) and not h.placed then
        h.x, h.y = x, y
        if C.DefaultCommand(f, target.id) and C.DefaultCommand(f, target.id).op == "walkUse" then h.placed = true end
      end
    end
  end
  h.placed = nil
  ns.AI.Refresh(f, {})
  ns.FightHover.Invalidate()
  eq(C.DefaultCommand(f, target.id).op, "walkUse", "an enemy within a walk")
  ns.Fight.Select("strike")
  eq(ns.Fight.targeting, "strike")
  ns.FightHover.Set(target.x, target.y, false, true)
  eq(ns.FightHover.state.cmd.op, "walkUse")
  local marks = ns.GridRenderer.FightMarks(f)
  ok(next(marks.walkTo), "the tile it ends on is marked")
  local hp = target.hp
  ns.Fight.Click(target.x, target.y, "LeftButton")
  settle(ns)
  eq(C.UnitGap(h, target), 1)
  ok(target.hp < hp or target.dead, "struck")
  eq(h.rage, 3); eq(h.action, true)
end)

test("CP3: Arms' talent cards and the learned abilities read whole, with their numbers", function()
  local ns, game, f = uiBoot()
  for _, id in ipairs({ "rend", "weaponmaster", "improvedoverpower", "hamstring", "sweepingstrikes", "spearingstrike" }) do
    local d = ns.TalentsUI.Desc(id)
    ok(d ~= "" and not d:find("%%%a"), id .. ": " .. d)
    ok(ns.Assets.Get("talent." .. id))
  end
  ok(ns.TalentsUI.Desc("weaponmaster"):find("every 4th Strike", 1, true))
  ok(ns.TalentsUI.Desc("rend"):find("2 damage", 1, true))
  for _, id in ipairs({ "hamstring", "sweepingstrikes" }) do
    ns.FightPanels.AbilityTooltip(UIParent, id, 5)
    local text = table.concat(GameTooltip._lines, "\n")
    ok(not text:find("%%%a"), id .. ": " .. text)
  end
end)

test("CP3: a picked T2 talent puts its ability on the bar; bleed and slow show on the enemy", function()
  local ns, game = uiBoot()
  game.run.talents = { "rend", "hamstring" }
  local f, h
  game.run.fight = nil
  local r = game.floor.rooms[2]
  game.run.player.x, game.run.player.y = r.x, r.y
  game:StartFight(2)
  f = game:Fight(); h = ns.Combat.Hero(f)
  ok(table.concat(ns.FightPanels.BarIds(f), ","):find("hamstring", 1, true))
  local e = ns.Combat.Living(f, "enemy")[1]
  e.bleed, e.slowed = { damage = 2, turns = 3, source = h.id }, 2
  local ids = {}
  for _, st in ipairs(ns.FightPanels.Statuses(f, e)) do ids[st.id] = st.text end
  ok(ids.bleed and ids.bleed:find("2", 1, true)); ok(ids.slowed)
  ok(ns.L.statusNames.bleed and ns.L.statusNames.slowed)
end)

test("Rend and the sword's Weaponmaster add a line to Strike's tooltip", function()
  local ns, game = uiBoot()
  game.run.talents = { "rend" }
  game.run.fight = nil
  local r = game.floor.rooms[2]
  game.run.player.x, game.run.player.y = r.x, r.y
  game:StartFight(2)
  ns.FightPanels.AbilityTooltip(UIParent, "strike", 1)
  local text = table.concat(GameTooltip._lines, "\n")
  ok(text:find("Rend: also leaves a bleed, 2 damage", 1, true), text)
  ok(not text:find("Weaponmaster", 1, true))
  ok(ns.TalentsUI.Desc("rend"):find("Strike ability", 1, true))
end)

test("a hit's tooltip shows what you deal: gear in the number, a buff in green, a breakdown, target lines", function()
  local ns, game, f = uiBoot()
  local h = ns.Combat.Hero(f)
  h.mods.damage, h.mods.lowHit = 2, ns.Balance.items.axe
  local function tip(id)
    ns.FightPanels.AbilityTooltip(UIParent, id, 1)
    return table.concat(GameTooltip._lines, "\n")
  end
  local t = tip("strike")
  ok(t:find("Deals 10 damage", 1, true), t); ok(not t:find("|cff40ff40", 1, true), "nothing temporary")
  ok(t:find("8 base  ·  +2 weapon", 1, true), t)
  ok(t:find("+3 more on an enemy that's below 50% of its HP", 1, true), t)
  h.shout = 2
  t = tip("strike")
  ok(t:find("Deals |cff40ff4012|r damage", 1, true), t)
  ok(t:find("+2 Battle Shout", 1, true))
  h.mods.creed = ns.Balance.relics.creed
  ok(tip("mortalstrike"):find("Deals |cff40ff4028|r damage", 1, true), "16 + 8 Creed + 2 + 2")
  ok(not tip("sweepingstrikes"):find("base", 1, true), "not a hit")
end)

test("the Diamond Flask at full Rage: a red line; Lingering Rage's carry shows between fights", function()
  local ns, game, f = uiBoot()
  local h = ns.Combat.Hero(f)
  h.mods.trinket = { id = "diamondflask", q = 1 }
  h.rage = h.maxRage
  ns.FightPanels.AbilityTooltip(UIParent, "diamondflask", 1)
  local t = table.concat(GameTooltip._lines, "\n")
  ok(t:find("Your Rage is already full.", 1, true), t); ok(not t:find("Not at full", 1, true))
  game.run.fight = nil
  game.run.carryRage = 3
  eq(ns.FightPanels.RunHero().rage, 3)
end)
