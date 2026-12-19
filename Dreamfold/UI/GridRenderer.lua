-- Draws the exploring state into the grid pane (§10.1 layers, D67, D77, D78).
--
-- Only the tiles inside the viewport exist as textures: a pool of cells sized to the pane,
-- re-pointed at floor tiles whenever the camera moves, so cost doesn't grow with the floor.
-- Per cell, bottom to top:
--   BACKGROUND  ground   floor / corridor / wall texture, repeating every 4 tiles (D1)
--   BORDER      grid     the soft dark grid at 60%
--   ARTWORK -2  tele     fights: a tile-state wash (reachable, bolt mark, collapse, void...)
--   ARTWORK     icon     a side-room door icon (D37) or the exit
--   ARTWORK  2  mark     fights: a small shape on the tile (bolt, collapse, echo, end of a move),
--                        so telegraphs never rely on color alone (D67)
--   OVERLAY     fog      explored but out of sight: dimmed (D77); never-seen tiles aren't drawn
-- Cells and units sit on one canvas frame; the camera glides by moving that frame (D79).
-- Units (portrait + ring) are pooled frames above the cells. In fights they also carry an
-- HP bar, an intent badge (icon, damage, acting order) on top and a Chill/Frozen badge at
-- the bottom: D67's two badges.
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
  neutral = { 1, 1, 0.35 }, -- the goblin trader (WoW's yellow for a neutral NPC)
}
GR.RING = RING

local viewport, canvas, cells, units = nil, nil, {}, {}
GR.cells, GR.units = cells, units -- exposed for tests
GR.SIDE_DOOR_ICONS = false -- side-room doors show their room's icon (D37); off for now
local game
GR.camX, GR.camY = 1, 1  -- floor tile shown in the top-left cell (whole tiles)
GR.posX, GR.posY = 1, 1  -- the camera's true position; fractional while gliding
GR.GLIDE = 0.4           -- seconds for the camera to ease to a new spot
GR.cols, GR.rows = 0, 0  -- cells in the pool (the viewport plus a partial row/column)
GR.viewCols, GR.viewRows = 0, 0 -- whole tiles that fit, used by the camera

local function tileSize() return ns.db.settings.tileSize end

---------------------------------------------------------------------------
-- Cells and units
---------------------------------------------------------------------------

local function makeCell()
  local c = {}
  c.ground = canvas:CreateTexture(nil, "BACKGROUND")
  c.grid = canvas:CreateTexture(nil, "BORDER")
  c.grid:SetTexture(ns.Assets.Get("grid.soft"))
  c.grid:SetAlpha(GRID_ALPHA)
  c.tele = canvas:CreateTexture(nil, "ARTWORK", nil, -2)
  c.icon = canvas:CreateTexture(nil, "ARTWORK")
  c.mark = canvas:CreateTexture(nil, "ARTWORK", nil, 2)
  c.bloom = canvas:CreateTexture(nil, "ARTWORK", nil, 3) -- a bloom under another mark, in the corner
  c.mote = canvas:CreateTexture(nil, "ARTWORK", nil, 3) -- a mana mote, in the other
  c.fog = canvas:CreateTexture(nil, "OVERLAY")
  c.fog:SetColorTexture(0, 0, 0, FOG_ALPHA)
  return c
end

local function placeCell(c, col, row, size)
  local x, y = (col - 1) * size, -(row - 1) * size
  for _, t in ipairs({ c.ground, c.grid, c.tele, c.fog }) do
    t:ClearAllPoints()
    t:SetPoint("TOPLEFT", canvas, "TOPLEFT", x, y)
    t:SetSize(size, size)
  end
  c.px, c.py, c.size, c.iconPart = x, y, size, nil
  GR.PlaceIcon(c, nil)
  local m = math.floor(size * 0.32)
  c.mark:ClearAllPoints()
  c.mark:SetPoint("TOPLEFT", canvas, "TOPLEFT", x + m, y - m)
  c.mark:SetSize(size - 2 * m, size - 2 * m)
  local b = math.floor(size * 0.3)
  c.mote:ClearAllPoints()
  c.mote:SetPoint("TOPRIGHT", canvas, "TOPLEFT", x + size - 2, y - 2)
  c.mote:SetSize(b, b)
  c.bloom:ClearAllPoints()
  c.bloom:SetPoint("TOPLEFT", canvas, "TOPLEFT", x + 2, y - 2)
  c.bloom:SetSize(b, b)
end

-- Puts a cell's icon in its usual inset square, or (part = { dx, dy }) on its quarter of one
-- icon spread over a 2x2 block (the floor gate, session 14): dx, dy are 0 or 1 within the block.
function GR.PlaceIcon(c, part)
  local key = part and (part[1] * 2 + part[2]) or false
  if c.iconPart == key then return end
  c.iconPart = key
  local x, y, size = c.px, c.py, c.size
  local inset = math.floor(size * 0.2)
  c.icon:ClearAllPoints()
  if not part then
    c.icon:SetPoint("TOPLEFT", canvas, "TOPLEFT", x + inset, y - inset)
    c.icon:SetSize(size - 2 * inset, size - 2 * inset)
    c.icon:SetTexCoord(0, 1, 0, 1)
    return
  end
  local dx, dy = part[1], part[2]
  c.icon:SetPoint("TOPLEFT", canvas, "TOPLEFT", x + (dx == 0 and inset or 0), y - (dy == 0 and inset or 0))
  c.icon:SetSize(size - inset, size - inset)
  c.icon:SetTexCoord(dx * 0.5, dx * 0.5 + 0.5, dy * 0.5, dy * 0.5 + 0.5)
end

local function hideCell(c)
  c.ground:Hide(); c.grid:Hide(); c.icon:Hide(); c.fog:Hide(); c.tele:Hide(); c.mark:Hide()
end

