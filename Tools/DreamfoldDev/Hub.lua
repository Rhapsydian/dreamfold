-- /probe hub (M0b): Hub art (hub-and-story.md, "For the M0b probe").
--   Merrow Vale   a human arcanist: the host:merrow display candidates
--   Somnaris      her true form, a green dragon: host:somnaris candidates plus Emeriss
--   Backdrop      Classic loading screens behind the Slumbering Gate; each path is
--                 checked (path -> GetTextureFileID, the check that works in Forever)
-- Each model has a Pick button; the backdrop has Prev / Next / Pick.
-- These are live models in a panel, as the Hub would use them (D1), not grid portraits.
-- Results: AssetProbeDB.review.hub = { merrow = displayID, somnaris = displayID,
--   backdrop = path, backdropChecks = { [path] = fileID | false } }

local ADDON, ns = ...

local BACKDROPS = {
  "Interface\\Glues\\LoadingScreens\\LoadScreenKarazhan",
  "Interface\\Glues\\LoadingScreens\\LoadScreenEnviroment",
  "Interface\\Glues\\LoadingScreens\\LoadScreenDungeon",
  "Interface\\Glues\\LoadingScreens\\LoadScreenEasternKingdom",
  "Interface\\Glues\\LoadingScreens\\LoadScreenKalimdor",
  "Interface\\Glues\\LoadingScreens\\LoadScreenHyjal",
  "Interface\\Glues\\LoadingScreens\\LoadScreenMonastery",
  "Interface\\Glues\\LoadingScreens\\LoadScreenDireMaul",
}
local MODEL_W, MODEL_H = 110, 140

local panel, backdrop, backdropIndex = nil, nil, 1

local function candidates(roles)
  local list, seen = {}, {}
  for _, c in ipairs(AssetProbe_Candidates.displays) do
    if roles[c[4]] and not seen[c[1]] then
      seen[c[1]] = true
      list[#list + 1] = c
    end
  end
  return list
end

-- One row of live models with a Pick button under each.
local function modelRow(title, y, list, key)
  local label = panel:CreateFontString(nil, "OVERLAY", "GameFontNormal")
  label:SetPoint("TOPLEFT", 12, y)
  label:SetText(title)
  for i, c in ipairs(list) do
    local x = 12 + (i - 1) * (MODEL_W + 6)
    local m = CreateFrame("PlayerModel", nil, panel)
    m:SetSize(MODEL_W, MODEL_H)
    m:SetPoint("TOPLEFT", x, y - 18)
    local bg = m:CreateTexture(nil, "BACKGROUND")
    bg:SetAllPoints()
    bg:SetColorTexture(0.12, 0.12, 0.16, 1)
    m:SetDisplayInfo(c[1])
    m:SetPortraitZoom(0)
    local b = ns.Button(panel, ("Pick %d"):format(c[1]), MODEL_W, function()
      ns.Review("hub")[key] = c[1]
      ns.Print(("hub: %s = display %d (%s)."):format(key, c[1], c[2]))
    end)
    b:SetPoint("TOPLEFT", x, y - 18 - MODEL_H - 2)
  end
  if #list == 0 then
    local none = panel:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    none:SetPoint("TOPLEFT", 12, y - 22)
    none:SetText("No candidates in Candidates.lua.")
  end
end

local function showBackdrop(i)
  backdropIndex = (i - 1) % #BACKDROPS + 1
  local path = BACKDROPS[backdropIndex]
  backdrop:SetTexture(path)
  local fileID = backdrop.GetTextureFileID and backdrop:GetTextureFileID() or nil
  local review = ns.Review("hub")
  review.backdropChecks = review.backdropChecks or {}
  review.backdropChecks[path] = fileID or false
  panel.info:SetText(("Backdrop %d / %d: %s | %s"):format(backdropIndex, #BACKDROPS,
    path:match("([^\\]+)$"), fileID and ("file " .. fileID) or "|cffff4040did not resolve|r"))
end

local function build()
  panel = ns.MakePanel("AssetProbeHub", 1000, 470, "Hub art")
  local merrow = candidates({ ["host:merrow"] = true })
  local somnaris = candidates({ ["host:somnaris"] = true, ["boss:emeriss"] = true })
  modelRow("Merrow Vale (human arcanist)", -36, merrow, "merrow")
  modelRow("Somnaris (green dragon)", -232, somnaris, "somnaris")

  local x0 = 600
  local label = panel:CreateFontString(nil, "OVERLAY", "GameFontNormal")
  label:SetPoint("TOPLEFT", x0, -36)
  label:SetText("Hub backdrop")
  backdrop = panel:CreateTexture(nil, "ARTWORK")
  backdrop:SetSize(384, 288)
  backdrop:SetPoint("TOPLEFT", x0, -54)
  local prev = ns.Button(panel, "< Prev", 80, function() showBackdrop(backdropIndex - 1) end)
  prev:SetPoint("TOPLEFT", x0, -350)
  local nxt = ns.Button(panel, "Next >", 80, function() showBackdrop(backdropIndex + 1) end)
  nxt:SetPoint("LEFT", prev, "RIGHT", 4, 0)
  local pick = ns.Button(panel, "Pick this one", 110, function()
    ns.Review("hub").backdrop = BACKDROPS[backdropIndex]
    ns.Print("hub: backdrop = " .. BACKDROPS[backdropIndex])
  end)
  pick:SetPoint("LEFT", nxt, "RIGHT", 12, 0)
  local own = ns.Button(panel, "None: our own art", 150, function()
    ns.Review("hub").backdrop = "own art"
    ns.Print("hub: backdrop = our own art.")
  end)
  own:SetPoint("TOPLEFT", x0, -378)
end

ns.commands.hub = function()
  if not panel then build() end
  panel:Show()
  showBackdrop(backdropIndex)
end
