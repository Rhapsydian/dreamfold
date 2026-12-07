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
