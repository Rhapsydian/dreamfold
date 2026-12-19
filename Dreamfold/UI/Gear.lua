-- The economy's UI (session 13, D136-D143): the gear pane (B), the found-item card, the vendor
-- and the log lines for gold, finds and Reveries. The commands live in Game/Economy.lua; this
-- file only shows them and sends them. The Reverie pick reuses the talent cards (UI/Talents.lua),
-- and Temper is a rest-site button (UI/Act.lua).
--
--   Gear pane (slides over the right column):   Found item (over the grid):
--   ┌──────────── Gear ──────────┐               ┌──────── In the chest ────────┐
--   │ [ic] Dreamwood Staff        │               │ [ic] Rimecut Wand (Rare)      │
--   │      Uncommon: +1 damage    │               │ +2 damage to every damaging   │
--   │      Epic: every 3rd ...    │               │ Epic: a kill gives back ...   │
--   │ [ic] Initiate's Robe        │               │ Worn: Dreamwood Staff (Uncommon)│
--   ├──────── Bag 2/6 ───────────┤               │ [Equip][Merge][To bag][Leave] │
--   │ [ic+][ic+][  ][  ][  ][  ]  │  + it merges  └───────────────────────────────┘
--   ├──────── Reveries ──────────┤
--   │ [ic][ic]                    │   Vendor (top of the grid): 5 rows of
--   │ Gold 42            [Close]  │   [ic] name  effect  [30g], a sell hint, [Close]
--   └────────────────────────────┘

local ADDON, ns = ...
local L = ns.L
local UI = ns.UI

local Gear = {}
ns.Gear = Gear

local function game() return ns.Explore.GetGame() end
local function E() return ns.Balance.economy end

---------------------------------------------------------------------------
-- Text
---------------------------------------------------------------------------

function Gear.QualityName(q)
  return ("|c%s%s|r"):format(L.qualityColor[q] or "ffffffff", L.quality[q] or "?")
end

-- A trinket has no quality (D204): plain wears green, a + blue.
function Gear.ItemName(item)
  if ns.Economy.IsTrinket(item) then
    return ("|c%s%s%s|r"):format(L.qualityColor[item.q + 1], L.abilityNames[item.base], item.q > 1 and " +" or "")
  end
  return ("|c%s%s|r"):format(L.qualityColor[item.q] or "ffffffff", L.itemNames[item.base] or item.base)
end

-- The same, short enough for a narrow row or card.
function Gear.ShortName(item)
  local short = L.itemShort[item.base]
  return short and ("|c%s%s|r"):format(L.qualityColor[item.q], short) or Gear.ItemName(item)
end

-- Its quality in words, or for a trinket "Trinket" / "Trinket +".
function Gear.Grade(item)
  if ns.Economy.IsTrinket(item) then
    return ("|c%s%s|r"):format(L.qualityColor[item.q + 1], L.trinketGrade[item.q])
  end
  return Gear.QualityName(item.q)
end

-- The one number each trinket's text names, and a + improves.
local TRINKET_NUMBER = { wardingcharm = "shield", hourglass = "turns", mirror = "range", tidalcharm = "range", manaruby = "mana",
                         diamondflask = "rage" }

-- What trinket id does, with the numbers in bal (Combat.Stat or TrinketStat).
function Gear.TrinketText(id, bal) return L.trinketDesc[id]:format(bal[TRINKET_NUMBER[id]]) end

local function trinketLimit(bal) return bal.once and L.trinketOnce or L.trinketCd:format(bal.cooldown) end

function Gear.ItemEffect(item)
  if ns.Economy.IsTrinket(item) then
    return Gear.TrinketText(item.base, ns.Combat.TrinketStat(item.base, item.q))
  end
  local q = E().quality[item.q]
  if ns.Economy.Slot(item) == "weapon" then return L.itemWeapon:format(q.damage) end
  return L.itemArmor:format(q.hp)
end

-- The same in few words, for the pane's narrow rows.
function Gear.ItemEffectShort(item)
  if ns.Economy.IsTrinket(item) then
    local bal = ns.Combat.TrinketStat(item.base, item.q)
    return L.trinketShort[item.base]:format(bal[TRINKET_NUMBER[item.base]]) .. ", " .. trinketLimit(bal)
  end
  if ns.Economy.Slot(item) == "weapon" then return L.itemWeaponShort:format(E().quality[item.q].damage) end
  return Gear.ItemEffect(item)
end

-- What the item does at Epic (D203), with its numbers.
-- Armor's looks share an effect (D203), so its text is the Frost look's.
local LOOK = { breastplate = "robe", hauberk = "vestments", brigandine = "garb" }

function Gear.ItemEpic(item)
  local base = LOOK[item.base] or item.base
  local b, d = ns.Balance.items[item.base], L.itemEffects[base]
  item = { base = base }
  if item.base == "staff" then return d:format(b.every)
  elseif item.base == "wand" then return d:format(b.mana)
  elseif item.base == "dagger" then return d:format(b.range, b.damage)
  elseif item.base == "robe" then return d:format(b.shield)
  elseif item.base == "vestments" then return d:format(b.move)
  elseif item.base == "shroud" then return d:format(b.hp)
  elseif item.base == "atiesh" then return d
  elseif item.base == "garb" then return d:format(math.floor(b.below * 100 + 0.5), b.shield)
  elseif item.base == "axe" then return d:format(math.floor(b.below * 100 + 0.5), b.damage)
  elseif item.base == "mace" then return d:format(b.move)
  elseif item.base == "sword" then return d:format(b.damage)
  elseif item.base == "gorehowl" then return d:format(b.rage) end
end

-- What a trinket's + changes, as "12 instead of 8".
function Gear.PlusLine(item)
  local id, n = item.base, TRINKET_NUMBER[item.base]
  local plain, plus = ns.Combat.TrinketStat(id, 1)[n], ns.Combat.TrinketStat(id, 2)[n]
  return (item.q > 1 and L.trinketPlus or L.trinketPlain):format(plus, plain)
end

