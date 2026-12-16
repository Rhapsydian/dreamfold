-- Shared UI helpers for the review screens (CP3): panels, buttons, saved review tables.

local ADDON, ns = ...

function ns.Button(parent, text, width, onClick)
  local b = CreateFrame("Button", nil, parent, "UIPanelButtonTemplate")
  b:SetSize(width, 22)
  b:SetText(text)
  b:SetScript("OnClick", onClick)
  return b
end

-- A movable dark panel with a title, a Close button and an info line at the bottom.
function ns.MakePanel(name, width, height, title)
  local p = CreateFrame("Frame", name, UIParent)
  p:SetSize(width, height)
  p:SetPoint("CENTER")
  p:SetFrameStrata("DIALOG")
  p:SetToplevel(true)
  p:SetMovable(true)
  p:EnableMouse(true)
  p:RegisterForDrag("LeftButton")
  p:SetScript("OnDragStart", p.StartMoving)
  p:SetScript("OnDragStop", p.StopMovingOrSizing)
  local bg = p:CreateTexture(nil, "BACKGROUND")
  bg:SetAllPoints()
  bg:SetColorTexture(0.05, 0.05, 0.08, 0.95)
  p.title = p:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
  p.title:SetPoint("TOP", 0, -10)
  p.title:SetText(title)
  p.info = p:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
  p.info:SetPoint("BOTTOMLEFT", 12, 14)
  p.info:SetJustifyH("LEFT")
  local close = ns.Button(p, "Close", 70, function() p:Hide() end)
  close:SetPoint("TOPRIGHT", -8, -8)
  p:Hide()
  return p
end

-- A wrapping grid of icon buttons, any of them marked as on. o = {
--   size, per      an icon's pixels (30), and how many to a line
--   icon(v)        its texture     tip(owner, v)  shows its tooltip     pick(v)  a click }
-- grid:Fill(list) shows one icon per value (again: a new list) and returns the height it takes.
-- grid:Mark(fn) lights those where fn(value) is true. grid:SetEnabled(on) stops clicks, not tooltips.
function ns.IconGrid(parent, x, y, o)
  local size = o.size or 30
  local grid = { buttons = {} }
  local function make(i)
    local b = CreateFrame("Button", nil, parent)
    b:SetSize(size, size)
    b:SetPoint("TOPLEFT", x + ((i - 1) % o.per) * (size + 4), y - math.floor((i - 1) / o.per) * (size + 4))
    b.edge = b:CreateTexture(nil, "BACKGROUND")
    b.edge:SetPoint("TOPLEFT", -2, 2); b.edge:SetPoint("BOTTOMRIGHT", 2, -2)
    b.edge:SetColorTexture(1, 0.82, 0, 1)
    b.icon = b:CreateTexture(nil, "ARTWORK")
    b.icon:SetAllPoints()
    b:SetMotionScriptsWhileDisabled(true)
    b:SetScript("OnClick", function(self) o.pick(self.value) end)
    b:SetScript("OnEnter", function(self) o.tip(self, self.value) end)
    b:SetScript("OnLeave", function() GameTooltip:Hide() end)
    grid.buttons[i] = b
    return b
  end
  function grid:Fill(list)
    for i, v in ipairs(list) do
      local b = self.buttons[i] or make(i)
      b.value = v
      b.icon:SetTexture(o.icon(v))
      b:Show()
    end
    for i = #list + 1, #self.buttons do self.buttons[i]:Hide() end
    return math.ceil(#list / o.per) * (size + 4)
  end
  function grid:Mark(fn)
    for _, b in ipairs(self.buttons) do
      b.on = b.value ~= nil and fn(b.value) and true or false
      b.edge:SetShown(b.on)
      b.icon:SetDesaturated(not b.on)
      b.icon:SetAlpha(b.on and 1 or 0.6)
    end
  end
  function grid:SetEnabled(on)
    for _, b in ipairs(self.buttons) do b:SetEnabled(on) end
  end
  -- The button showing value v, for tests.
  function grid:Of(v)
    for _, b in ipairs(self.buttons) do if b.value == v and b:IsShown() then return b end end
  end
  return grid
end

-- A page the mouse wheel scrolls once its content is taller than it: the frame to place, and
-- `content` to build on. Call scroll:Fit(height) when the content's height is known.
function ns.ScrollPage(parent, width)
  local scroll = CreateFrame("ScrollFrame", nil, parent)
  local content = CreateFrame("Frame", nil, scroll)
  content:SetSize(width, 1)
  scroll:SetScrollChild(content)
  scroll.content = content
  scroll:EnableMouseWheel(true)
  scroll.at = 0
  local function go(self, to)
    local spare = math.max(0, (content:GetHeight() or 0) - (self:GetHeight() or 0))
    self.at = math.max(0, math.min(spare, to))
    self:SetVerticalScroll(self.at)
  end
  scroll:SetScript("OnMouseWheel", function(self, delta) go(self, self.at - delta * 30) end)
  function scroll:Fit(height)
    content:SetHeight(height)
    go(self, self.at)
  end
  return scroll
end

-- A one-pixel colored outline around a frame (used to show clip boundaries).
function ns.Outline(frame, r, g, b)
  local edges = {
    { "TOPLEFT", "TOPRIGHT", nil, 1 }, { "BOTTOMLEFT", "BOTTOMRIGHT", nil, 1 },
    { "TOPLEFT", "BOTTOMLEFT", 1, nil }, { "TOPRIGHT", "BOTTOMRIGHT", 1, nil },
  }
  for _, e in ipairs(edges) do
    local t = frame:CreateTexture(nil, "OVERLAY")
    t:SetColorTexture(r, g, b, 1)
    t:SetPoint(e[1]); t:SetPoint(e[2])
    if e[3] then t:SetWidth(e[3]) else t:SetHeight(e[4]) end
  end
end

-- Saved review results: AssetProbeDB.review[key], created on first use.
function ns.Review(key)
  AssetProbeDB.review = AssetProbeDB.review or {}
  AssetProbeDB.review[key] = AssetProbeDB.review[key] or {}
  return AssetProbeDB.review[key]
end

-- Display candidates without duplicates (a creature type can appear in two biomes).
function ns.UniqueDisplays()
  if ns.uniqueDisplays then return ns.uniqueDisplays end
  local list, seen = {}, {}
  for _, c in ipairs(AssetProbe_Candidates.displays) do
    if not seen[c[1]] then
      seen[c[1]] = true
      list[#list + 1] = c
    end
  end
  ns.uniqueDisplays = list
  return list
end