local function getUnit(n)
  local u = units[n]
  if not u then
    u = CreateFrame("Frame", nil, canvas)
    u:SetFrameLevel(canvas:GetFrameLevel() + 5)
    u.portrait = u:CreateTexture(nil, "ARTWORK")
    u.ring = u:CreateTexture(nil, "OVERLAY")
    u.ring:SetTexture(ns.Assets.Get("unit.ring"))
    u.ring:SetAllPoints()
    -- Hovering a unit shows its tooltip; clicks pass through to the tile it stands on.
    u:EnableMouse(true)
    u:SetScript("OnEnter", function(self)
      if self.npc then
        if GR.onNpcEnter then GR.onNpcEnter(self, self.npc) end
      elseif self.preview then GR.onPreviewEnter(self)
      elseif GR.onUnitEnter and self.unitId then GR.onUnitEnter(self, self.unitId) end
    end)
    u:SetScript("OnLeave", function(self)
      GameTooltip:Hide()
      if GR.previewOwner == self then GR.previewOwner = nil end
      if GR.onUnitLeave then GR.onUnitLeave(self, self.unitId) end
    end)
    u:SetScript("OnMouseDown", function(self, button)
      if button == "RightButton" then GR.StartPan() end
    end)
    u:SetScript("OnMouseUp", function(self, button)
      if button == "RightButton" and GR.StopPan() then return end
      if GR.onClick and self.tileX then GR.onClick(self.tileX, self.tileY, button) end
    end)
    -- Fight extras (hidden while exploring)
    u.hpBg = u:CreateTexture(nil, "OVERLAY", nil, 1)
    u.hpBg:SetColorTexture(0, 0, 0, 0.8)
    u.hpFill = u:CreateTexture(nil, "OVERLAY", nil, 2)
    u.badge = CreateFrame("Frame", nil, u)
    u.badge:SetFrameLevel(u:GetFrameLevel() + 2)
    u.badge.icon = u.badge:CreateTexture(nil, "ARTWORK")
    u.badge.order = u.badge:CreateFontString(nil, "OVERLAY", "NumberFontNormalSmall")
    u.badge.text = u.badge:CreateFontString(nil, "OVERLAY", "NumberFontNormalSmall")
    u.pip = CreateFrame("Frame", nil, u)
    u.pip:SetFrameLevel(u:GetFrameLevel() + 2)
    u.pip.icon = u.pip:CreateTexture(nil, "ARTWORK")
    u.pip.stun = u.pip:CreateTexture(nil, "ARTWORK")
    u.pip.text = u.pip:CreateFontString(nil, "OVERLAY", "NumberFontNormalSmall")
    -- Hover previews (CP4): the HP a hit would take, and a skull for a kill.
    -- A shield (any unit, session 18): a pale blue strip on top of the HP bar, its width the
    -- shield as a share of max HP.
    u.hpShield = u:CreateTexture(nil, "OVERLAY", nil, 2)
    u.hpShield:SetColorTexture(0.55, 0.85, 1, 1)
    u.hpLoss = u:CreateTexture(nil, "OVERLAY", nil, 3)
    u.hpLoss:SetColorTexture(1, 0.95, 0.6, 1)
    u.kill = u:CreateTexture(nil, "OVERLAY", nil, 4)
    u.kill:SetTexture(ns.Assets.Get("mark.kill"))
    -- Playback: the damage a beat deals, over the unit.
    u.float = u:CreateFontString(nil, "OVERLAY", "NumberFontNormalLarge")
    u.float:SetPoint("CENTER", 0, 4)
    u.float:SetTextColor(1, 0.25, 0.2)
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
  -- Every cell and unit sits on the canvas, so a camera glide moves one frame per frame
  -- and only re-points the cells when it crosses a whole tile.
  canvas = CreateFrame("Frame", nil, viewport)
  canvas:SetPoint("TOPLEFT")
  canvas:SetSize(1, 1)
  viewport:SetScript("OnSizeChanged", function() GR.Rebuild() end)
  viewport:SetScript("OnMouseDown", function(self, button)
    if button == "RightButton" then GR.StartPan() end
  end)
  viewport:SetScript("OnMouseUp", function(self, button)
    if button == "RightButton" and GR.StopPan() then return end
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
  return math.floor(GR.posX + px / size), math.floor(GR.posY + py / size)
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

-- Puts the canvas at the camera's true position. Cells are re-pointed (Refresh) only
-- when the whole-tile part changes; the fraction is just the canvas offset.
local function applyPosition(forceRefresh)
  local baseX, baseY = math.floor(GR.posX), math.floor(GR.posY)
  local size = tileSize()
  canvas:ClearAllPoints()
  canvas:SetPoint("TOPLEFT", viewport, "TOPLEFT", -(GR.posX - baseX) * size, (GR.posY - baseY) * size)
  if forceRefresh or baseX ~= GR.camX or baseY ~= GR.camY then
    GR.camX, GR.camY = baseX, baseY
    GR.Refresh()
  end
end

local glide -- { fromX, fromY, toX, toY, t }

-- Advances a camera glide by dt seconds (OnUpdate calls this; tests call it directly).
function GR.Advance(dt)
  if not glide then return end
  glide.t = math.min(1, glide.t + dt / GR.GLIDE)
  local e = 1 - (1 - glide.t) ^ 3 -- ease out: quick start, soft landing
  GR.posX = glide.fromX + (glide.toX - glide.fromX) * e
  GR.posY = glide.fromY + (glide.toY - glide.fromY) * e
  if glide.t >= 1 then
    GR.posX, GR.posY = glide.toX, glide.toY
    glide = nil
    viewport:SetScript("OnUpdate", nil)
  end
  applyPosition(false)
end

function GR.IsGliding() return glide ~= nil end

-- Manual pan (session 09): right-drag. Pressing the right button arms a pan; once the
-- cursor moves PAN_SLOP pixels it becomes a drag and the view follows the cursor, kept
-- near the floor. Released without a drag, it's an ordinary right-click (cancel). The
-- next move, command or fight re-centers the view (Follow).
GR.PAN_SLOP = 6
function GR.StartPan()
  if not game then return end
  local cx, cy = GetCursorPosition()
  GR.panning = { cx = cx, cy = cy, x = GR.posX, y = GR.posY, dragged = false }
  viewport:SetScript("OnUpdate", function() GR.UpdatePan() end)
end

function GR.UpdatePan(cx, cy)
  local p = GR.panning
  if not p then return end
  if not cx then cx, cy = GetCursorPosition() end
  local scale = viewport:GetEffectiveScale()
  if not p.dragged then
    if math.abs(cx - p.cx) / scale < GR.PAN_SLOP and math.abs(cy - p.cy) / scale < GR.PAN_SLOP then return end
    p.dragged = true
    glide = nil
  end
  local size = tileSize()
  local f = game.floor
  local x = p.x - (cx - p.cx) / scale / size
  local y = p.y + (cy - p.cy) / scale / size
  local lo = function(view, len) return math.min(1, 1 - math.floor((view - len) / 2)) end
  local hi = function(view, len) return math.max(lo(view, len), len - view + 1) end
  GR.posX = math.max(lo(GR.viewCols, f.w) - 2, math.min(hi(GR.viewCols, f.w) + 2, x))
  GR.posY = math.max(lo(GR.viewRows, f.h) - 2, math.min(hi(GR.viewRows, f.h) + 2, y))
  applyPosition(false)
end

-- Ends a right-button press. Returns true if it was a drag (so it isn't also a click).
function GR.StopPan()
  local p = GR.panning
  if not p then return false end
  viewport:SetScript("OnUpdate", nil)
  GR.panning = nil -- the view stays where it was dragged
  return p.dragged
end

-- In a fight whose room (walls included) fits the view, the camera holds the room centered
-- (session 09). Returns the camera's top-left tile, or nil if the room doesn't fit.
function GR.RoomCamera(fight)
  local a = fight and fight.arena
  if not a then return nil end
  local w, h = a.w + 2, a.h + 2 -- the wall ring
  if w > GR.viewCols or h > GR.viewRows then return nil end
  return (a.x - 1) - math.floor((GR.viewCols - w) / 2), (a.y - 1) - math.floor((GR.viewRows - h) / 2)
end

-- Keeps the player inside the middle third of the view. Leaving it starts a glide that
-- re-centers on them (D79); force snaps there at once (new floor, resize, first show).
-- In a fight that fits the view, it holds the room centered instead. Any of these ends a
-- manual pan (right-drag).
function GR.Follow(force)
  if not game then GR.Refresh() return end
  GR.panning = nil
  local f = game.floor
  local fight = game:Fight()
  local p = fight and ns.Combat.Hero(fight) or game.run.player
  -- Measure against where the camera is heading, so steps during a glide don't restart it.
  local curX = glide and glide.toX or GR.posX
  local curY = glide and glide.toY or GR.posY
  local toX, toY = curX, curY
  local roomX, roomY = GR.RoomCamera(fight)
  if roomX then
    toX, toY = roomX, roomY
  else
    local relX, relY = p.x - curX, p.y - curY
    if force or relX < GR.viewCols / 3 or relX >= GR.viewCols * 2 / 3 then toX = p.x - math.floor(GR.viewCols / 2) end
    if force or relY < GR.viewRows / 3 or relY >= GR.viewRows * 2 / 3 then toY = p.y - math.floor(GR.viewRows / 2) end
    toX = clampAxis(toX, GR.viewCols, f.w)
    toY = clampAxis(toY, GR.viewRows, f.h)
  end

  if force then
    glide = nil
    viewport:SetScript("OnUpdate", nil)
    GR.posX, GR.posY = toX, toY
  elseif toX ~= curX or toY ~= curY then
    glide = { fromX = GR.posX, fromY = GR.posY, toX = toX, toY = toY, t = 0 }
    viewport:SetScript("OnUpdate", function(_, elapsed) GR.Advance(elapsed) end)
  end
  applyPosition(true)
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
  [T.COUNTER] = "ground.vault.counter", -- a vendor's counter (session 13 refinement; /dreamfold planks)
  [T.KEEPER] = "ground.vault.floor",
}
GR.GROUND_KEY = GROUND_KEY

local function drawCell(c, x, y)
  local code = game:tile(x, y)
  if code == T.VOID or not game:IsExplored(x, y) then
    hideCell(c)
    return
  end
  if GR.marks and GR.marks.void[ns.Combat.Key(x, y)] then -- D81: collapsed into the void
    hideCell(c)
    c.tele:SetColorTexture(0, 0, 0, 1); c.tele:Show()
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
  -- No grid lines on walls or a vendor's counter (the tiles behind it keep theirs).
  c.grid:SetShown(code ~= T.WALL and code ~= T.COUNTER)

  -- Icons: the exit is grey until it opens; a chest room's find lies on its tile. Side-room
  -- doors can show what's behind them (D37), off for now (GR.SIDE_DOOR_ICONS).
  local iconKey, grey
  local i = game:index(x, y)
  local ex = game.floor.exit
  if code == T.EXIT and ex then -- the 2x2 gate: one icon across its four tiles
    iconKey, grey = "floor.exit", not game:ExitOpen()
    GR.PlaceIcon(c, { x - ex.x, y - ex.y })
  else
    GR.PlaceIcon(c, nil)
    local door = game.floor.doors[i]
    local room = door and game.floor.rooms[door.room]
    if GR.SIDE_DOOR_ICONS and room and room.kind == "side" then iconKey = "door." .. room.icon end
    local rid = game.floor.roomAt[i]
    local here = rid and game.floor.rooms[rid]
    if here and here.lootAt and game.LootAt then -- a chest room's find, or its gold piles
      local loot = game:LootAt(rid, x, y)
      if loot then iconKey = GR.LootIcon(loot) end
    end
    if code == T.KEEPER and game.ShelfEntry then -- a vendor's shelf shows its stock
      local e = game:ShelfEntry(rid, x, y)
      if e then iconKey = GR.StockIcon(e) end
    end
  end
  if iconKey then
    c.icon:SetTexture(ns.Assets.Get(iconKey))
    c.icon:SetDesaturated(grey and true or false)
    c.icon:Show()
  else
    c.icon:Hide()
  end

  c.fog:SetShown(not game:IsVisible(x, y))
  GR.DrawFightCell(c, x, y)
end

-- The icon key for a vendor's stock entry on a shelf.
function GR.StockIcon(e)
  if e.kind == "item" then return ns.Items.bases[e.item.base].icon end
  if e.kind == "reverie" then return ns.Reveries[e.id].icon end
  return "icon.ration"
end

-- The icon key for a chest room's find on the floor.
function GR.LootIcon(loot)
  if loot.kind == "item" then return ns.Items.bases[loot.item.base].icon end
  if loot.kind == "reverie" and loot.id then return ns.Reveries[loot.id].icon end
  return "loot.gold"
end

-- span: how many tiles wide and tall the unit is (nil = 1); x, y is its top-left tile.
local function drawUnit(n, x, y, ring, setPortrait, info, span)
  local size = tileSize()
  local width = size * (span or 1)
  local u = getUnit(n)
  u:ClearAllPoints()
  u:SetPoint("TOPLEFT", canvas, "TOPLEFT", (x - GR.camX) * size, -(y - GR.camY) * size)
  u:SetSize(width, width)
  local inset = math.max(2, math.floor(width * 0.08))
  u.portrait:ClearAllPoints()
  u.portrait:SetPoint("TOPLEFT", inset, -inset)
  u.portrait:SetPoint("BOTTOMRIGHT", -inset, inset)
  if u.portraitKey ~= setPortrait.key then
    u.portrait:SetVertexColor(1, 1, 1) -- the hero's dark disc is tinted; portraits aren't
    setPortrait.fn(u.portrait)
    u.portraitKey = setPortrait.key
  end
  GR.HeroModel(u, setPortrait.model, inset, x, y)
  u.ring:SetVertexColor(ring[1], ring[2], ring[3])
  u:SetAlpha((info and info.alpha or 1) * (info and info.alphaOver or 1))
  u.tileX, u.tileY = x, y
  u.npc, u.preview = false, false
  GR.DrawUnitExtras(u, size, info, width)
  u:Show()
end

-- The hero's token (session 15, an exception to D1 the user chose): a live model of your
-- character in the run's spec set, zoomed to head and shoulders and frozen, over a dark disc.
-- One live model costs about 1-6% of frame rate (M0 probe); enemies stay static portraits.
-- The model sits one frame level BELOW the token, so the ring and the fight extras draw over
-- it. A model can't be masked, so it fills a square out to the middle of the ring's band and
-- four "corner" patches cover what lies outside the circle: copies of the hero's tile (its
-- floor slice and grid line) masked by an inverted circle, drawn on the token above the model
-- and under the ring. A mark on the hero's own tile shows plain floor in those slivers. The
-- token's own portrait texture stays empty.
local playerPortrait = {
  key = "player",
  model = true,
  fn = function(tex) tex:SetTexture(nil) end,
}
local HERO_SQUARE = 29 / 32 -- the model's side as a share of the token: the ring band's middle
                            -- (Ring.tga: inner radius 26.5, outer 31.5 of 32)

