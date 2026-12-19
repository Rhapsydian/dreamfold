-- The talent pick (session 12, D30): when a tier is due (State:DueTier) its cards cover the
-- grid until you pick one. Two an act, as you arrive on its floors 2 and 3 (D244).
-- The command lives in Game/State.lua (PickTalent); this file only shows it and sends it.
--
--   ┌──────────── Choose a talent — Tier 1: sharpen a spell ────────────┐
--   │  [icon]          [icon]          [icon, greyed]                    │
--   │  Ice Shards      Arctic Reach    Winter's Chill                    │
--   │  Frostbolt also  +1 range to     Locked                            │
--   │  hits ...        Frostbolt ...   Unlocked by mastery (later).      │
--   │        Click a card to choose. It's yours for the whole run.       │
--   └────────────────────────────────────────────────────────────────────┘

local ADDON, ns = ...
local L = ns.L
local UI = ns.UI

local Talents = {}
ns.TalentsUI = Talents -- ns.Talents is the talent data (Data/Specs)

local CARD_W, CARD_H, GAP = 150, 170, 10

local function game() return ns.Explore.GetGame() end

-- A talent card's text: its numbers from Data/Balance.lua, one formatter per talent (any spec).
local function ordinal(n)
  local t = n % 100
  if t >= 11 and t <= 13 then return "th" end
  return ({ "st", "nd", "rd" })[n % 10] or "th"
end
Talents.Ordinal = ordinal
local DESC_ARGS = {
  iceshards = function(B)
    local t = B.talents.iceshards
    return math.floor(B.abilities.frostbolt.damage * t.share + 0.5), t.chill
  end,
  arcticreach = function(B)
    local r, base = B.talents.arcticreach.range, B.abilities.frostbolt.range
    return r, base, base + r, B.talents.arcticreach.rangeWeapon
  end,
  coneofcold = function(B) local a = B.abilities.coneofcold; return a.damage, a.chill, a.cooldown end,
  icebarrier = function(B) local a = B.abilities.icebarrier; return a.shield, a.cooldown end,
  rend = function(B) return B.talents.rend.damage, B.talents.rend.turns end,
  weaponmaster = function(B)
    local w = B.talents.weaponmaster
    return w.axe, w.every, ordinal(w.every)
  end,
  hamstring = function(B) local a = B.abilities.hamstring; return a.damage, a.slow, a.cost end,
  sweepingstrikes = function(B) local a = B.abilities.sweepingstrikes; return a.cost, a.cooldown end,
  fingersoffrost = function(B) local n = B.talents.fingersoffrost.every; return n, ordinal(n) end,
  bloodthrill = function(B) local n = B.talents.bloodthrill.every; return n, ordinal(n) end,
  coldcalculation = function(B) local t = B.talents.coldcalculation; return t.cooldown, t.chill, t.range end,
  icyveins = function(B) local a = B.abilities.icyveins; return a.turns, a.chill, B.abilities.frostbolt.chill end,
  blizzard = function(B) local a = B.abilities.blizzard; return a.damage, a.chill, a.cost, a.cooldown end,
  execute = function(B) local a = B.abilities.execute; return math.floor(a.below * 100 + 0.5), a.damage, a.perRage end,
  recklessness = function(B)
    local a = B.abilities.recklessness
    return a.turns, math.floor(a.deal * 100 + 0.5), math.floor(a.taken * 100 + 0.5)
  end,
  brainfreeze = function() end,
  dreamrime = function(B) local t = B.talents.dreamrime; return t.damage, t.max end,
  angermanagement = function(B) local t = B.talents.angermanagement; return t.rage, t.max end,
  deepwounds = function(B) local t = B.talents.deepwounds; return math.floor(t.share * 100 + 0.5), t.turns end,
  lastingveins = function(B) return B.talents.lastingveins.turns, B.abilities.icyveins.turns end,
  lastingrecklessness = function(B) return B.talents.lastingrecklessness.turns, B.abilities.recklessness.turns end,
  deepfreeze = function(B) return B.novaResolveChill end,
  movingstorm = function(B) local t = B.talents.movingstorm; return t.strikes, t.drift end,
  arcticmastery = function(B) local d = B.abilities.icelance.damage; return d + B.talents.arcticmastery.damage, d end,
  armsmastery = function(B) return math.floor(B.talents.armsmastery.share * 100 + 0.5) end,
  suddendeath = function(B) return math.floor(B.talents.suddendeath.below * 100 + 0.5), math.floor(B.abilities.execute.below * 100 + 0.5) end,
  recklessabandon = function(B) return B.talents.recklessabandon.cost, B.abilities.mortalstrike.cost end,
  tacticalmastery = function(B) local t = B.talents.tacticalmastery; return t.cooldown, t.rage end,
}
function Talents.Desc(id)
  local d, args = L.talentDesc[id] or "", DESC_ARGS[id]
  if args then return d:format(args(ns.Balance)) end
  return d
