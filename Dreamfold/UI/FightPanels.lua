-- The fight's controls in the bottom bar (§10.1): the ability bar (keys 1-4), Undo Move and
-- End Turn, plus the tooltips for abilities and units. Shown only during a fight; it reads
-- the fight and calls UI/Fight.lua, never the game directly.
--
--   ┌ bar ─────────────────────────────────────────────────────┐
--   │ [1][2][3][4]                                [Undo Move]  │
--   │ log line 1                                               │
--   │ log line 2                                  [ End Turn ] │
--   │ log line 3                                               │
--   └──────────────────────────────────────────────────────────┘

local ADDON, ns = ...
local L = ns.L
local UI = ns.UI
local C = ns.Combat

local FP = {}
ns.FightPanels = FP

FP.BUTTON = 30 -- ability button size in pixels

local bar -- UI.blocks.bar

local function fight() return ns.Fight.Get() end

---------------------------------------------------------------------------
-- Tooltips
---------------------------------------------------------------------------

function FP.AbilityTooltip(owner, id, slotIndex)
  local ab, bal = ns.Abilities[id], ns.Balance.abilities[id]
  GameTooltip:SetOwner(owner, "ANCHOR_TOP")
  GameTooltip:AddLine(L.abilityNames[id] or id, 1, 1, 1)
  GameTooltip:AddLine(L.slotNames[ab.slot], 0.6, 0.8, 1)
  local parts = { L.abilityCost:format(bal.cost or 0) }
  if bal.range then parts[#parts + 1] = L.abilityRange:format(bal.range) end
  if bal.cooldown then parts[#parts + 1] = L.abilityCd:format(bal.cooldown) end
  GameTooltip:AddLine(table.concat(parts, "  ·  "), 0.8, 0.8, 0.8)
  local desc = L.abilityDesc[id]
  if id == "frostbolt" then desc = desc:format(bal.damage, bal.chill)
  elseif id == "icelance" then desc = desc:format(bal.damage, bal.shatter)
  elseif id == "frostnova" then desc = desc:format(bal.damage, ns.Balance.novaResolveChill)
  elseif id == "blink" then desc = desc:format(bal.range) end
  GameTooltip:AddLine(desc, 1, 0.82, 0, true)
  local f = fight()
  local hero = f and C.Hero(f)
  if hero and (hero.cd[id] or 0) > 0 then
    GameTooltip:AddLine(L.abilityCdLeft:format(hero.cd[id]), 1, 0.3, 0.3)
  end
  GameTooltip:AddLine(L.abilityKey:format(slotIndex), 0.5, 0.5, 0.5, true)
  GameTooltip:Show()
end

-- What an enemy's intent means, in words.
function FP.IntentText(f, e)
  local i = e.intent
  if not i then return nil end
  if i.surprised then return L.intentSurprised end
  if i.kind == "attack" then
    local steps = i.path and #i.path or 0
    if steps > 0 then return L.intentAttackMove:format(steps, i.damage) end
    return L.intentAttack:format(i.damage)
  elseif i.kind == "bolt" then
    return L.intentBolt:format(i.damage)
  elseif i.kind == "move" then
    return ns.Monsters[e.kind].archetype == "caster" and L.intentMoveCaster or L.intentMove
  end
  return L.intentIdle
end

function FP.UnitTooltip(owner, unitId)
  local f = fight()
  local u = f and f.units[unitId]
  if not u or u.dead then return end
  GameTooltip:SetOwner(owner, "ANCHOR_RIGHT")
  GameTooltip:AddLine(ns.Fight.Name(f, u), 1, 1, 1)
  if u.side == "enemy" then
    GameTooltip:AddLine(L.monsterKinds[u.kind] or u.kind, 0.7, 0.7, 0.7)
  end
  GameTooltip:AddLine(L.unitHp:format(u.hp, u.maxHp), 0.3, 1, 0.3)
  if u.side == "friend" then
    GameTooltip:AddLine(L.unitMana:format(u.mana, u.maxMana), 0.4, 0.6, 1)
    GameTooltip:AddLine(L.unitMoveLeft:format(u.moveLeft), 0.8, 0.8, 0.8)
  else
    local text = FP.IntentText(f, u)
    if text then GameTooltip:AddLine(text, 1, 0.82, 0, true) end
    if u.intent and u.intent.order and not u.intent.surprised then
      GameTooltip:AddLine(L.intentOrder:format(L.ordinals[u.intent.order] or tostring(u.intent.order)), 0.8, 0.8, 0.8)
    end
    if u.frozen then
      GameTooltip:AddLine(L.unitFrozen, 0.5, 0.8, 1, true)
    elseif (u.chill or 0) > 0 then
      if u.tier ~= "normal" then
        GameTooltip:AddLine(L.unitChillResolve:format(u.chill, C.FreezeAt(u)), 0.5, 0.8, 1)
      else
        GameTooltip:AddLine(L.unitChill:format(u.chill, C.MoveOf(u)), 0.5, 0.8, 1)
      end
    end
    if u.echo then GameTooltip:AddLine(L.unitEcho, 0.7, 0.5, 0.9, true) end
    if not ns.Fight.targeting then GameTooltip:AddLine(L.unitClickHint, 0.5, 0.5, 0.5, true) end
  end
  GameTooltip:Show()
end

---------------------------------------------------------------------------
-- Building and updating the bar
---------------------------------------------------------------------------

local function abilityButton(parent, index, id)
  local b = CreateFrame("Button", "DreamfoldAbility" .. index, parent)
  b:SetSize(FP.BUTTON, FP.BUTTON)
  b.selected = b:CreateTexture(nil, "BACKGROUND")
  b.selected:SetPoint("TOPLEFT", -3, 3); b.selected:SetPoint("BOTTOMRIGHT", 3, -3)
  b.selected:SetColorTexture(0.35, 0.7, 1, 0.9)
  b.icon = b:CreateTexture(nil, "ARTWORK")
  b.icon:SetAllPoints()
  b.icon:SetTexture(ns.Assets.Get("ability." .. id))
  b.key = b:CreateFontString(nil, "OVERLAY", "NumberFontNormalSmall")
  b.key:SetPoint("TOPLEFT", 2, -2)
  b.key:SetText(tostring(index))
  b.cd = b:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
  b.cd:SetPoint("CENTER")
  b.abilityId, b.index = id, index
  b:SetScript("OnClick", function() ns.Input.Safe(ns.Fight.Select, id) end)
  b:SetScript("OnEnter", function(self) FP.AbilityTooltip(self, id, index) end)
  b:SetScript("OnLeave", function() GameTooltip:Hide() end)
  return b
end

function FP.Build()
  if FP.built or not UI.blocks then return end
  bar = UI.blocks.bar
  FP.abilities = {}
  for i, id in ipairs(ns.Specs.frost.abilities) do
    local b = abilityButton(bar, i, id)
    b:SetPoint("TOPLEFT", 10 + (i - 1) * (FP.BUTTON + 8), -8)
    FP.abilities[i] = b
  end

  FP.endTurn = CreateFrame("Button", "DreamfoldEndTurn", bar, "UIPanelButtonTemplate")
  FP.endTurn:SetSize(110, 26)
  FP.endTurn:SetPoint("BOTTOMRIGHT", -10, 10)
  FP.endTurn:SetText(L.endTurn)
  FP.endTurn:SetScript("OnClick", function() ns.Input.Safe(ns.Fight.EndTurn) end)
  FP.endTurn:SetScript("OnEnter", function(self)
    GameTooltip:SetOwner(self, "ANCHOR_TOP"); GameTooltip:AddLine(L.endTurnTip, 1, 1, 1, true); GameTooltip:Show()
  end)
  FP.endTurn:SetScript("OnLeave", function() GameTooltip:Hide() end)

  FP.undo = CreateFrame("Button", "DreamfoldUndoMove", bar, "UIPanelButtonTemplate")
  FP.undo:SetSize(110, 22)
  FP.undo:SetPoint("BOTTOMRIGHT", FP.endTurn, "TOPRIGHT", 0, 6)
  FP.undo:SetText(L.undoMove)
  FP.undo:SetScript("OnClick", function() ns.Input.Safe(ns.Fight.Undo) end)
  FP.undo:SetScript("OnEnter", function(self)
    GameTooltip:SetOwner(self, "ANCHOR_TOP"); GameTooltip:AddLine(L.undoTip, 1, 1, 1, true); GameTooltip:Show()
  end)
  FP.undo:SetScript("OnLeave", function() GameTooltip:Hide() end)

  -- The log keeps clear of the buttons on the right.
  bar.log:ClearAllPoints()
  bar.log:SetPoint("BOTTOMLEFT", 10, 8)
  bar.log:SetPoint("RIGHT", -130, 0)
  FP.built = true
  FP.Update()
end

-- Re-reads the fight: shows or hides the controls, greys what can't be used now.
function FP.Update()
  if not FP.built then return end
  local f = fight()
  local hero = f and C.Hero(f)
  local inFight = f ~= nil and f.phase == "player"
  if bar.label then bar.label:SetShown(not f) end
  for _, b in ipairs(FP.abilities) do
    b:SetShown(f ~= nil)
    if f then
      local ready = inFight and C.Ready(f, nil, b.abilityId)
      b.icon:SetDesaturated(not ready)
      b.icon:SetVertexColor(ready and 1 or 0.5, ready and 1 or 0.5, ready and 1 or 0.5)
      local cd = hero and hero.cd[b.abilityId]
      b.cd:SetText(cd and cd > 0 and tostring(cd) or "")
      b.selected:SetShown(ns.Fight.targeting == b.abilityId)
    end
  end
  FP.endTurn:SetShown(f ~= nil)
  FP.undo:SetShown(f ~= nil)
  if f then
    FP.endTurn:SetText(ns.Fight.IsArmed() and L.endTurnArmed or L.endTurn)
    if FP.undo.SetEnabled then FP.undo:SetEnabled(inFight and hero and hero.undo ~= nil) end
  end
end
