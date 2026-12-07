-- /probe clip: do live models stay inside a clipping parent while it scrolls?
-- The dungeon grid will scroll its camera, so creatures near the edge must be
-- cut off at the grid's border instead of drawing over the side panel.
-- Two boxes, each outlined in red, each scrolling a row of live models back and forth:
--   left:  a ScrollFrame (the classic scrolling container)
--   right: a plain Frame with SetClipsChildren(true), moving its child
-- Watch the red borders. Answer for each box: do models stay inside, or leak out?
-- Results: AssetProbeDB.review.clip = { scroll = "ok"|"leak", clipframe = "ok"|"leak" }

local ADDON, ns = ...

local VIEW_W, VIEW_H = 260, 120
local CONTENT_W = 760
local SIZE = 40
local COUNT = 14

local panel

local function fillRow(parent)
  local displays = ns.UniqueDisplays()
  for i = 1, COUNT do
    local m = CreateFrame("PlayerModel", nil, parent)
    m:SetSize(SIZE, SIZE)
    m:SetPoint("TOPLEFT", 10 + (i - 1) * (SIZE + 14), -((i % 3) * 30 + 10))
    m:SetDisplayInfo(displays[i][1])
    m:SetPortraitZoom(1)
  end
end

local function offsetAt(t)
  return (math.sin(t * 0.6) * 0.5 + 0.5) * (CONTENT_W - VIEW_W)
end

local function box(x, title, key)
  local holder = CreateFrame("Frame", nil, panel)
  holder:SetSize(VIEW_W, VIEW_H)
  holder:SetPoint("TOPLEFT", x, -56)
  ns.Outline(holder, 1, 0.1, 0.1)
  local caption = panel:CreateFontString(nil, "OVERLAY", "GameFontNormal")
  caption:SetPoint("BOTTOMLEFT", holder, "TOPLEFT", 0, 4)
  caption:SetText(title)
  local ok = ns.Button(panel, "Stays inside", 110, function()
    ns.Review("clip")[key] = "ok"; panel.info:SetText("Saved: " .. title .. " = stays inside.")
  end)
  ok:SetPoint("TOPLEFT", holder, "BOTTOMLEFT", 0, -8)
  local leak = ns.Button(panel, "Leaks out", 110, function()
    ns.Review("clip")[key] = "leak"; panel.info:SetText("Saved: " .. title .. " = leaks out.")
  end)
  leak:SetPoint("LEFT", ok, "RIGHT", 6, 0)
  return holder
end

local function build()
  panel = ns.MakePanel("AssetProbeClip", 2 * VIEW_W + 60, VIEW_H + 140, "Clipping test")

  -- Left: ScrollFrame
  local left = box(20, "ScrollFrame", "scroll")
  local scroll = CreateFrame("ScrollFrame", nil, left)
  scroll:SetAllPoints()
  local content = CreateFrame("Frame", nil, scroll)
  content:SetSize(CONTENT_W, VIEW_H)
  scroll:SetScrollChild(content)
  fillRow(content)

  -- Right: plain Frame that clips its children
  local right = box(VIEW_W + 40, "Clipping Frame", "clipframe")
  local clipper = CreateFrame("Frame", nil, right)
  clipper:SetAllPoints()
  clipper:SetClipsChildren(true)
  local mover = CreateFrame("Frame", nil, clipper)
  mover:SetSize(CONTENT_W, VIEW_H)
  mover:SetPoint("TOPLEFT")
  fillRow(mover)

  local t = 0
  panel:SetScript("OnUpdate", function(_, elapsed)
    t = t + elapsed
    local off = offsetAt(t)
    scroll:SetHorizontalScroll(off)
    mover:SetPoint("TOPLEFT", -off, 0)
  end)
  panel.info:SetText("Watch the red borders while the rows scroll.")
end

ns.commands.clip = function()
  if not panel then build() end
  panel:Show()
end
