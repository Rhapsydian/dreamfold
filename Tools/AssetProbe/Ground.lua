-- /probe ground: prototype of continuous ground with a grid overlay (Decision 1, terrain).
-- Instead of squeezing a whole ground texture into every 25 px tile (which repeats
-- the pattern every tile), each tile shows its own piece of a texture laid over
-- the whole floor: wrap mode REPEAT plus texture coordinates taken from the
-- tile's grid position. One texture repeat spans `scale` tiles.
-- On top sits one repeating, semi-transparent grid texture (our own art,
-- Media/GridOverlay.tga), so the grid stays readable without cutting up the ground.
-- Results: AssetProbeDB.review.ground = { biome, scale, gridAlpha, tokens, verdict }

local ADDON, ns = ...

local COLS, ROWS, TILE = 24, 16, 25
local SCALES = { 4, 8, 16 }
local ALPHAS = { 0, 0.15, 0.25, 0.4 }
local GRID = "Interface\\AddOns\\AssetProbe\\Media\\GridOverlay"

-- Per biome: floor, second floor (patches), path, wall. File IDs from Candidates.lua.
local SETS = {
  { name = "Verdant Hush",    floor = 188639, floor2 = 187146, path = 187147, wall = 188643 }, -- Moonglade grass, Dream moss/path, Moonglade rock
  { name = "Vault of Echoes", floor = 187071, floor2 = 187091, path = 187072, wall = 187095 }, -- Duskwood cobblestone, mulch, rock
  { name = "Nightmare Bloom", floor = 188474, floor2 = 188463, path = 188477, wall = 188479 }, -- Felwood moss, corruption, road, rock
}

local panel, tiles, grid, tokens
local state = { set = 1, scale = 2, alpha = 3, tokens = true }

-- Fixed sample floor: walls around the edge and a few pillars, a winding path,
-- and patches of the second floor texture from a cheap deterministic hash.
local function kindAt(x, y)
  if x == 0 or y == 0 or x == COLS - 1 or y == ROWS - 1 then return "wall" end
  if (x == 6 or x == 17) and (y >= 4 and y <= 5 or y >= 10 and y <= 11) then return "wall" end
  local pathY = math.floor(ROWS / 2 + math.sin(x * 0.45) * 3 + 0.5)
  if y == pathY or y == pathY + 1 then return "path" end
  local h = (x * 73856093 + y * 19349663) % 97
  local blob = math.sin(x * 0.7) + math.cos(y * 0.9)
  if blob > 0.9 or h < 4 then return "floor2" end
  return "floor"
end

local function apply()
  local set, scale = SETS[state.set], SCALES[state.scale]
  for y = 0, ROWS - 1 do
    for x = 0, COLS - 1 do
      local t = tiles[y * COLS + x + 1]
      local kind = kindAt(x, y)
      t:SetTexture(set[kind], "REPEAT", "REPEAT")
      t:SetTexCoord(x / scale, (x + 1) / scale, y / scale, (y + 1) / scale)
      if kind == "wall" then t:SetVertexColor(0.55, 0.55, 0.6) else t:SetVertexColor(1, 1, 1) end
    end
  end
  grid:SetAlpha(ALPHAS[state.alpha])
  for _, tok in ipairs(tokens) do tok:SetShown(state.tokens) end
  local review = ns.Review("ground")
  review.biome, review.scale, review.gridAlpha, review.tokens = set.name, scale, ALPHAS[state.alpha], state.tokens
  panel.info:SetText(("%s | texture repeats every %d tiles | grid %d%% | tokens %s")
    :format(set.name, scale, ALPHAS[state.alpha] * 100, state.tokens and "on" or "off"))
end

local function build()
  panel = ns.MakePanel("AssetProbeGround", COLS * TILE + 24, ROWS * TILE + 120, "Ground prototype")
  local floor = CreateFrame("Frame", nil, panel)
  floor:SetSize(COLS * TILE, ROWS * TILE)
  floor:SetPoint("TOPLEFT", 12, -40)
  floor:SetClipsChildren(true)

  tiles = {}
  for y = 0, ROWS - 1 do
    for x = 0, COLS - 1 do
      local t = floor:CreateTexture(nil, "BACKGROUND")
      t:SetSize(TILE, TILE)
      t:SetPoint("TOPLEFT", x * TILE, -y * TILE)
      tiles[#tiles + 1] = t
    end
  end

  -- One texture for the whole grid: the 32 px overlay repeated once per tile.
  grid = floor:CreateTexture(nil, "ARTWORK")
  grid:SetAllPoints()
  grid:SetTexture(GRID, "REPEAT", "REPEAT")
  grid:SetTexCoord(0, COLS, 0, ROWS)

  -- A few creatures as static portrait tokens, to judge them against the ground.
  tokens = {}
  local displays = ns.UniqueDisplays()
  local spots = { { 4, 3 }, { 11, 12 }, { 19, 6 }, { 14, 3 } }
  for i, spot in ipairs(spots) do
    local tok = floor:CreateTexture(nil, "OVERLAY")
    tok:SetSize(TILE - 2, TILE - 2)
    tok:SetPoint("TOPLEFT", spot[1] * TILE + 1, -spot[2] * TILE - 1)
    local c = displays[(i - 1) * 30 + 1]
    if _G.SetPortraitTextureFromCreatureDisplayID and c then pcall(SetPortraitTextureFromCreatureDisplayID, tok, c[1]) end
    tokens[i] = tok
  end

  local function cycle(key, n) state[key] = state[key] % n + 1; apply() end
  local b1 = ns.Button(panel, "Biome", 80, function() cycle("set", #SETS) end)
  b1:SetPoint("BOTTOMLEFT", 12, 34)
  local b2 = ns.Button(panel, "Scale", 80, function() cycle("scale", #SCALES) end)
  b2:SetPoint("LEFT", b1, "RIGHT", 6, 0)
  local b3 = ns.Button(panel, "Grid", 80, function() cycle("alpha", #ALPHAS) end)
  b3:SetPoint("LEFT", b2, "RIGHT", 6, 0)
  local b4 = ns.Button(panel, "Tokens", 80, function() state.tokens = not state.tokens; apply() end)
  b4:SetPoint("LEFT", b3, "RIGHT", 6, 0)
  local good = ns.Button(panel, "Looks right", 110, function()
    ns.Review("ground").verdict = "good"; ns.Print("ground: saved 'looks right' with the current settings.")
  end)
  good:SetPoint("LEFT", b4, "RIGHT", 24, 0)
  local bad = ns.Button(panel, "Still wrong", 110, function()
    ns.Review("ground").verdict = "wrong"; ns.Print("ground: saved 'still wrong'. Tell Claude what looks off.")
  end)
  bad:SetPoint("LEFT", good, "RIGHT", 6, 0)
end

ns.commands.ground = function()
  if not panel then build() end
  panel:Show()
  apply()
end
