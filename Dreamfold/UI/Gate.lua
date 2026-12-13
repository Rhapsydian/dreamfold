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
-- Coming back (D66, reworked in session 15): when a run ends you drop back through the portal,
-- land, and cheer (a win) or cry (a death); then the run's summary slides in. See Gate.Wake.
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
  -- Solid black behind the whole room (session 16): the floor's farthest strip stops a few px
  -- short of the horizon, and the window showed through that band.
  f.room.back = f:CreateTexture(nil, "BACKGROUND", nil, -8)
  f.room.back:SetAllPoints(f)
  f.room.back:SetColorTexture(0, 0, 0, 1)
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
  -- Dressing reloads the model, which resets its animation: a wake in progress re-applies it.
  f.you:SetScript("OnModelLoaded", function(m)
    if Gate.wakeAnim then pcall(m.SetAnimation, m, Gate.wakeAnim) end
  end)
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
  -- The frame is larger than the figure by headroom above and to the sides; view insets keep the
  -- camera framed on the inner area, so the figure stays the same size and place but a raised
  -- hand (a Tauren's cheer, session 15) draws into the headroom instead of clipping.
  local top, side = (a.you.top or 0) * k, (a.you.side or 0) * k
  if f.you.SetViewInsets then
    f.you:SetSize(a.you.w * k + 2 * side, a.you.h * k + top)
    -- Setting insets reloads the model as the player in their own gear (session 15), so only
    -- when they change, and then dress again a frame later.
    local key = math.floor(side) .. ":" .. math.floor(top)
    if Gate.insetKey ~= key then
      Gate.insetKey = key
      pcall(f.you.SetViewInsets, f.you, side, side, top, 0)
      if C_Timer and C_Timer.After then
        C_Timer.After(0, function() if Gate.IsShown() then Gate.Dress() end end)
      end
    end
  else
    f.you:SetSize(a.you.w * k, a.you.h * k)
  end
  Gate.k = k
  Gate.PlaceYou()
end

-- Your character's place: its spot on the floor, raised by Gate.youLift px (the drop out of
-- the portal while coming back, session 15).
Gate.youLift = 0
function Gate.PlaceYou()
  local f, k = Gate.frame, Gate.k
  if not f or not k then return end
  local a = art()
  f.you:ClearAllPoints()
  f.you:SetPoint("BOTTOM", f.box, "BOTTOM", 0, a.you.y * k + Gate.youLift)
end

-- How far above its spot your character starts so its middle sits on the portal's centre.
function Gate.PortalLift()
  local a, k = art(), Gate.k
  if not k then return 0 end
  local youMid = (a.you.y + a.you.h / 2) * k
  local portalMid = (a.stage.h / 2 + a.ringsY) * k
  return math.max(0, portalMid - youMid)
end

