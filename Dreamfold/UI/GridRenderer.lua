-- Draws the exploring state into the grid pane (§10.1 layers, D67, D77, D78).
--
-- Only the tiles inside the viewport exist as textures: a pool of cells sized to the pane,
-- re-pointed at floor tiles whenever the camera moves, so cost doesn't grow with the floor.
-- Per cell, bottom to top:
--   BACKGROUND  ground   floor / corridor / wall texture, repeating every 4 tiles (D1)
--   BORDER      grid     the soft dark grid at 60%
--   ARTWORK     icon     a side-room door icon (D37) or the exit
--   OVERLAY     fog      explored but out of sight: dimmed (D77); never-seen tiles aren't drawn
-- Units (portrait + ring) are pooled frames above the cells.
--
-- The renderer only reads the game (Game/State.lua). Clicks are reported to GR.onClick.

local ADDON, ns = ...
local UI = ns.UI

local GR = {}
ns.GridRenderer = GR

local T = ns.MapGen.T
local GROUND_REPEAT = 4                  -- D1: the ground pattern repeats every 4 tiles
local WALL_TINT = { 0.55, 0.55, 0.6 }    -- D78: rock, darkened
local FOG_ALPHA = 0.55                   -- explored, out of sight
local GRID_ALPHA = 0.6                   -- D1: soft dark grid at 60%
local RING = {
  hostile = { 0.85, 0.2, 0.2 },
  friendly = { 0.3, 0.85, 0.3 },
  elite = { 1, 0.8, 0.2 },
}
GR.RING = RING

local viewport, cells, units = nil, {}, {}
GR.cells, GR.units = cells, units -- exposed for tests
local game
GR.camX, GR.camY = 1, 1  -- floor tile shown in the top-left cell
GR.cols, GR.rows = 0, 0  -- cells in the pool (the viewport plus a partial row/column)
GR.viewCols, GR.viewRows = 0, 0 -- whole tiles that fit, used by the camera

local function tileSize() return ns.db.settings.tileSize end

---------------------------------------------------------------------------
-- Cells and units
---------------------------------------------------------------------------

local function makeCell()
  local c = {}
  c.ground = viewport:CreateTexture(nil, "BACKGROUND")
  c.grid = viewport:CreateTexture(nil, "BORDER")
  c.grid:SetTexture(ns.Assets.Get("grid.soft"))
  c.grid:SetAlpha(GRID_ALPHA)
  c.icon = viewport:CreateTexture(nil, "ARTWORK")
  c.fog = viewport:CreateTexture(nil, "OVERLAY")
  c.fog:SetColorTexture(0, 0, 0, FOG_ALPHA)
  return c
end

local function placeCell(c, col, row, size)
  local x, y = (col - 1) * size, -(row - 1) * size
  for _, t in ipairs({ c.ground, c.grid, c.fog }) do
    t:ClearAllPoints()
    t:SetPoint("TOPLEFT", viewport, "TOPLEFT", x, y)
    t:SetSize(size, size)
  end
  local inset = math.floor(size * 0.2)
  c.icon:ClearAllPoints()
  c.icon:SetPoint("TOPLEFT", viewport, "TOPLEFT", x + inset, y - inset)
  c.icon:SetSize(size - 2 * inset, size - 2 * inset)
end

local function hideCell(c)
  c.ground:Hide(); c.grid:Hide(); c.icon:Hide(); c.fog:Hide()
end

local function getUnit(n)
  local u = units[n]
  if not u then
    u = CreateFrame("Frame", nil, viewport)
    u:SetFrameLevel(viewport:GetFrameLevel() + 5)
    u.portrait = u:CreateTexture(nil, "ARTWORK")
    u.ring = u:CreateTexture(nil, "OVERLAY")
    u.ring:SetTexture(ns.Assets.Get("unit.ring"))
    u.ring:SetAllPoints()
    units[n] = u
  end
  return u
end

---------------------------------------------------------------------------
-- Viewport
---------------------------------------------------------------------------

