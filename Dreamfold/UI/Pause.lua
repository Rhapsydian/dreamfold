-- Auto-pause on combat (§10.3), the paused button (D76) and the combat refusal (D70).
--
--   combat starts, window open  -> keys released, window hidden, button "in combat" (dim)
--   combat ends                 -> button turns to a glowing "Resume"; nothing reopens by itself
--   click Resume or /dreamfold  -> window opens, button goes away
--   /dreamfold (or a click) during combat -> refused with a chat line, opens when combat ends
--   right-click the button      -> dismiss it

local ADDON, ns = ...
local L = ns.L
local UI = ns.UI

local Pause = {}
ns.Pause = Pause

local button
Pause.state = "hidden"     -- "hidden", "combat" or "resume"
Pause.pendingOpen = false  -- an explicit open request made during combat

local function savePosition()
  local p = ns.db.pausedButton
  local point, _, relativePoint, x, y = button:GetPoint(1)
  p.point, p.relativePoint, p.x, p.y = point, relativePoint, x, y
end

local function build()
  button = CreateFrame("Button", "DreamfoldPausedButton", UIParent, "BackdropTemplate")
  button:SetSize(190, 32)
  button:SetFrameStrata("HIGH")
  button:SetClampedToScreen(true)
  button:SetMovable(true)
  button:RegisterForDrag("LeftButton")
  button:RegisterForClicks("LeftButtonUp", "RightButtonUp")
  button:SetBackdrop({
    bgFile = ns.Assets.Get("frame.panel.bg"),
    edgeFile = ns.Assets.Get("frame.panel.border"),
    tile = true, tileSize = 16, edgeSize = 12,
    insets = { left = 3, right = 3, top = 3, bottom = 3 },
  })
  button:SetBackdropColor(0.05, 0.05, 0.09, 0.9)
  button:SetBackdropBorderColor(0.6, 0.55, 0.45, 0.9)

  button.icon = button:CreateTexture(nil, "ARTWORK")
  button.icon:SetSize(22, 22)
  button.icon:SetPoint("LEFT", 6, 0)
  ns.Assets.SetTexture(button.icon, "icon.addon")

  button.text = button:CreateFontString(nil, "OVERLAY", "GameFontNormal")
  button.text:SetPoint("LEFT", button.icon, "RIGHT", 6, 0)
  button.text:SetPoint("RIGHT", -6, 0)
  button.text:SetJustifyH("LEFT")

  -- Soft pulsing glow for the Resume state.
  button.glow = button:CreateTexture(nil, "BORDER")
  button.glow:SetPoint("TOPLEFT", 3, -3)
  button.glow:SetPoint("BOTTOMRIGHT", -3, 3)
  button.glow:SetTexture(ns.Assets.Get("fallback.solid"))
  button.glow:SetBlendMode("ADD")
  button.glow:SetVertexColor(1, 0.8, 0.4)
  button.pulse = button.glow:CreateAnimationGroup()
  button.pulse:SetLooping("BOUNCE")
  local fade = button.pulse:CreateAnimation("Alpha")
  fade:SetFromAlpha(0.05)
  fade:SetToAlpha(0.35)
  fade:SetDuration(0.8)

  button:SetScript("OnDragStart", function() button:StartMoving() end)
  button:SetScript("OnDragStop", function() button:StopMovingOrSizing(); savePosition() end)
  button:SetScript("OnClick", function(_, mouse)
    if mouse == "RightButton" then
      Pause.HideButton()
    else
      Pause.Open()
    end
  end)
  button:SetScript("OnEnter", function(self)
    GameTooltip:SetOwner(self, "ANCHOR_BOTTOM")
    GameTooltip:SetText(L.title)
    GameTooltip:AddLine(Pause.state == "combat" and L.pausedTipCombat or L.pausedTipResume, 1, 1, 1, true)
    GameTooltip:AddLine(L.pausedTipDismiss, 0.7, 0.7, 0.7, true)
    GameTooltip:Show()
  end)
  button:SetScript("OnLeave", function() GameTooltip:Hide() end)

  local p = ns.db.pausedButton
  button:ClearAllPoints()
  if p.point then
    button:SetPoint(p.point, UIParent, p.relativePoint or p.point, p.x or 0, p.y or 0)
  else
    button:SetPoint("TOP", UIParent, "TOP", 0, -160)
  end
  button:Hide()
end

local function showButton(state)
  if not button then build() end
  Pause.state = state
  if state == "combat" then
    button.text:SetText(L.pausedCombat)
    button.text:SetTextColor(0.6, 0.6, 0.6)
    button.glow:SetAlpha(0)
    button.pulse:Stop()
  else
    button.text:SetText(L.pausedResume)
    button.text:SetTextColor(1, 0.82, 0)
    button.pulse:Play()
  end
  button:Show()
end

function Pause.HideButton()
  Pause.state = "hidden"
  if button then
    button.pulse:Stop()
    button:Hide()
  end
end

function Pause.IsButtonShown()
  return button ~= nil and button:IsShown()
end

-- Every explicit "open the game" request goes through here (D70).
function Pause.Open()
  if InCombatLockdown() then
    Pause.pendingOpen = true
    ns.Print(L.combatRefused)
    return
  end
  Pause.pendingOpen = false
  Pause.HideButton()
  UI.Show()
end

ns.Toggle = function()
  if UI.IsShown() then UI.Hide() else Pause.Open() end
end

-- Hiding the window, for any reason, gives the keys back.
table.insert(UI.hideHooks, function() ns.Input.Release() end)

ns.On("PLAYER_REGEN_DISABLED", function()
  if UI.IsShown() then
    ns.Input.Release()  -- before lockdown begins
    UI.Hide()
    showButton("combat")
  end
end)

ns.On("PLAYER_REGEN_ENABLED", function()
  if Pause.pendingOpen then
    Pause.Open()
  elseif Pause.state == "combat" then
    showButton("resume")  -- D76: say it's safe, but don't reopen by itself
  end
end)