end

-- What a talent that counts your Reveries (T5) is worth with n of them, in words; nil for the others.
function Talents.ReverieLine(id, n)
  local t = id and L.talentReveries[id] and ns.Balance.talents[id]
  return t and L.talentReveries[id]:format(n, math.min(t.max, n * (t.damage or t.rage))) or nil
end

-- A card's text: the description, what it's worth now if it counts Reveries, and a warning on a trinket talent while none is worn (session 25).
function Talents.CardText(id, run)
  local t = ns.Talents[id]
  local text = Talents.Desc(id)
  local now = Talents.ReverieLine(id, #(run and run.reveries or {}))
  if now then text = text .. "\n\n|cff99d9ff" .. now .. "|r" end
  if t and t.trinket and not (run and run.gear and run.gear.trinket) then
    text = text .. "\n\n|cffff4d4d" .. L.talentNoTrinket .. "|r"
  end
  return text
end

-- Picks talent id for the tier that's due, and logs it.
function Talents.Pick(id)
  local g = game()
  if not g then return false end
  local okPick, result = g:PickTalent(id)
  if not okPick then
    UI.Log(L.refusal[result] or tostring(result))
  else
    UI.Log(L.logTalentPicked:format(L.talentNames[id] or id))
  end
  if ns.FightPanels then ns.FightPanels.Update() end -- a talent may teach an ability: the bar
  if ns.Act then ns.Act.Update() end
  if ns.Explore.UpdateLocation then ns.Explore.UpdateLocation() end
  return okPick
end

---------------------------------------------------------------------------
-- Building
---------------------------------------------------------------------------

local function card(parent, index)
  local c = CreateFrame("Button", "DreamfoldTalentCard" .. index, parent, "BackdropTemplate")
  c:SetSize(CARD_W, CARD_H)
  UI.Skin(c, "card")
  c.icon = c:CreateTexture(nil, "ARTWORK")
  c.icon:SetSize(36, 36)
  c.icon:SetPoint("TOP", 0, -10)
  c.name = c:CreateFontString(nil, "OVERLAY", "GameFontNormal")
  c.name:SetPoint("TOP", c.icon, "BOTTOM", 0, -6)
  c.name:SetWidth(CARD_W - 12)
  c.text = c:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
  c.text:SetPoint("TOP", c.name, "BOTTOM", 0, -4)
  c.text:SetWidth(CARD_W - 16)
  c:SetScript("OnClick", function(self)
    if type(self.relicId) == "string" then ns.Input.Safe(ns.Gear.PickRelic, self.relicId)
    elseif type(self.reverieId) == "string" then ns.Input.Safe(ns.Gear.PickReverie, self.reverieId)
    elseif self.talentId and self.available then ns.Input.Safe(Talents.Pick, self.talentId) end
  end)
  c:SetScript("OnEnter", function(self)
    if self.available then UI.SkinHover(self, true) end
  end)
  c:SetScript("OnLeave", function(self)
    UI.SkinHover(self, false)
  end)
  return c
end

-- The cards grow to fit the longest text on show (session 23: Narrow Escape ran past its card),
-- all to the same height, and the panel with them. Never smaller than CARD_H.
function Talents.Fit()
  local p, h = Talents.panel, CARD_H
  for _, c in ipairs(Talents.cards) do
    if c:IsShown() then
      local nh, th = c.name:GetStringHeight(), c.text:GetStringHeight()
      if type(nh) == "number" and type(th) == "number" then h = math.max(h, math.ceil(10 + 36 + 6 + nh + 4 + th + 14)) end
    end
  end
  for _, c in ipairs(Talents.cards) do c:SetHeight(h) end
  p:SetHeight(h + 90)
  Talents.cardHeight = h
end

function Talents.Build()
  if Talents.built or not UI.blocks then return end
  local p = CreateFrame("Frame", "DreamfoldTalentPanel", UI.blocks.grid.overlay, "BackdropTemplate")
  p:SetSize(3 * CARD_W + 4 * GAP + 20, CARD_H + 90)
  p:SetPoint("CENTER", 0, 10)
  UI.Skin(p, "panel", 0.95)
  p:EnableMouse(true) -- clicks don't fall through to the floor beneath
  p.title = p:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
  p.title:SetPoint("TOP", 0, -12)
  p.hint = p:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
  p.hint:SetPoint("BOTTOM", 0, 12)
  p.hint:SetText(L.talentHint)
  Talents.cards = {}
  for i = 1, 3 do
    local c = card(p, i)
    c:SetPoint("TOPLEFT", 20 + (i - 1) * (CARD_W + GAP) + GAP / 2, -40)
    Talents.cards[i] = c
  end
  p.leave = CreateFrame("Button", "DreamfoldRelicLeave", p, "UIPanelButtonTemplate") -- a Heart's relics only
  p.leave:SetSize(170, 24)
  p.leave:SetPoint("BOTTOM", 0, 10)
  p.leave:SetScript("OnClick", function() ns.Input.Safe(ns.Gear.Do, "LeaveRelics") end)
  p:Hide()
  Talents.panel = p
  Talents.built = true
end

---------------------------------------------------------------------------
-- Updating
---------------------------------------------------------------------------

-- Shows the due tier's cards, or hides them. Returns true while a pick is on screen.
function Talents.Update()
  Talents.Build()
  if not Talents.built then return false end
  local g = game()
  local run = g and g.run
  local busy = not run or run.dead or g:Fight() ~= nil or ns.Fight.IsPlaying()
  local tier = not busy and g:DueTier() or nil
  local offer = not busy and not tier and run.offer or nil
  Talents.panel:SetShown(tier ~= nil or offer ~= nil)
  Talents.panel.leave:SetShown(offer ~= nil and offer.relics == true)
  Talents.panel.hint:SetShown(not (offer and offer.relics))
  if offer and offer.relics then return Talents.ShowRelics(offer) end
  if offer then return Talents.ShowOffer(offer) end
  if not tier then return false end
  Talents.panel.hint:SetText(L.talentHint)
  Talents.panel.title:SetText(L.talentTitle .. " — " .. (L.talentTier[tier] or tostring(tier)))
  local opts = ns.State.TalentOptions(run, tier)
  for i, c in ipairs(Talents.cards) do
    local o = opts[i]
    c:SetShown(o ~= nil)
    if o then
      c.talentId, c.available, c.reverieId, c.relicId = o.id, o.available, nil, nil
      c.icon:SetTexture(ns.Assets.Get("talent." .. o.id))
      c.icon:SetDesaturated(not o.available)
      c.name:SetText(L.talentNames[o.id] or o.id)
      c.text:SetText(o.available and Talents.CardText(o.id, run) or (L.talentLocked .. "\n" .. Talents.Desc(o.id)))
      c:SetAlpha(o.available and 1 or 0.55)
      if c.SetEnabled then c:SetEnabled(o.available) end
    end
  end
  Talents.Fit()
  return true
end

-- A Reverie pick (session 13): the same cards, one per offered Reverie, rarity under the name.
function Talents.ShowOffer(offer)
  local p = Talents.panel
  p.title:SetText(L.reverieTitle)
  p.hint:SetText(L.reverieHint)
  for i, c in ipairs(Talents.cards) do
    local id = offer.ids[i]
    c:SetShown(id ~= nil)
    if id then
      c.reverieId, c.relicId, c.talentId, c.available = id, nil, nil, true
      c.icon:SetTexture(ns.Assets.Get(ns.Reveries[id].icon))
      c.icon:SetDesaturated(false)
      c.name:SetText(ns.Gear.ReverieName(id))
      c.text:SetText(ns.Gear.ReverieRarity(id) .. "\n" .. ns.Gear.ReverieDesc(id))
      c:SetAlpha(1)
      if c.SetEnabled then c:SetEnabled(true) end
    end
  end
  Talents.Fit()
  return true
end

-- A Heart's boss relics (session 22, D205): what each gives in white, what it takes in red. A button
-- leaves them all for gold.
function Talents.ShowRelics(offer)
  local p = Talents.panel
  p.title:SetText(L.relicTitle)
  p.leave:SetText(L.relicLeave:format(ns.Balance.economy.relicLeave))
  for i, c in ipairs(Talents.cards) do
    local id = offer.ids[i]
    c:SetShown(id ~= nil)
    if id then
      local gain, cost = ns.Gear.RelicText(id)
      c.relicId, c.reverieId, c.talentId, c.available = id, nil, nil, true
      c.icon:SetTexture(ns.Assets.Get(ns.Relics[id].icon))
      c.icon:SetDesaturated(false)
      c.name:SetText(L.relicNames[id])
      c.text:SetText(cost and (gain .. "\n\n|cffff4d4d" .. cost .. "|r") or (gain .. "\n\n" .. L.relicEmberKind .. "."))
      c:SetAlpha(1)
      if c.SetEnabled then c:SetEnabled(true) end
    end
  end
  Talents.Fit()
  return true
end