-- Re-sizes the cell pool for the current pane and tile size, then redraws.
function GR.Rebuild()
  if not viewport then return end
  local size = tileSize()
  local w, h = viewport:GetWidth(), viewport:GetHeight()
  GR.viewCols, GR.viewRows = math.max(1, math.floor(w / size)), math.max(1, math.floor(h / size))
  GR.cols, GR.rows = math.ceil(w / size) + 1, math.ceil(h / size) + 1
  local needed = GR.cols * GR.rows
  for i = 1, needed do
    cells[i] = cells[i] or makeCell()
    placeCell(cells[i], (i - 1) % GR.cols + 1, math.floor((i - 1) / GR.cols) + 1, size)
  end
  for i = needed + 1, #cells do hideCell(cells[i]) end
  for _, u in ipairs(units) do u:SetSize(size, size) end
  GR.Follow(true)
end

function GR.Attach(block)
  viewport = CreateFrame("Frame", nil, block)
  viewport:SetPoint("TOPLEFT", 4, -4)
  viewport:SetPoint("BOTTOMRIGHT", -4, 4)
  viewport:SetClipsChildren(true)
  viewport:EnableMouse(true)
  local bg = viewport:CreateTexture(nil, "BACKGROUND", nil, -8)
  bg:SetAllPoints()
  bg:SetColorTexture(0, 0, 0, 1)
  viewport:SetScript("OnSizeChanged", function() GR.Rebuild() end)
  viewport:SetScript("OnMouseUp", function(self, button)
    if not game or not GR.onClick then return end
    local x, y = GR.TileAtCursor()
    if x then GR.onClick(x, y, button) end
  end)
  GR.viewport = viewport
  GR.Rebuild()
end

-- Floor tile under the mouse, or nil.
function GR.TileAtCursor()
  local cx, cy = GetCursorPosition()
  local scale = viewport:GetEffectiveScale()
  local left, top = viewport:GetLeft(), viewport:GetTop()
  if not left then return nil end
  local px, py = cx / scale - left, top - cy / scale
  if px < 0 or py < 0 then return nil end
  local size = tileSize()
  return GR.camX + math.floor(px / size), GR.camY + math.floor(py / size)
end

---------------------------------------------------------------------------
-- Camera (follows with a dead zone; clamped; small floors are centered)
---------------------------------------------------------------------------

local function clampAxis(cam, view, length)
  if length <= view then
    return 1 - math.floor((view - length) / 2) -- center a floor smaller than the pane
  end
  return math.max(1, math.min(cam, length - view + 1))
end

-- Keeps the player inside the middle third of the view; recenters when they leave it.
function GR.Follow(force)
  if not game then GR.Refresh() return end
  local p, f = game.run.player, game.floor
  local relX, relY = p.x - GR.camX, p.y - GR.camY
  local loX, hiX = GR.viewCols / 3, GR.viewCols * 2 / 3
  local loY, hiY = GR.viewRows / 3, GR.viewRows * 2 / 3
  if force or relX < loX or relX >= hiX then GR.camX = p.x - math.floor(GR.viewCols / 2) end
  if force or relY < loY or relY >= hiY then GR.camY = p.y - math.floor(GR.viewRows / 2) end
  GR.camX = clampAxis(GR.camX, GR.viewCols, f.w)
  GR.camY = clampAxis(GR.camY, GR.viewRows, f.h)
  GR.Refresh()
end

---------------------------------------------------------------------------
-- Drawing
---------------------------------------------------------------------------

local GROUND_KEY = {
  [T.FLOOR] = "ground.vault.floor",
  [T.EXIT] = "ground.vault.floor",
  [T.CORRIDOR] = "ground.vault.path",
  [T.DOOR] = "ground.vault.path",
  [T.WALL] = "ground.vault.wall",
}

