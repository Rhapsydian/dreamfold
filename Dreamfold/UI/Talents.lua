-- The talent pick (session 12, D30): when a tier is due (State:DueTier) its cards cover the
-- grid until you pick one. T1 after floor 1; T2 at the rest site, before Rest / Forage.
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

-- A talent card's text: its numbers from Data/Balance.lua.
function Talents.Desc(id)
  local B, d = ns.Balance, L.talentDesc[id] or ""
  if id == "iceshards" then
    local t = B.talents.iceshards
    return d:format(math.floor(B.abilities.frostbolt.damage * t.share + 0.5), t.chill)
  elseif id == "arcticreach" then
    local r, base = B.talents.arcticreach.range, B.abilities.frostbolt.range
    return d:format(r, base, base + r)
  elseif id == "coneofcold" then
    local a = B.abilities.coneofcold
    return d:format(a.damage, a.chill, a.cooldown)
  elseif id == "icebarrier" then
    local a = B.abilities.icebarrier
    return d:format(a.shield, a.cooldown)
  end
  return d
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
  if c.SetBackdrop then
    c:SetBackdrop({
      bgFile = ns.Assets.Get("frame.panel.bg"), edgeFile = ns.Assets.Get("frame.panel.border"),
      tile = true, tileSize = 16, edgeSize = 10, insets = { left = 2, right = 2, top = 2, bottom = 2 },
    })
    c:SetBackdropColor(0.08, 0.1, 0.16, 0.95)
  end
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
    if type(self.reverieId) == "string" then ns.Input.Safe(ns.Gear.PickReverie, self.reverieId)
    elseif self.talentId and self.available then ns.Input.Safe(Talents.Pick, self.talentId) end
  end)
  c:SetScript("OnEnter", function(self)
    if self.available and self.SetBackdropBorderColor then self:SetBackdropBorderColor(0.4, 0.75, 1, 1) end
  end)
  c:SetScript("OnLeave", function(self)
    if self.SetBackdropBorderColor then self:SetBackdropBorderColor(0.6, 0.55, 0.45, 0.9) end
  end)
  return c
end

function Talents.Build()
  if Talents.built or not UI.blocks then return end
  local p = CreateFrame("Frame", "DreamfoldTalentPanel", UI.blocks.grid.overlay, "BackdropTemplate")
  p:SetSize(3 * CARD_W + 4 * GAP + 20, CARD_H + 90)
  p:SetPoint("CENTER", 0, 10)
  if p.SetBackdrop then
    p:SetBackdrop({
      bgFile = ns.Assets.Get("frame.panel.bg"), edgeFile = ns.Assets.Get("frame.panel.border"),
      tile = true, tileSize = 16, edgeSize = 12, insets = { left = 3, right = 3, top = 3, bottom = 3 },
    })
    p:SetBackdropColor(0.05, 0.05, 0.09, 0.95)
    p:SetBackdropBorderColor(0.6, 0.55, 0.45, 0.9)
  end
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
  if offer then return Talents.ShowOffer(offer) end
  if not tier then return false end
  Talents.panel.hint:SetText(L.talentHint)
  Talents.panel.title:SetText(L.talentTitle .. " — " .. (L.talentTier[tier] or tostring(tier)))
  local opts = ns.State.TalentOptions(run, tier)
  for i, c in ipairs(Talents.cards) do
    local o = opts[i]
    c:SetShown(o ~= nil)
    if o then
      c.talentId, c.available, c.reverieId = o.id, o.available, nil
      c.icon:SetTexture(ns.Assets.Get("talent." .. o.id))
      c.icon:SetDesaturated(not o.available)
      c.name:SetText(L.talentNames[o.id] or o.id)
      c.text:SetText(o.available and Talents.Desc(o.id) or (L.talentLocked .. "\n" .. Talents.Desc(o.id)))
      c:SetAlpha(o.available and 1 or 0.55)
      if c.SetEnabled then c:SetEnabled(o.available) end
    end
  end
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
      c.reverieId, c.talentId, c.available = id, nil, true
      c.icon:SetTexture(ns.Assets.Get(ns.Reveries[id].icon))
      c.icon:SetDesaturated(false)
      c.name:SetText(ns.Gear.ReverieName(id))
      c.text:SetText(ns.Gear.ReverieRarity(id) .. "\n" .. ns.Gear.ReverieDesc(id))
      c:SetAlpha(1)
      if c.SetEnabled then c:SetEnabled(true) end
    end
  end
  return true
end