-- Its line as shown: grey while dormant, Epic's purple once awake. A trinket's is about its +.
function Gear.EpicLine(item)
  if ns.Economy.IsTrinket(item) then
    return ("|c%s%s|r"):format(item.q > 1 and L.qualityColor[3] or "ff808080", Gear.PlusLine(item))
  end
  if ns.Economy.IsLegendary(item) then
    return ("|c%s%s|r"):format(L.qualityColor[item.q], L.itemLegendary:format(Gear.ItemEpic(item)))
  end
  return ("|c%s%s|r"):format(ns.Economy.Awake(item) and L.qualityColor[4] or "ff808080", L.itemEpic:format(Gear.ItemEpic(item)))
end

-- What merging item would do, or nil. skip: its own bag index.
function Gear.MergeText(run, item, skip)
  local at = ns.Economy.Match(run, item, skip)
  if not at then return nil end
  local made = ns.Economy.Merged(item)
  return (at == "worn" and L.mergeTipWorn or L.mergeTip):format(Gear.ItemName(made), Gear.Grade(made))
end

function Gear.ReverieName(id) return L.reverieNames[id] or id end

function Gear.ReverieDesc(id)
  local n, d = ns.Balance.reveries[id] or {}, L.reverieDesc[id] or ""
  if id == "mantle" then return d:format(n.hp)
  elseif id == "purse" then return d:format(math.floor(n.gold * 100 + 0.5))
  elseif id == "appetite" then return d:format(math.floor(n.heal * 100 + 0.5))
  elseif id == "frayed" then return d:format(n.hp)
  elseif id == "opening" then return d:format(n.damage)
  elseif id == "bloom" then return d:format(n.heal)
  elseif id == "sleeper" then return d:format(n.move)
  elseif id == "dominoes" then return d:format(n.range)
  elseif id == "clearwater" or id == "motes" then return d:format(n.mana)
  elseif id == "moment" then return d:format(L.abilityNames[ns.Reveries.moment.readies])
  elseif id == "lingering" or id == "harvest" then return d:format(n.rage)
  elseif id == "momentum" then return d:format(L.abilityNames[ns.Reveries.momentum.readies])
  end
  return d
end

function Gear.ReverieRarity(id)
  local r = ns.Reveries[id] and ns.Reveries[id].rarity
  return L.rarityNames[r] or r or ""
end

local function tipItem(owner, item, extra, anchor)
  GameTooltip:SetOwner(owner, anchor or "ANCHOR_RIGHT")
  GameTooltip:AddLine(Gear.ItemName(item))
  local trinket = ns.Economy.IsTrinket(item)
  GameTooltip:AddLine(trinket and Gear.Grade(item)
    or ("%s  ·  %s"):format(L.gearSlotNames[ns.Economy.Slot(item)], Gear.Grade(item)), 0.7, 0.7, 0.7)
  GameTooltip:AddLine(Gear.ItemEffect(item), 1, 1, 1, true)
  if trinket then
    local bal = ns.Combat.TrinketStat(item.base, item.q)
    GameTooltip:AddLine(bal.once and L.abilityOnce or L.abilityCd:format(bal.cooldown), 0.8, 0.8, 0.8)
  end
  GameTooltip:AddLine(Gear.EpicLine(item), 1, 1, 1, true)
  if extra then GameTooltip:AddLine(extra, 0.6, 0.8, 1, true) end
  GameTooltip:Show()
end
Gear.TipItem = tipItem

local function tipReverie(owner, id, anchor)
  GameTooltip:SetOwner(owner, anchor or "ANCHOR_RIGHT")
  GameTooltip:AddLine(Gear.ReverieName(id))
  GameTooltip:AddLine(Gear.ReverieRarity(id), 0.7, 0.7, 0.7)
  GameTooltip:AddLine(Gear.ReverieDesc(id), 1, 1, 1, true)
  GameTooltip:Show()
end
Gear.TipReverie = tipReverie

-- A spec's built-in passive (D225): Victory Rush. Its numbers come from the spec's hero stats.
local PASSIVE_ARGS = { victoryrush = function(spec) return ns.Balance.heroes[spec].killHeal end }
function Gear.PassiveText(id, spec)
  local arg = PASSIVE_ARGS[id]
  return arg and L.passiveDesc[id]:format(arg(spec)) or (L.passiveDesc[id] or "")
end
-- A passive is a spec's own (Victory Rush) or a talent you picked that sharpens an ability
-- (Rend, Weaponmaster, Ice Shards: session 23). Talent ids and passive ids don't overlap.
local function isTalent(id) return ns.Talents ~= nil and ns.Talents[id] ~= nil end
Gear.IsTalentPassive = isTalent
function Gear.PassiveIcon(id) return (isTalent(id) and "talent." or "passive.") .. id end

-- The weapon kind of hero h, or of the run's worn weapon outside a fight.
local function weaponKind(h, run)
  if h then return ns.Combat.WeaponKind(h) end
  local w = run and run.gear and run.gear.weapon
  return w and ns.Combat.WeaponKind({ mods = { weapon = w.base } })
end
local function swordTwiceNext(h)
  return ns.Combat.HasTalent(h, "weaponmaster") and ns.Combat.WeaponKind(h) == "sword"
    and ((h.strikes or 0) + 1) % ns.Balance.talents.weaponmaster.every == 0
end

-- Is passive id waiting to go off for hero h in a fight? Victory Rush after a kill (D226);
-- Weaponmaster when your next Strike is the sword's double.
local PASSIVE_WAITING = {
  victoryrush = function(h) return h.rushUntil ~= nil end,
  weaponmaster = swordTwiceNext,
  fingersoffrost = function(h) return h.fingersReady == true end,
  bloodthrill = function(h) return h.litUntil ~= nil end,
  brainfreeze = function(h) return h.brainReady == true end,
}
-- Does passive id ever light up? One that never does is the first to go from a crowded YOU row.
function Gear.PassiveLights(id) return PASSIVE_WAITING[id] ~= nil end
-- A passive that counts up to something (T3, session 25): how far hero h is, of how many. nil: it doesn't count.
local PASSIVE_COUNT = { fingersoffrost = "fingers", bloodthrill = "thrill" }
function Gear.PassiveCount(id, h)
  local field = PASSIVE_COUNT[id]
  if not (field and h) then return nil end
  return h[field] or 0, ns.Balance.talents[id].every
