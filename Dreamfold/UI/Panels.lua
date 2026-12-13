-- The §10.1 blocks inside the main window, as empty named panels (D55, D75).
-- Later milestones fill them: ns.UI.blocks.you, .target, .map, .grid, .bar, .strip.
--
--   ┌ strip (location · cog · close) ───────────────┐
--   │ grid (grows with the window) │ you    (fixed)  │
--   │                              │ target          │
--   ├ bar (abilities, log, End Turn)┤ map (rest)      │
--   └──────────────────────────────┴─────────────────┘
-- Mirror (D55) only swaps which side the column anchors to.

local ADDON, ns = ...
local L = ns.L

local UI = ns.UI or {}
ns.UI = UI

-- Fixed chrome sizes in pixels (D75: only the grid pane grows).
UI.CHROME = { pad = 12, strip = 28, gap = 4, column = 240, bar = 88, you = 150, target = 186 }
UI.ROOM = { w = 15, h = 11 }  -- the largest fight room (D67) must always fit

-- Smallest window that still shows a whole fight room at this tile size.
function UI.MinSize(tile)
  local c = UI.CHROME
  local w = c.pad + UI.ROOM.w * tile + c.gap + c.column + c.pad
  local h = c.pad + c.strip + c.gap + UI.ROOM.h * tile + c.gap + c.bar + c.pad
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
  b.bar    = makeBlock(main, L.blockBar)
  b.you    = makeBlock(b.column, L.blockYou)
  b.target = makeBlock(b.column, L.blockTarget)
  b.map    = makeBlock(b.column, L.blockMap)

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

  -- The log: the last 3 lines, bottom-left of the bar (§10.1).
  b.bar.log = b.bar:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
  b.bar.log:SetPoint("BOTTOMLEFT", 10, 8)
  b.bar.log:SetPoint("RIGHT", -10, 0)
  b.bar.log:SetJustifyH("LEFT")
  b.bar.log:SetJustifyV("BOTTOM")
  b.bar.log:SetSpacing(2)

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
  b.map:SetPoint("TOPLEFT", b.target, "BOTTOMLEFT", 0, -c.gap)
  b.map:SetPoint("BOTTOMRIGHT")
  b.map.status = b.map:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
  b.map.status:SetPoint("TOPLEFT", b.map.label, "BOTTOMLEFT", 0, -4)
  b.map.status:SetText(L.goldRationsNone)

  return b
end

-- Adds a line to the log, keeping the last 3 (the bar shows only those).
UI.logLines = {}
function UI.Log(text)
  table.insert(UI.logLines, text)
  while #UI.logLines > 3 do table.remove(UI.logLines, 1) end
  if UI.blocks then UI.blocks.bar.log:SetText(table.concat(UI.logLines, "\n")) end
end

function UI.SetLocation(text)
  if UI.blocks then UI.blocks.strip.location:SetText(text) end
end

-- Anchors the strip, grid, bar and column; mirror puts the column on the left.
function UI.Layout(main, mirror)
  local b, c = UI.blocks, UI.CHROME
  for _, f in ipairs({ b.strip, b.column, b.grid, b.bar }) do f:ClearAllPoints() end

  b.strip:SetPoint("TOPLEFT", c.pad, -c.pad)
  b.strip:SetPoint("TOPRIGHT", -c.pad, -c.pad)
  b.strip:SetHeight(c.strip)

  local top = -(c.pad + c.strip + c.gap)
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
