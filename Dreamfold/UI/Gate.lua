-- The Slumbering Gate (session 15, D152; D42, D148): the screen between runs. It fills the
-- main window under the strip whenever no run is going; the grid, the column and the bar hide.
-- The art is the user's pick from /probe gate (ns.GateArt): the Great Tree Emerald Dream portal
-- with three turning rune rings, in a Vault room (its wall behind, its floor in perspective),
-- and your own character in front, dressed in the selected spec's T0.5 set (D91).
--
--   ┌ strip: The Slumbering Gate ·································· [cog] [x] ┐
--   │ ┌ Who will you be? ┐          .-~~~~~~~~-.                            │
--   │ │ [❄] [⚔🔒] [☠🔒] │        /  portal and  \                          │
--   │ │ Frost Mage        │       |   rune rings   |                          │
--   │ │ Ranged control... │        \   ┌──────┐   /                           │
--   │ │ [Enter the fold]  │         '-~│ you  │~-'                            │
--   │ └───────────────────┘            │(T0.5)│           [Journal 🔒]       │
--   │ Last run: ... [Summary]          └──────┘           [Lucidity 🔒]      │
--   └───────────────────────────────────────────────────────────────────────┘
--
-- The art sits in a box with the probe stage's 520x420 shape, scaled to the Gate's height and
-- centred; the room runs the full width. Only the rings move (three rotation animations).
-- G3: the Enter button starts a run; the art is cosmetic. G5: the Journal and Lucidity are
-- shown locked until the beta builds them. Spec icons other than Frost are locked too (G4).

local ADDON, ns = ...
local L = ns.L
local UI = ns.UI

local Gate = {}
ns.Gate = Gate

Gate.SPECS = { "frost", "arms", "affliction" } -- the beta's specs (D146), in icon order
local STRIPS = 36 -- the floor's perspective strips

local function art() return ns.GateArt end
local function meta() return ns.db and ns.db.meta end

-- The spec the Gate has selected: the saved one if it's playable, else Frost.
function Gate.SelectedSpec()
  local m = meta()
  local id = m and m.spec
  if id and ns.Specs[id] then return id end
  return "frost"
end

function Gate.Playable(id) return ns.Specs[id] ~= nil end

---------------------------------------------------------------------------
-- The room: a tiled wall above the horizon, the floor below it as thin full-width strips whose
-- tiles shrink toward the horizon (a pinhole camera; see /probe gate). Drawn once per resize.
---------------------------------------------------------------------------

local function layoutRoom(f, W, H, k)
  local r = art().room
  local hz = r.horizon * k
  local tile, wallTile = r.tile * k, r.wallTile * k
  local wall = f.room.wall
  wall:SetTexture(ns.Assets.Get(r.wall), "REPEAT", "REPEAT")
  wall:ClearAllPoints()
  wall:SetPoint("TOPLEFT", 0, 0)
  wall:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", 0, hz)
  wall:SetTexCoord(0, W / wallTile, 0, math.max(0, H - hz) / wallTile)
  wall:SetVertexColor(r.wallShade, r.wallShade, r.wallShade, 1)
  local base = f.room.base
  base:ClearAllPoints()
  base:SetPoint("BOTTOMLEFT", 0, hz - 3)
  base:SetPoint("BOTTOMRIGHT", 0, hz - 3)
  base:SetHeight(6)

  local floorTex = ns.Assets.Get(r.floor)
  local sMax, sMin = hz, math.max(4, hz * 0.06)
  local C = sMax * sMax / tile -- the bottom row's tiles are square at `tile` px
  for i = 1, STRIPS do
    local t = f.room.strips[i]
    local sb = sMax * (sMin / sMax) ^ ((i - 1) / STRIPS) -- bottom edge, px below the horizon
    local st = sMax * (sMin / sMax) ^ (i / STRIPS)       -- top edge
    t:SetTexture(floorTex, "REPEAT", "REPEAT")
    t:ClearAllPoints()
    t:SetPoint("BOTTOMLEFT", 0, hz - sb)
    t:SetPoint("BOTTOMRIGHT", 0, hz - sb)
    t:SetHeight(math.max(1, sb - st))
    local sm = (sb + st) / 2
    local half = (W / 2) * sMax / (tile * sm)
    t:SetTexCoord(0.5 - half, 0.5 + half, C / st, C / sb)
    local shade = 0.35 + 0.55 * (sm / sMax) -- darker with distance
    t:SetVertexColor(shade, shade, shade, 1)
  end

  local fog = f.room.fog
  fog:ClearAllPoints()
  fog:SetPoint("BOTTOMLEFT", 0, hz * 0.65)
  fog:SetPoint("TOPRIGHT", f, "BOTTOMRIGHT", 0, hz)
