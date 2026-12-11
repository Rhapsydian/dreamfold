-- Between fights in act 1 (M4 session 08, D93): the run's status line, the Eat / Camp /
-- Conjure buttons, the rest site's choice, the boss door and the win. The commands live in
-- Game/State.lua; this file only shows them and sends them.
--
--   FLOOR MAP block:  Floor 2/3 · Rations 2/3 (1 conjured)
--   bar (exploring):                                  [Eat] [Camp] [Conjure]
--   grid overlay at the rest site:   Rest site — [Rest +24 HP] [Forage +1 ration]
--                                   [Weapon to Uncommon: +1 dmg] [Armor to Uncommon: +6 HP]
--   grid overlay at the boss door:   The boss door — [Enter]
--   grid overlay after the boss:     The Heart of the Vault breaks — [End the run]

local ADDON, ns = ...
local L = ns.L
local UI = ns.UI

local Act = {}
ns.Act = Act

local function game() return ns.Explore.GetGame() end

local function tip(owner, lines)
  GameTooltip:SetOwner(owner, "ANCHOR_TOP")
  for i, line in ipairs(lines) do
    if i == 1 then GameTooltip:AddLine(line, 1, 1, 1, true) else GameTooltip:AddLine(line, 1, 0.3, 0.3, true) end
  end
  GameTooltip:Show()
end

---------------------------------------------------------------------------
-- Commands
---------------------------------------------------------------------------

local function refresh()
  if ns.FightPanels then ns.FightPanels.Update() end -- YOU's HP, then Act.Update
  Act.Update()
end

-- Sends one between-fight command (State:Eat, :Camp, :Conjure) and logs the result.
function Act.Do(name)
  local g = game()
  if not g then return false end
  local okDo, result = g[name](g)
  if not okDo then
    UI.Log(L.refusal[result] or tostring(result))
    refresh()
    return false
  end
  for _, e in ipairs(result) do
    if e.type == "ate" then
      UI.Log((e.kind == "conjured" and L.logAteConj or L.logAte):format(e.amount))
    elseif e.type == "camped" then UI.Log(L.logCamped:format(e.shield))
    elseif e.type == "conjured" then UI.Log(L.logConjured)
    end
  end
  refresh()
  return true
end

function Act.Rest(choice, slot)
  local g = game()
  if not g then return false end
  local okDo, result = g:RestChoice(choice, slot)
  if not okDo then
    if L.refusal[result] then UI.Log(L.refusal[result]) end
    refresh()
    return false
  end
  for _, e in ipairs(result) do
    if e.type == "rested" then UI.Log(L.logRested:format(e.amount))
    elseif e.type == "foraged" then UI.Log(e.full and L.logForagedFull or L.logForaged)
    elseif ns.Gear then ns.Gear.LogOne(e) -- tempered
    end
  end
  refresh()
  return true
end

---------------------------------------------------------------------------
-- Building
---------------------------------------------------------------------------

local function button(parent, name, text, w, h)
  local b = CreateFrame("Button", name, parent, "UIPanelButtonTemplate")
  b:SetSize(w, h)
  b:SetText(text)
  b:SetScript("OnLeave", function() GameTooltip:Hide() end)
  return b
end

-- What tempering a worn piece would do (session 14): the button's text, and the tooltip's
-- lines (the item, the quality step in rarity colors, the stat change). nil text = no piece.
function Act.TemperInfo(run, slot)
  local item = run and run.gear and run.gear[slot]
  if not item then return nil end
  local G, Q = ns.Gear, ns.Balance.economy.quality
  local slotName = L.slotNames[slot] or slot
  if item.q >= ns.Balance.economy.maxQuality then
    return L.restTemperMax:format(slotName, G.QualityName(item.q)), false,
      { G.ItemName(item), L.refusal.maxed }
  end
  local now, nxt = Q[item.q], Q[item.q + 1]
  local gain, lines
  lines = { G.ItemName(item), L.restTemperStep:format(G.QualityName(item.q), G.QualityName(item.q + 1)) }
  if slot == "weapon" then
    gain = L.restTemperDmg:format(nxt.damage - now.damage)
    lines[3] = L.restTemperDmgTip:format(now.damage, nxt.damage)
  else
    gain = L.restTemperHp:format(nxt.hp - now.hp)
    lines[3] = L.restTemperHpTip:format(now.hp, nxt.hp)
    lines[4] = L.restTemperHeal:format(nxt.hp - now.hp)
  end
  return L.restTemper:format(slotName, G.QualityName(item.q + 1), gain), true, lines
end

