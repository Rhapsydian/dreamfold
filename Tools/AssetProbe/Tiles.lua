-- /probe tiles: ground textures at grid scale, 12 per page.
-- Tileset paths don't resolve by name in Forever, and SetTexture says yes to any
-- file ID, so the only existence test for tiles is whether they actually draw.
-- Each cell shows a 3x3 patch of 25 px tiles two ways:
--   left:  the whole texture shrunk into each tile
--   right: a quarter of the texture per tile (more detail, coarser pattern)
-- Click the cell's button to cycle: ok -> ugly -> blank.
--   ok    = draws and would work as a floor tile
--   ugly  = draws but doesn't read well at this size
--   blank = nothing drawn (the file is missing in this client)
-- Results: AssetProbeDB.review.tiles[fileID] = "ok" | "ugly" | "blank"
-- /probe tiles r2 (M0b): only round-2 ground tiles, then the indoor Vault textures
-- that passed the path check in /probe auto r2 (see ns.IndoorSurvivors).

local ADDON, ns = ...

local COLS, ROWS = 4, 3
local PER_PAGE = COLS * ROWS
local TILE = 25
local CELL_W, CELL_H = 2 * 3 * TILE + 26, 3 * TILE + 44
local NEXT_STATE = { ok = "ugly", ugly = "blank", blank = "ok" }
local STATE_TEXT = { ok = "ok", ugly = "|cffffd040ugly|r", blank = "|cffff4040blank|r" }

local panel, cells, page, tiles, tilesRound2

local function tileList()
  if tiles then return tiles end
  tiles = {}
  for _, c in ipairs(AssetProbe_Candidates.textures) do
    if c[3] == "tile" and (not tilesRound2 or c[5] == 2) then tiles[#tiles + 1] = c end
  end
  if tilesRound2 then
    local indoor, kept, all = ns.IndoorSurvivors()
    for _, c in ipairs(indoor) do tiles[#tiles + 1] = c end
    ns.Print(("tiles r2: indoor textures %d of %d passed the path check%s.")
      :format(kept, all, kept == 0 and " (none did, so all are shown)" or ""))
  end
  return tiles
end

local function savePage()
  local review = ns.Review("tiles")
  for _, cell in ipairs(cells) do
    if cell.c then review[cell.c[1]] = cell.state end
  end
end

-- Saves immediately, so a /reload with the window still open loses nothing.
local function setState(cell, state)
  cell.state = state
  if cell.c then ns.Review("tiles")[cell.c[1]] = state end
  cell.toggle:SetText(STATE_TEXT[state])
end

local function showPage(n)
  local list = tileList()
  local pages = math.ceil(#list / PER_PAGE)
  page = math.max(1, math.min(n, pages))
  local review = ns.Review("tiles")
  for i, cell in ipairs(cells) do
    local c = list[(page - 1) * PER_PAGE + i]
    cell.c = c
    if c then
      cell:Show()
      for _, t in ipairs(cell.full) do t:SetTexture(c[1]) end
      for _, t in ipairs(cell.crop) do t:SetTexture(c[1]); t:SetTexCoord(0, 0.25, 0, 0.25) end
      cell.label:SetText(("%s (%s%s)"):format(c[2]:match("([^\\]+)$"), c[4], c[3] == "indoor" and ", indoor" or ""))
      setState(cell, review[c[1]] or "ok")
    else
      cell:Hide()
    end
  end
  panel.info:SetText(("Page %d / %d. Button cycles ok > ugly > blank. Left: whole texture per tile. Right: quarter crop."):format(page, pages))
end

local function patch(cell, x)
  local list = {}
  for r = 0, 2 do
    for col = 0, 2 do
      local t = cell:CreateTexture(nil, "ARTWORK")
      t:SetSize(TILE, TILE)
      t:SetPoint("TOPLEFT", x + col * TILE, -r * TILE)
      list[#list + 1] = t
    end
  end
  return list
end

local function build()
  panel = ns.MakePanel("AssetProbeTiles", COLS * CELL_W + 24, ROWS * CELL_H + 90, "Ground tiles at 25 px")
  cells = {}
  for i = 1, PER_PAGE do
    local col, row = (i - 1) % COLS, math.floor((i - 1) / COLS)
    local cell = CreateFrame("Frame", nil, panel)
    cell:SetSize(CELL_W - 6, CELL_H - 6)
    cell:SetPoint("TOPLEFT", 12 + col * CELL_W, -40 - row * CELL_H)
    local bg = cell:CreateTexture(nil, "BACKGROUND")
    bg:SetAllPoints()
    bg:SetColorTexture(1, 0, 1, 0.25) -- magenta behind the tiles, so a blank tile is obvious
    cell.full = patch(cell, 0)
    cell.crop = patch(cell, 3 * TILE + 8)
    cell.label = cell:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    cell.label:SetPoint("TOPLEFT", 0, -3 * TILE - 4)
    cell.label:SetWidth(CELL_W - 70)
    cell.label:SetJustifyH("LEFT")
    cell.toggle = ns.Button(cell, "ok", 56, function() setState(cell, NEXT_STATE[cell.state]) end)
    cell.toggle:SetPoint("BOTTOMRIGHT", -2, 2)
    cells[i] = cell
  end
  local prev = ns.Button(panel, "< Prev", 80, function() savePage(); showPage(page - 1) end)
  prev:SetPoint("BOTTOMRIGHT", -100, 8)
  local nxt = ns.Button(panel, "Next >", 80, function() savePage(); showPage(page + 1) end)
  nxt:SetPoint("BOTTOMRIGHT", -12, 8)
  panel:SetScript("OnHide", savePage)
end

ns.commands.tiles = function(args)
  local r2 = ns.IsRound2(args)
  if r2 ~= tilesRound2 then tiles, page, tilesRound2 = nil, 1, r2 end -- switching lists
  if not panel then build() end
  panel:Show()
  showPage(page or 1)
end