local function freezeModel(m)
  if m.SetPortraitZoom then pcall(m.SetPortraitZoom, m, 1) end
  if m.FreezeAnimation then pcall(m.FreezeAnimation, m, 0, 0, 0)
  elseif m.SetPaused then pcall(m.SetPaused, m, true) end
end

-- Shows the hero's model on unit u (or hides it when u is someone else), dressing it again
-- only when the run's spec changes.
local heroModels = {} -- unit frame -> its DressUpModel (made the first time it holds the hero)
local dressedFor = {} -- model -> the spec it wears
function GR.HeroModelOf(u) return heroModels[u] end
local covers = {} -- unit frame -> { ground, grid, tele, mask }: the tile copies over the corners
local heroTile    -- { u, x, y }: where the patches are, so a cell's wash can follow onto them

-- Copies a wash (r, g, b, a, or nil for none) onto the hero's patches if (x, y) is the hero's
-- tile. GR.DrawFightCell calls it for every cell, so hover previews reach the patches too.
function GR.HeroWash(x, y, w)
  if not heroTile or heroTile.x ~= x or heroTile.y ~= y then return end
  local c = covers[heroTile.u]
  if not c then return end
  if w then c.tele:SetColorTexture(w[1], w[2], w[3], w[4]); c.tele:Show() else c.tele:Hide() end
end

local function makeCovers(u)
  local c = { mask = u:CreateMaskTexture() }
  c.mask:SetTexture(ns.Assets.Get("mask.circle.out"), "CLAMPTOBLACKADDITIVE", "CLAMPTOBLACKADDITIVE")
  c.ground = u:CreateTexture(nil, "BORDER", nil, -1)
  c.grid = u:CreateTexture(nil, "BORDER", nil, 0)
  c.grid:SetTexture(ns.Assets.Get("grid.soft"))
  c.grid:SetAlpha(GRID_ALPHA)
  c.tele = u:CreateTexture(nil, "BORDER", nil, 1) -- the tile's wash (an area, a lock...), as on the cell
  if c.mask then
    c.ground:AddMaskTexture(c.mask)
    c.grid:AddMaskTexture(c.mask)
    c.tele:AddMaskTexture(c.mask)
  end
  -- The Move outline's sides on the hero's own tile (session 18): the patches and the disc sit
  -- above the canvas and would hide them, so they're drawn here, over the patches, under the ring.
  c.edges = {}
  for _, side in ipairs({ "N", "S", "W", "E", "NW", "NE", "SW", "SE" }) do
    c.edges[side] = u:CreateTexture(nil, "BORDER", nil, 2)
    c.edges[side]:Hide()
  end
  -- A storm on its tile (Blizzard, session 25): the snow and the outline's sides, over the rest.
  c.storm = u:CreateTexture(nil, "BORDER", nil, 3)
  c.storm:SetTexture(ns.Assets.Get("grid.storm"))
  if c.mask then c.storm:AddMaskTexture(c.mask) end
  c.storm:Hide()
  c.stormEdges = {}
  for _, side in ipairs({ "N", "S", "W", "E", "NW", "NE", "SW", "SE" }) do
    c.stormEdges[side] = u:CreateTexture(nil, "BORDER", nil, 4)
    c.stormEdges[side]:Hide()
  end
  covers[u] = c
  return c
end

-- Shows the outline's sides set on (x, y) (GR.heroEdgeSides) on the hero's token, if it's there.
local function drawCoverEdges(u, x, y)
  local c = covers[u]
  if not c or not c.edges then return end
  local sides = GR.heroEdgeSides
  local on = sides and sides.x == x and sides.y == y
  local size, px, col = u:GetWidth(), GR.REACH_EDGE_PX, GR.REACH_EDGE
  for side, t in pairs(c.edges) do
    if on and sides[side] then
      t:SetColorTexture(col[1], col[2], col[3], col[4])
      GR.PlaceEdge(t, u, 0, 0, side, size, px)
      t:Show()
    else
      t:Hide()
    end
  end
end

-- Shows the storm on (x, y) (GR.stormAt) on the hero's token: snow over the patches, whose square is
-- [a, b] of the tile, and the outline's sides.
local function drawCoverStorm(u, x, y, a, b)
  local c = covers[u]
  local at = GR.stormAt and GR.stormAt[x + y * 1000]
  c.storm:SetShown(at ~= nil and at.on == true)
  c.storm:SetTexCoord(a, b, a, b)
  for side, t in pairs(c.stormEdges) do
    local how = at and at[side]
    if how then GR.StormEdge(t, u, 0, 0, side, u:GetWidth(), how == "dashed") else t:Hide() end
  end
end

local function hideCovers(c)
  c.ground:Hide(); c.grid:Hide(); c.tele:Hide(); c.storm:Hide()
  for _, t in pairs(c.edges) do t:Hide() end
  for _, t in pairs(c.stormEdges) do t:Hide() end
end

-- Lays the corner patches over the square [o, o + side] of the hero's tile (x, y).
local function drawCovers(u, x, y, o, side)
  local c = covers[u] or makeCovers(u)
  local size = u:GetWidth()
  local code = game and game:tile(x, y)
  local key = code and GROUND_KEY[code]
  if not key or size <= 0 then
    hideCovers(c)
    heroTile = nil
    return
  end
  heroTile = { u = u, x = x, y = y }
  drawCoverEdges(u, x, y)
  GR.HeroWash(x, y, GR.WashAt(x, y))
  for _, t in ipairs({ c.ground, c.grid, c.tele, c.storm, c.mask }) do
    if t then
      t:ClearAllPoints()
      t:SetPoint("TOPLEFT", u, "TOPLEFT", o, -o)
      t:SetSize(side, side)
    end
  end
  local a, b = o / size, (o + side) / size -- the square, as a share of the tile
  c.ground:SetTexture(ns.Assets.Get(key))
  local u0, v0 = ((x - 1) % GROUND_REPEAT) / GROUND_REPEAT, ((y - 1) % GROUND_REPEAT) / GROUND_REPEAT
  c.ground:SetTexCoord(u0 + a / GROUND_REPEAT, u0 + b / GROUND_REPEAT, v0 + a / GROUND_REPEAT, v0 + b / GROUND_REPEAT)
  c.ground:SetVertexColor(1, 1, 1)
  c.ground:Show()
  c.grid:SetTexCoord(a, b, a, b)
  drawCoverStorm(u, x, y, a, b)
  c.grid:SetShown(code ~= T.WALL and code ~= T.COUNTER)
end
GR.HeroCoversOf = function(u) return covers[u] end

function GR.HeroModel(u, isHero, inset, x, y)
  local m = heroModels[u]
  if not isHero then
    if m then m:Hide() end
    local c = covers[u]
    if c then hideCovers(c) end
    if heroTile and heroTile.u == u then heroTile = nil end
    return
  end
  if not m then
    m = CreateFrame("DressUpModel", nil, u)
    m:SetFrameLevel(math.max(0, u:GetFrameLevel() - 1)) -- under the ring and the extras
    if m.EnableMouse then m:EnableMouse(false) end -- hover and clicks reach the token
    m:SetScript("OnModelLoaded", freezeModel)
    -- A model frame coming back into view (the grid returns after the Gate, a new run) shows
    -- the player in their own gear again (session 15): dress it once more, a frame later.
    m:SetScript("OnShow", function(self)
      dressedFor[self] = nil
      if C_Timer and C_Timer.After then
        C_Timer.After(0, function()
          if dressedFor[self] == nil and self:IsVisible() and ns.Gate then
            local g = ns.Explore.GetGame()
            dressedFor[self] = g and g.run.spec or "frost"
            ns.Gate.DressModel(self, dressedFor[self], freezeModel)
          end
        end)
      end
    end)
    -- The dark disc behind the head: the model frame's own background, full ring size.
    m.disc = m:CreateTexture(nil, "BACKGROUND")
    ns.Assets.SetTexture(m.disc, "gate.circle")
    m.disc:SetVertexColor(0.08, 0.08, 0.12)
    heroModels[u] = m
  end
  -- Whole pixels, with an even side so the margin is whole too: a fractional edge rounds
  -- differently for the model and the patches and leaves a 1 px seam (seen at 32 and 48).
  local size = u:GetWidth()
  local side = 2 * math.floor(size * HERO_SQUARE / 2)
  local o = (size - side) / 2
  m:ClearAllPoints()
  m:SetSize(side, side)
  m:SetPoint("TOPLEFT", u, "TOPLEFT", o, -o)
  m.disc:ClearAllPoints()
  m.disc:SetAllPoints(m)
  m:Show()
  -- The patches reach 1 px past the model on every side, so its edge pixels stay covered.
  drawCovers(u, x, y, o - 1, side + 2)
  local spec = game and game.run and game.run.spec or "frost"
  if dressedFor[m] ~= spec and ns.Gate then
    dressedFor[m] = spec
    ns.Gate.DressModel(m, spec, freezeModel)
  end