end

local function buildRoom(f)
  f.room = { strips = {} }
  f.room.wall = f:CreateTexture(nil, "BACKGROUND", nil, -7)
  for i = 1, STRIPS do f.room.strips[i] = f:CreateTexture(nil, "BACKGROUND", nil, -6) end
  local fog = f:CreateTexture(nil, "BACKGROUND", nil, -5)
  fog:SetColorTexture(1, 1, 1, 1)
  local okG = fog.SetGradient and CreateColor and
    pcall(fog.SetGradient, fog, "VERTICAL", CreateColor(0, 0, 0, 0), CreateColor(0, 0, 0, 0.75))
  if not okG then fog:SetColorTexture(0, 0, 0, 0.4) end
  f.room.fog = fog
  f.room.base = f:CreateTexture(nil, "BACKGROUND", nil, -4)
  f.room.base:SetColorTexture(0, 0, 0, 0.6)
end

---------------------------------------------------------------------------
-- The art: the gate's shadow, the portal model, the rings and you
---------------------------------------------------------------------------

local function applyPortal(f)
  local p = art().portal
  local m = f.portal
  pcall(m.SetModel, m, p.model)
  if m.SetCamDistanceScale then pcall(m.SetCamDistanceScale, m, p.zoom) end
  pcall(m.SetFacing, m, p.facing)
  pcall(m.SetPosition, m, p.z, p.x, p.y)
  if m.SetPitch then pcall(m.SetPitch, m, p.pitch) end
  if m.SetRoll then pcall(m.SetRoll, m, p.roll) end
end

local function buildArt(f)
  local level = f:GetFrameLevel()
  f.box = CreateFrame("Frame", nil, f) -- the probe stage's shape, scaled; art anchors to it
  f.box:SetFrameLevel(level + 1)

  -- The gate's shadow: five fading ellipses, darkest in the middle.
  f.shadow = CreateFrame("Frame", nil, f)
  f.shadow:SetFrameLevel(level + 1)
  f.shadow.layers = {}
  local sh = art().shadow
  for i = 1, 5 do
    local t = f.shadow:CreateTexture(nil, "ARTWORK")
    ns.Assets.SetTexture(t, "gate.circle")
    t:SetVertexColor(0, 0, 0, sh.alpha / 4)
    f.shadow.layers[i] = t
  end

  f.portal = CreateFrame("PlayerModel", "DreamfoldGatePortal", f)
  f.portal:SetFrameLevel(level + 2)

  f.rings = {}
  for i, r in ipairs(art().rings) do
    local holder = CreateFrame("Frame", nil, f)
    holder:SetFrameLevel(level + 2 + i)
    holder:SetAllPoints(f.box)
    local t = holder:CreateTexture(nil, "ARTWORK")
    t:SetTexture(r.tex)
    t:SetBlendMode(r.add and "ADD" or "BLEND")
    t:SetVertexColor(r.color[1], r.color[2], r.color[3], 0.9)
    local group = t:CreateAnimationGroup()
    group:SetLooping("REPEAT")
    local rot = group:CreateAnimation("Rotation")
    rot:SetOrigin("CENTER", 0, 0)
    rot:SetDegrees(r.speed > 0 and -360 or 360)
    rot:SetDuration(math.abs(r.speed))
    f.rings[i] = { tex = t, group = group, def = r }
  end

  f.you = CreateFrame("DressUpModel", "DreamfoldGateYou", f)
  f.you:SetFrameLevel(level + 8)
end

