-- /probe models: review every creature display by eye, 12 per page.
-- Each cell starts as "Pass"; click its button to mark it FAIL (wrong, broken,
-- untextured or unusable). Moving to another page or closing saves the page.
-- Results: AssetProbeDB.review.models[displayID] = "pass" | "fail"

local ADDON, ns = ...

local COLS, ROWS = 4, 3
local PER_PAGE = COLS * ROWS
local CELL_W, CELL_H = 160, 150
local MODEL_H = 112

local panel, cells, page

local function savePage()
  local review = ns.Review("models")
  for _, cell in ipairs(cells) do
    if cell.c then review[cell.c[1]] = cell.state end
  end
end

-- Saves immediately, so a /reload with the window still open loses nothing.
local function setState(cell, state)
  cell.state = state
  if cell.c then ns.Review("models")[cell.c[1]] = state end
  cell.toggle:SetText(state == "pass" and "Pass" or "|cffff4040FAIL|r")
end

local function showPage(n)
  local list = ns.UniqueDisplays()
  local pages = math.ceil(#list / PER_PAGE)
  page = math.max(1, math.min(n, pages))
  local review = ns.Review("models")
  for i, cell in ipairs(cells) do
    local c = list[(page - 1) * PER_PAGE + i]
    cell.c = c
    if c then
      cell:Show()
      cell.model:ClearModel()
      cell.model:SetDisplayInfo(c[1])
      cell.model:SetPortraitZoom(0)
      cell.model:SetFacing(0.5)
      cell.label:SetText(("%s %d\n%s / %s"):format(c[2], c[1], c[3], c[4]))
      setState(cell, review[c[1]] or "pass")
    else
      cell:Hide()
    end
  end
  panel.info:SetText(("Page %d / %d. Click a cell's button to mark it FAIL. Pages are saved when you leave them."):format(page, pages))
end

local function build()
  panel = ns.MakePanel("AssetProbeGallery", COLS * CELL_W + 24, ROWS * CELL_H + 90, "Creature displays")
  cells = {}
  for i = 1, PER_PAGE do
    local col, row = (i - 1) % COLS, math.floor((i - 1) / COLS)
    local cell = CreateFrame("Frame", nil, panel)
    cell:SetSize(CELL_W - 6, CELL_H - 6)
    cell:SetPoint("TOPLEFT", 12 + col * CELL_W, -40 - row * CELL_H)
    local bg = cell:CreateTexture(nil, "BACKGROUND")
    bg:SetAllPoints()
    bg:SetColorTexture(0.15, 0.15, 0.2, 1)
    cell.model = CreateFrame("PlayerModel", nil, cell)
    cell.model:SetPoint("TOPLEFT")
    cell.model:SetSize(CELL_W - 6, MODEL_H)
    cell.label = cell:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    cell.label:SetPoint("TOPLEFT", cell.model, "BOTTOMLEFT", 4, -2)
    cell.label:SetJustifyH("LEFT")
    cell.toggle = ns.Button(cell, "Pass", 54, function()
      setState(cell, cell.state == "pass" and "fail" or "pass")
    end)
    cell.toggle:SetPoint("BOTTOMRIGHT", -2, 2)
    cells[i] = cell
  end
  local prev = ns.Button(panel, "< Prev", 80, function() savePage(); showPage(page - 1) end)
  prev:SetPoint("BOTTOMRIGHT", -100, 8)
  local nxt = ns.Button(panel, "Next >", 80, function() savePage(); showPage(page + 1) end)
  nxt:SetPoint("BOTTOMRIGHT", -12, 8)
  panel:SetScript("OnHide", savePage)
end

ns.commands.models = function()
  if not panel then build() end
  panel:Show()
  showPage(page or 1)
end