end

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
    for _, l in ipairs(GR.lines) do l:Hide() end
    GR.DrawReachOutline(nil)
    GR.DrawStorms(nil)
    return
  end
  -- A blow that ends the fight still plays out on the fight's board (GR.playFight).
  local fight = game:Fight() or (GR.playing and GR.playFight) or nil
  GR.marks = fight and GR.FightMarks(fight) or nil
  local m = GR.marks -- a telegraphed or locked attack on the board: Merrow's hint (D150)
  if m and ns.Hints and (next(m.bolt) or next(m.echoArea) or next(m.vanish) or next(m.chime) or next(m.burst) or next(m.wave)) then
    ns.Hints.Fire("telegraph")
  end
  for i = 1, GR.cols * GR.rows do
    local col, row = (i - 1) % GR.cols, math.floor((i - 1) / GR.cols)
    drawCell(cells[i], GR.camX + col, GR.camY + row)
  end
  GR.DrawReachOutline(fight and GR.ReachEdges(fight, m) or nil)
  GR.DrawStorms(fight)

  if fight then
    GR.DrawFightUnits(fight, drawUnit, playerPortrait)
    GR.UpdatePreview()
    return
  end

  for _, l in ipairs(GR.lines) do l:Hide() end -- fight paths
  GR.linesShown = 0
  -- Units: the player, then every enemy currently in sight (D52: seen from the doorway).
  local n = 1
  local p = game.run.player
  drawUnit(n, p.x, p.y, RING.friendly, playerPortrait, nil)
  local perRoom = {}
  for _, e in ipairs(game:Enemies()) do
    perRoom[e.room] = (perRoom[e.room] or 0) + 1
    local def = e.kind and ns.Monsters[e.kind]
    local span = def and def.size or 1
    local seen = false
    for ty = e.y, e.y + span - 1 do
      for tx = e.x, e.x + span - 1 do seen = seen or game:IsVisible(tx, ty) end
    end
    if seen then
      n = n + 1
      -- The portrait the fight will give it (GR.DisplayFor: unit id = 1 + its index).
      local id = e.kind and GR.DisplayFor({ room = e.room }, { kind = e.kind, id = e.index + 1 })
        or GR.StubDisplay(game.run.floorIndex, e.room, perRoom[e.room])
      drawUnit(n, e.x, e.y, def and def.boss and RING.elite or RING.hostile, {
        key = id,
        fn = function(tex) SetPortraitTextureFromCreatureDisplayID(tex, id) end,
      }, nil, span)
      if e.kind then units[n].preview = { room = e.room, id = e.index + 1 } end
    end
  end
  -- The goblin trader behind each vendor's counter, once in sight.
  for _, r in ipairs(game.floor.rooms) do
    local k = r.keeper
    if k and game:IsVisible(k.x, k.y) then
      n = n + 1
      local id = GR.GoblinDisplay(game, r.id)
      drawUnit(n, k.x, k.y, RING.neutral, {
        key = "npc" .. id,
        fn = function(tex) SetPortraitTextureFromCreatureDisplayID(tex, id) end,
      }, nil)
      units[n].npc = "goblin"
    end
  end
  for i = n + 1, #units do units[i]:Hide(); units[i].preview = false end
  GR.unitsShown = n
  GR.UpdatePreview()
end

-- An enemy moused over from outside its room (D195): its tooltip, and TARGET.
function GR.onPreviewEnter(token)
  local FP, p = ns.FightPanels, token.preview
  if not FP then return end
  GR.previewOwner, GR.previewShown = token, p
  FP.SetPreviewed(p.room, p.id)
  FP.PreviewTooltip(token)
end

-- After a redraw: tokens are shared out anew, so a tooltip left open follows its token's new
-- enemy or closes, and TARGET forgets an enemy no longer in sight.
function GR.UpdatePreview()
  local FP, token = ns.FightPanels, GR.previewOwner
  if token then
    local now, was = token.preview, GR.previewShown
    if not now then
      GR.previewOwner = nil
      GameTooltip:Hide()
    elseif now.room ~= was.room or now.id ~= was.id then
      GR.onPreviewEnter(token)
    end
  end
  local p = FP and FP.previewed
  if not p then return end
  for i = 1, GR.unitsShown do
    local s = units[i].preview
    if s and s.room == p.room and s.id == p.id and p.floor == game.floor then return end
  end
  FP.SetPreviewed(nil)
end

-- The goblin trader's portrait: one of the goblins, seeded per run, floor and room (so the
-- same trader keeps his face), or the one /dreamfold goblin picked.
function GR.GoblinDisplay(g, roomId)
  if GR.goblinOverride then return GR.goblinOverride end
  local list = ns.NpcData["npc.goblin"]
  if not (g and roomId) then return list[1] end
  local run = g.run
  return ns.RNG.new(ns.State.FloorSeed(run.seed, ns.State.FloorKey(run)) .. "/goblin/" .. roomId):pick(list)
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

---------------------------------------------------------------------------
-- Fights (M3): tile marks, unit badges and HP bars. The renderer only reads the fight.
---------------------------------------------------------------------------

local key = function(x, y) return ns.Combat.Key(x, y) end

-- Tile washes: r, g, b, a. Each mark also has a shape (GR.MARK_ICON), never color alone.
GR.WASH = {
  reach    = { 0.3, 0.55, 0.95, 0.16 },  -- where your Move can take you
  bolt     = { 0.9, 0.15, 0.15, 0.38 },  -- a Caster's locked tile (D50)
  boltZone = { 0.9, 0.15, 0.15, 0.2 },   -- the rest of its tracking zone (D85); the shape
                                         -- is the bolt icon on the centre tile
  ends     = { 0.95, 0.5, 0.15, 0.22 },  -- where a melee enemy will end its move
  collapse = { 0.55, 0.2, 0.8, 0.4 },    -- an Unraveling collapse next round (D81)
  echo     = { 0.55, 0.2, 0.8, 0.25 },   -- an Unraveling echo next round
  raise    = { 0.45, 0.85, 0.35, 0.4 },  -- a Necromancer's marked bones: a skeleton next turn
  raiseBlocked = { 0.6, 0.6, 0.6, 0.3 }, -- marked bones someone stands on: the raise fails
  corpse   = { 0.85, 0.8, 0.65, 0.12 },  -- a bone pile it could raise later (session 10)
  flower   = { 0.35, 0.9, 0.45, 0.22 },  -- Emerald Bloom: step on it to heal (session 13)
  mote     = { 0.3, 0.55, 1, 0.22 },     -- Mana Motes: step on it for Mana (session 22)
}
GR.WASH.target = { 0.35, 0.75, 1, 0.45 }  -- a valid target for the picked ability
GR.WASH.area   = { 0.55, 0.85, 1, 0.35 }  -- the area a no-target ability hits (Frost Nova)
GR.WASH.threat = { 0.95, 0.2, 0.2, 0.2 }  -- a hovered enemy's threat zone (D84)
GR.WASH.danger = { 1, 0.3, 0.1, 0.45 }    -- a hovered Move tile where you'd be hit
GR.MARK_ICON = { bolt = "intent.bolt", ends = "intent.move", collapse = "mark.collapse", echo = "mark.echo",
                 danger = "intent.attack", raise = "intent.raise", raiseBlocked = "intent.raise",
                 corpse = "mark.corpse", flower = "mark.flower", mote = "mark.mote" }
-- Blizzard (T4): while you place one, the tiles it can go on. The storm itself is GR.DrawStorms'.
GR.WASH.stormRange = { 0.35, 0.75, 1, 0.14 }
GR.WASH.splash = { 0.45, 0.8, 1, 0.35 }   -- the enemy a hovered Frostbolt's Ice Shards would hit
GR.WASH.flash  = { 1, 0.85, 0.3, 0.55 }   -- playback: a hit landing this beat
GR.WASH.frost  = { 0.55, 0.85, 1, 0.55 }  -- playback: Frost Nova's ring, Blink's arrival
-- The act 1 boss (session 11)
GR.WASH.vanish     = { 0.9, 0.15, 0.15, 0.42 } -- the 2x2 spot where his Vanish lands
GR.WASH.vanishZone = { 0.9, 0.15, 0.15, 0.22 } -- the rest of what it strikes
GR.WASH.guest      = { 0.75, 0.45, 0.9, 0.4 }  -- a dinner guest arrives here
GR.WASH.chime      = { 1, 0.8, 0.2, 0.34 }     -- the middle of a lane the midnight chimes will strike
GR.WASH.chimeZone  = { 1, 0.8, 0.2, 0.22 }     -- the rest of the lane; the bells run down its middle
GR.MARK_ICON.vanish, GR.MARK_ICON.guest, GR.MARK_ICON.chime = "intent.vanish", "mark.guest", "mark.chime"
-- The Unformed Heart (B1 CP4): its burst, and where the add it summons arrives.
GR.WASH.burst      = { 0.9, 0.15, 0.15, 0.42 } -- the middle, with the icon
GR.WASH.burstZone  = { 0.9, 0.15, 0.15, 0.26 }
GR.WASH.called     = { 0.75, 0.45, 0.9, 0.4 }
GR.WASH.wave       = GR.WASH.burst             -- act 3's: the middle of each shockwave (D234); the rest is burstZone
GR.MARK_ICON.burst, GR.MARK_ICON.called, GR.MARK_ICON.wave = "intent.burst", "intent.summon", "intent.wave"
-- An Echo's copied area spell (session 12): the shape at the spot it walks to. The copied
-- ability's icon sits on the shape's middle line (none for a shape without an aim).
GR.WASH.echoArea   = { 0.85, 0.2, 0.55, 0.34 }
-- Rank II tricks (B1): a Brute's charge line, a Skirmisher's pounce tile.
GR.WASH.charge     = { 1, 0.45, 0.1, 0.34 }
GR.WASH.chargeZone = { 1, 0.45, 0.1, 0.26 } -- what a 2x2 body sweeps on its way; the icon is only on you
GR.WASH.pounce     = { 1, 0.45, 0.1, 0.42 }
GR.WASH.shotZone   = { 1, 0.6, 0.2, 0.14 }  -- an Aimed Shot's range, from where it stands (D183)
GR.MARK_ICON.charge, GR.MARK_ICON.pounce = "intent.charge", "intent.pounce"
GR.WASH.blinkTo    = { 0.55, 0.2, 0.8, 0.38 } -- where a rank II Echo's copied Blink lands (D165)
GR.MARK_ICON.blinkTo = "ability.blink"
-- A rank III Warden's Taunting Roar (CP3): the tiles it pulls you over, and where you land.
GR.WASH.pullPath   = { 1, 0.45, 0.1, 0.2 }
GR.WASH.pullTo     = { 1, 0.45, 0.1, 0.42 }
GR.MARK_ICON.pullTo = "intent.roar"
-- A rank II Archer's Disengage (CP3b): where it jumps to before it shoots.
GR.WASH.disengageTo = { 0.6, 0.8, 0.4, 0.35 }
GR.MARK_ICON.disengageTo = "intent.disengage"
-- Arms (D200, D222): an enemy you can Overpower this turn, and a hovered walk-up Strike's route.
GR.WASH.walkTo     = { 1, 0.82, 0.3, 0.4 }
GR.WASH.walkPath   = { 1, 0.82, 0.3, 0.2 }
GR.MARK_ICON.walkTo = "intent.move"
local PRIORITY = { "flash", "target", "walkTo", "splash", "area", "danger", "collapse", "raise", "raiseBlocked", "bolt", "pounce", "pullTo", "charge", "blinkTo", "disengageTo", "vanish", "guest", "called", "burst", "wave",
                   "echoArea", "boltZone", "vanishZone", "burstZone", "chargeZone", "chime", "chimeZone", "echo", "ends", "pullPath", "walkPath", "shotZone", "threat", "stormRange", "flower", "mote", "corpse", "reach" }