local function drawCell(c, x, y)
  local code = game:tile(x, y)
  if code == T.VOID or not game:IsExplored(x, y) then
    hideCell(c)
    return
  end
  -- Ground: one texture per tile, its slice of a 4x4-tile repeat.
  local key = GROUND_KEY[code]
  if c.groundKey ~= key then
    c.ground:SetTexture(ns.Assets.Get(key))
    c.groundKey = key
  end
  local u, v = ((x - 1) % GROUND_REPEAT) / GROUND_REPEAT, ((y - 1) % GROUND_REPEAT) / GROUND_REPEAT
  c.ground:SetTexCoord(u, u + 1 / GROUND_REPEAT, v, v + 1 / GROUND_REPEAT)
  if code == T.WALL then
    c.ground:SetVertexColor(WALL_TINT[1], WALL_TINT[2], WALL_TINT[3])
  else
    c.ground:SetVertexColor(1, 1, 1)
  end
  c.ground:Show()
  c.grid:SetShown(code ~= T.WALL)

  -- Icons: side-room doors show what's behind them (D37); the exit is grey until it opens.
  local iconKey, grey
  local i = game:index(x, y)
  if code == T.EXIT then
    iconKey, grey = "floor.exit", not game:ExitOpen()
  else
    local door = game.floor.doors[i]
    local room = door and game.floor.rooms[door.room]
    if room and room.kind == "side" then iconKey = "door." .. room.icon end
  end
  if iconKey then
    c.icon:SetTexture(ns.Assets.Get(iconKey))
    c.icon:SetDesaturated(grey and true or false)
    c.icon:Show()
  else
    c.icon:Hide()
  end

  c.fog:SetShown(not game:IsVisible(x, y))
end

local function drawUnit(n, x, y, ring, setPortrait)
  local size = tileSize()
  local u = getUnit(n)
  u:ClearAllPoints()
  u:SetPoint("TOPLEFT", viewport, "TOPLEFT", (x - GR.camX) * size, -(y - GR.camY) * size)
  u:SetSize(size, size)
  local inset = math.max(2, math.floor(size * 0.08))
  u.portrait:ClearAllPoints()
  u.portrait:SetPoint("TOPLEFT", inset, -inset)
  u.portrait:SetPoint("BOTTOMRIGHT", -inset, inset)
  if u.portraitKey ~= setPortrait.key then
    setPortrait.fn(u.portrait)
    u.portraitKey = setPortrait.key
  end
  u.ring:SetVertexColor(ring[1], ring[2], ring[3])
  u:Show()
end

local playerPortrait = {
  key = "player",
  fn = function(tex) SetPortraitTexture(tex, "player") end,
}

-- The creature drawn at an enemy spot: stable per floor, room and spot.
function GR.StubDisplay(floorIndex, room, spot)
  local list = ns.CreatureData["creature.vault.stub"]
  return list[(floorIndex * 7 + room * 3 + spot) % #list + 1]
end

function GR.Refresh()
  if not viewport then return end
  if not game then
    for _, c in ipairs(cells) do hideCell(c) end
    for _, u in ipairs(units) do u:Hide() end
    return
  end
  for i = 1, GR.cols * GR.rows do
    local col, row = (i - 1) % GR.cols, math.floor((i - 1) / GR.cols)
    drawCell(cells[i], GR.camX + col, GR.camY + row)
  end

  -- Units: the player, then every enemy currently in sight (D52: seen from the doorway).
  local n = 1
  local p = game.run.player
  drawUnit(n, p.x, p.y, RING.friendly, playerPortrait)
  local perRoom = {}
  for _, e in ipairs(game:Enemies()) do
    perRoom[e.room] = (perRoom[e.room] or 0) + 1
    if game:IsVisible(e.x, e.y) then
      n = n + 1
      local id = GR.StubDisplay(game.run.floorIndex, e.room, perRoom[e.room])
      drawUnit(n, e.x, e.y, RING.hostile, {
        key = id,
        fn = function(tex) SetPortraitTextureFromCreatureDisplayID(tex, id) end,
      })
    end
  end
  for i = n + 1, #units do units[i]:Hide() end
  GR.unitsShown = n
end

-- Shows a game (or nothing, with nil). The pane's "quiet" text shows only without one.
function GR.SetGame(g)
  game = g
  if UI.blocks and UI.blocks.grid.empty then UI.blocks.grid.empty:SetShown(g == nil) end
  GR.Follow(true)
end

function GR.GetGame() return game end

-- Tile size option (D67: 32 / 40 / 48). The window's minimum follows it (D75).
function UI.SetTileSize(size)
  ns.db.settings.tileSize = size
  if UI.frame then UI.ApplyBounds() end
  GR.Rebuild()
end
