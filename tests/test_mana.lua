-- Frost's Mana (D198): its rules, the bar and tooltips, and a hero without any (pool 0).

local wow = require("wow_stub")

-- A run in the window, and a function that begins fight room 2. mana: a pool to play with (nil:
-- the game's own).
local function boot(mana)
  wow.install()
  DreamfoldDB, DreamfoldRunDB, DreamfoldDevDB = nil, nil, nil
  local ns = wow.loadAddon()
  wow.fire("ADDON_LOADED", "Dreamfold")
  if mana then ns.Balance.heroes.frost.mana = mana end
  wow.slash("")
  ns.Explore.StartRun("77")
  local game = ns.Explore.GetGame()
  local function enter()
    game.run.fight = nil
    local r = game.floor.rooms[2]
    game.run.player.x, game.run.player.y = r.x, r.y
    game:StartFight(2); ns.Fight.Begin()
    return game:Fight(), ns.Combat.Hero(game:Fight())
  end
  return ns, enter
end

local function tip(ns, id)
  ns.FightPanels.AbilityTooltip(UIParent, id, 1)
  return table.concat(GameTooltip._lines, "\n")
end
local function has(text, part) return text:find(part, 1, true) ~= nil end

test("a pool of 0 is no Mana at all: no pool, no bar, no costs shown, nothing refused for it", function()
  local ns, enter = boot(0)
  local f, h = enter()
  eq(h.mana, nil); eq(h.maxMana, nil)
  eq(ns.UI.blocks.you.mana:IsShown(), false)
  for id in pairs(ns.Balance.abilities) do ok(id == "manaruby" or not has(tip(ns, id), "Mana"), id) end
  ok(ns.Combat.Ready(f, nil, "frostbolt"))
end)

test("a fight starts full; casts spend, a turn gives 3 back, up to the pool", function()
  local ns, enter = boot()
  local f, h = enter()
  eq(h.mana, 10)
  ok(ns.Combat.Use(f, nil, "frostnova")); eq(h.mana, 7)
  h.hp, h.maxHp = 500, 500
  h.mana = 4
  ns.Turn.EndTurn(f); eq(h.mana, 7)
  h.mana = 9
  ns.Turn.EndTurn(f); eq(h.mana, 10, "capped")
  ok(ns.Combat.Use(f, nil, "blink", (function()
    for y = h.y - 4, h.y + 4 do for x = h.x - 4, h.x + 4 do
      if ns.Combat.CanUse(f, nil, "blink", { x = x, y = y }) then return { x = x, y = y } end
    end end
  end)()))
  eq(h.mana, 10, "Blink is free")
end)

test("dry: Frostbolt is refused for Mana, but Ice Lance is always affordable the turn after", function()
  local ns, enter = boot()
  local f, h = enter()
  local B = ns.Balance
  ok(B.heroes.frost.regen >= B.abilities.icelance.cost)
  h.mana = 3
  local okR, why = ns.Combat.Ready(f, nil, "frostbolt")
  eq(okR, false); eq(why, "mana")
  h.mana, h.hp, h.maxHp = 0, 500, 500
  ns.Turn.EndTurn(f)
  ok(ns.Combat.Ready(f, nil, "icelance"))
end)

test("the bar shows what the hovered cast would leave, and the tooltip its cost", function()
  local ns, enter = boot()
  local _, h = enter()
  local FP, bar = ns.FightPanels, ns.UI.blocks.you.mana
  h.mana = 6; FP.UpdatePanels()
  ok(bar:IsShown()); eq(bar.text:GetText(), "6 / 10"); eq(bar.spend:IsShown(), false)
  FP.hoverAbility = "frostbolt"; FP.UpdatePanels()
  eq(bar.text:GetText(), "6 -> 2 / 10"); ok(bar.spend:IsShown()); eq(bar.spend:GetWidth(), 4 * 216 / 10)
  ok(has(tip(ns, "frostbolt"), "4 Mana")); ok(not has(tip(ns, "frostbolt"), "Needs 4 Mana"))
  h.mana = 2; FP.UpdatePanels()
  eq(bar.text:GetText(), "2 / 10", "can't cast it: nothing to spend"); eq(bar.spend:IsShown(), false)
  ok(has(tip(ns, "frostbolt"), ns.L.abilityNeedsMana:format(4, 2)))
  FP.hoverAbility = nil
end)

test("between fights the bar stays up, full", function()
  local ns, enter = boot()
  local bar, game = ns.UI.blocks.you.mana, ns.Explore.GetGame()
  ns.FightPanels.Update()
  ok(bar:IsShown(), "before the first fight"); eq(bar.text:GetText(), "10 / 10")
  local _, h = enter()
  h.mana = 3; ns.FightPanels.UpdatePanels(); eq(bar.text:GetText(), "3 / 10")
  game.run.fight = nil; ns.FightPanels.Update()
  ok(bar:IsShown()); eq(bar.text:GetText(), "10 / 10", "refilled for the next")
  eq(ns.UI.blocks.you.pips:IsShown(), false)
  ns = boot(0); ns.FightPanels.Update()
  eq(ns.UI.blocks.you.mana:IsShown(), false, "Mana off")
end)

test("Frostbolt, Frostbolt, Ice Lance pays for itself; Frostbolt every turn runs dry", function()
  local ns = boot()
  local hero, ab = ns.Balance.heroes.frost, ns.Balance.abilities
  ok(2 * ab.frostbolt.cost + ab.icelance.cost <= 3 * hero.regen)
  ok(ab.frostbolt.cost > hero.regen)
end)