-- Marks every tile of a span x span square whose top-left is (x, y).
local function markSquare(set, x, y, span)
  for ty = y, y + (span or 1) - 1 do
    for tx = x, x + (span or 1) - 1 do set[key(tx, ty)] = true end
  end
end

-- Every open tile a Vanish marked at `spot` strikes, as a list (also used by playback and hover).
function GR.VanishTiles(fight, e, spot)
  local list, far = {}, e.size or 1
  for y = spot.y - 1, spot.y + far do
    for x = spot.x - 1, spot.x + far do
      if ns.Combat.Open(fight, x, y) and ns.Boss.VanishHits(e, spot, x, y) then list[#list + 1] = { x = x, y = y } end
    end
  end
  return list
end

-- Every open tile on these chime lanes, as a list.
function GR.ChimeTiles(fight, lanes)
  local list, a = {}, fight.arena
  for y = a.y, a.y + a.h - 1 do
    for x = a.x, a.x + a.w - 1 do
      if ns.Combat.Open(fight, x, y) and ns.Boss.ChimeHits({ chimes = lanes }, x, y) then
        list[#list + 1] = { x = x, y = y }
      end
    end
  end
  return list
end

-- The outline around where your Move can take you (session 18): drawn over every wash, so a
-- threat zone covering the room still shows it. Each edge is a tile side where the area (the
-- reach tiles plus your own) meets a tile outside it: { x, y, side = "N"|"S"|"W"|"E" }.
GR.REACH_EDGE = { 0.35, 0.65, 1, 0.85 }
GR.REACH_EDGE_PX = 2
local SIDES = { { "N", 0, -1 }, { "S", 0, 1 }, { "W", -1, 0 }, { "E", 1, 0 } }
-- An inside corner: both tiles beside it are in the area, the diagonal isn't. Their two lines
-- stop short of each other there, so a small square at this tile's corner closes the notch.
local CORNERS = { { "NW", -1, -1 }, { "NE", 1, -1 }, { "SW", -1, 1 }, { "SE", 1, 1 } }
-- The outline of a set of tiles (inside: tile key -> true), in a stable order so the pool's textures
-- don't shuffle.
local function outlineOf(inside)
  local list, edges = {}, {}
  for k in pairs(inside) do list[#list + 1] = k end
  table.sort(list)
  for _, k in ipairs(list) do
    local x, y = k % 1000, math.floor(k / 1000)
    for _, s in ipairs(SIDES) do
      if not inside[key(x + s[2], y + s[3])] then edges[#edges + 1] = { x = x, y = y, side = s[1] } end
    end
    for _, c in ipairs(CORNERS) do
      if inside[key(x + c[2], y)] and inside[key(x, y + c[3])] and not inside[key(x + c[2], y + c[3])] then
        edges[#edges + 1] = { x = x, y = y, side = c[1] }
      end
    end
  end
  return edges
end

function GR.ReachEdges(fight, m)
  if not m or not next(m.reach) then return {} end
  local hero = ns.Combat.Hero(fight)
  local inside = {}
  for k in pairs(m.reach) do inside[k] = true end
  if hero then inside[key(hero.x, hero.y)] = true end
  local edges = outlineOf(inside)
  edges.hero = hero and { x = hero.x, y = hero.y } or nil
  return edges
end

-- Puts edge texture t on the tile whose top-left is (x, y) on frame rel: a side (N/S/W/E) is a
-- px-thick line the tile's length; a corner (NW/NE/SW/SE) a px square.
function GR.PlaceEdge(t, rel, x, y, side, size, px)
  local w = (side == "N" or side == "S") and size or px
  local h = (side == "W" or side == "E") and size or px
  local ox = side:find("E") and size - px or 0
  local oy = side:find("S") and size - px or 0
  t:ClearAllPoints()
  t:SetPoint("TOPLEFT", rel, "TOPLEFT", x + ox, y - oy)
  t:SetSize(w, h)
end

-- Draws these edges from a pool of thin textures (nil or empty: hides them all).
GR.edges = {}
function GR.DrawReachOutline(edges)
  local n = 0
  -- The hero's own tile's sides also go on its token (drawCoverEdges); units draw after this.
  local hs = edges and edges.hero and { x = edges.hero.x, y = edges.hero.y } or nil
  for _, e in ipairs(edges or {}) do
    if hs and e.x == hs.x and e.y == hs.y then hs[e.side] = true end
  end
  GR.heroEdgeSides = hs
  if edges and #edges > 0 then
    local size, px, c = tileSize(), GR.REACH_EDGE_PX, GR.REACH_EDGE
    for _, e in ipairs(edges) do
      n = n + 1
      local t = GR.edges[n]
      if not t then
        t = canvas:CreateTexture(nil, "ARTWORK", nil, 1) -- over the washes, under the marks' icons
        GR.edges[n] = t
      end
      t:SetColorTexture(c[1], c[2], c[3], c[4])
      GR.PlaceEdge(t, canvas, (e.x - GR.camX) * size, -(e.y - GR.camY) * size, e.side, size, px)
      t:Show()
    end
  end
  for i = n + 1, #GR.edges do GR.edges[i]:Hide() end
  GR.edgesShown = n
end

-- The storms on the ground (Blizzard, T4; session 25): driving snow on each one's tiles inside a white
-- line, so it can't be taken for where you can walk (blue), and on the middle of its top edge a badge
-- with the strikes still to come. It stays up while the enemies act. With Moving Storm (T6), a dashed
-- line shows where it would drift to with the enemies where they are. Nil or none: hides them all.
-- GR.stormAt holds the same per tile, for the hero's token, which covers its own tile.
GR.STORM_EDGE = { 0.95, 0.98, 1, 0.95 }
GR.stormLines, GR.stormBadges, GR.stormSnow = {}, {}, {}
function GR.StormEdges(tiles)
  local inside = {}
  for _, t in ipairs(tiles) do inside[key(t.x, t.y)] = true end
  return outlineOf(inside)
end

-- One side of a storm's outline on the tile whose top-left is (x, y) on frame rel. Dashed: the
-- middle half of the side.
function GR.StormEdge(t, rel, x, y, side, size, dashed)
  local c, px, flat = GR.STORM_EDGE, GR.REACH_EDGE_PX, side == "N" or side == "S"
  t:SetColorTexture(c[1], c[2], c[3], c[4])
  if dashed then
    GR.PlaceEdge(t, rel, x + (flat and size / 4 or 0), y - (flat and 0 or size / 4), side, size, px)
    t:SetSize(flat and size / 2 or px, flat and px or size / 2)
  else
    GR.PlaceEdge(t, rel, x, y, side, size, px)
  end
  t:Show()
end

local function stormBadge(n)
  local b = GR.stormBadges[n]
  if not b then
    b = CreateFrame("Frame", nil, canvas)
    b:SetFrameLevel(canvas:GetFrameLevel() + 8) -- over the units
    b:SetSize(30, 16)
    b.icon = b:CreateTexture(nil, "ARTWORK")
    b.icon:SetSize(16, 16)
    b.icon:SetPoint("LEFT")
    b.icon:SetTexture(ns.Assets.Get("ability.blizzard"))
    b.text = b:CreateFontString(nil, "OVERLAY", "NumberFontNormalSmall")
    b.text:SetPoint("LEFT", b.icon, "RIGHT", 2, 0)
    GR.stormBadges[n] = b
  end
  return b
end

function GR.DrawStorms(fight)
  local lines, badges, snow, size = 0, 0, 0, tileSize()
  GR.stormAt = {}
  local function at(x, y)
    GR.stormAt[key(x, y)] = GR.stormAt[key(x, y)] or {}
    return GR.stormAt[key(x, y)]
  end
  local function outline(x, y, dashed)
    for _, e in ipairs(GR.StormEdges(ns.Combat.StormTiles(fight, x, y))) do
      if not dashed or #e.side == 1 then
        lines = lines + 1
        local t = GR.stormLines[lines]
        if not t then
          t = canvas:CreateTexture(nil, "ARTWORK", nil, 1)
          GR.stormLines[lines] = t
        end
        GR.StormEdge(t, canvas, (e.x - GR.camX) * size, -(e.y - GR.camY) * size, e.side, size, dashed)
        local tile = at(e.x, e.y)
        tile[e.side] = tile[e.side] == "solid" and "solid" or dashed and "dashed" or "solid"
      end
    end
  end
  local storms = fight and (GR.playing and GR.playStorms or not GR.playing and fight.storms) or {}
  for _, s in ipairs(storms) do
    for _, tile in ipairs(ns.Combat.StormTiles(fight, s.x, s.y)) do
      if not at(tile.x, tile.y).on then
        at(tile.x, tile.y).on = true
        snow = snow + 1
        local t = GR.stormSnow[snow]
        if not t then
          t = canvas:CreateTexture(nil, "ARTWORK", nil, -1) -- over the washes, under the lines
          t:SetTexture(ns.Assets.Get("grid.storm"))
          GR.stormSnow[snow] = t
        end
        t:ClearAllPoints()
        t:SetPoint("TOPLEFT", canvas, "TOPLEFT", (tile.x - GR.camX) * size, -(tile.y - GR.camY) * size)
        t:SetSize(size, size)
        t:Show()
      end
    end
    outline(s.x, s.y)
    local drift = not GR.playing and fight.phase == "player" and ns.Combat.Stat(fight.units[s.source], "blizzard").drift
    if drift then
      local x, y = ns.Combat.DriftTile(fight, s, drift)
      if x ~= s.x or y ~= s.y then outline(x, y, true) end
    end
    if s.left > 0 then
      badges = badges + 1
      local b = stormBadge(badges)
      b:ClearAllPoints()
      b:SetPoint("CENTER", canvas, "TOPLEFT", (s.x - GR.camX + 0.5) * size, -(math.max(s.y - 1, fight.arena.y) - GR.camY) * size)
      b.text:SetText(tostring(s.left))
      b:Show()
    end
  end
  for i = lines + 1, #GR.stormLines do GR.stormLines[i]:Hide() end
  for i = snow + 1, #GR.stormSnow do GR.stormSnow[i]:Hide() end
  for i = badges + 1, #GR.stormBadges do GR.stormBadges[i]:Hide() end
  GR.stormLinesShown, GR.stormBadgesShown, GR.stormSnowShown = lines, badges, snow
end

-- What every tile shows this frame: sets of tile keys per kind.
function GR.FightMarks(fight)
  local m = { void = fight.void, reach = {}, bolt = {}, boltZone = {}, ends = {}, collapse = {}, echo = {}, target = {}, area = {},
              threat = {}, danger = {}, flash = GR.flash or {}, raise = {}, raiseBlocked = {},
              corpse = fight.corpses or {}, flower = fight.flowers or {}, mote = fight.motes or {}, vanish = {}, vanishZone = {}, guest = {}, called = {}, burst = {}, burstZone = {}, wave = {}, chargeZone = {}, chime = {}, chimeZone = {},
              echoArea = {}, echoAreaIcon = {}, splash = {}, walkTo = {}, walkPath = {}, charge = {}, pounce = {}, shotZone = {}, blinkTo = {}, pullPath = {}, pullTo = {}, disengageTo = {}, stormRange = {} }
  if GR.playing then return m end -- enemy-phase playback: only the beat's flash
  local hero = ns.Combat.Hero(fight)
  local picked = ns.Fight and ns.Fight.targeting
  if picked and hero and fight.phase == "player" then
    local kind = ns.Abilities[picked].target
    if kind == "enemy" then
      for _, e in ipairs(ns.Combat.Living(fight, "enemy")) do
        if ns.Combat.CanUse(fight, nil, picked, e.id) then markSquare(m.target, e.x, e.y, e.size) end
      end
    elseif kind == "tile" then
      local r = ns.Balance.abilities[picked].range or 1
      for y = hero.y - r, hero.y + r do
        for x = hero.x - r, hero.x + r do
          if ns.Combat.CanUse(fight, nil, picked, { x = x, y = y }) then m.target[key(x, y)] = true end
        end
      end
    elseif kind == "ground" then -- a storm (Blizzard): where it can go, and the hovered spot's tiles
      local r = ns.Combat.Stat(hero, picked).range
      for y = hero.y - r, hero.y + r do
        for x = hero.x - r, hero.x + r do
          if ns.Combat.CanUse(fight, nil, picked, { x = x, y = y }) then m.stormRange[key(x, y)] = true end
        end
      end
      local s = ns.FightHover and ns.FightHover.state
      local cmd = s and s.cmd
      if cmd and cmd.ability == picked and type(cmd.target) == "table" then
        for _, t in ipairs(ns.Combat.StormTiles(fight, cmd.target.x, cmd.target.y)) do m.area[key(t.x, t.y)] = true end
      end
    elseif kind == "dir" then -- an aimed shape (Cone of Cold): its 4 aim tiles; the hovered aim's shape
      for _, d in ipairs(ns.Combat.AIMS) do
        local x, y = hero.x + d[1], hero.y + d[2]
        if ns.Combat.CanUse(fight, nil, picked, { x = x, y = y }) then m.target[key(x, y)] = true end
      end
      local s = ns.FightHover and ns.FightHover.state
      local cmd = s and s.cmd
      if cmd and cmd.op == "use" and cmd.ability == picked and type(cmd.target) == "table" then
        for _, t in ipairs(ns.Combat.AreaTiles(fight, hero, picked, cmd.target)) do
          if not m.target[key(t.x, t.y)] then m.area[key(t.x, t.y)] = true end
        end
      end
    elseif ns.Abilities[picked].delivery == "area" and not ns.Combat.SHAPES[ns.Abilities[picked].shape].aimed then
      for _, t in ipairs(ns.Combat.AreaTiles(fight, hero, picked)) do m.area[key(t.x, t.y)] = true end
    end
  end
  -- A hovered bolt with a splash talent (Ice Shards): the enemy the splash would hit.
  local hs = ns.FightHover and ns.FightHover.state
  local hcmd = hs and hs.cmd
  if hero and hcmd and hcmd.op == "use" and type(hcmd.target) == "number" then
    local tid = ns.Combat.SplashTalent(hero, hcmd.ability)
    local s = tid and ns.Combat.SplashTarget(fight, fight.units[hcmd.target])
    if s then markSquare(m.splash, s.x, s.y, s.size); m.splashIcon = "talent." .. tid end
  end
  -- A hovered default click that walks up first (D222): its route and the tile it ends on.
  -- A hovered Charge (D201) shows the same: its rush and the tile it lands on.
  local path
  if hero and hcmd and hcmd.op == "walkUse" then
    path = ns.Combat.PathFor(fight, hero, hcmd.x, hcmd.y)
  elseif hero and hcmd and hcmd.op == "use" and type(hcmd.target) == "number"
      and ns.Abilities[hcmd.ability] and ns.Abilities[hcmd.ability].delivery == "charge"
      and ns.Combat.CanUse(fight, nil, hcmd.ability, hcmd.target) then
    local bal = ns.Combat.Stat(hero, hcmd.ability)
    path = select(2, ns.Combat.ChargeTile(fight, hero, fight.units[hcmd.target], bal.range))
  end
  if path then
    for i, st in ipairs(path) do
      if i == #path then m.walkTo[key(st.x, st.y)] = true else m.walkPath[key(st.x, st.y)] = true end
    end
  end
  if fight.phase == "player" and hero and not hero.dead and ns.Combat.WalkLeft(hero) > 0 then
    for _, t in ipairs(ns.AI.Reachable(fight, hero, ns.Combat.WalkLeft(hero))) do
      if t.steps > 0 then m.reach[key(t.x, t.y)] = true end
    end
  end
  for _, e in ipairs(ns.Combat.Living(fight, "enemy")) do
    local i = e.intent
    if i and i.kind == "bolt" and i.tile then
      for _, tile in ipairs({ i.tile, i.tile2, i.tile3 }) do -- a rank II Caster marks two, the act 2 Heart three (B1)
        m.bolt[key(tile.x, tile.y)] = true
        local r = i.track or 0 -- D85: the target is still hit anywhere in this square
        for y = tile.y - r, tile.y + r do
          for x = tile.x - r, tile.x + r do m.boltZone[key(x, y)] = true end
        end
      end
    end
    if i and i.kind == "charge" then
      for k, t in ipairs(i.tiles or {}) do
        m[(e.size or 1) > 1 and k < #i.tiles and "chargeZone" or "charge"][key(t.x, t.y)] = true
      end
    end
    if i and i.kind == "pounce" and i.tile then m.pounce[key(i.tile.x, i.tile.y)] = true end
    if i and i.disengage and i.dest then m.disengageTo[key(i.dest.x, i.dest.y)] = true end
    if i and i.kind == "roar" and i.tiles and #i.tiles > 0 then
      for k, t in ipairs(i.tiles) do
        if k == #i.tiles then m.pullTo[key(t.x, t.y)] = true else m.pullPath[key(t.x, t.y)] = true end
      end
    end
    if i and i.blink then -- where its copied Blink lands (it may walk on from there)
      local at = i.blinkAt or i.dest
      if at then m.blinkTo[key(at.x, at.y)] = true end
    end
    -- Aimed Shot only, aiming or firing (D183): the tiles in range and in sight of its spot. An
    -- ordinary shot's line and the move preview already say it.
    if i and (i.kind == "aim" or i.aimed) and i.range and i.dest then
      local d = i.dest
      for y = d.y - i.range, d.y + i.range do
        for x = d.x - i.range, d.x + i.range do
          if (x ~= d.x or y ~= d.y) and ns.Combat.Open(fight, x, y) and ns.Combat.LOS(fight, d.x, d.y, x, y, e) then
            m.shotZone[key(x, y)] = true
          end
        end
      end
    end
    if i and (i.kind == "attack" or i.kind == "move" or i.kind == "area" or i.kind == "charge" or i.kind == "pounce" or i.kind == "bolt") and i.dest and (i.dest.x ~= e.x or i.dest.y ~= e.y) then
      markSquare(m.ends, i.dest.x, i.dest.y, e.size)
    end
    if i and i.kind == "area" then -- its route is drawn with the others (GR.DrawPaths)
      for _, t in ipairs(i.tiles or {}) do
        m.echoArea[key(t.x, t.y)] = i.mimic or true
        if t.centre then m.echoAreaIcon[key(t.x, t.y)] = true end
      end
    end
    if i and i.kind == "vanish" then
      markSquare(m.vanish, i.tile.x, i.tile.y, e.size)
      for _, t in ipairs(GR.VanishTiles(fight, e, i.tile)) do m.vanishZone[key(t.x, t.y)] = true end
    end
    if i and i.kind == "phase" then
      for _, g in ipairs(i.guests or {}) do m.guest[key(g.x, g.y)] = true end
    end
    if i and i.kind == "summon" then
      for _, g in ipairs(i.guests or {}) do m.called[key(g.x, g.y)] = true end
    end
    if i and i.kind == "burst" then
      local a = fight.arena
      for _, c in ipairs(i.centres) do -- one centred in the wall shows its icon at the wall's foot
        m.burst[key(math.max(a.x, math.min(a.x + a.w - 1, c.x)), math.max(a.y, math.min(a.y + a.h - 1, c.y)))] = true
      end
      for _, t in ipairs(i.tiles or {}) do m.burstZone[key(t.x, t.y)] = true end
    end
    if i and i.kind == "wave" then
      for _, c in ipairs(i.centres) do m.wave[key(c.x, c.y)] = true end
      for _, t in ipairs(i.tiles) do m.burstZone[key(t.x, t.y)] = true end
    end
    if i and i.kind == "raise" and i.tile then
      local covered = ns.Combat.UnitAt(fight, i.tile.x, i.tile.y) ~= nil
      m[covered and "raiseBlocked" or "raise"][key(i.tile.x, i.tile.y)] = true
    end
  end
  if fight.chimes then
    for _, t in ipairs(GR.ChimeTiles(fight, fight.chimes)) do
      m.chimeZone[key(t.x, t.y)] = true
      for _, l in ipairs(fight.chimes) do
        if l.at == (l.axis == "row" and t.y or t.x) then m.chime[key(t.x, t.y)] = true end
      end
    end
  end
  local p = fight.unravel and fight.unravel.pending
  if p and p.kind == "collapse" then
    for _, t in ipairs(p.tiles) do m.collapse[key(t.x, t.y)] = true end
  elseif p and p.kind == "echo" then
    m.echo[key(p.tile.x, p.tile.y)] = true
  end
  local h = ns.FightHover and ns.FightHover.Marks() or {}
  m.threat, m.danger = h.threat or {}, h.danger or {}
  return m
end

-- A flash's colour: frost, or the plain one, at a share of its strength if it's a number.
local faded = {}
local function flashWash(v)
  if v == "frost" then return GR.WASH.frost end
  if type(v) ~= "number" then return GR.WASH.flash end
  local w = GR.WASH.flash
  faded[v] = faded[v] or { w[1], w[2], w[3], w[4] * v }
  return faded[v]
end

-- The wash colour a tile shows (the highest-priority mark on it), and that mark's kind.
function GR.WashAt(x, y)
  local m = GR.marks
  if not m then return nil end
  local k = key(x, y)
  for _, kind in ipairs(PRIORITY) do
    if m[kind][k] then
      if kind == "flash" then return flashWash(m.flash[k]), kind end
      return GR.WASH[kind], kind
    end
  end
end

function GR.DrawFightCell(c, x, y)
  local m = GR.marks
  if GR.HeroWash then GR.HeroWash(x, y, GR.WashAt(x, y)) end
  if c.bloom then c.bloom:Hide() end
  if c.mote then c.mote:Hide() end
  if not m then c.tele:Hide(); c.mark:Hide(); return end
  local k = key(x, y)
  for _, kind in ipairs(PRIORITY) do
    if m[kind][k] then
      local w = GR.WASH[kind]
      if kind == "flash" then w = flashWash(m.flash[k]) end
      c.tele:SetColorTexture(w[1], w[2], w[3], w[4]); c.tele:Show()
      local icon = GR.MARK_ICON[kind]
      if kind == "target" or kind == "area" then icon = "ability." .. ns.Fight.targeting end
      if kind == "splash" then icon = m.splashIcon end
      if kind == "echoArea" then
        icon = m.echoAreaIcon[k] and type(m.echoArea[k]) == "string" and ("ability." .. m.echoArea[k]) or nil
      end
      -- The boss's marks overlap: a lane keeps its bell under the Vanish's strike, and Blink's
      -- targets keep the icon of whatever will hit that tile.
      local blink = kind == "target" and ns.Abilities[ns.Fight.targeting].target == "tile"
      if blink and m.vanishZone[k] then icon = "intent.vanish"
      elseif (blink or kind == "vanishZone") and m.chimeZone[k] then icon = "mark.chime" end
      -- An Emerald Bloom stays visible under another mark (session 18): in the middle as usual
      -- when that mark has no icon (a threat zone, a bolt's outer tiles), else small in the corner.
      if m.flower[k] and kind ~= "flower" then
        if not icon then icon = "mark.flower"
        elseif c.bloom then c.bloom:SetTexture(ns.Assets.Get("mark.flower")); c.bloom:Show() end
      end
      if m.mote[k] and kind ~= "mote" then -- a mana mote the same way, in the other corner
        if not icon then icon = "mark.mote"
        elseif c.mote then c.mote:SetTexture(ns.Assets.Get("mark.mote")); c.mote:Show() end
      end
      if icon then c.mark:SetTexture(ns.Assets.Get(icon)); c.mark:Show() else c.mark:Hide() end
      c.markKind = kind
      return
    end
  end
  c.tele:Hide(); c.mark:Hide(); c.markKind = nil
end

-- The creature portrait for a fight unit: stable per unit and room.
function GR.DisplayFor(fight, u)
  local parent = u.splitFrom and fight.units[u.splitFrom] -- a Split Echo wears its parent's look
  if parent then return GR.DisplayFor(fight, parent) end
  if u.raisedBy then return ns.CreatureData["creature.vault.raised"][1] end
  local list = ns.CreatureData["creature.vault." .. u.kind] or ns.CreatureData["creature.vault.stub"]
  return list[(u.id + (fight.room or 0)) % #list + 1]
end

local INTENT_ICON = { attack = "intent.attack", bolt = "intent.bolt", move = "intent.move", idle = "intent.idle",
                      raise = "intent.raise", vanish = "intent.vanish", charge = "intent.charge", pounce = "intent.pounce",
                      ward = "intent.ward", roar = "intent.roar", aim = "intent.aim",
                      summon = "intent.summon", burst = "intent.burst", wave = "intent.wave" }
local PHASE_ICON = { [2] = "mark.guest", [3] = "mark.chime" } -- the boss's phase changes
local HEART_PHASE_ICON = { [2] = "intent.summon", [3] = "intent.burst" }
local BRUTE_PHASE_ICON = { [2] = "intent.summon", [3] = "intent.wave" } -- act 3's Heart

-- HP bar along the ring's bottom, the intent badge on top, Chill/Frozen at the bottom.
-- size: a tile; width: the whole unit (2 tiles for the boss).
function GR.DrawUnitExtras(u, size, info, width)
  if not info then
    u.hpBg:Hide(); u.hpFill:Hide(); u.badge:Hide(); u.pip:Hide(); u.hpLoss:Hide(); u.kill:Hide(); u.float:Hide()
    if u.hpShield then u.hpShield:Hide() end
    return
  end
  local fl = info.float
  u.float:SetText(fl and fl.text or ""); u.float:SetShown(fl ~= nil)
  if fl and fl.color == "frost" then u.float:SetTextColor(0.55, 0.85, 1)
  elseif fl and fl.color == "gold" then u.float:SetTextColor(1, 0.82, 0.2)
  else u.float:SetTextColor(1, 0.25, 0.2) end
  local pv = info.preview
  local barH = math.max(3, math.floor(size * 0.08))
  local barW = width - 6
  u.hpBg:ClearAllPoints(); u.hpBg:SetPoint("BOTTOMLEFT", 3, 1); u.hpBg:SetSize(barW, barH); u.hpBg:Show()
  local after = math.max(0, info.hp - (pv and pv.damage or 0))
  local frac = info.maxHp > 0 and after / info.maxHp or 0
  u.hpFill:ClearAllPoints(); u.hpFill:SetPoint("BOTTOMLEFT", 3, 1)
  u.hpFill:SetSize(math.max(1, barW * frac), barH)
  local col = info.friendly and RING.friendly or RING.hostile
  u.hpFill:SetColorTexture(col[1], col[2], col[3], 1)
  u.hpFill:SetShown(frac > 0)
  local sh = info.maxHp > 0 and math.min(1, (info.shield or 0) / info.maxHp) or 0
  if u.hpShield then
    if sh > 0 then
      local sH = math.max(2, math.floor(barH * 0.6))
      u.hpShield:ClearAllPoints(); u.hpShield:SetPoint("BOTTOMLEFT", 3, 1 + barH)
      u.hpShield:SetSize(math.max(2, barW * sh), sH); u.hpShield:Show()
    else
      u.hpShield:Hide()
    end
  end
  -- A previewed hit: the HP it takes shows pale, after what's left.
  local lost = info.maxHp > 0 and (info.hp - after) / info.maxHp or 0
  if lost > 0 then
    u.hpLoss:ClearAllPoints(); u.hpLoss:SetPoint("BOTTOMLEFT", 3 + barW * frac, 1)
    u.hpLoss:SetSize(math.max(1, barW * lost), barH); u.hpLoss:Show()
  else
    u.hpLoss:Hide()
  end
  if pv and pv.kill then
    local ks = math.floor(width * 0.5)
    u.kill:ClearAllPoints(); u.kill:SetPoint("CENTER"); u.kill:SetSize(ks, ks); u.kill:Show()
  else
    u.kill:Hide()
  end

  local b = u.badge
  local iconSize = math.floor(size * 0.38)
  local changedIntent = pv and pv.intent
  if changedIntent then info.intent = changedIntent end
  b:SetAlpha(info.badgeAlpha or 1)
  if info.intent and not (pv and pv.kill) then
    b:ClearAllPoints(); b:SetPoint("BOTTOM", u, "TOP", 0, -math.floor(size * 0.2))
    b:SetSize(size, iconSize)
    b.icon:ClearAllPoints(); b.icon:SetPoint("CENTER"); b.icon:SetSize(iconSize, iconSize)
    -- An Echo's intent shows the ability of yours it will copy (D66).
    local icon = info.intent.mimic and ("ability." .. info.intent.mimic)
      or ((info.intent.kind == "aim" or info.intent.aimed) and "intent.aim") or (info.intent.ranged and "intent.shot")
      or (info.intent.blink and info.intent.kind == "move" and ("ability." .. info.intent.blink))
      or INTENT_ICON[info.intent.kind] or (info.brute and BRUTE_PHASE_ICON or info.heart and HEART_PHASE_ICON or PHASE_ICON)[info.intent.phase] or "intent.idle"
    b.icon:SetTexture(ns.Assets.Get(icon))
    b.order:ClearAllPoints(); b.order:SetPoint("RIGHT", b.icon, "LEFT", -1, 0)
    b.order:SetText(info.intent.order and tostring(info.intent.order) or "")
    b.text:ClearAllPoints(); b.text:SetPoint("LEFT", b.icon, "RIGHT", 1, 0)
    -- A charge or pounce that will miss you shows no number (B1).
    local trick = info.intent.kind == "charge" or info.intent.kind == "pounce"
    b.text:SetText(info.intent.damage and not (trick and not info.intent.hit) and tostring(info.intent.damage) or "")
    if changedIntent then b.text:SetTextColor(1, 1, 0.3) else b.text:SetTextColor(1, 1, 1) end
    b:Show()
  else
    b:Hide()
  end

  local p = u.pip
  if pv and pv.frozen and not pv.kill then info.frozen = true end
  if info.frozen or info.stunned or (info.chill or 0) > 0 then
    local ps = math.floor(size * 0.3)
    p:ClearAllPoints(); p:SetPoint("BOTTOMLEFT", u, "BOTTOMLEFT", 0, barH + 1); p:SetSize(size, ps)
    p.icon:ClearAllPoints(); p.icon:SetPoint("LEFT"); p.icon:SetSize(ps, ps)
    -- a stun, at the other end of the row
    p.stun:ClearAllPoints(); p.stun:SetPoint("RIGHT"); p.stun:SetSize(ps, ps)
    p.stun:SetShown(info.stunned ~= nil)
    if info.stunned then p.stun:SetTexture(ns.Assets.Get("status.stunned")) end
    local frost = info.frozen or (info.chill or 0) > 0
    p.icon:SetShown(frost); p.text:SetShown(frost)
    p.icon:SetTexture(ns.Assets.Get(info.frozen and (info.rooted and "status.rooted" or "status.frozen") or "status.chill"))
    p.text:ClearAllPoints(); p.text:SetPoint("LEFT", p.icon, "RIGHT", 1, 0)
    p.text:SetText(info.frozen and "" or (info.freezeAt and (info.chill .. "/" .. info.freezeAt) or tostring(info.chill)))
    p:Show()
  else
    p:Hide()
  end
end

-- Draws the hero and every living enemy (echoes are drawn faint).
function GR.DrawFightUnits(fight, drawUnit, playerPortrait)
  local n = 0
  for _, u in ipairs(fight.units) do
    local over = GR.positions and GR.positions[u.id] -- enemy-phase playback
    local visible
    if over then visible = not over.dead else visible = not u.dead end
    if visible then
      n = n + 1
      local H = ns.FightHover
      local info = { hp = u.hp, maxHp = u.maxHp, shield = u.shield, friendly = u.side == "friend", preview = H and H.UnitPreview(u.id) }
      local hitters, inspect = H and H.Hitters(), H and H.Inspecting()
      local x, y = over and over.x or u.x, over and over.y or u.y
      if over then
        info.hp, info.preview = over.hp, nil
        if over.alpha then info.alphaOver = over.alpha end
        info.float = GR.floats and GR.floats[u.id]
      end
      if u.side == "friend" then
        if inspect then info.alpha = 0.35 end
        info.chill, info.frozen = u.chill, u.frozen -- an Echo's Chill or root on you
        info.rooted = u.rootedBy -- Hobble: the net, not the freeze (D173)
        drawUnit(n, x, y, RING.friendly, playerPortrait, info)
      else
        info.intent, info.chill, info.frozen = u.intent, u.chill, u.frozen
        info.stunned = u.stunned
        info.rooted = u.rootedBy
        info.heart = ns.Monsters[u.kind].heart
        info.brute = info.heart and ns.Monsters[u.kind].archetype == "melee"
        if GR.playing then info.intent = nil end -- the new intents show once it's over
        if u.tier ~= "normal" then info.freezeAt = ns.Combat.FreezeAt(u) end
        info.alpha = u.summoned and not ns.Monsters[u.kind].guest and not u.calledBy and 0.65 or 1
        if hitters and not hitters[u.id] then info.badgeAlpha = 0.3 end -- not a threat there
        if inspect and inspect ~= u.id then info.alpha = info.alpha * 0.35 end -- Alt inspect
        local id = GR.DisplayFor(fight, u)
        drawUnit(n, x, y, u.tier ~= "normal" and RING.elite or RING.hostile, {
          key = id, fn = function(tex) SetPortraitTextureFromCreatureDisplayID(tex, id) end,
        }, info, u.size)
      end
      units[n].unitId = u.id
    end
  end
  for i = n + 1, #units do units[i]:Hide(); units[i].unitId = nil end
  GR.unitsShown = n
  GR.DrawPaths(fight)
end

-- Each moving enemy's route, a thin line from its tile to where it will stop (D84), so
-- it's clear who is going where. Follows the path round walls. Hidden during playback.
GR.PATH_COLOR = { 0.95, 0.5, 0.15, 0.75 }
GR.RETREAT_COLOR = { 0.95, 0.75, 0.4, 0.75 } -- a Skirmisher's step back after its hit
GR.WARD_COLOR = { 0.45, 0.7, 1, 0.6 } -- a Warden's link to the ally it guards
GR.SHOT_COLOR = { 1, 0.6, 0.2, 0.8 }  -- a ranged shot that will hit: dotted, to its target's tile
                                       -- (none for one that will whiff, session 18)
GR.RAISE_COLOR = { 0.45, 0.85, 0.35, 0.7 } -- a Necromancer's link to the bones it will raise
GR.VANISH_COLOR = { 0.95, 0.25, 0.2, 0.75 } -- from Moroes to where his Vanish lands
GR.lines = {}
function GR.DrawPaths(fight)
  local n = 0
  if not GR.playing and canvas.CreateLine then -- line objects: WoW 7.1+; skip quietly if absent
    local size = tileSize()
    -- The middle of a unit (or of one tile) whose top-left tile is (x, y).
    local function at(x, y, span)
      local half = (span or 1) / 2
      return (x - GR.camX + half) * size, -(y - GR.camY + half) * size
    end
    local H = ns.FightHover
    for _, e in ipairs(ns.Combat.Living(fight, "enemy")) do
      local pv = H and H.UnitPreview(e.id)
      local i = (pv and pv.intent) or e.intent
      -- One segment from (x1, y1) to (x2, y2), as a share [a, b] of its length.
      local function seg(x1, y1, x2, y2, a, b, c)
        n = n + 1
        local l = GR.lines[n]
        if not l then
          l = canvas:CreateLine(nil, "ARTWORK", nil, 3)
          l:SetThickness(3)
          GR.lines[n] = l
        end
        l:SetColorTexture(c[1], c[2], c[3], c[4])
        l:SetStartPoint("TOPLEFT", canvas, x1 + (x2 - x1) * a, y1 + (y2 - y1) * a)
        l:SetEndPoint("TOPLEFT", canvas, x1 + (x2 - x1) * b, y1 + (y2 - y1) * b)
        l.unitId = e.id
        l:Show()
      end
      local px, py = e.x, e.y
      if i and i.path then
        for _, st in ipairs(i.path) do
          local x1, y1 = at(px, py, e.size)
          local x2, y2 = at(st.x, st.y, e.size)
          seg(x1, y1, x2, y2, 0, 1, GR.PATH_COLOR)
          px, py = st.x, st.y
        end
      end
      if i and i.ward and fight.units[i.ward] and not fight.units[i.ward].dead then
        -- A Warden's link to its ward, from where it will stand: short dashes, in blue.
        local w = fight.units[i.ward]
        local d = i.dest or e
        local x1, y1 = at(d.x, d.y)
        local x2, y2 = at(w.x, w.y)
        for k = 0, 3 do seg(x1, y1, x2, y2, k * 0.25 + 0.05, k * 0.25 + 0.17, GR.WARD_COLOR) end
      end
      if i and i.ranged and i.damage and i.target and fight.units[i.target] then -- a shot that hits: dots to you
        local t = fight.units[i.target]
        local d = i.dest or e
        local x1, y1 = at(d.x, d.y)
        local x2, y2 = at(t.x, t.y, t.size)
        for k = 0, 7 do seg(x1, y1, x2, y2, k * 0.125 + 0.03, k * 0.125 + 0.08, GR.SHOT_COLOR) end
      end
      if i and i.kind == "raise" and i.tile then -- the bones it will raise: green dashes
        local x1, y1 = at(e.x, e.y)
        local x2, y2 = at(i.tile.x, i.tile.y)
        for k = 0, 3 do seg(x1, y1, x2, y2, k * 0.25 + 0.05, k * 0.25 + 0.17, GR.RAISE_COLOR) end
      end
      if i and i.kind == "vanish" then -- where he will appear: red dashes
        local x1, y1 = at(e.x, e.y, e.size)
        local x2, y2 = at(i.tile.x, i.tile.y, e.size)
        for k = 0, 3 do seg(x1, y1, x2, y2, k * 0.25 + 0.05, k * 0.25 + 0.17, GR.VANISH_COLOR) end
      end
      if i and i.retreat then -- the Skirmisher's way back: dashed, two dashes a tile
        for _, st in ipairs(i.retreat) do
          local x1, y1 = at(px, py)
          local x2, y2 = at(st.x, st.y)
          seg(x1, y1, x2, y2, 0.1, 0.4, GR.RETREAT_COLOR)
          seg(x1, y1, x2, y2, 0.6, 0.9, GR.RETREAT_COLOR)
          px, py = st.x, st.y
        end
      end
    end
  end
  for i = n + 1, #GR.lines do GR.lines[i]:Hide(); GR.lines[i].unitId = nil end
  GR.linesShown = n
end

GR.onUnitEnter = function(owner, unitId)
  if ns.FightPanels and ns.Fight.Active() then
    ns.FightPanels.UnitTooltip(owner, unitId)
    ns.FightPanels.hoverId = unitId -- TARGET follows the mouse
    -- and stays on the last enemy you moused over (D185); one sliding under the mouse as the
    -- enemies move doesn't count.
    local f = ns.Fight.Get()
    local u = f and f.units[unitId]
    if u and u.side == "enemy" and not GR.playing then ns.FightPanels.selectedId = unitId end
    ns.FightPanels.UpdatePanels()
  end
end

GR.onUnitLeave = function(owner, unitId)
  if ns.FightPanels and ns.FightPanels.hoverId == unitId then
    ns.FightPanels.hoverId = nil
    ns.FightPanels.UpdatePanels()
  end
end

-- Playback: a spell icon flying from one tile to another over dur seconds (Frostbolt,
-- Ice Lance). One texture on its own frame above the units; m = nil hides it.
function GR.ShowMissile(m, dur)
  if not GR.missileFrame then
    if not canvas then return end
    local f = CreateFrame("Frame", nil, canvas)
    f:SetFrameLevel(canvas:GetFrameLevel() + 20)
    f:SetAllPoints(canvas)
    f.tex = f:CreateTexture(nil, "OVERLAY")
    f:SetScript("OnUpdate", function(self, elapsed) GR.AdvanceMissile(elapsed) end)
    GR.missileFrame = f
  end
  local f = GR.missileFrame
  GR.flight = m and { m = m, t = 0, dur = math.max(0.01, dur or 0.2) } or nil
  if not m then f:Hide() return end
  local s = math.floor(tileSize() * 0.45)
  f.tex:SetTexture(ns.Assets.Get(m.icon)); f.tex:SetSize(s, s)
  f:Show()
  GR.AdvanceMissile(0)
end

function GR.AdvanceMissile(dt)
  local fl = GR.flight
  if not fl then return end
  fl.t = math.min(fl.dur, fl.t + dt)
  local k = fl.t / fl.dur
  local size = tileSize()
  local x = fl.m.from.x + (fl.m.to.x - fl.m.from.x) * k
  local y = fl.m.from.y + (fl.m.to.y - fl.m.from.y) * k
  GR.missileFrame.tex:ClearAllPoints()
  GR.missileFrame.tex:SetPoint("CENTER", canvas, "TOPLEFT", (x - GR.camX + 0.5) * size, -(y - GR.camY + 0.5) * size)
  GR.missileFrame.tex.at = { x = x, y = y } -- tests read where it is
end