end
function Gear.PassiveWaiting(id, h)
  return h ~= nil and PASSIVE_WAITING[id] ~= nil and PASSIVE_WAITING[id](h)
end
-- A passive's line about now: what Weaponmaster does with the weapon you carry.
local PASSIVE_NOW = {
  weaponmaster = function(h, run)
    local kind = weaponKind(h, run)
    local line = kind and L.weaponmasterNow[kind]
    if not line then return nil end
    if kind == "axe" then return line:format(ns.Balance.talents.weaponmaster.axe) end
    if kind == "sword" then
      local every = ns.Balance.talents.weaponmaster.every
      return line:format(h and ((h.strikes or 0) % every) + 1 or 1, every)
    end
    return line
  end,
}
for _, id in ipairs({ "dreamrime", "angermanagement" }) do -- what they're worth with the Reveries you hold (T5)
  PASSIVE_NOW[id] = function(h, run)
    return ns.TalentsUI.ReverieLine(id, h and h.mods and h.mods.reveries or run and #(run.reveries or {}) or 0)
  end
end
-- hero: the fight's hero, when in one, to say whether it's waiting. run: for the worn weapon.
function Gear.TipPassive(owner, id, spec, anchor, hero, run)
  GameTooltip:SetOwner(owner, anchor or "ANCHOR_RIGHT")
  if isTalent(id) then
    GameTooltip:AddLine(L.talentNames[id] or id)
    GameTooltip:AddLine(L.passiveTalent, 0.7, 0.7, 0.7)
    GameTooltip:AddLine(ns.TalentsUI.Desc(id), 1, 1, 1, true)
  else
    GameTooltip:AddLine(L.passiveNames[id] or id)
    GameTooltip:AddLine(L.passiveKind, 0.7, 0.7, 0.7)
    GameTooltip:AddLine(Gear.PassiveText(id, spec), 1, 1, 1, true)
  end
  local now = PASSIVE_NOW[id] and PASSIVE_NOW[id](hero, run or (ns.runDB and ns.runDB.run))
  if now then GameTooltip:AddLine(now, 0.6, 0.85, 1, true) end
  local n, of = Gear.PassiveCount(id, hero)
  if n then GameTooltip:AddLine(L.passiveCount[id]:format(n, of), 0.6, 0.85, 1, true) end
  if Gear.PassiveWaiting(id, hero) then GameTooltip:AddLine(L.passiveReadyFor[id] or L.passiveReady, 0.3, 1, 0.3, true) end
  GameTooltip:Show()
end
-- The passives of spec: its own, then the picked talents of its "modify" tiers. talents is
-- run.talents ({ [tier] = id }) or a hero's list.
function Gear.Passives(spec, talents)
  local s = spec and ns.Specs[spec]
  if not s then return {} end
  local out = {}
  for _, id in ipairs(s.passives or {}) do out[#out + 1] = id end
  local picked = {}
  for _, id in pairs(talents or {}) do picked[id] = true end
  for _, tier in ipairs(s.talents or {}) do
    if tier.kind == "modify" then
      for _, id in ipairs(tier.options) do if picked[id] and isTalent(id) then out[#out + 1] = id end end
    end
  end
  return out
end

-- A boss relic's two halves (D205), with their numbers: what it gives, what it takes (nil: the Ember).
function Gear.RelicText(id)
  local n, gain, cost = ns.Balance.relics[id] or {}, L.relicGain[id], L.relicCost[id]
  if id == "slippers" then return gain:format(n.move), cost:format(n.hp)
  elseif id == "signet" then return gain:format(n.damage), cost:format(n.taken)
  elseif id == "watch" then return gain:format(1 + n.actions), cost:format(n.held)
  elseif id == "vial" then return gain:format(n.regen), cost
  elseif id == "crystal" then return gain:format(n.resolve), cost:format(n.cooldown)
  elseif id == "boilingblood" then return gain:format(n.start), cost:format(n.hit)
  elseif id == "creed" then return gain:format(n.damage), cost:format(n.cost) end
  return gain, cost
end

local function tipRelic(owner, id, anchor)
  local gain, cost = Gear.RelicText(id)
  GameTooltip:SetOwner(owner, anchor or "ANCHOR_RIGHT")
  GameTooltip:AddLine(L.relicNames[id], 1, 0.82, 0)
  GameTooltip:AddLine(id == "ember" and L.relicEmberKind or L.relicKind, 0.7, 0.7, 0.7)
  GameTooltip:AddLine(gain, 1, 1, 1, true)
  if cost then GameTooltip:AddLine(cost, 1, 0.3, 0.3, true) end
  GameTooltip:Show()
end
Gear.TipRelic = tipRelic

-- Hovering the goblin trader.
ns.GridRenderer.onNpcEnter = function(owner, npc)
  GameTooltip:SetOwner(owner, "ANCHOR_RIGHT")
  GameTooltip:AddLine(L.goblinName, 1, 1, 0.35)
  GameTooltip:AddLine(L.goblinTip, 1, 1, 1, true)
  GameTooltip:Show()
end

-- A chest room's find on an explored tile at x, y, or nil.
function Gear.LootAt(game, x, y)
  local f = game.floor
  if x < 1 or y < 1 or x > f.w or y > f.h or not game:IsExplored(x, y) or not game.Loot then return nil end
  local rid = f.roomAt[game:index(x, y)]
  return rid and game:LootAt(rid, x, y) or nil
end

-- A vendor's stock entry on the shelf tile at x, y (explored), or nil.
function Gear.StockAt(game, x, y)
  local f = game.floor
  if x < 1 or y < 1 or x > f.w or y > f.h or not game:IsExplored(x, y) or not game.ShelfEntry then return nil end
  if game:tile(x, y) ~= ns.MapGen.T.KEEPER then return nil end
  return game:ShelfEntry(f.roomAt[game:index(x, y)], x, y)
end

-- The floor gate's tooltip (session 14), when the explored tile at x, y is part of it: its
-- name, where it leads, and whether it's open. nil elsewhere.
function Gear.GateTip(game, x, y)
  local f = game.floor
  if x < 1 or y < 1 or x > f.w or y > f.h or not game:IsExplored(x, y) then return nil end
  if game:tile(x, y) ~= ns.MapGen.T.EXIT then return nil end
  local run = game.run
  local open = game:ExitOpen()
  return {
    key = open and "gate:open" or "gate:sealed",
    L.gateName,
    run.floorIndex >= ns.Balance.run.floorsPerAct and L.gateToRest or L.gateToFloor:format(run.floorIndex + 1),
    open and L.gateOpen or L.gateSealed,
    open = open,
  }
end

-- Hovering a find on the floor shows what it is (outside fights; polled while the mouse is
-- over the grid).
function Gear.PollLoot()
  local GR = ns.GridRenderer
  local vp, game = GR.viewport, ns.Explore.GetGame()
  local loot, stock, gate
  -- IsMouseOver is true over a hidden frame's place too: a closed window shows no tooltips.
  if vp and game and not game.run.fight and vp:IsVisible() and vp:IsMouseOver() then
    local x, y = GR.TileAtCursor()
    if x then
      loot = Gear.LootAt(game, x, y)
      stock = not loot and Gear.StockAt(game, x, y) or nil
      gate = not (loot or stock) and Gear.GateTip(game, x, y) or nil
    end
  end
  -- The gate's tip is rebuilt each poll, so it's compared by its key (open or sealed).
  local hover = loot or stock or (gate and gate.key)
  if hover == Gear.hoverLoot then return end
  Gear.hoverLoot = hover
  if not hover then GameTooltip:Hide(); return end
  if gate then
    GameTooltip:SetOwner(vp, "ANCHOR_CURSOR")
    GameTooltip:AddLine(gate[1], 1, 1, 1)
    GameTooltip:AddLine(gate[2], 1, 0.82, 0, true)
    if gate.open then GameTooltip:AddLine(gate[3], 0.3, 1, 0.3, true)
    else GameTooltip:AddLine(gate[3], 1, 0.3, 0.3, true) end
    GameTooltip:Show()
    return
  end
  if stock then -- a vendor's shelf
    local hint = L.shelfHint:format(stock.price)
    if stock.kind == "item" then tipItem(vp, stock.item, hint, "ANCHOR_CURSOR")
    else
      if stock.kind == "reverie" then tipReverie(vp, stock.id, "ANCHOR_CURSOR")
      else GameTooltip:SetOwner(vp, "ANCHOR_CURSOR"); GameTooltip:AddLine(L.shelfRation) end
      GameTooltip:AddLine(hint, 0.6, 0.8, 1, true); GameTooltip:Show()
    end
    return
  end
  local hint = L.lootHint
  if loot.kind == "item" then tipItem(vp, loot.item, hint, "ANCHOR_CURSOR")
  elseif loot.kind == "reverie" and loot.id then
    tipReverie(vp, loot.id, "ANCHOR_CURSOR"); GameTooltip:AddLine(hint, 0.6, 0.8, 1, true); GameTooltip:Show()
  else
    GameTooltip:SetOwner(vp, "ANCHOR_CURSOR")
    GameTooltip:AddLine(L.lootGold:format(loot.gold))
    GameTooltip:AddLine(hint, 0.6, 0.8, 1, true)
    GameTooltip:Show()
  end
end

-- One economy event -> a log line. Returns true if it was one of ours.
function Gear.LogOne(e)
  local t = e.type
  if t == "gold" then UI.Log(L.logGold:format(e.amount))
  elseif t == "chest" then
    if e.contents == "gold" then -- the gold event logs the amount
    elseif e.contents == "item" then UI.Log(L.logChestItem:format(Gear.ItemName(e.item)))
    else UI.Log(L.logChestReverie) end
  elseif t == "reverie" then UI.Log(L.logReverie:format(Gear.ReverieName(e.id)))
  elseif t == "reverieOffer" then UI.Log(L.logReverieOffer)
  elseif t == "relicOffer" then UI.Log(L.logRelicOffer)
  elseif t == "relic" then UI.Log(L.logRelic:format(L.relicNames[e.id]))
  elseif t == "relicsLeft" then UI.Log(L.logRelicsLeft)
  elseif t == "kindled" then UI.Log(L.logKindled:format(Gear.ItemName(e.item)))
  elseif t == "vendor" then UI.Log(L.logVendor)
  elseif t == "bought" then UI.Log(L.logBought:format(e.price))
  elseif t == "sold" then UI.Log(L.logSold:format(Gear.ItemName(e.item), e.price))
  elseif t == "equipped" then UI.Log(L.logEquipped:format(Gear.ItemName(e.item)))
  elseif t == "merged" then UI.Log(L.logMerged:format(Gear.ItemName(e.item), Gear.Grade(e.item)))
  elseif t == "bagged" then UI.Log(L.logBagged:format(Gear.ItemName(e.item)))
  elseif t == "leftItem" then UI.Log(L.logLeft:format(Gear.ItemName(e.item)))
  elseif t == "discarded" then UI.Log(L.logDiscarded:format(Gear.ItemName(e.item)))
  elseif t == "tempered" then UI.Log(L.logTempered:format(L.itemNames[e.item.base] or L.abilityNames[e.item.base] or e.item.base, Gear.Grade(e.item)))
  elseif t == "flower" then UI.Log(L.logFlower)
  elseif t == "flowerPicked" then UI.Log(L.logFlowerPicked)
  elseif t == "mote" then UI.Log(L.logMote)
  elseif t == "motePicked" then UI.Log(L.logMotePicked)
  else return false end
  return true
end

-- Logs a list; returns true if any was a chest, vendor or offer (stop walking to look).
function Gear.LogEvents(events)
  local stop = false
  for _, e in ipairs(events or {}) do
    if Gear.LogOne(e) and ((e.type == "chest" and e.contents ~= "gold") or e.type == "vendor" or e.type == "reverieOffer") then stop = true end
  end
  return stop
end

---------------------------------------------------------------------------
-- Commands
---------------------------------------------------------------------------

local function refresh()
  if ns.FightPanels then ns.FightPanels.Update() end -- YOU's HP (max HP may change)
  if ns.Act then ns.Act.Update() end
  Gear.Update()
  ns.GridRenderer.Refresh() -- the board shows the economy too: a bought item leaves its shelf
end

-- Sends State:<name>(...) and logs it; a refusal logs its reason.
-- Throwing an item away asks first (session 23). The box names the item; Throw away discards
-- it only if that slot still holds the same item, Keep it closes the box.
function Gear.ConfirmDiscard(index)
  local g = game(); local item = g and g.run.bag[index]
  if not item then return false end
  local d = Gear.confirm
  if not d then
    d = CreateFrame("Frame", "DreamfoldConfirmDiscard", UI.blocks.top, "BackdropTemplate") -- moves and closes with the window
    d:SetSize(300, 110)
    d:SetPoint("CENTER", UI.blocks.grid, "CENTER", 0, 20)
    d:SetFrameLevel((UI.blocks.top:GetFrameLevel() or 1) + 30) -- above the panes
    UI.Skin(d, "panel", 0.97)
    d:EnableMouse(true)
    d.text = d:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    d.text:SetPoint("TOP", 0, -18)
    d.text:SetWidth(270)
    d.yes = CreateFrame("Button", "DreamfoldConfirmDiscardYes", d, "UIPanelButtonTemplate")
    d.yes:SetSize(110, 24)
    d.yes:SetPoint("BOTTOMRIGHT", d, "BOTTOM", -6, 14)
    d.yes:SetText(L.confirmDiscardYes)
    d.yes:SetScript("OnClick", function()
      local gg = game()
      d:Hide()
      if gg and gg.run.bag[d.index] == d.item then ns.Input.Safe(Gear.Do, "Discard", d.index) end
    end)
    d.no = CreateFrame("Button", "DreamfoldConfirmDiscardNo", d, "UIPanelButtonTemplate")
    d.no:SetSize(110, 24)
    d.no:SetPoint("BOTTOMLEFT", d, "BOTTOM", 6, 14)
    d.no:SetText(L.confirmDiscardNo)
    d.no:SetScript("OnClick", function() d:Hide() end)
    Gear.confirm = d
  end
  d.index, d.item = index, item
  d.text:SetText(L.confirmDiscard:format(Gear.ItemName(item)))
  d:Show()
  return true
end

function Gear.Do(name, ...)
  local g = game()
  if not g then return false end
  local okDo, result = g[name](g, ...)
  if not okDo then
    UI.Log(L.refusal[result] or tostring(result))
  else
    Gear.LogEvents(result)
  end
  refresh()
  return okDo
end

function Gear.PickReverie(id) return Gear.Do("PickReverie", id) end

function Gear.PickRelic(id) return Gear.Do("PickRelic", id) end

function Gear.Toggle()
  Gear.open = not Gear.open
  Gear.autoOpened = nil -- your choice now: leaving the shop won't close it
  Gear.Update()
end

---------------------------------------------------------------------------
-- Building
---------------------------------------------------------------------------

local function backdrop(f) UI.Skin(f, "panel") end

local function button(parent, name, text, w, h)
  local b = CreateFrame("Button", name, parent, "UIPanelButtonTemplate")
  b:SetSize(w, h)
  b:SetText(text)
  b:SetScript("OnLeave", function() GameTooltip:Hide() end)
  return b
end

-- An icon slot: a button with a texture; hover shows its tooltip (set by the updater).
local function slot(parent, name, size)
  local s = CreateFrame("Button", name, parent)
  s:SetSize(size, size)
  s.icon = s:CreateTexture(nil, "ARTWORK")
  s.icon:SetAllPoints()
  s.border = s:CreateTexture(nil, "BACKGROUND")
  s.border:SetPoint("TOPLEFT", -1, 1); s.border:SetPoint("BOTTOMRIGHT", 1, -1)
  s.border:SetColorTexture(0.25, 0.25, 0.3, 1)
  s:RegisterForClicks("LeftButtonUp", "RightButtonUp")
  s:SetScript("OnLeave", function() GameTooltip:Hide() end)
  return s
end

local function text(parent, font)
  local f = parent:CreateFontString(nil, "OVERLAY", font or "GameFontHighlightSmall")
  f:SetJustifyH("LEFT")
  return f
end

local ROW = 56 -- a worn piece: its name, what its quality adds, and its Epic line on up to two

local function buildPane()
  local col = UI.blocks.column
  local p = CreateFrame("Frame", "DreamfoldGearPane", col, "BackdropTemplate")
  p:SetAllPoints(col)
  p:SetFrameLevel(col:GetFrameLevel() + 30)
  p:EnableMouse(true)
  backdrop(p)
  p.title = p:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
  p.title:SetPoint("TOP", 0, -10)
  p.title:SetText(L.gearTitle)

  -- Worn gear: a row per slot, then the empty trinket slot.
  p.worn = {}
  for i, s in ipairs(ns.Items.slots) do
    local row = slot(p, "DreamfoldGearWorn" .. i, 32)
    row:SetPoint("TOPLEFT", 12, -36 - (i - 1) * ROW)
    row.name = text(p, "GameFontNormalSmall")
    row.name:SetPoint("TOPLEFT", row, "TOPRIGHT", 8, -2)
    row.effect = text(p)
    row.effect:SetPoint("TOPLEFT", row.name, "BOTTOMLEFT", 0, -2)
    row.effect:SetPoint("RIGHT", p, "RIGHT", -10, 0)
    row.epic = text(p)
    row.epic:SetPoint("TOPLEFT", row.effect, "BOTTOMLEFT", 0, -1)
    row.epic:SetPoint("RIGHT", p, "RIGHT", -10, 0)
    row.slot = s
    row:SetScript("OnEnter", function(self)
      local g = game(); local item = g and g.run.gear[self.slot]
      if item then tipItem(self, item) end
    end)
    p.worn[i] = row
  end

  -- The trinket slot (D17, D204): empty until you find one.
  local tr = slot(p, "DreamfoldGearTrinket", 32)
  tr:SetPoint("TOPLEFT", 12, -36 - #ns.Items.slots * ROW)
  tr.icon:Hide()
  tr.name = text(p, "GameFontDisableSmall")
  tr.name:SetPoint("TOPLEFT", tr, "TOPRIGHT", 8, -2)
  tr.name:SetText(L.gearTrinket)
  tr.effect = text(p, "GameFontDisableSmall")
  tr.effect:SetPoint("TOPLEFT", tr.name, "BOTTOMLEFT", 0, -2)
  tr.effect:SetText(L.gearTrinketEmpty)
  tr.effect:SetPoint("RIGHT", p, "RIGHT", -10, 0)
  tr.epic = text(p)
  tr.epic:SetPoint("TOPLEFT", tr.effect, "BOTTOMLEFT", 0, -1)
  tr.epic:SetPoint("RIGHT", p, "RIGHT", -10, 0)
  tr:SetScript("OnEnter", function(self)
    local g = game(); local item = g and g.run.gear.trinket
    if item then tipItem(self, item) return end
    GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
    GameTooltip:AddLine(L.gearTrinket, 1, 1, 1)
    GameTooltip:AddLine(L.gearTrinketTip, 0.7, 0.7, 0.7, true)
    GameTooltip:Show()
  end)
  p.trinket = tr

  -- The bag: 6 slots in a row.
  p.bagLabel = text(p, "GameFontNormal")
  p.bagLabel:SetPoint("TOPLEFT", 12, -194)
  p.bag = {}
  for i = 1, E().bag do
    local b = slot(p, "DreamfoldGearBag" .. i, 28)
    b:SetPoint("TOPLEFT", 12 + (i - 1) * 33, -214)
    b.index = i
    b.plus = b:CreateFontString(nil, "OVERLAY", "GameFontGreenLarge") -- it merges with something you have
    b.plus:SetPoint("BOTTOMRIGHT", 1, -2)
    b.plus:SetText("+")
    b:SetScript("OnEnter", function(self)
      local g = game(); local item = g and g.run.bag[self.index]
      if not item then return end
      local right = g:VendorRoom() and L.gearSellWord:format(ns.Economy.SellPrice(item)) or L.gearDropWord
      local merge = Gear.MergeText(g.run, item, self.index)
      tipItem(self, item, L.gearBagTip:format(right) .. (merge and ("\n" .. L.gearMergeWord .. " " .. merge) or ""))
    end)
    b:SetScript("OnClick", function(self, mouse)
      local g = game(); if not g or not g.run.bag[self.index] then return end
      if mouse ~= "RightButton" and IsShiftKeyDown() then
        ns.Input.Safe(Gear.Do, "Merge", self.index)
      elseif mouse == "RightButton" then
        if g:VendorRoom() then ns.Input.Safe(Gear.Do, "Sell", self.index) else Gear.ConfirmDiscard(self.index) end
      else
        ns.Input.Safe(Gear.Do, "Equip", self.index)
      end
      GameTooltip:Hide()
    end)
    p.bag[i] = b
  end

  -- Reveries: a wrapping row of icons.
  p.revLabel = text(p, "GameFontNormal")
  p.revLabel:SetPoint("TOPLEFT", 12, -254)
  p.revLabel:SetText(L.gearReveries)
  p.none = text(p, "GameFontDisableSmall")
  p.none:SetPoint("TOPLEFT", 12, -274)
  p.none:SetText(L.gearNoReveries)
  p.revs = {}
  for i = 1, #ns.Reveries.order + 6 do -- and up to three passives, two relics and the Heart Ember, first
    local r = slot(p, "DreamfoldGearReverie" .. i, 28)
    r:SetPoint("TOPLEFT", 12 + ((i - 1) % 6) * 33, -274 - math.floor((i - 1) / 6) * 33)
    r:SetScript("OnEnter", function(self)
      if type(self.id) ~= "string" then return end
      if self.passive then Gear.TipPassive(self, self.id, self.passive, nil, nil, ns.runDB and ns.runDB.run)
      elseif self.relic then tipRelic(self, self.id) else tipReverie(self, self.id) end
    end)
    p.revs[i] = r
  end

  p.gold = text(p, "GameFontNormal")
  p.gold:SetPoint("BOTTOMLEFT", 12, 14)
  p.close = button(p, "DreamfoldGearClose", L.gearClose, 70, 22)
  p.close:SetPoint("BOTTOMRIGHT", -10, 10)
  p.close:SetScript("OnClick", function() Gear.open = false; Gear.Update() end)
  p:Hide()
  return p
end

local function buildFind()
  local p = CreateFrame("Frame", "DreamfoldFindPanel", UI.blocks.grid.overlay, "BackdropTemplate")
  p:SetSize(400, 164)
  p:SetPoint("CENTER", 0, 10)
  p:EnableMouse(true)
  backdrop(p)
  p.title = p:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
  p.title:SetPoint("TOP", 0, -10)
  p.item = slot(p, "DreamfoldFindIcon", 36)
  p.item:SetPoint("TOPLEFT", 16, -36)
  p.item:SetScript("OnEnter", function(self)
    local g = game(); local pend = g and g.run.pending
    if pend then tipItem(self, pend.item) end
  end)
  p.name = text(p, "GameFontNormal")
  p.name:SetPoint("TOPLEFT", p.item, "TOPRIGHT", 10, -1)
  p.effect = text(p)
  p.effect:SetPoint("TOPLEFT", p.name, "BOTTOMLEFT", 0, -3)
  p.effect:SetWidth(320)
  p.epic = text(p)
  p.epic:SetPoint("TOPLEFT", p.effect, "BOTTOMLEFT", 0, -3)
  p.epic:SetWidth(320)
  p.worn = text(p, "GameFontDisableSmall")
  p.worn:SetPoint("TOPLEFT", p.epic, "BOTTOMLEFT", 0, -3)
  p.equip = button(p, "DreamfoldFindEquip", L.findEquip, 84, 24)
  p.equip:SetPoint("BOTTOMLEFT", 14, 12)
  p.merge = button(p, "DreamfoldFindMerge", L.findMerge, 84, 24) -- shown only with a match
  p.merge:SetPoint("LEFT", p.equip, "RIGHT", 6, 0)
  p.merge:SetScript("OnClick", function() ns.Input.Safe(Gear.Do, "TakePending", "merge") end)
  p.merge:SetScript("OnEnter", function(self)
    local g = game(); local pend = g and g.run.pending
    local what = pend and Gear.MergeText(g.run, pend.item)
    if not what then return end
    GameTooltip:SetOwner(self, "ANCHOR_TOP"); GameTooltip:AddLine(what, 1, 1, 1, true); GameTooltip:Show()
  end)
  p.equip:SetScript("OnClick", function() ns.Input.Safe(Gear.Do, "TakePending", "equip") end)
  p.equip:SetScript("OnEnter", function(self)
    GameTooltip:SetOwner(self, "ANCHOR_TOP"); GameTooltip:AddLine(L.findEquipTip, 1, 1, 1, true); GameTooltip:Show()
  end)
  p.bag = button(p, "DreamfoldFindBag", "", 100, 24)
  p.bag:SetScript("OnClick", function() ns.Input.Safe(Gear.Do, "TakePending", "bag") end)
  p.leave = button(p, "DreamfoldFindLeave", L.findLeave, 84, 24)
  p.leave:SetPoint("BOTTOMRIGHT", -14, 12)
  p.bag:SetPoint("RIGHT", p.leave, "LEFT", -6, 0)
  p.leave:SetScript("OnClick", function() ns.Input.Safe(Gear.Do, "TakePending", "leave") end)
  p:Hide()
  return p
end

local function buildVendor()
  local p = CreateFrame("Frame", "DreamfoldVendorPanel", UI.blocks.grid.overlay, "BackdropTemplate")
  p:SetSize(400, 246)
  p:SetPoint("TOP", 0, -10)
  p:EnableMouse(true)
  backdrop(p)
  p.title = p:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
  p.title:SetPoint("TOPLEFT", 14, -10)
  p.title:SetText(L.vendorTitle)
  p.gold = text(p, "GameFontNormal")
  p.gold:SetPoint("TOPRIGHT", -14, -12)
  p.rows = {}
  for i = 1, 5 do
    local row = slot(p, "DreamfoldVendorIcon" .. i, 26)
    row:SetPoint("TOPLEFT", 14, -38 - (i - 1) * 32)
    row.index = i
    row.name = text(p, "GameFontNormalSmall")
    row.name:SetPoint("TOPLEFT", row, "TOPRIGHT", 8, -1)
    row.effect = text(p)
    row.effect:SetPoint("TOPLEFT", row.name, "BOTTOMLEFT", 0, -1)
    row.effect:SetWidth(250)
    row.buy = button(p, "DreamfoldVendorBuy" .. i, "", 64, 22)
    row.buy:SetPoint("RIGHT", p, "RIGHT", -14, 0)
    row.buy:SetPoint("TOP", row, "TOP", 0, -2)
    row.buy:SetScript("OnClick", function() ns.Input.Safe(Gear.Do, "Buy", i) end)
    row.buy:SetScript("OnEnter", function(self)
      local g = game(); if not g then return end
      local okB, why = g:CanBuy(i)
      if not okB and L.refusal[why] then
        GameTooltip:SetOwner(self, "ANCHOR_TOP"); GameTooltip:AddLine(L.refusal[why], 1, 0.3, 0.3, true); GameTooltip:Show()
      end
    end)
    row:SetScript("OnEnter", function(self)
      local g = game(); local room = g and g:VendorRoom()
      local e = room and g:Shop(room)[self.index]
      if e and e.kind == "item" then tipItem(self, e.item)
      elseif e and e.kind == "reverie" then tipReverie(self, e.id) end
    end)
    p.rows[i] = row
  end
  p.hint = text(p, "GameFontDisableSmall")
  p.hint:SetPoint("BOTTOMLEFT", 14, 16)
  p.hint:SetWidth(290)
  p.close = button(p, "DreamfoldVendorClose", L.vendorClose, 70, 22)
  p.close:SetPoint("BOTTOMRIGHT", -12, 10)
  p.close:SetScript("OnClick", function()
    local g = game(); Gear.vendorClosed = g and g:VendorRoom(); Gear.Update()
  end)
  p:Hide()
  return p
end

function Gear.Build()
  if Gear.built or not UI.blocks then return end
  Gear.pane = buildPane()
  Gear.poll = CreateFrame("Frame")
  Gear.poll:SetScript("OnUpdate", Gear.PollLoot)
  Gear.find = buildFind()
  Gear.vendor = buildVendor()
  -- A Gear icon on the bar, left of Eat (session 16; UI/Act.lua's FlowIcons places it).
  Gear.button = UI.IconButton(UI.blocks.bar, "DreamfoldGearButton", "bar.gear", "B")
  Gear.button:SetScript("OnClick", function() Gear.Toggle() end)
  Gear.button:SetScript("OnEnter", function(self)
    GameTooltip:SetOwner(self, "ANCHOR_TOP")
    GameTooltip:AddLine(L.gearButton, 1, 0.82, 0)
    GameTooltip:AddLine(L.gearButtonTip, 1, 1, 1, true)
    GameTooltip:Show()
  end)
  Gear.built = true
end

---------------------------------------------------------------------------
-- Updating
---------------------------------------------------------------------------

local function setItemSlot(s, item)
  s.icon:SetTexture(item and ns.Assets.Get(ns.Items.bases[item.base].icon) or nil)
  s.icon:SetShown(item ~= nil)
end

local function updatePane(run)
  local p = Gear.pane
  for _, row in ipairs(p.worn) do
    local item = run.gear[row.slot]
    setItemSlot(row, item)
    row.name:SetText(item and Gear.ShortName(item) or "")
    row.effect:SetText(item and (Gear.Grade(item) .. ": " .. Gear.ItemEffectShort(item)) or "")
    row.epic:SetText(item and Gear.EpicLine(item) or "")
  end
  local tr, trinket = p.trinket, run.gear.trinket
  setItemSlot(tr, trinket)
  tr.name:SetText(trinket and Gear.ItemName(trinket) or L.gearTrinket)
  tr.effect:SetText(trinket and ("|cffffffff" .. Gear.ItemEffectShort(trinket) .. "|r") or L.gearTrinketEmpty)
  tr.epic:SetText(trinket and Gear.EpicLine(trinket) or "")
  p.bagLabel:SetText(L.gearBag:format(#run.bag, E().bag))
  for i, b in ipairs(p.bag) do
    local item = run.bag[i]
    setItemSlot(b, item)
    b.plus:SetShown(item ~= nil and ns.Economy.Match(run, item, i) ~= nil)
  end
  local relics = {} -- gold edges, ahead of the Reveries
  for _, id in ipairs(run.relics or {}) do relics[#relics + 1] = id end
  if run.ember then relics[#relics + 1] = "ember" end
  local passives = Gear.Passives(run.spec, run.talents) -- first, with a steel edge (D225)
  p.revLabel:SetText(#passives > 0 and L.gearPassives or #relics > 0 and L.gearRelics or L.gearReveries)
  local np = #passives
  for i, r in ipairs(p.revs) do
    r.passive = i <= np and run.spec or false
    r.relic = not r.passive and i <= np + #relics
    local id = passives[i] or relics[i - np] or run.reveries[i - np - #relics]
    r.id = id
    r:SetShown(id ~= nil)
    if r.passive then r.border:SetColorTexture(0.6, 0.75, 0.85, 1)
    elseif r.relic then r.border:SetColorTexture(1, 0.82, 0, 1) else r.border:SetColorTexture(0.25, 0.25, 0.3, 1) end
    if id then
      r.icon:SetTexture(ns.Assets.Get(r.passive and Gear.PassiveIcon(id) or (r.relic and ns.Relics or ns.Reveries)[id].icon))
    end
  end
  p.none:SetShown(np + #relics + #run.reveries == 0)
  p.gold:SetText(L.vendorGold:format(run.gold or 0))
end

local function updateFind(run)
  local p, pend = Gear.find, run.pending
  local item = pend.item
  p.title:SetText(L.findTitle[pend.source] or L.findTitle.chest)
  setItemSlot(p.item, item)
  p.name:SetText(("%s  (%s)"):format(Gear.ItemName(item), Gear.Grade(item)))
  p.effect:SetText(Gear.ItemEffect(item))
  p.epic:SetText(Gear.EpicLine(item))
  p.merge:SetShown(ns.Economy.Match(run, item) ~= nil)
  local worn = run.gear[ns.Economy.Slot(item)]
  p.worn:SetText(worn and L.findWorn:format(("%s (%s)"):format(Gear.ItemName(worn), ns.Economy.IsTrinket(worn) and Gear.ItemEffectShort(worn) or Gear.ItemEffect(worn))) or "")
  p.bag:SetText(L.findBag:format(#run.bag, E().bag))
  if p.bag.SetEnabled then p.bag:SetEnabled(#run.bag < E().bag) end
end

local function updateVendor(g, run, room)
  local p = Gear.vendor
  p.gold:SetText(L.vendorGold:format(run.gold or 0))
  local stock = g:Shop(room)
  for i, row in ipairs(p.rows) do
    local e = stock[i]
    row:SetShown(e ~= nil); row.name:SetShown(e ~= nil); row.effect:SetShown(e ~= nil); row.buy:SetShown(e ~= nil)
    if e then
      if e.kind == "item" then
        setItemSlot(row, e.item)
        row.name:SetText(("%s  (%s)"):format(Gear.ItemName(e.item), Gear.Grade(e.item)))
        row.effect:SetText(ns.Economy.IsTrinket(e.item) and Gear.ItemEffectShort(e.item) or Gear.ItemEffect(e.item))
      elseif e.kind == "reverie" then
        row.icon:SetTexture(ns.Assets.Get(ns.Reveries[e.id].icon)); row.icon:Show()
        row.name:SetText(("%s  (%s %s)"):format(Gear.ReverieName(e.id), Gear.ReverieRarity(e.id), L.vendorReverie))
        row.effect:SetText(Gear.ReverieDesc(e.id))
      else
        row.icon:SetTexture(ns.Assets.Get("icon.ration")); row.icon:Show()
        row.name:SetText(L.vendorRation:format(#run.rations, ns.Balance.run.ration.cap))
        row.effect:SetText(L.eatTip:format(ns.State.RationHeal(run, "normal")))
      end
      row.buy:SetText(e.sold and L.vendorSold or L.vendorBuy:format(e.price))
      if row.buy.SetEnabled then row.buy:SetEnabled((g:CanBuy(i)) and true or false) end
    end
  end
  p.hint:SetText(L.vendorHint:format(math.floor(E().sellShare * 100 + 0.5)))
end

-- Re-reads the run: the pane, the found-item card and the vendor.
function Gear.Update()
  Gear.Build()
  if not Gear.built then return end
  local g = game()
  local run = g and g.run
  local inFight = g ~= nil and (g:Fight() ~= nil or (ns.Fight and ns.Fight.IsPlaying()))
  Gear.button:SetShown(run ~= nil)
  if ns.Act and ns.Act.FlowIcons then ns.Act.FlowIcons() end
  local calm = run and not inFight and not run.dead
  local room = calm and not run.pending and not run.offer and g:VendorRoom() or nil
  if room ~= Gear.vendorClosed then Gear.vendorClosed = nil end
  local shop = room ~= nil and Gear.vendorClosed == nil
  -- A shop opens your bag with it, and closes it again when it goes if it opened it (session 18).
  if shop and not Gear.shopShown and not Gear.open then Gear.open, Gear.autoOpened = true, true
  elseif not shop and Gear.shopShown and Gear.autoOpened then Gear.open, Gear.autoOpened = false, nil end
  Gear.shopShown = shop
  local paneOn = Gear.open and run ~= nil
  Gear.pane:SetShown(paneOn and true or false)
  if paneOn then updatePane(run) end

  local finding = calm and run.pending ~= nil and not run.offer
  Gear.find:SetShown(finding and true or false)
  if finding then updateFind(run) end

  Gear.vendor:SetShown(shop)
  if shop then updateVendor(g, run, room) end
end

table.insert(UI.showHooks, function()
  Gear.Build()
  Gear.Update()
end)
