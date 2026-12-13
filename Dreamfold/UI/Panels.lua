-- The §10.1 blocks inside the main window, as empty named panels (D55, D75).
-- Later milestones fill them: ns.UI.blocks.you, .target, .log, .grid, .bar, .strip.
--
--   ┌ strip (location · cog · close) ───────────────┐
--   │ grid (grows with the window) │ you    (fixed)  │
--   │                              │ target (fixed)  │
--   ├ bar (the player's controls)  ┤ log    (rest)   │
--   └──────────────────────────────┴─────────────────┘
-- Mirror (D55) only swaps which side the column anchors to.
-- Session 16: the floor map (never used; the camera pans) became the log, gold/floor/rations
-- moved into YOU, TARGET grew for intent text, and the bar holds only controls.

local ADDON, ns = ...
local L = ns.L

local UI = ns.UI or {}
ns.UI = UI

-- Fixed chrome sizes in pixels (D75: only the grid pane grows).
UI.CHROME = { pad = 12, strip = 28, gap = 4, column = 240, bar = 74, you = 128, target = 240 }
UI.ROOM = { w = 15, h = 11 }  -- the largest fight room (D67) must always fit

-- Extra room a chrome style needs (session 16, UI/MainFrame.lua's ApplyChrome): above the
-- strip for a title bar, and at the strip's left for a corner portrait.
UI.chromeTop, UI.chromeLeft = 0, 0

-- Smallest window that still shows a whole fight room at this tile size.
function UI.MinSize(tile)
  local c = UI.CHROME
  local w = c.pad + UI.ROOM.w * tile + c.gap + c.column + c.pad
  local h = UI.chromeTop + c.pad + c.strip + c.gap + UI.ROOM.h * tile + c.gap + c.bar + c.pad
  return w, h
end

-- One block: tooltip-style backdrop plus a dim label in its top-left corner.
local function makeBlock(parent, label)
  local f = CreateFrame("Frame", nil, parent, "BackdropTemplate")
  f:SetBackdrop({
    bgFile = ns.Assets.Get("frame.panel.bg"),
    edgeFile = ns.Assets.Get("frame.panel.border"),
    tile = true, tileSize = 16, edgeSize = 12,
    insets = { left = 3, right = 3, top = 3, bottom = 3 },
  })
  f:SetBackdropColor(0.05, 0.05, 0.09, 0.85)
  f:SetBackdropBorderColor(0.6, 0.55, 0.45, 0.9)
  if label then
    f.label = f:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
    f.label:SetPoint("TOPLEFT", 8, -7)
    f.label:SetText(label)
  end
  return f
end

function UI.BuildPanels(main)
  local b = {}
  UI.blocks = b

  b.strip  = CreateFrame("Frame", nil, main)
  b.column = CreateFrame("Frame", nil, main)
  b.grid   = makeBlock(main, nil)
  b.bar    = makeBlock(main, nil)
  b.you    = makeBlock(b.column, L.blockYou)
  b.target = makeBlock(b.column, L.blockTarget)
  b.log    = makeBlock(b.column, L.blockLog)

  -- A layer above the grid viewport for messages and the "Enter the fold" button.
  b.grid.overlay = CreateFrame("Frame", nil, b.grid)
  b.grid.overlay:SetAllPoints()
  b.grid.overlay:SetFrameLevel(b.grid:GetFrameLevel() + 20)
  b.grid.empty = b.grid.overlay:CreateFontString(nil, "OVERLAY", "GameFontDisableLarge")
  b.grid.empty:SetPoint("CENTER", 0, 20)
  b.grid.empty:SetText(L.gridEmpty)

  -- A layer above everything in the window (session 15): the run summary and Merrow's bubble
  -- live here, so they show over the Gate as well as over the grid. They still anchor to the
  -- grid, which keeps its place (only hidden) while the Gate is up.
  b.top = CreateFrame("Frame", nil, main)
  b.top:SetAllPoints()
  b.top:SetFrameLevel((main.GetFrameLevel and main:GetFrameLevel() or 1) + 100)

  -- The log (session 16): its own panel under TARGET, newest at the bottom; the wheel scrolls back.
  local lines = CreateFrame("ScrollingMessageFrame", "DreamfoldLog", b.log)
  lines:SetPoint("TOPLEFT", b.log.label, "BOTTOMLEFT", 0, -6)
  lines:SetPoint("BOTTOMRIGHT", -8, 8)
  if lines.SetFontObject then lines:SetFontObject(GameFontHighlightSmall) end
  lines:SetJustifyH("LEFT")
  if lines.SetFading then lines:SetFading(false) end
  if lines.SetMaxLines then lines:SetMaxLines(UI.LOG_MAX) end
  if lines.SetSpacing then lines:SetSpacing(2) end
  lines:EnableMouseWheel(true)
  lines:SetScript("OnMouseWheel", function(self, delta)
    if delta > 0 then self:ScrollUp() else self:ScrollDown() end
  end)
  b.log.lines = lines

  -- The instruction line: bottom-left of the bar, clear of Undo Move and End Turn on the right.
  b.bar.instruction = b.bar:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
  b.bar.instruction:SetPoint("BOTTOMLEFT", 10, 10)
  b.bar.instruction:SetPoint("RIGHT", -(10 + 110 + 12), 0)
  b.bar.instruction:SetJustifyH("LEFT")
  b.bar.instruction:SetJustifyV("BOTTOM")
  if b.bar.instruction.SetMaxLines then b.bar.instruction:SetMaxLines(1) end

  b.strip.fanMade = b.strip:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
  b.strip.fanMade:SetPoint("LEFT", 4, 0)
  b.strip.fanMade:SetText(L.fanMadeLong)
  b.strip.location = b.strip:CreateFontString(nil, "OVERLAY", "GameFontNormal")
  b.strip.location:SetPoint("BOTTOM", 0, 1) -- sits below the header plate
  b.strip.location:SetText(L.locationNone)

  -- Inside the column: YOU and TARGET are fixed height, the map takes the rest.
  local c = UI.CHROME
  b.you:SetPoint("TOPLEFT"); b.you:SetPoint("TOPRIGHT"); b.you:SetHeight(c.you)
  b.target:SetPoint("TOPLEFT", b.you, "BOTTOMLEFT", 0, -c.gap)
  b.target:SetPoint("TOPRIGHT", b.you, "BOTTOMRIGHT", 0, -c.gap)
  b.target:SetHeight(c.target)
  b.log:SetPoint("TOPLEFT", b.target, "BOTTOMLEFT", 0, -c.gap)
  b.log:SetPoint("BOTTOMRIGHT")
  -- Gold, floor and rations: the foot of YOU (session 16; UI/Act.lua fills it).
  b.you.status = b.you:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
  b.you.status:SetPoint("BOTTOMLEFT", 10, 10)
  b.you.status:SetPoint("RIGHT", -10, 0)
  b.you.status:SetJustifyH("LEFT")
  b.you.status:SetText(L.goldRationsNone)

  return b
end

-- A square icon button for the bar (session 16), styled like the ability buttons: the icon
-- fills it, a hover highlight, a small key letter, and grey while disabled. Tooltips are the
-- caller's (OnEnter); the name goes in the tooltip, as there's no label.
UI.ICON = 40 -- session 16: the bar is just Undo Move + End Turn tall; icons fill it above the instruction
function UI.IconButton(parent, name, iconKey, key)
  local b = CreateFrame("Button", name, parent)
  b:SetSize(UI.ICON, UI.ICON)
  b.icon = b:CreateTexture(nil, "ARTWORK")
  b.icon:SetAllPoints()
  ns.Assets.SetTexture(b.icon, iconKey)
  if b.SetHighlightTexture then b:SetHighlightTexture("Interface\\Buttons\\ButtonHilight-Square", "ADD") end
  if key then
    b.key = b:CreateFontString(nil, "OVERLAY", "NumberFontNormalSmall")
    b.key:SetPoint("TOPLEFT", 2, -2)
    b.key:SetText(key)
  end
  b:SetScript("OnEnable", function(self) self.icon:SetDesaturated(false); self.icon:SetVertexColor(1, 1, 1) end)
  b:SetScript("OnDisable", function(self) self.icon:SetDesaturated(true); self.icon:SetVertexColor(0.6, 0.6, 0.6) end)
  b:SetScript("OnLeave", function() GameTooltip:Hide() end)
  return b
end

-- The bar's instruction line (session 16): what to do now, under the buttons (UI/Act.lua sets it).
function UI.SetInstruction(text)
  if UI.blocks then UI.blocks.bar.instruction:SetText(text or "") end
end

-- Adds a line to the log. UI.logLines mirrors what the panel holds (the last LOG_MAX).
UI.LOG_MAX = 100
UI.logLines = {}
function UI.Log(text)
  table.insert(UI.logLines, text)
  while #UI.logLines > UI.LOG_MAX do table.remove(UI.logLines, 1) end
  if UI.blocks then UI.blocks.log.lines:AddMessage(text) end
end

-- Empties the log (a run ended or was abandoned).
function UI.ClearLog()
  UI.logLines = {}
  if UI.blocks then UI.blocks.log.lines:Clear() end
end

function UI.SetLocation(text)
  if UI.blocks then UI.blocks.strip.location:SetText(text) end
end

-- Anchors the strip, grid, bar and column; mirror puts the column on the left.
function UI.Layout(main, mirror)
  local b, c = UI.blocks, UI.CHROME
  for _, f in ipairs({ b.strip, b.column, b.grid, b.bar }) do f:ClearAllPoints() end

  local t = c.pad + UI.chromeTop
  b.strip:SetPoint("TOPLEFT", c.pad + UI.chromeLeft, -t)
  b.strip:SetPoint("TOPRIGHT", -c.pad, -t)
  b.strip:SetHeight(c.strip)

  local top = -(t + c.strip + c.gap)
  local side, other = "RIGHT", "LEFT"
  local sign = 1
  if mirror then side, other, sign = "LEFT", "RIGHT", -1 end

  -- Column: full height under the strip, on `side`.
  b.column:SetPoint("TOP" .. side, -sign * c.pad, top)
  b.column:SetPoint("BOTTOM" .. side, -sign * c.pad, c.pad)
  b.column:SetWidth(c.column)

  -- Bar: along the bottom, from the far edge to the column.
  b.bar:SetPoint("BOTTOM" .. other, sign * c.pad, c.pad)
  b.bar:SetPoint("BOTTOM" .. side, b.column, "BOTTOM" .. other, -sign * c.gap, 0)
  b.bar:SetHeight(c.bar)

  -- Grid: everything that's left (D75).
  b.grid:SetPoint("TOP" .. other, sign * c.pad, top)
  b.grid:SetPoint("BOTTOM" .. side, b.bar, "TOP" .. side, 0, c.gap)
end