-- A small panel in the middle of the grid, above the floor.
local function panel(title, text)
  local p = CreateFrame("Frame", nil, UI.blocks.grid.overlay, "BackdropTemplate")
  p:SetSize(360, 120)
  p:SetPoint("CENTER", 0, 10)
  if p.SetBackdrop then
    p:SetBackdrop({
      bgFile = ns.Assets.Get("frame.panel.bg"), edgeFile = ns.Assets.Get("frame.panel.border"),
      tile = true, tileSize = 16, edgeSize = 12, insets = { left = 3, right = 3, top = 3, bottom = 3 },
    })
    p:SetBackdropColor(0.05, 0.05, 0.09, 0.95)
    p:SetBackdropBorderColor(0.6, 0.55, 0.45, 0.9)
  end
  p.title = p:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
  p.title:SetPoint("TOP", 0, -12)
  p.title:SetText(title)
  p.text = p:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
  p.text:SetPoint("TOP", p.title, "BOTTOM", 0, -8)
  p.text:SetWidth(330)
  p.text:SetText(text)
  p:Hide()
  return p
end

function Act.Build()
  if Act.built or not UI.blocks then return end
  local bar = UI.blocks.bar

  -- Eat / Camp / Conjure: top right of the bar, where End Turn sits during fights.
  Act.conjure = button(bar, "DreamfoldConjure", L.conjure, 80, 22)
  Act.conjure:SetPoint("TOPRIGHT", -10, -8)
  Act.camp = button(bar, "DreamfoldCamp", L.camp, 80, 22)
  Act.camp:SetPoint("RIGHT", Act.conjure, "LEFT", -6, 0)
  Act.eat = button(bar, "DreamfoldEat", L.eat, 80, 22)
  Act.eat:SetPoint("RIGHT", Act.camp, "LEFT", -6, 0)

  Act.eat:SetScript("OnClick", function() ns.Input.Safe(Act.Do, "Eat") end)
  Act.camp:SetScript("OnClick", function() ns.Input.Safe(Act.Do, "Camp") end)
  Act.conjure:SetScript("OnClick", function() ns.Input.Safe(Act.Do, "Conjure") end)

  Act.eat:SetScript("OnEnter", function(self)
    local g = game(); if not g then return end
    local _, kind = g:NextRation()
    local heal = ns.State.RationHeal(g.run, kind or "normal")
    local lines = { (kind == "conjured" and L.eatTipConj or L.eatTip):format(heal) }
    local okE, why = g:CanEat()
    if not okE then lines[2] = L.refusal[why] end
    tip(self, lines)
  end)
  Act.camp:SetScript("OnEnter", function(self)
    local g = game(); if not g then return end
    local lines = { L.campTip:format(ns.State.WarmGlow(g.run)) }
    local okC, why = g:CanCamp()
    if not okC then lines[2] = L.refusal[why] end
    tip(self, lines)
  end)
  Act.conjure:SetScript("OnEnter", function(self)
    local g = game(); if not g then return end
    local lines = { L.conjureTip:format(ns.State.RationHeal(g.run, "conjured")) }
    local okC, why = g:CanConjure()
    if not okC then lines[2] = L.refusal[why] end
    tip(self, lines)
  end)

  -- The rest site (D40).
  Act.restPanel = panel(L.restTitle, L.restText)
  Act.restPanel:SetSize(440, 150)
  Act.rest = button(Act.restPanel, "DreamfoldRestRest", "", 205, 26)
  Act.rest:SetPoint("BOTTOMRIGHT", Act.restPanel, "BOTTOM", -6, 46)
  Act.rest:SetScript("OnClick", function() ns.Input.Safe(Act.Rest, "rest") end)
  Act.rest:SetScript("OnEnter", function(self)
    local g = game(); if g then tip(self, { L.restRestTip:format(ns.State.RestHeal(g.run)) }) end
  end)
  Act.forage = button(Act.restPanel, "DreamfoldRestForage", "", 205, 26)
  Act.forage:SetPoint("BOTTOMLEFT", Act.restPanel, "BOTTOM", 6, 46)
  Act.forage:SetScript("OnClick", function() ns.Input.Safe(Act.Rest, "forage") end)
  Act.forage:SetScript("OnEnter", function(self) tip(self, { L.restForageTip }) end)
  -- Temper (session 13, D143): one button per worn piece.
  Act.temper = {}
  for i, slot in ipairs({ "weapon", "armor" }) do
    local b = button(Act.restPanel, "DreamfoldRestTemper" .. i, "", 205, 26)
    if i == 1 then b:SetPoint("BOTTOMRIGHT", Act.restPanel, "BOTTOM", -6, 14)
    else b:SetPoint("BOTTOMLEFT", Act.restPanel, "BOTTOM", 6, 14) end
    b.slot = slot
    b:SetScript("OnClick", function(self) ns.Input.Safe(Act.Rest, "temper", self.slot) end)
    b:SetScript("OnEnter", function(self)
      local g = game()
      local text, _, lines = Act.TemperInfo(g and g.run, self.slot)
      if not text then return end
      GameTooltip:SetOwner(self, "ANCHOR_TOP")
      for n, line in ipairs(lines) do
        if n <= 2 then GameTooltip:AddLine(line, 1, 1, 1, true) else GameTooltip:AddLine(line, 0.6, 0.8, 1, true) end
      end
      GameTooltip:Show()
    end)
    Act.temper[i] = b
  end

  -- The boss door, and the panel after the boss falls (session 11).
  Act.doorPanel = panel(L.bossDoorTitle, L.bossDoorText)
  Act.enterBoss = button(Act.doorPanel, "DreamfoldBossDoorEnter", L.bossDoorEnter, 160, 26)
  Act.enterBoss:SetPoint("BOTTOM", 0, 14)
  Act.enterBoss:SetScript("OnClick", function() ns.Input.Safe(ns.Explore.EnterBoss) end)
  Act.wonPanel = panel(L.actWonTitle, "")
  Act.endRun = button(Act.wonPanel, "DreamfoldActWonEnd", L.actWonEnd, 160, 26)
  Act.endRun:SetPoint("BOTTOM", 0, 14)
  Act.endRun:SetScript("OnClick", function() ns.Input.Safe(ns.Explore.EndWonRun) end)

  Act.built = true
  Act.Update()
