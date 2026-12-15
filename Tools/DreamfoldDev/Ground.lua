-- /probe ground: prototype of continuous ground with a grid overlay (Decision 1, terrain).
-- Instead of squeezing a whole ground texture into every 25 px tile (which repeats
-- the pattern every tile), each tile shows its own piece of a texture laid over
-- the whole floor: wrap mode REPEAT plus texture coordinates taken from the
-- tile's grid position. One texture repeat spans `scale` tiles.
-- On top sits one repeating grid texture (our own art, in Media/):
--   soft dark  - rounded inset rim that darkens toward each tile's edge
--   soft light - the same rim in white, for a glowing, dreamier look
--   lines      - a 1 px line per tile edge
-- Floor, Patch, Path and Wall each cycle through every tile of the current biome,
-- so the combination is picked by eye.
-- Results: AssetProbeDB.review.ground = { biome, scale, gridStyle, gridAlpha, tokens,
--   picks = { [biome] = { floor = id, floor2 = id, path = id, wall = id } }, verdict }

local ADDON, ns = ...

local COLS, ROWS, TILE = 24, 16, 25
local SCALES = { 4, 8, 16 }
local ALPHAS = { 0, 0.25, 0.4, 0.6, 0.85 }
local MEDIA = "Interface\\AddOns\\DreamfoldDev\\Media\\"
local STYLES = {
  { name = "soft dark",  file = MEDIA .. "GridSoftDark" },
  { name = "soft light", file = MEDIA .. "GridSoftLight" },
  { name = "lines",      file = MEDIA .. "GridOverlay" },
}
local SLOTS = { "floor", "floor2", "path", "wall" }
local SLOT_LABEL = { floor = "Floor", floor2 = "Patch", path = "Path", wall = "Wall" }

-- Starting picks per biome (file IDs from Candidates.lua); every slot can be changed in-game.
local SETS = {
  { name = "Verdant Hush",    biome = "verdant",   floor = 188639, floor2 = 186836, path = 188636, wall = 188643 }, -- Moonglade grass, Ashenvale moss, Moonglade dirt, Moonglade rock
  { name = "Vault of Echoes", biome = "vault",     floor = 187071, floor2 = 187091, path = 187072, wall = 187095 }, -- Duskwood cobblestone, mulch, cobblestone 2, rock
  { name = "Nightmare Bloom", biome = "nightmare", floor = 188474, floor2 = 188463, path = 188477, wall = 188479 }, -- Felwood moss, corruption, road, rock
  -- M0b: indoor Vault textures. Starts on D78's outdoor set; each slot cycles through the
  -- indoor textures that passed /probe auto r2. The picks are what CP3 swaps into Dreamfold.
  { name = "Vault indoor (M0b)", biome = "vaultIndoor", floor = 187071, floor2 = 187071, path = 187072, wall = 187095 },
}

local panel, tiles, grid, tokens, pools, names
local state = { set = 1, scale = 2, alpha = 4, style = 1, tokens = true }

-- Every tile of a biome, and a short display name per file ID.
local function buildPools()
  pools, names = {}, {}
  for _, c in ipairs(AssetProbe_Candidates.textures) do
    if c[3] == "tile" then
      pools[c[4]] = pools[c[4]] or {}
      table.insert(pools[c[4]], c[1])
      names[c[1]] = c[2]:match("([^\\]+)$")
    end
  end
  pools.vaultIndoor = {}
  for _, c in ipairs(ns.IndoorSurvivors()) do
    table.insert(pools.vaultIndoor, c[1])
    names[c[1]] = c[2]:match("([^\\]+)$")
  end
end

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
  local set, scale, style = SETS[state.set], SCALES[state.scale], STYLES[state.style]
  for y = 0, ROWS - 1 do
    for x = 0, COLS - 1 do
      local t = tiles[y * COLS + x + 1]
      local kind = kindAt(x, y)
      t:SetTexture(set[kind], "REPEAT", "REPEAT")
      t:SetTexCoord(x / scale, (x + 1) / scale, y / scale, (y + 1) / scale)
      if kind == "wall" then t:SetVertexColor(0.55, 0.55, 0.6) else t:SetVertexColor(1, 1, 1) end
    end
  end
  grid:SetTexture(style.file, "REPEAT", "REPEAT")
  grid:SetTexCoord(0, COLS, 0, ROWS)
  grid:SetAlpha(ALPHAS[state.alpha])
  for _, tok in ipairs(tokens) do tok:SetShown(state.tokens) end

  local review = ns.Review("ground")
  review.biome, review.scale, review.gridStyle = set.name, scale, style.name
  review.gridAlpha, review.tokens = ALPHAS[state.alpha], state.tokens
  review.picks = review.picks or {}
  review.picks[set.biome] = { floor = set.floor, floor2 = set.floor2, path = set.path, wall = set.wall }

  panel.info:SetText(("%s | repeats every %d tiles | grid: %s %d%%\nFloor %s | Patch %s | Path %s | Wall %s")
    :format(set.name, scale, style.name, ALPHAS[state.alpha] * 100,
      names[set.floor] or "?", names[set.floor2] or "?", names[set.path] or "?", names[set.wall] or "?"))
end

-- Moves one slot of the current biome to the next tile in that biome's pool.
local function nextPick(slot)
  local set = SETS[state.set]
  local pool = pools[set.biome] or {}
  local index = 0
  for i, id in ipairs(pool) do if id == set[slot] then index = i end end
  set[slot] = pool[index % #pool + 1] or set[slot]
  apply()
end

local function build()
  buildPools()
  panel = ns.MakePanel("AssetProbeGround", COLS * TILE + 24, ROWS * TILE + 150, "Ground prototype")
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

  -- One texture for the whole grid, repeated once per tile.
  grid = floor:CreateTexture(nil, "ARTWORK")
  grid:SetAllPoints()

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
  -- Row 1: view settings
  local row1 = {
    { "Biome", function() cycle("set", #SETS) end },
    { "Scale", function() cycle("scale", #SCALES) end },
    { "Style", function() cycle("style", #STYLES) end },
    { "Strength", function() cycle("alpha", #ALPHAS) end },
    { "Tokens", function() state.tokens = not state.tokens; apply() end },
  }
  local prev
  for _, b in ipairs(row1) do
    local btn = ns.Button(panel, b[1], 84, b[2])
    if prev then btn:SetPoint("LEFT", prev, "RIGHT", 6, 0) else btn:SetPoint("BOTTOMLEFT", 12, 64) end
    prev = btn
  end
  -- Row 2: tile picks for the current biome, then the verdict
  prev = nil
  for _, slot in ipairs(SLOTS) do
    local btn = ns.Button(panel, SLOT_LABEL[slot], 70, function() nextPick(slot) end)
    if prev then btn:SetPoint("LEFT", prev, "RIGHT", 6, 0) else btn:SetPoint("BOTTOMLEFT", 12, 38) end
    prev = btn
  end
  local good = ns.Button(panel, "Looks right", 100, function()
    ns.Review("ground").verdict = "good"; ns.Print("ground: saved 'looks right' with the current settings.")
  end)
  good:SetPoint("LEFT", prev, "RIGHT", 24, 0)
  local bad = ns.Button(panel, "Still wrong", 100, function()
    ns.Review("ground").verdict = "wrong"; ns.Print("ground: saved 'still wrong'. Tell Claude what looks off.")
  end)
  bad:SetPoint("LEFT", good, "RIGHT", 6, 0)
  panel.info:SetPoint("BOTTOMLEFT", 12, 6)
end

ns.commands.ground = function()
  if not panel then build() end
  panel:Show()
  apply()
end
