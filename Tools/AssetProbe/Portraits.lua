-- /probe portraits: the portrait-sharing test.
-- Every portrait from SetPortraitTextureFromCreatureDisplayID came back named
-- "RTPortrait1", which suggests one shared render target. This screen draws 8
-- different creatures as static portraits at the same time (top row), with
-- live models of the same creatures underneath for comparison. If the top row
-- shows 8 different faces, static portraits can work as grid tokens; if it
-- shows the same face 8 times, they can't.
-- Results: AssetProbeDB.review.portraits = { answer, textures = { ... } }

local ADDON, ns = ...

local PICKS = { "fleshgolem", "wisp", "arcanegolem", "satyr", "medivh", "dryad", "imp", "gargoyle" }
local SIZE, GAP = 72, 8

local panel, slots

local function pickDisplays()
  local chosen = {}
  for _, name in ipairs(PICKS) do
    for _, c in ipairs(AssetProbe_Candidates.displays) do
      if c[2] == name then chosen[#chosen + 1] = c; break end
    end
  end
  return chosen
end

local function draw()
  local api = _G.SetPortraitTextureFromCreatureDisplayID
  local review = ns.Review("portraits")
  review.textures = {}
  for i, s in ipairs(slots) do
    s.portrait:SetTexture(nil)
    if api then pcall(api, s.portrait, s.c[1]) end
    s.model:ClearModel()
    s.model:SetDisplayInfo(s.c[1])
    s.model:SetPortraitZoom(1)
  end
  C_Timer.After(1, function()
    for i, s in ipairs(slots) do review.textures[i] = s.c[2] .. "=" .. tostring(s.portrait:GetTexture()) end
  end)
end

local function answer(value)
  ns.Review("portraits").answer = value
  panel.info:SetText("Saved: " .. value .. ". You can close this window.")
end

local function build()
  local chosen = pickDisplays()
  local width = #chosen * (SIZE + GAP) + 24
  panel = ns.MakePanel("AssetProbePortraits", math.max(width, 520), 2 * SIZE + 150, "Portrait-sharing test")
  local hint = panel:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
  hint:SetPoint("TOPLEFT", 12, -34)
  hint:SetText("Top: static portraits. Bottom: live models of the same creatures.")
  slots = {}
  for i, c in ipairs(chosen) do
    local x = 12 + (i - 1) * (SIZE + GAP)
    local s = { c = c }
    s.portrait = panel:CreateTexture(nil, "ARTWORK")
    s.portrait:SetSize(SIZE, SIZE)
    s.portrait:SetPoint("TOPLEFT", x, -52)
    s.model = CreateFrame("PlayerModel", nil, panel)
    s.model:SetSize(SIZE, SIZE)
    s.model:SetPoint("TOPLEFT", x, -52 - SIZE - 6)
    local label = panel:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    label:SetPoint("TOP", s.model, "BOTTOM", 0, -2)
    label:SetText(c[2])
    slots[i] = s
  end
  local q = panel:CreateFontString(nil, "OVERLAY", "GameFontNormal")
  q:SetPoint("BOTTOMLEFT", 12, 40)
  q:SetText("Does the top row show 8 different creatures?")
  local b1 = ns.Button(panel, "All different", 110, function() answer("different") end)
  b1:SetPoint("BOTTOMLEFT", 12, 12)
  local b2 = ns.Button(panel, "All the same", 110, function() answer("same") end)
  b2:SetPoint("LEFT", b1, "RIGHT", 6, 0)
  local b3 = ns.Button(panel, "Mixed / blank", 110, function() answer("mixed") end)
  b3:SetPoint("LEFT", b2, "RIGHT", 6, 0)
  local redraw = ns.Button(panel, "Redraw", 80, draw)
  redraw:SetPoint("LEFT", b3, "RIGHT", 16, 0)
  panel.info:ClearAllPoints()
  panel.info:SetPoint("BOTTOMRIGHT", -12, 44)
end

ns.commands.portraits = function()
  if not panel then build() end
  panel:Show()
  draw()
end