end

---------------------------------------------------------------------------
-- Updating
---------------------------------------------------------------------------

local function enable(b, on)
  if b.SetEnabled then b:SetEnabled(on and true or false) end
end

-- Re-reads the run: the status line, which buttons show and work, and the overlays.
function Act.Update()
  if not Act.built then return end
  local g = game()
  local run = g and g.run
  -- The blow that ends a fight is still playing: not yet time for buttons or panels.
  local inFight = g ~= nil and (g:Fight() ~= nil or ns.Fight.IsPlaying())
  local cap = ns.Balance.run.ration.cap

  local status = UI.blocks.map.status
  local setText = status.SetText
  if run then -- gold leads the line (session 13)
    local gold = L.goldPrefix:format(run.gold or 0)
    status = { SetText = function(_, t) setText(UI.blocks.map.status, gold .. t) end }
  end
  if not run then
    status:SetText(L.goldRationsNone)
  else
    local n, conj = #run.rations, 0
    for _, kind in ipairs(run.rations) do if kind == "conjured" then conj = conj + 1 end end
    if run.stage == "rest" then
      status:SetText(L.actStatusRest:format(n, cap))
    elseif run.stage == "bossDoor" then
      status:SetText(L.actStatusDoor:format(n, cap))
    elseif run.stage == "boss" or run.stage == "won" then
      status:SetText(L.actStatusBoss:format(n, cap))
    elseif conj > 0 then
      status:SetText(L.actStatusConj:format(run.floorIndex, ns.Balance.run.floorsPerAct, n, cap, conj))
    else
      status:SetText(L.actStatus:format(run.floorIndex, ns.Balance.run.floorsPerAct, n, cap))
    end
  end

  local showButtons = run ~= nil and not inFight and not run.dead and run.stage ~= "won"
  Act.eat:SetShown(showButtons)
  Act.camp:SetShown(showButtons and run.stage == "floor")
  Act.conjure:SetShown(showButtons and ns.State.CONJURE[run.spec or "frost"] == true)
  if showButtons then
    enable(Act.eat, (g:CanEat()))
    enable(Act.camp, (g:CanCamp()))
    enable(Act.conjure, (g:CanConjure()))
  end

  local stage = run and not inFight and run.stage
  local picking = ns.TalentsUI and ns.TalentsUI.Update() -- a due talent's cards come first
  if picking then stage = "talent" end
  if run and (run.pending or run.offer) then stage = "economy" end -- a find or a Reverie pick first
  Act.restPanel:SetShown(stage == "rest")
  Act.doorPanel:SetShown(stage == "bossDoor")
  Act.wonPanel:SetShown(stage == "won")
  if stage == "won" then
    Act.wonPanel.text:SetText(L.actWonText:format(run.bossRounds or 0, run.hp, ns.State.MaxHp(run)))
  end
  if stage == "rest" then
    Act.rest:SetText(L.restRest:format(ns.State.RestHeal(run)))
    Act.forage:SetText(#run.rations >= cap and L.restForageFull or L.restForage)
    for _, b in ipairs(Act.temper) do
      local text, can = Act.TemperInfo(run, b.slot)
      b:SetShown(text ~= nil)
      if text then
        b:SetText(text)
        enable(b, can)
      end
    end
  end
  if ns.Gear then ns.Gear.Update() end
end

table.insert(UI.showHooks, function()
  Act.Build()
  Act.Update()
end)