-- Slides your character from the portal's centre down to its spot over `time` seconds
-- (ease-in, like a fall). The figure is one frame, so this is one anchor change a frame.
function Gate.DropFromPortal(time)
  local f = Gate.frame
  local lift = Gate.PortalLift()
  if not f or lift <= 0 or time <= 0 then return end
  local t = 0
  Gate.youLift = lift
  Gate.PlaceYou()
  f.you:SetScript("OnUpdate", function(self, dt)
    t = t + dt
    local p = math.min(1, t / time)
    Gate.youLift = lift * (1 - p * p)
    Gate.PlaceYou()
    if p >= 1 then self:SetScript("OnUpdate", nil) end
  end)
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
  enter:SetScript("OnClick", function() Gate.Depart() end)
  f.enter = enter

  -- The locked links (G5), bottom right.
  local function link(name, label, tip)
    local b = CreateFrame("Button", name, f, "UIPanelButtonTemplate")
    b:SetFrameLevel(level)
    b:SetSize(150, 26)
    b:SetText(label) -- no icon (session 16: icons don't sit well in the standard button)
    b:SetEnabled(false)
    b:SetScript("OnEnter", function(self) tooltip(self, label, tip .. "\n" .. L.gateComing) end)
    b:SetScript("OnLeave", function() GameTooltip:Hide() end)
    if b.SetMotionScriptsWhileDisabled then b:SetMotionScriptsWhileDisabled(true) end
    return b
  end
  f.lucidity = link("DreamfoldGateLucidity", L.gateLucidity, L.gateLucidityTip)
  f.lucidity:SetPoint("BOTTOMRIGHT", -10, 10)
  f.journal = link("DreamfoldGateJournal", L.gateJournal, L.gateJournalTip)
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

-- Under the strip, filling the window to its inner edge (a chrome style's portrait inset on
-- the strip doesn't move it; session 16).
function Gate.Anchor()
  local f, main, b, c = Gate.frame, UI.frame, UI.blocks, UI.CHROME
  if not f then return end
  f:ClearAllPoints()
  f:SetPoint("TOPLEFT", b.strip, "BOTTOMLEFT", -UI.chromeLeft, -c.gap)
  f:SetPoint("BOTTOMRIGHT", main, "BOTTOMRIGHT", -c.pad, c.pad)
end

function Gate.Build()
  if Gate.frame or not UI.blocks or not UI.frame then return end
  local main, b, c = UI.frame, UI.blocks, UI.CHROME
  local f = CreateFrame("Frame", "DreamfoldGate", main)
  Gate.frame = f
  Gate.Anchor()
  f:SetFrameLevel((main.GetFrameLevel and main:GetFrameLevel() or 1) + 5)
  if f.SetClipsChildren then f:SetClipsChildren(true) end
  f:EnableMouse(true) -- clicks don't fall through to the hidden grid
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
  f.enter:SetShown(up and not Gate.waking and not Gate.departing
    and not (ns.Summary and ns.Summary.IsShown()))
end

function Gate.IsShown() return Gate.frame ~= nil and Gate.frame:IsShown() == true end

---------------------------------------------------------------------------
-- Coming back (D66, session 15): fall, land, cheer or cry, then the summary
---------------------------------------------------------------------------

-- Seconds at Normal speed; Fast halves them, Instant skips straight to the summary.
Gate.WAKE = {
  -- Back through the portal (the user's design, session 15, replacing the sleep-and-wake):
  -- you fade in mid-fall (40), land (39), then cheer (68) after a win or cry (77) after a
  -- death, then stand (0) and the summary slides in.
  fadeIn = 0.6,                             -- runs on past the fall, through the landing
  fall   = { 40, 0.2 },                     -- while sliding down out of the portal
  land   = { 39, 0.6 },
  won    = { 68, 2.2 },
  fell   = { 77, 2.6 },
  stand  = 0.4,
}

local function setAnim(id)
  Gate.wakeAnim = id
  local f = Gate.frame
  if f then pcall(f.you.SetAnimation, f.you, id) end
end

local function cancelWake()
  for _, t in ipairs(Gate.wakeTimers or {}) do t:Cancel() end
  Gate.wakeTimers = {}
end

-- Ends a wake now: standing, the summary in, Enter back. A click on the Gate skips to here.
function Gate.FinishWake()
  if not Gate.waking then return end
  local data = Gate.waking.data
  cancelWake()
  Gate.waking = nil
  setAnim(0)
  Gate.wakeAnim = nil
  if Gate.frame then
    Gate.frame:SetScript("OnMouseDown", nil)
    Gate.frame.you:SetAlpha(1)
    Gate.frame.you:SetScript("OnUpdate", nil) -- a skip lands you at once
  end
  Gate.youLift = 0
  Gate.PlaceYou()
  if data and ns.Summary then ns.Summary.Show(data, false, true) end
  Gate.Update()
end

-- Opens the Gate on a finished run: kind "fell" or "won", data its summary (saved at once, so
-- the last-run line is right even if the wake is skipped or the window closed).
function Gate.Wake(kind, data)
  cancelWake()
  if data and ns.db then ns.db.lastSummary = data end
  Gate.waking = { kind = kind, data = data }
  Gate.Update()
  local factor = ns.Fight and ns.Fight.SpeedFactor() or 1
  if factor <= 0 or not Gate.frame or not C_Timer or not C_Timer.NewTimer then
    Gate.FinishWake()
    return
  end
  Gate.frame:SetScript("OnMouseDown", function() Gate.FinishWake() end)
  local W = Gate.WAKE
  local emote = W[kind] or W.won
  local you = Gate.frame.you
  local beats = {
    { W.fall[1], W.fall[2], function()
        you:SetAlpha(0)
        if UIFrameFadeIn then UIFrameFadeIn(you, W.fadeIn * factor, 0, 1) else you:SetAlpha(1) end
        Gate.DropFromPortal(W.fall[2] * factor)
      end },
    { W.land[1], W.land[2] },
    { emote[1], emote[2] },
    { 0, W.stand },
  }
  local function beat(i)
    local b = beats[i]
    if not b then Gate.FinishWake() return end
    setAnim(b[1])
    if b[3] then b[3]() end
    Gate.wakeTimers = { C_Timer.NewTimer(b[2] * factor, function() beat(i + 1) end) }
  end
  beat(1)
end

function Gate.IsWaking() return Gate.waking ~= nil end

---------------------------------------------------------------------------
-- Departing (session 15): Enter turns you to face the portal, you jump (37) and rise into it,
-- fading out; then the run starts. The mirror of coming back.
---------------------------------------------------------------------------

Gate.DEPART = {
  turn = 0.4,   -- turning round to face the portal
  jump = 0.7,   -- the jump: rising toward the portal and fading out
  walk = 4,     -- the animation while turning (a few steps round, not a slide)
  rise = 0.6,   -- how far up the jump goes, as a share of the way to the portal's centre
}

-- Runs fn(p) each frame for p from 0 to 1 over `time` seconds on your figure.
local function tween(time, fn)
  local you, t = Gate.frame.you, 0
  fn(0)
  you:SetScript("OnUpdate", function(self, dt)
    t = t + dt
    local p = math.min(1, t / time)
    fn(p)
    if p >= 1 then self:SetScript("OnUpdate", nil) end
  end)
end

-- Ends a departure now and starts the run. A click on the Gate skips to here.
function Gate.FinishDepart()
  local d = Gate.departing
  if not d then return end
  cancelWake()
  Gate.departing = nil
  local f = Gate.frame
  if f then
    f:SetScript("OnMouseDown", nil)
    f.you:SetScript("OnUpdate", nil)
    if UIFrameFadeRemoveFrame then UIFrameFadeRemoveFrame(f.you) end
    f.you:SetAlpha(1)
    pcall(f.you.SetFacing, f.you, d.facing)
  end
  setAnim(0)
  Gate.youLift = 0
  Gate.PlaceYou()
  ns.Explore.StartRun()
end

-- Enter: the departure, then the run (Instant speed starts it at once).
function Gate.Depart()
  if Gate.departing or Gate.waking then return end
  local factor = ns.Fight and ns.Fight.SpeedFactor() or 1
  local f = Gate.frame
  if factor <= 0 or not f or not f:IsShown() or not (C_Timer and C_Timer.NewTimer) then
    ns.Explore.StartRun()
    return
  end
  local you, D = f.you, Gate.DEPART
  local facing = you.GetFacing and you:GetFacing() or 0
  if type(facing) ~= "number" then facing = 0 end
  Gate.departing = { facing = facing }
  Gate.Update()
  f:SetScript("OnMouseDown", function() Gate.FinishDepart() end)
  -- Turn round (half a turn) to face the portal behind you, walking.
  setAnim(D.walk)
  tween(D.turn * factor, function(p) pcall(you.SetFacing, you, facing + math.pi * p) end)
  Gate.wakeTimers = { C_Timer.NewTimer(D.turn * factor, function()
    -- Jump up into the portal, fading out (ease-out: fast off the floor, slowing at the top).
    local lift = Gate.PortalLift() * D.rise
    setAnim(37)
    if UIFrameFadeOut then UIFrameFadeOut(you, D.jump * factor, 1, 0) else you:SetAlpha(0) end
    tween(D.jump * factor, function(p)
      Gate.youLift = lift * (1 - (1 - p) * (1 - p))
      Gate.PlaceYou()
    end)
    Gate.wakeTimers = { C_Timer.NewTimer(D.jump * factor, Gate.FinishDepart) }
  end) }
end

function Gate.IsDeparting() return Gate.departing ~= nil end

-- Dev only (session 15): /dreamfold anim <id> plays one animation on the Gate's figure, as the
-- probe's Dress page did, to find the death's wake by hand (e.g. 100, then 8, then 0).
ns.commands.anim = function(arg)
  local id = tonumber(arg)
  if not id or not Gate.IsShown() then ns.Print(L.animUsage) return end
  cancelWake()
  Gate.waking, Gate.wakeAnim = nil, nil
  Gate.frame.you:SetAlpha(1)
  setAnim(id)
  Gate.wakeAnim = nil -- don't re-apply it on a reload of the model
  ns.Print(L.animPlaying:format(id))
end

-- Dev only (session 15): /dreamfold wake fell | won replays a wake on the Gate (no run going),
-- with the last summary, to judge the animations without ending a run.
ns.commands.wake = function(arg)
  local kind = (arg == "won") and "won" or "fell"
  if ns.Explore.GetGame() then ns.Print(L.wakeNeedsGate) return end
  if not UI.frame or not UI.frame:IsShown() then UI.Show() end
  if ns.Summary and ns.Summary.IsShown() then ns.Summary.Dismiss(false) end
  Gate.Wake(kind, ns.db and ns.db.lastSummary)
end
