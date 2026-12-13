-- The minimap button (session 17, D156; pulled forward from M9): Dreamless Waking's icon on
-- the minimap's rim.
--
--   left-click   open or close the window (ns.Toggle: refused in combat, opens after it)
--   right-click  the cog's settings menu (UI.OpenMenu)
--   drag         slide it around the rim; the angle is saved (ns.db.minimap.angle)
--   hide         the cog menu's "Minimap button" checkbox or /dreamfold minimap
-- Also listed in the Addon Compartment where the client has one.
-- Render cost: one small frame; OnUpdate runs only while it's being dragged.

local ADDON, ns = ...
local L = ns.L
local UI = ns.UI

local MinimapButton = {}
ns.MinimapButton = MinimapButton

MinimapButton.SIZE = 31
MinimapButton.RIM = 10 -- beyond the minimap's edge, in px

local button

local function db() return ns.db.minimap end

-- Puts the button at `angle` degrees on the rim (0 = east, 90 = north).
function MinimapButton.Place(angle)
  local r = (Minimap:GetWidth() or 140) / 2 + MinimapButton.RIM
  local a = math.rad(angle)
  button:ClearAllPoints()
  button:SetPoint("CENTER", Minimap, "CENTER", math.cos(a) * r, math.sin(a) * r)
end

-- The angle from the minimap's centre to the cursor, in degrees 0..360.
function MinimapButton.CursorAngle()
  local mx, my = Minimap:GetCenter()
  local cx, cy = GetCursorPosition()
  local scale = Minimap:GetEffectiveScale() or 1
  local deg = math.deg(math.atan2(cy / scale - (my or 0), cx / scale - (mx or 0)))
  return (deg + 360) % 360
end

local function onDragUpdate()
  db().angle = MinimapButton.CursorAngle()
  MinimapButton.Place(db().angle)
end

-- The tooltip's status line: where the live run is, or the Gate.
function MinimapButton.Status()
  local run = ns.runDB and ns.runDB.run
  if not run or run.dead then return L.minimapNoRun end
  if run.teaching then return L.minimapTeaching end
  return L.minimapRun:format(run.act or 1, run.floorIndex or 1)
end

local function showTooltip(self)
  GameTooltip:SetOwner(self, "ANCHOR_LEFT")
  GameTooltip:AddLine(L.title, 1, 0.82, 0)
  GameTooltip:AddLine(MinimapButton.Status(), 1, 1, 1)
  GameTooltip:AddLine(" ")
  GameTooltip:AddLine(L.minimapTipLeft, 0.7, 0.7, 0.7)
  GameTooltip:AddLine(L.minimapTipRight, 0.7, 0.7, 0.7)
  GameTooltip:AddLine(L.minimapTipDrag, 0.7, 0.7, 0.7)
  GameTooltip:Show()
end

-- What a click does, by mouse button (shared with the Addon Compartment).
function MinimapButton.OnClick(owner, mouse)
  if mouse == "RightButton" then UI.OpenMenu(owner) else ns.Toggle() end
end

local function build()
  button = CreateFrame("Button", "DreamfoldMinimapButton", Minimap)
  button:SetSize(MinimapButton.SIZE, MinimapButton.SIZE)
  button:SetFrameStrata("MEDIUM")
  button:SetFrameLevel(8)
  button:RegisterForClicks("LeftButtonUp", "RightButtonUp")
  button:RegisterForDrag("LeftButton")
  button:SetHighlightTexture("Interface\\Minimap\\UI-Minimap-ZoomButton-Highlight")

  local bg = button:CreateTexture(nil, "BACKGROUND")
  bg:SetSize(20, 20)
  bg:SetTexture("Interface\\Minimap\\UI-Minimap-Background")
  bg:SetPoint("TOPLEFT", 7, -5)

  local icon = button:CreateTexture(nil, "ARTWORK")
  icon:SetSize(18, 18)
  icon:SetPoint("TOPLEFT", 7, -6)
  ns.Assets.SetTexture(icon, "icon.addon")
  local mask = button:CreateMaskTexture()
  mask:SetAllPoints(icon)
  mask:SetTexture("Interface\\CharacterFrame\\TempPortraitAlphaMask", "CLAMPTOBLACKADDITIVE", "CLAMPTOBLACKADDITIVE")
  icon:AddMaskTexture(mask)
  button.icon = icon

  local border = button:CreateTexture(nil, "OVERLAY")
  border:SetSize(53, 53)
  border:SetTexture("Interface\\Minimap\\MiniMap-TrackingBorder")
  border:SetPoint("TOPLEFT")

  button:SetScript("OnClick", function(self, mouse) MinimapButton.OnClick(self, mouse) end)
  button:SetScript("OnDragStart", function(self)
    GameTooltip:Hide()
    self:SetScript("OnUpdate", onDragUpdate)
  end)
  button:SetScript("OnDragStop", function(self)
    self:SetScript("OnUpdate", nil)
    onDragUpdate()
  end)
  button:SetScript("OnEnter", showTooltip)
  button:SetScript("OnLeave", function() GameTooltip:Hide() end)

  MinimapButton.button = button
  MinimapButton.Place(db().angle)
  button:SetShown(not db().hide)
end

function MinimapButton.IsShown() return button ~= nil and button:IsShown() end

-- Shows or hides the button, and remembers it.
function MinimapButton.SetShown(on)
  db().hide = not on
  if button then button:SetShown(on) end
end

local function registerCompartment()
  if not (AddonCompartmentFrame and AddonCompartmentFrame.RegisterAddon) then return end
  AddonCompartmentFrame:RegisterAddon({
    text = L.title,
    icon = ns.Assets.Get("icon.addon"),
    notCheckable = true,
    func = function(_, inputData, menu)
      local mouse = type(inputData) == "table" and inputData.buttonName or inputData
      MinimapButton.OnClick(menu or AddonCompartmentFrame, mouse)
    end,
  })
  MinimapButton.compartment = true
end

table.insert(ns.onLoad, function()
  if not Minimap then return end -- nothing to sit on
  build()
  registerCompartment()
end)

ns.commands.minimap = function()
  local on = not MinimapButton.IsShown()
  MinimapButton.SetShown(on)
  ns.Print(on and L.minimapShown or L.minimapHidden)
end