-- Places the art for the Gate's current size: k scales the probe's pixels to this height.
function Gate.Layout()
  local f = Gate.frame
  if not f then return end
  local W, H = f:GetWidth(), f:GetHeight()
  if not W or not H or W <= 0 or H <= 0 then return end
  local a = art()
  local k = H / a.stage.h
  f.box:ClearAllPoints()
  f.box:SetSize(a.stage.w * k, H)
  f.box:SetPoint("BOTTOM", f, "BOTTOM", 0, 0)
  layoutRoom(f, W, H, k)

  local sw, shY = a.shadow.width * k, a.shadow.y * k
  local shH = sw * 0.28 -- flattened by the floor's perspective
  f.shadow:ClearAllPoints()
  f.shadow:SetSize(sw, shH)
  f.shadow:SetPoint("CENTER", f.box, "BOTTOM", 0, shY)
  for i, t in ipairs(f.shadow.layers) do
    local s = 1 - (i - 1) * 0.17
    t:ClearAllPoints()
    t:SetSize(sw * s, shH * s)
    t:SetPoint("CENTER")
  end

  f.portal:ClearAllPoints()
  f.portal:SetAllPoints(f.box)
  for _, ring in ipairs(f.rings) do
    ring.tex:ClearAllPoints()
    ring.tex:SetSize(ring.def.size * k, ring.def.size * k)
    ring.tex:SetPoint("CENTER", f.box, "CENTER", 0, a.ringsY * k)
  end
  f.you:ClearAllPoints()
  f.you:SetSize(a.you.w * k, a.you.h * k)
  f.you:SetPoint("BOTTOM", f.box, "BOTTOM", 0, a.you.y * k)
end

-- Dresses a DressUpModel as your character in a spec's set (D91): the Gate's figure and the
-- hero's token on the grid (session 15). It resets the model once (SetUnit, Undress). Items
-- whose data isn't cached yet are tried on again when it arrives, WITHOUT another reset: a
-- reset reloads the model, which showed as a blink a second after opening. after(m), if given,
-- runs after the dressing (and again after a late try-on).
local function cached(id)
  if C_Item and C_Item.IsItemDataCachedByID then return C_Item.IsItemDataCachedByID(id) and true or false end
  return GetItemInfo ~= nil and GetItemInfo(id) ~= nil
end

