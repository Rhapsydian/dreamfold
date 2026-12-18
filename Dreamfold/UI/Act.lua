-- Between fights in act 1 (M4 session 08, D93): the run's status line, the Eat / Camp /
-- Conjure buttons, the rest site's choice, the boss door and the win. The commands live in
-- Game/State.lua; this file only shows them and sends them.
--
--   FLOOR MAP block:  Floor 2/3 · Rations 2/3 (1 conjured)
--   bar (exploring):                                  [Eat] [Camp] [Conjure]
--   grid overlay at the rest site:   Rest site, two rows of cards (a third Temper with a trinket):
--                                      [Rest]                  [Forage]
--                                      [Temper Dreamwood Staff] [Temper Initiate's Robe]
--   grid overlay at the boss door:   The boss door — [Enter]
--   after the boss: the run's summary (UI/Summary.lua)

local ADDON, ns = ...
local L = ns.L
local UI = ns.UI

local Act = {}
ns.Act = Act

local function game() return ns.Explore.GetGame() end

local function tip(owner, lines, title)
  GameTooltip:SetOwner(owner, "ANCHOR_TOP")
  if title then GameTooltip:AddLine(title, 1, 0.82, 0) end -- icon buttons have no label (session 16)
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
  if ns.Hints then ns.Hints.OnAction() end
  local okDo, result = g[name](g)
  if not okDo then
    UI.Log(L.refusal[result] or tostring(result))
    refresh()
    return false
  end
  for _, e in ipairs(result) do
    if e.type == "ate" then
      UI.Log(L.logAte:format(e.amount))
    elseif e.type == "camped" then UI.Log(L.logCamped:format(e.shield))
    elseif e.type == "conjured" then UI.Log(L.logConjured:format(e.amount))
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

-- The rest site's four choices as cards (session 14, like the Reverie pick's): Rest, Forage,
-- then Temper for what you wear, the trinket too. Each is { choice, slot, icon, name, text, enabled },
-- or nil where there's no piece to temper.
function Act.RestCards(run)
  local urn = ns.Economy.HasRelic(run, "urn")
  local cap = ns.Balance.run.ration.cap
  local full = #run.rations >= cap
  local cards = {
    { choice = "rest", icon = "rest.rest", name = L.restRestName, enabled = true,
      text = L.restRestText:format(ns.State.RestHeal(run)) },
    { choice = "forage", icon = "rest.forage", name = L.restForageName, enabled = not full,
      text = full and L.restForageFullText:format(#run.rations, cap) or L.restForageText:format(cap) },
  }
  if urn then -- the Blackened Urn (D205, D219): no Rest, but Temper and Forage both, in either order
    cards[1].enabled, cards[1].text = false, L.restUrnRest
    if not ns.State.UrnLeft(run) then cards[2].enabled, cards[2].text = true, L.restUrnMoveOn -- never stuck here
    elseif run.urnDone == "forage" then cards[2].enabled, cards[2].text = false, L.restUrnDone
    elseif not full and not run.urnDone then cards[2].text = cards[2].text .. "\n" .. L.restUrnBoth end
  end
  local G, E = ns.Gear, ns.Balance.economy
  for i, slot in ipairs(ns.Items.worn) do
    local item = run.gear and run.gear[slot]
    if item then
      local c = { choice = "temper", slot = slot, icon = ns.Items.bases[item.base].icon,
                  name = L.restTemperName:format(G.ItemName(item)) }
      local legend = ns.Economy.Kindles(run, slot)
      if legend then -- the Heart Ember (D207)
        local made = ns.Economy.NewLegendary(legend)
        c.enabled, c.icon = true, ns.Items.bases[legend].icon
        c.name = L.restKindleName:format(G.ShortName(made))
        c.text = L.restKindle .. "\n" .. G.ItemEpic(made)
      elseif item.q >= ns.Economy.MaxQ(item) then
        c.enabled, c.text = false, L.restTemperMaxText:format(G.Grade(item))
      elseif slot == "trinket" then
        c.enabled = true
        c.text = L.restTemperStep:format(G.Grade(item), G.Grade(ns.Economy.Merged(item))) .. "\n" .. G.ItemEffectShort(item)
          .. "\n" .. G.PlusLine(item)
      else
        local now, nxt = E.quality[item.q], E.quality[item.q + 1]
        local lines = { L.restTemperStep:format(G.QualityName(item.q), G.QualityName(item.q + 1)) }
        if slot == "weapon" then
          lines[2] = L.restTemperDmgTip:format(now.damage, nxt.damage)
        else
          lines[2] = L.restTemperHpTip:format(now.hp, nxt.hp)
          lines[3] = L.restTemperHeal:format(nxt.hp - now.hp)
        end
        if item.q + 1 == E.maxQuality then lines[#lines + 1] = L.restTemperWakes:format(G.ItemEpic(item)) end
        c.enabled, c.text = true, table.concat(lines, "\n")
      end
      if urn and run.urnDone == "temper" then c.enabled, c.text = false, L.restUrnDone end
      cards[2 + i] = c
    end
  end
  return cards
end

-- A small panel in the middle of the grid, above the floor.
local function panel(title, text)
  local p = CreateFrame("Frame", nil, UI.blocks.grid.overlay, "BackdropTemplate")
  p:SetSize(360, 120)
  p:SetPoint("CENTER", 0, 10)
  UI.Skin(p, "panel", 0.95)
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

  -- Eat / Camp / Conjure: icon buttons, top right of the bar (session 16); Act.FlowIcons places them.
  Act.eat = UI.IconButton(bar, "DreamfoldEat", "bar.eat")
  Act.camp = UI.IconButton(bar, "DreamfoldCamp", "bar.camp")
  Act.conjure = UI.IconButton(bar, "DreamfoldConjure", "bar.conjure")

  Act.eat:SetScript("OnClick", function() ns.Input.Safe(Act.Do, "Eat") end)
  Act.camp:SetScript("OnClick", function() ns.Input.Safe(Act.Do, "Camp") end)
  Act.conjure:SetScript("OnClick", function() ns.Input.Safe(Act.Do, "Conjure") end)

  for b, name in pairs({ [Act.eat] = "Eat", [Act.conjure] = "Conjure" }) do
    local function clear() if ns.FightPanels.hoverHeal == name then ns.FightPanels.HoverHeal(nil) end end
    b:SetScript("OnLeave", function() GameTooltip:Hide(); clear() end)
    b:SetScript("OnHide", clear)
  end
  Act.eat:SetScript("OnEnter", function(self)
    local g = game(); if not g then return end
    ns.FightPanels.HoverHeal("Eat")
    local lines = { L.eatTip:format(ns.State.RationHeal(g.run, "normal")) }
    local okE, why = g:CanEat()
    if not okE then lines[2] = L.refusal[why] end
    tip(self, lines, L.eat)
  end)
  Act.camp:SetScript("OnEnter", function(self)
    local g = game(); if not g then return end
    local lines = { L.campTip:format(ns.State.WarmGlow(g.run)) }
    local okC, why = g:CanCamp()
    if not okC then lines[2] = L.refusal[why] end
    tip(self, lines, L.camp)
  end)
  Act.conjure:SetScript("OnEnter", function(self)
    local g = game(); if not g then return end
    ns.FightPanels.HoverHeal("Conjure")
    local lines = { L.conjureTip:format(ns.State.RationHeal(g.run, "conjured")) }
    local okC, why = g:CanConjure()
    if not okC then lines[2] = L.refusal[why] end
    tip(self, lines, L.conjure)
  end)

  -- The rest site (D40): two rows of cards (session 14; Act.PlaceRest), styled like the Reverie pick's.
  local CW, CH, GAP = 210, 116, 10
  Act.restPanel = panel(L.restTitle, L.restText)
  Act.restPanel:SetSize(2 * CW + GAP + 40, 2 * CH + GAP + 76)
  Act.restPanel:EnableMouse(true) -- clicks don't fall through to the floor beneath
  Act.restPanel.hint = Act.restPanel:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
  Act.restPanel.hint:SetPoint("BOTTOM", 0, 10)
  Act.restPanel.hint:SetText(L.restCardHint)
  Act.restCards = {}
  local names = { "DreamfoldRestRest", "DreamfoldRestForage", "DreamfoldRestTemper1", "DreamfoldRestTemper2", "DreamfoldRestTemper3" }
  for i = 1, 5 do
    local c = CreateFrame("Button", names[i], Act.restPanel, "BackdropTemplate")
    UI.Skin(c, "card")
    c.icon = c:CreateTexture(nil, "ARTWORK")
    c.icon:SetSize(32, 32)
    c.icon:SetPoint("TOP", 0, -8)
    c.name = c:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    c.name:SetPoint("TOP", c.icon, "BOTTOM", 0, -4)
    c.text = c:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    c.text:SetPoint("TOP", c.name, "BOTTOM", 0, -3)
    c:SetScript("OnClick", function(self)
      if self.card and self.card.enabled then ns.Input.Safe(Act.Rest, self.card.choice, self.card.slot) end
    end)
    c:SetScript("OnEnter", function(self)
      if self.card and self.card.enabled then UI.SkinHover(self, true) end
    end)
    c:SetScript("OnLeave", function(self)
      UI.SkinHover(self, false)
    end)
    Act.restCards[i] = c
  end
  -- Rest and Forage on top, the Tempers below: three of those are narrower and taller, with the
  -- top row cut down to make room, so the panel still fits a small window.
  function Act.PlaceRest(tempers)
    local three = tempers >= 3
    local topH, lowH = three and 100 or CH, three and 156 or CH
    for i, c in ipairs(Act.restCards) do
      local top, k = i <= 2, i <= 2 and i - 1 or i - 3
      local w = (top or not three) and CW or (2 * CW + GAP - 2 * 8) / 3
      c:SetSize(w, top and topH or lowH)
      c:ClearAllPoints()
      c:SetPoint("TOPLEFT", 20 + k * (w + (three and not top and 8 or GAP)), top and -56 or -56 - topH - GAP)
      c.name:SetWidth(w - 12)
      c.text:SetWidth(w - 12)
    end
    Act.restPanel:SetHeight(topH + lowH + GAP + 76)
  end
  Act.PlaceRest(2)

  -- The boss door, and the panel after the boss falls (session 11).
  Act.doorPanel = panel(L.bossDoorTitle, L.bossDoorText)
  Act.enterBoss = button(Act.doorPanel, "DreamfoldBossDoorEnter", L.bossDoorEnter, 160, 26)
  Act.enterBoss:SetPoint("BOTTOM", 0, 14)
  Act.enterBoss:SetScript("OnClick", function() ns.Input.Safe(ns.Explore.EnterBoss) end)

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

  local status = UI.blocks.you.status
  local setText = status.SetText
  if run then -- gold leads the line (session 13)
    local gold = L.goldPrefix:format(run.gold or 0)
    status = { SetText = function(_, t) setText(UI.blocks.you.status, gold .. t) end }
  end
  if not run then
    status:SetText(L.goldRationsNone)
  else
    status:SetText(L.actStatus:format(#run.rations, cap))
  end

  local showButtons = run ~= nil and not inFight and not run.dead and run.stage ~= "won" and run.stage ~= "actDone"
  Act.eat:SetShown(showButtons)
  Act.camp:SetShown(showButtons and (run.stage == "floor" or run.stage == "boss"))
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
  if stage == "bossDoor" and ns.Hints then ns.Hints.Fire("bossDoor") end
  -- The act is won: you wake at the Gate, then its summary (D66; session 15).
  if stage == "won" then ns.Explore.WinRun() end
  -- An earlier act's Heart fell: on to the next act (B1, D158).
  if stage == "actDone" then ns.Explore.NextAct() end
  if stage == "rest" then
    local cards = Act.RestCards(run)
    Act.PlaceRest(cards[5] and 3 or 2)
    for i, c in ipairs(Act.restCards) do
      local d = cards[i]
      c.card = d
      c:SetShown(d ~= nil)
      if d then
        c.icon:SetTexture(ns.Assets.Get(d.icon))
        c.icon:SetDesaturated(not d.enabled)
        c.name:SetText(d.name)
        c.text:SetText(d.text)
        c:SetAlpha(d.enabled and 1 or 0.55)
        enable(c, d.enabled)
      end
    end
  end
  if ns.Gear then ns.Gear.Update() end
  Act.FlowIcons()
  Act.UpdateInstruction()
end

-- The shown icon buttons (Gear, Eat, Camp, Conjure), right-aligned in that order along the top
-- of the bar: at its right edge between fights, left of Undo Move and End Turn's column in one.
Act.ICON_GAP = 6
function Act.FlowIcons()
  if not Act.built then return end
  local inFight = ns.FightPanels and ns.FightPanels.endTurn and ns.FightPanels.endTurn:IsShown()
  local x = inFight and -(10 + 110 + 12) or -10
  local order = { Act.conjure, Act.camp, Act.eat, ns.Gear and ns.Gear.button }
  for _, b in ipairs(order) do
    if b and b:IsShown() then
      b:ClearAllPoints()
      b:SetPoint("TOPRIGHT", x, -8)
      x = x - UI.ICON - Act.ICON_GAP
    end
  end
end

-- The bar's instruction line (session 16): how to use the ability you've picked, else blank.
-- FightPanels.Update runs Act.Update as the fight changes.
function Act.Instruction()
  local g = game()
  local id = g and g:Fight() and ns.Fight.targeting
  if not id then return "" end
  local name = L.abilityNames[id] or id
  local kind = ns.Abilities[id].target
  return (kind == "self" and L.targetSelf or kind == "dir" and L.targetAim or kind == "ground" and L.targetGround or L.targetPick):format(name)
end

function Act.UpdateInstruction()
  if Act.built then UI.SetInstruction(Act.Instruction()) end
end

table.insert(UI.showHooks, function()
  Act.Build()
  Act.Update()
end)