function Gate.DressModel(m, specId, after)
  local spec = ns.Specs[specId or "frost"]
  local outfit = spec and spec.outfit or {}
  local missing = {}
  for _, id in ipairs(outfit) do
    if not cached(id) then
      missing[#missing + 1] = id
      if C_Item and C_Item.RequestLoadItemDataByID then pcall(C_Item.RequestLoadItemDataByID, id) end
    end
  end
  pcall(m.SetUnit, m, "player")
  if m.Undress then pcall(m.Undress, m) end
  for _, id in ipairs(outfit) do pcall(m.TryOn, m, "item:" .. id) end
  if after then after(m) end
  -- Late items: check every half second for up to 5 s, then try on only those.
  if #missing > 0 and C_Timer and C_Timer.NewTicker then
    local tries = 0
    local ticker
    ticker = C_Timer.NewTicker(0.5, function()
      tries = tries + 1
      local still = {}
      for _, id in ipairs(missing) do
        if cached(id) then pcall(m.TryOn, m, "item:" .. id) else still[#still + 1] = id end
      end
      if #still < #missing and after then after(m) end
      missing = still
      if #missing == 0 or tries >= 10 then ticker:Cancel() end
    end)
  end
  return outfit
end

function Gate.Dress()
  local f = Gate.frame
  if not f then return end
  Gate.dressed = Gate.DressModel(f.you, Gate.SelectedSpec())
end

---------------------------------------------------------------------------
-- The controls: spec select (left), the locked links (right), the last run (bottom left)
---------------------------------------------------------------------------

local function tooltip(owner, title, line)
  GameTooltip:SetOwner(owner, "ANCHOR_RIGHT")
  GameTooltip:SetText(title)
  if line then GameTooltip:AddLine(line, 1, 1, 1, true) end
  GameTooltip:Show()
end

local function panel(parent)
  local p = CreateFrame("Frame", nil, parent, "BackdropTemplate")
  if p.SetBackdrop then
    p:SetBackdrop({
      bgFile = ns.Assets.Get("frame.panel.bg"), edgeFile = ns.Assets.Get("frame.panel.border"),
      tile = true, tileSize = 16, edgeSize = 12, insets = { left = 3, right = 3, top = 3, bottom = 3 },
    })
    p:SetBackdropColor(0.05, 0.05, 0.09, 0.82)
    p:SetBackdropBorderColor(0.6, 0.55, 0.45, 0.9)
  end
  return p
end

local function buildControls(f)
  local level = f:GetFrameLevel() + 10
  local left = panel(f)
  left:SetFrameLevel(level)
  left:SetSize(210, 196)
  left:SetPoint("TOPLEFT", 10, -10)
  f.left = left

  left.title = left:CreateFontString(nil, "OVERLAY", "GameFontNormal")
  left.title:SetPoint("TOP", 0, -12)
  left.title:SetText(L.gateChoose)

  f.specButtons = {}
  for i, id in ipairs(Gate.SPECS) do
    local b = CreateFrame("Button", "DreamfoldGateSpec_" .. id, left)
    b:SetSize(40, 40)
    b:SetPoint("TOP", left, "TOP", (i - 2) * 52, -36)
    b.ring = b:CreateTexture(nil, "BACKGROUND")
    b.ring:SetPoint("TOPLEFT", -3, 3)
    b.ring:SetPoint("BOTTOMRIGHT", 3, -3)
    ns.Assets.SetTexture(b.ring, "fallback.solid")
    b.ring:SetVertexColor(1, 0.82, 0.2)
    b.icon = b:CreateTexture(nil, "ARTWORK")
    b.icon:SetAllPoints()
    ns.Assets.SetTexture(b.icon, "spec." .. id)
    b.spec = id
    b:SetScript("OnClick", function() Gate.Select(id) end)
    b:SetScript("OnEnter", function(self)
      local s = L.gateSpecs[id]
      tooltip(self, s.name, Gate.Playable(id) and s.role or L.gateComing)
    end)
    b:SetScript("OnLeave", function() GameTooltip:Hide() end)
    f.specButtons[id] = b
  end

  left.name = left:CreateFontString(nil, "OVERLAY", "GameFontHighlightLarge")
  left.name:SetPoint("TOP", 0, -88)
  left.role = left:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
  left.role:SetPoint("TOP", left.name, "BOTTOM", 0, -4)
  left.role:SetWidth(186)

  -- The name is the old Enter button's, so the summary and tests still find it.
  local enter = CreateFrame("Button", "DreamfoldEnterButton", left, "UIPanelButtonTemplate")
  enter:SetSize(170, 28)
  enter:SetPoint("BOTTOM", 0, 14)
  enter:SetText(L.enterFold)
  enter:SetScript("OnClick", function() ns.Explore.StartRun() end)
  f.enter = enter

  -- The locked links (G5), bottom right.
  local function link(name, label, tip, iconKey)
    local b = CreateFrame("Button", name, f, "UIPanelButtonTemplate")
    b:SetFrameLevel(level)
    b:SetSize(150, 26)
    b:SetText(label)
    b.icon = b:CreateTexture(nil, "OVERLAY")
    b.icon:SetSize(18, 18)
    b.icon:SetPoint("LEFT", 6, 0)
    ns.Assets.SetTexture(b.icon, iconKey)
    b.icon:SetDesaturated(true)
    b:SetEnabled(false)
    b:SetScript("OnEnter", function(self) tooltip(self, label, tip .. "\n" .. L.gateComing) end)
    b:SetScript("OnLeave", function() GameTooltip:Hide() end)
    if b.SetMotionScriptsWhileDisabled then b:SetMotionScriptsWhileDisabled(true) end
    return b
  end
  f.lucidity = link("DreamfoldGateLucidity", L.gateLucidity, L.gateLucidityTip, "icon.lucidity")
  f.lucidity:SetPoint("BOTTOMRIGHT", -10, 10)
  f.journal = link("DreamfoldGateJournal", L.gateJournal, L.gateJournalTip, "icon.journal")
  f.journal:SetPoint("BOTTOMRIGHT", f.lucidity, "TOPRIGHT", 0, 4)

  -- The last run (G5): one line, and its summary again.
  local last = panel(f)
  last:SetFrameLevel(level)
  last:SetPoint("BOTTOMLEFT", 10, 10)
  last:SetSize(330, 30)
  last.text = last:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
  last.text:SetPoint("LEFT", 10, 0)
  last.text:SetPoint("RIGHT", -84, 0)
  last.text:SetJustifyH("LEFT")
  last.button = CreateFrame("Button", "DreamfoldGateSummary", last, "UIPanelButtonTemplate")
  last.button:SetSize(76, 22)
  last.button:SetPoint("RIGHT", -4, 0)
  last.button:SetText(L.gateSummary)
  last.button:SetScript("OnClick", function()
    local data = ns.db and ns.db.lastSummary
    if type(data) == "table" then ns.Summary.Show(data, false) end
  end)
  f.last = last
end

-- Selects a spec on the Gate (G4). Locked specs can't be selected.
function Gate.Select(id)
  if not Gate.Playable(id) then return false end
  local m = meta()
  if m then m.spec = id end
  Gate.Refresh()
  Gate.Dress()
  return true
end

-- Spec icons, the selected spec's name and role, and the last-run line.
function Gate.Refresh()
  local f = Gate.frame
  if not f then return end
  local sel = Gate.SelectedSpec()
  for id, b in pairs(f.specButtons) do
    local playable = Gate.Playable(id)
    b.icon:SetDesaturated(not playable)
    b.icon:SetAlpha(playable and 1 or 0.5)
    b.ring:SetShown(id == sel)
    b:SetEnabled(playable)
    if b.SetMotionScriptsWhileDisabled then b:SetMotionScriptsWhileDisabled(true) end
  end
  local s = L.gateSpecs[sel]
  f.left.name:SetText(s.name)
  f.left.role:SetText(s.role)
  local data = ns.db and ns.db.lastSummary
  local has = type(data) == "table" and type(data.lines) == "table"
  f.last.text:SetText(has and L.gateLastRun:format(data.lines[2] or data.title or "") or L.gateNoRun)
  f.last.button:SetShown(has)
end

---------------------------------------------------------------------------
-- Showing and hiding with the run
---------------------------------------------------------------------------

function Gate.Build()
  if Gate.frame or not UI.blocks or not UI.frame then return end
  local main, b, c = UI.frame, UI.blocks, UI.CHROME
  local f = CreateFrame("Frame", "DreamfoldGate", main)
  f:SetPoint("TOPLEFT", b.strip, "BOTTOMLEFT", 0, -c.gap)
  f:SetPoint("BOTTOMRIGHT", main, "BOTTOMRIGHT", -c.pad, c.pad)
  f:SetFrameLevel((main.GetFrameLevel and main:GetFrameLevel() or 1) + 5)
  if f.SetClipsChildren then f:SetClipsChildren(true) end
  f:EnableMouse(true) -- clicks don't fall through to the hidden grid
  Gate.frame = f
  buildRoom(f)
  buildArt(f)
  buildControls(f)
  f:SetScript("OnSizeChanged", function() Gate.Layout() end)
  f:SetScript("OnShow", function()
    Gate.Layout()
    applyPortal(f)
    for _, ring in ipairs(f.rings) do ring.group:Play() end
    Gate.Refresh()
    Gate.Dress()
  end)
  f:Hide()
end

-- The Gate shows whenever no run is going; the run's blocks show otherwise.
function Gate.Update()
  if not UI.blocks then return end
  Gate.Build()
  local f = Gate.frame
  if not f then return end
  local up = ns.Explore.GetGame() == nil
  local b = UI.blocks
  b.grid:SetShown(not up)
  b.column:SetShown(not up)
  b.bar:SetShown(not up)
  if up and not f:IsShown() then f:Show() elseif not up and f:IsShown() then f:Hide() end
  if up then Gate.Refresh() end
  f.enter:SetShown(up and not (ns.Summary and ns.Summary.IsShown()))
end

function Gate.IsShown() return Gate.frame ~= nil and Gate.frame:IsShown() == true end
