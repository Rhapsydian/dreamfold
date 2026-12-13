-- /probe gate (session 15, D152 G2): art for the Slumbering Gate's ring or portal.
-- One stage with the Gate's backdrop (D92), and three things you can stack on it:
--   Model    a portal/circle model loaded by FileDataID (SetModel), e.g. the Great Tree
--            Emerald Dream portal. GetModelFileID() afterwards says whether it loaded.
--   Rings    up to three rune-circle textures, each turning at its own speed and direction.
--            Each is tried by path first (GetTextureFileID is the real existence check in
--            Forever); if the path doesn't resolve it's set by FileDataID and judged by eye.
--   You      your own character in front (DressUpModel), to judge the whole picture.
-- An FPS line helps compare the cost of each layer (toggle layers off for a baseline).
-- Results: AssetProbeDB.review.gate = { models = { [fileID] = {loaded, verdict, cam} },
--   textures = { [fileID] = {pathResolved, verdict} }, pick = { model, rings = {...} } }
--   (each "Pick" also stores the zoom, facing, position, speed and tint you set).

local ADDON, ns = ...

-- Candidates from Tools/listfile (retail-wide; this probe confirms Forever has them).
local MODELS = {
  { 197068, "WorldTreePortal01 (Emerald Dream portal, the Great Trees)" },
  { 197045, "MagePortal_Karazhan" },
  { 197017, "Summon_Ritual" },
  { 197008, "InstancePortal_Green" },
  { 165833, "Creature_SpellPortalLarge_Green" },
  { 165834, "Creature_SpellPortalLarge_Purple" },
  { 165825, "Creature_ScourgeRuneCircleCrystal" },
  { 197007, "InstancePortal" },
  { 197012, "InstancePortal_White" },
}

local TEXTURES = {
  { 165633, "Spells\\AURARUNE5GREEN" },
  { 165624, "Spells\\AURARUNE1" },
  { 165625, "Spells\\AURARUNE10" },
  { 165626, "Spells\\AuraRune11" },
  { 165628, "Spells\\AuraRune11b" },
  { 165630, "Spells\\AuraRune256" },
  { 165631, "Spells\\AURARUNE256B" },
  { 165632, "Spells\\AURARUNE3" },
  { 165634, "Spells\\AuraRune7" },
  { 165635, "Spells\\AURARUNE8" },
  { 165637, "Spells\\AURARUNE9" },
  { 165638, "Spells\\AuraRune_A" },
  { 165639, "Spells\\AuraRune_B" },
  { 165640, "Spells\\AURARUNE_C" },
  { 165641, "Spells\\AURARUNE_D" },
  { 165922, "Spells\\DEMONICRUNESUMMON01" },
  { 166340, "Spells\\Holy_Rune1" },
  { 166341, "Spells\\HOLY_RUNE_128" },
  { 165793, "Spells\\Circle" },
  { 197065, "World\\GENERIC\\ActiveDoodads\\WORLDTREEPORTALS\\TWISTEDNETHER2" },
  { 197066, "World\\GENERIC\\ActiveDoodads\\WORLDTREEPORTALS\\TWISTEDNETHER4" },
  { 197067, "World\\GENERIC\\ActiveDoodads\\WORLDTREEPORTALS\\TWISTEDNETHER8" },
}

local TINTS = {
  { "white", 1, 1, 1 }, { "green", 0.45, 1, 0.55 }, { "violet", 0.75, 0.5, 1 },
  { "blue", 0.5, 0.75, 1 }, { "gold", 1, 0.85, 0.45 },
}

local STAGE_W, STAGE_H = 520, 420
local panel, stage, model, you, fpsText
local modelIndex = 1
local function newCam() return { zoom = 1, facing = 0, pitch = 0, roll = 0, x = 0, y = 0, z = 0 } end
local cam = newCam()
local layers = {} -- three ring layers
-- The room (session 15, the user's ask): the Vault's wall behind, its floor in perspective.
-- File IDs as in Dreamfold/Data/Assets.lua (ground tilesets don't resolve by path).
local FLOORS = { { 127725, "BM_KZN_COBBLESTONE01" }, { 127730, "KZN_STONEFLOOR01" }, { 127818, "JLO_KZN_MARBLEFLR" } }
local WALLS  = { { 127818, "JLO_KZN_MARBLEFLR" }, { 127725, "BM_KZN_COBBLESTONE01" }, { 127730, "KZN_STONEFLOOR01" } }
local STRIPS = 36
local scene = { room = true, horizon = 150, tile = 72, floor = 1, wall = 1, wallTile = 56, wallShade = 0.5 }
local offs = { rings = 30, you = 10 }
local room = {} -- wall, strips, fog, bg (the loading screen)
-- Blob shadows on the floor under the gate and under you (session 15, the user's ask). A frame
-- can't cast real shadows; a soft dark ellipse reads as one. Sources: client textures by
-- FileDataID, or "stack", five fading circles from the portrait mask (sure to exist).
local SHADOWS = {
  { "stack", "stacked circles" },
  { 132042, "UI_TAUREN GROUNDSHADOW" },
  { 131967, "UI_MainMenu rockShadow" },
  { 131918, "UI_BloodElf rg_shadow" },
  { 131150, "CharacterCreate IconShadow" },
}
local CIRCLE = "Interface\\CharacterFrame\\TempPortraitAlphaMask"
local shadow = { src = 1, alpha = 0.6, gateW = 300, gateY = 20, youW = 110 }
local blobs = {} -- gate, you: { holder, layers = {...} }

local function review() return ns.Review("gate") end
local indexOf, restoreModel, restoreScene -- defined before build()
local modelHidden = false

---------------------------------------------------------------------------
-- The model
---------------------------------------------------------------------------

local function applyCam()
  if model.SetCamDistanceScale then pcall(model.SetCamDistanceScale, model, cam.zoom) end
  pcall(model.SetFacing, model, cam.facing)
  pcall(model.SetPosition, model, cam.z, cam.x, cam.y)
  -- Tilt (session 15: the world-tree portal first showed from below).
  local okP = model.SetPitch and pcall(model.SetPitch, model, cam.pitch)
  local okR = model.SetRoll and pcall(model.SetRoll, model, cam.roll)
  panel.camText:SetText(("zoom %.2f  facing %.2f  pitch %s  roll %s  pos %.2f / %.2f / %.2f")
    :format(cam.zoom, cam.facing, okP and ("%.2f"):format(cam.pitch) or "n/a",
      okR and ("%.2f"):format(cam.roll) or "n/a", cam.x, cam.y, cam.z))
end

local function checkModel()
  local c = MODELS[modelIndex]
  local fid = model.GetModelFileID and model:GetModelFileID() or nil
  local r = review()
  r.models = r.models or {}
  r.models[c[1]] = r.models[c[1]] or {}
  r.models[c[1]].loaded = fid and true or false
  panel.modelText:SetText(("Model %d / %d: %s (%d) | %s"):format(modelIndex, #MODELS, c[2], c[1],
    fid and ("|cff40ff40loaded, file " .. fid .. "|r") or "|cffff4040no model file|r"))
end

local function showModel(i)
  modelIndex = (i - 1) % #MODELS + 1
  local c = MODELS[modelIndex]
  if model.ClearModel then model:ClearModel() end
  local ok, err = pcall(model.SetModel, model, c[1])
  if not ok then ns.Print("SetModel failed: " .. tostring(err)) end
  applyCam()
  checkModel()
  C_Timer.After(0.5, checkModel) -- models load a moment later
end

local function modelVerdict(v)
  local c = MODELS[modelIndex]
  local r = review()
  r.models = r.models or {}
  r.models[c[1]] = r.models[c[1]] or {}
  r.models[c[1]].verdict = v
  ns.Print(("gate: model %d (%s) = %s."):format(c[1], c[2], v))
end

---------------------------------------------------------------------------
-- The ring layers
---------------------------------------------------------------------------

local function layerLabel(L)
  local c = TEXTURES[L.index]
  local speed = L.speed == 0 and "still" or (("%ds/turn %s"):format(math.abs(L.speed), L.speed > 0 and "cw" or "ccw"))
  L.text:SetText(("Ring %d: %s%s (%d) | %s | %s | size %d | %s"):format(L.n,
    L.shown and "" or "|cff808080[off]|r ", c[2]:match("([^\\]+)$"), c[1],
    L.resolved and "|cff40ff40path resolves|r" or "|cffffc040by id only|r",
    speed, L.size, TINTS[L.tint][1]))
end

local function restartSpin(L)
  L.group:Stop()
  if L.speed ~= 0 then
    L.rot:SetDegrees(L.speed > 0 and -360 or 360)
    L.rot:SetDuration(math.abs(L.speed))
    L.group:Play()
  end
end

local function showTexture(L, i)
  L.index = (i - 1) % #TEXTURES + 1
  local c = TEXTURES[L.index]
  L.tex:SetTexture(c[2])
  local fid = L.tex.GetTextureFileID and L.tex:GetTextureFileID() or nil
  L.resolved = fid and true or false
  if not fid then L.tex:SetTexture(c[1]) end
  L.tex:SetBlendMode(L.add and "ADD" or "BLEND")
  local t = TINTS[L.tint]
  L.tex:SetVertexColor(t[2], t[3], t[4], L.alpha)
  local r = review()
  r.textures = r.textures or {}
  r.textures[c[1]] = r.textures[c[1]] or {}
  r.textures[c[1]].pathResolved = L.resolved
  layerLabel(L)
end

local function setSize(L, s)
  L.size = math.max(64, math.min(STAGE_H, s))
  L.tex:SetSize(L.size, L.size)
  layerLabel(L)
end

local function textureVerdict(L, v)
  local c = TEXTURES[L.index]
  local r = review()
  r.textures = r.textures or {}
  r.textures[c[1]] = r.textures[c[1]] or {}
  r.textures[c[1]].verdict = v
  ns.Print(("gate: texture %d (%s) = %s."):format(c[1], c[2], v))
end

local function makeLayer(n, y, defaults)
  local L = { n = n, index = defaults.index, speed = defaults.speed, size = defaults.size,
              tint = defaults.tint or 1, alpha = 0.9, add = defaults.add ~= false,
              shown = defaults.shown == nil and n == 1 or defaults.shown }
  L.holder = CreateFrame("Frame", nil, stage)
  L.holder:SetAllPoints()
  L.holder:SetFrameLevel(stage:GetFrameLevel() + 1 + n)
  L.tex = L.holder:CreateTexture(nil, "ARTWORK")
  L.tex:SetPoint("CENTER", 0, offs.rings)
  L.tex:SetSize(L.size, L.size)
  L.group = L.tex:CreateAnimationGroup()
  L.group:SetLooping("REPEAT")
  L.rot = L.group:CreateAnimation("Rotation")
  L.rot:SetOrigin("CENTER", 0, 0)

  local x0 = STAGE_W + 24
  L.text = panel:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
  L.text:SetPoint("TOPLEFT", x0, y)
  L.text:SetWidth(440)
  L.text:SetJustifyH("LEFT")
  local row = {
    { "On/off", 56, function() L.shown = not L.shown; L.holder:SetShown(L.shown); layerLabel(L) end },
    { "<", 24, function() showTexture(L, L.index - 1) end },
    { ">", 24, function() showTexture(L, L.index + 1) end },
    { "Spin", 44, function()
        local steps = { 0, 40, 25, 15, -15, -25, -40 }
        local at = 1
        for k, v in ipairs(steps) do if v == L.speed then at = k end end
        L.speed = steps[at % #steps + 1]
        restartSpin(L)
        layerLabel(L)
      end },
    { "-", 24, function() setSize(L, L.size - 32) end },
    { "+", 24, function() setSize(L, L.size + 32) end },
    { "Tint", 40, function() L.tint = L.tint % #TINTS + 1; showTexture(L, L.index) end },
    { "Add", 40, function() L.add = not L.add; showTexture(L, L.index) end },
    { "Works", 52, function() textureVerdict(L, "works") end },
    { "Fails", 46, function() textureVerdict(L, "fails") end },
  }
  local prev
  for _, b in ipairs(row) do
    local btn = ns.Button(panel, b[1], b[2], b[3])
    if prev then btn:SetPoint("LEFT", prev, "RIGHT", 2, 0) else btn:SetPoint("TOPLEFT", x0, y - 16) end
    prev = btn
  end
  L.holder:SetShown(L.shown)
  showTexture(L, L.index)
  restartSpin(L)
  return L
end

---------------------------------------------------------------------------
-- The page
---------------------------------------------------------------------------

---------------------------------------------------------------------------
-- The room: a tiled wall above the horizon, and the floor below it as thin full-width
-- strips. Each strip's texture coordinates follow a pinhole camera: a row s pixels below
-- the horizon sits at depth B/s and shows (W/2)*A/s tiles either side of centre, so the
-- tiles shrink toward the horizon. 36 textures, drawn once; nothing moves.
---------------------------------------------------------------------------

local function layoutRoom()
  local W, H, hz = STAGE_W, STAGE_H, scene.horizon
  room.bg:SetShown(not scene.room)
  room.wall:SetShown(scene.room)
  room.fog:SetShown(scene.room)
  room.base:SetShown(scene.room)
  -- Wall: from the horizon to the top, tiled.
  local wf = WALLS[scene.wall]
  room.wall:SetTexture(wf[1], "REPEAT", "REPEAT")
  room.wall:ClearAllPoints()
  room.wall:SetPoint("TOPLEFT", 0, 0)
  room.wall:SetPoint("BOTTOMRIGHT", stage, "BOTTOMRIGHT", 0, hz)
  room.wall:SetTexCoord(0, W / scene.wallTile, 0, (H - hz) / scene.wallTile)
  local sh = scene.wallShade
  room.wall:SetVertexColor(sh, sh, sh, 1)
  room.base:ClearAllPoints()
  room.base:SetPoint("BOTTOMLEFT", 0, hz - 3)
  room.base:SetPoint("BOTTOMRIGHT", 0, hz - 3)
  room.base:SetHeight(6)
  -- Floor: strips from the bottom edge (s = hz) up to just under the horizon.
  local ff = FLOORS[scene.floor]
  local sMax, sMin = hz, math.max(4, hz * 0.06)
  -- Depth in tiles at a row s px below the horizon is C / s; C makes the bottom row's tiles
  -- square at scene.tile px. Width: that row shows (W/2) * sMax / (tile * s) tiles each side.
  local C = sMax * sMax / scene.tile
  for i = 1, STRIPS do
    local t = room.strips[i]
    -- geometric spacing: thin strips near the horizon, where depth changes fastest
    local sb = sMax * (sMin / sMax) ^ ((i - 1) / STRIPS) -- bottom edge (nearer you)
    local st = sMax * (sMin / sMax) ^ (i / STRIPS)       -- top edge (nearer the horizon)
    local yb, yt = hz - sb, hz - st
    t:SetShown(scene.room)
    t:SetTexture(ff[1], "REPEAT", "REPEAT")
    t:ClearAllPoints()
    t:SetPoint("BOTTOMLEFT", 0, yb)
    t:SetPoint("BOTTOMRIGHT", 0, yb)
    t:SetHeight(math.max(1, yt - yb))
    local sm = (sb + st) / 2
    local half = (W / 2) * sMax / (scene.tile * sm)
    t:SetTexCoord(0.5 - half, 0.5 + half, C / st, C / sb)
    local shade = 0.35 + 0.55 * (sm / sMax) -- darker with distance
    t:SetVertexColor(shade, shade, shade, 1)
  end
  -- A dark haze over the far floor hides the strips' thinnest rows.
  room.fog:ClearAllPoints()
  room.fog:SetPoint("BOTTOMLEFT", 0, hz - hz * 0.35)
  room.fog:SetPoint("TOPRIGHT", stage, "BOTTOMRIGHT", 0, hz)
  local okG = room.fog.SetGradient and CreateColor and
    pcall(room.fog.SetGradient, room.fog, "VERTICAL", CreateColor(0, 0, 0, 0), CreateColor(0, 0, 0, 0.75))
  if not okG then room.fog:SetColorTexture(0, 0, 0, 0.4) end -- no gradient API: a flat haze
  panel.sceneText:SetText(scene.room and ("Room: floor %s, wall %s | horizon %d | tile %d px | wall shade %.2f | rings %+d, you %+d")
    :format(ff[2], wf[2], hz, scene.tile, sh, offs.rings, offs.you) or "Loading-screen backdrop")
end

local function buildRoom()
  room.bg = stage:CreateTexture(nil, "BACKGROUND", nil, -8)
  room.bg:SetAllPoints()
  room.bg:SetTexture("Interface\\Glues\\LoadingScreens\\LoadScreenKarazhan")
  room.bg:SetTexCoord(0.1, 0.9, 0.05, 0.95)
  room.wall = stage:CreateTexture(nil, "BACKGROUND", nil, -7)
  room.strips = {}
  for i = 1, STRIPS do room.strips[i] = stage:CreateTexture(nil, "BACKGROUND", nil, -6) end
  room.fog = stage:CreateTexture(nil, "BACKGROUND", nil, -5)
  room.fog:SetColorTexture(1, 1, 1, 1)
  room.base = stage:CreateTexture(nil, "BACKGROUND", nil, -4)
  room.base:SetColorTexture(0, 0, 0, 0.6)
end

local function makeBlob(level)
  local b = { holder = CreateFrame("Frame", nil, stage), layers = {} }
  b.holder:SetFrameLevel(stage:GetFrameLevel() + level)
  for i = 1, 5 do b.layers[i] = b.holder:CreateTexture(nil, "ARTWORK") end
  return b
end

local function layoutBlob(b, w, y)
  local h = w * 0.28 -- flattened by the floor's perspective
  b.holder:ClearAllPoints()
  b.holder:SetSize(w, h)
  b.holder:SetPoint("CENTER", stage, "BOTTOM", 0, y)
  local src = SHADOWS[shadow.src][1]
  for i, t in ipairs(b.layers) do
    t:ClearAllPoints()
    if src == "stack" then
      local k = 1 - (i - 1) * 0.17 -- 1.0, 0.83 ... 0.32 of the full size
      t:SetTexture(CIRCLE)
      t:SetSize(w * k, h * k)
      t:SetPoint("CENTER")
      t:SetVertexColor(0, 0, 0, shadow.alpha / 4)
      t:Show()
    elseif i == 1 then
      t:SetTexture(src)
      t:SetAllPoints()
      t:SetVertexColor(0, 0, 0, shadow.alpha)
      t:Show()
    else
      t:Hide()
    end
  end
end

local function layoutShadows()
  layoutBlob(blobs.gate, shadow.gateW, shadow.gateY)
  layoutBlob(blobs.you, shadow.youW, offs.you + 6)
  panel.shadowText:SetText(("Shadows: %s | alpha %.2f | gate %d px at %+d | you %d px")
    :format(SHADOWS[shadow.src][2], shadow.alpha, shadow.gateW, shadow.gateY, shadow.youW))
end

local function moveRings(d)
  offs.rings = offs.rings + d
  for _, L in ipairs(layers) do L.tex:SetPoint("CENTER", 0, offs.rings) end
  layoutRoom()
end

local function moveYou(d)
  offs.you = offs.you + d
  you:SetPoint("BOTTOM", 0, offs.you)
  layoutRoom()
  layoutShadows()
end

-- Lookups for restoring a saved Pick: a list entry's index by its first field.
function indexOf(list, key)
  for i, e in ipairs(list) do if e[1] == key then return i end end
end

function restoreModel(m)
  if m == false then modelHidden = true return end
  if not m then return end
  modelIndex = indexOf(MODELS, m.fileID) or modelIndex
  cam = { zoom = m.zoom or 1, facing = m.facing or 0, pitch = m.pitch or 0, roll = m.roll or 0,
          x = m.x or 0, y = m.y or 0, z = m.z or 0 }
end

function restoreScene(sc)
  if not sc then return end
  scene.room = sc.room ~= false
  scene.floor = indexOf(FLOORS, sc.floor) or scene.floor
  scene.wall = indexOf(WALLS, sc.wall) or scene.wall
  scene.horizon, scene.tile = sc.horizon or scene.horizon, sc.tile or scene.tile
  scene.wallTile, scene.wallShade = sc.wallTile or scene.wallTile, sc.wallShade or scene.wallShade
  offs.rings, offs.you = sc.ringsY or offs.rings, sc.youY or offs.you
  local sh = sc.shadow
  if sh then
    shadow.src = indexOf(SHADOWS, sh.src) or shadow.src
    shadow.alpha, shadow.gateW = sh.alpha or shadow.alpha, sh.gateW or shadow.gateW
    shadow.gateY, shadow.youW = sh.gateY or shadow.gateY, sh.youW or shadow.youW
  end
end

local function pick()
  local rings = {}
  for _, L in ipairs(layers) do
    if L.shown then
      rings[#rings + 1] = { fileID = TEXTURES[L.index][1], path = TEXTURES[L.index][2],
        resolved = L.resolved, speed = L.speed, size = L.size, tint = TINTS[L.tint][1], add = L.add }
    end
  end
  local m = model:IsShown() and { fileID = MODELS[modelIndex][1], name = MODELS[modelIndex][2],
    zoom = cam.zoom, facing = cam.facing, pitch = cam.pitch, roll = cam.roll, x = cam.x, y = cam.y, z = cam.z } or false
  review().pick = { model = m, rings = rings, at = time(),
    scene = { room = scene.room, floor = FLOORS[scene.floor][1], wall = WALLS[scene.wall][1], horizon = scene.horizon,
      tile = scene.tile, wallTile = scene.wallTile, wallShade = scene.wallShade, ringsY = offs.rings, youY = offs.you,
      shadow = { src = SHADOWS[shadow.src][1], alpha = shadow.alpha, gateW = shadow.gateW, gateY = shadow.gateY,
        youW = shadow.youW } } }
  ns.Print(("gate: picked %s and %d ring layer(s)."):format(m and m.name or "no model", #rings))
end

local function build()
  panel = ns.MakePanel("AssetProbeGate", STAGE_W + 490, STAGE_H + 150, "Gate ring / portal")

  stage = CreateFrame("Frame", nil, panel)
  stage:SetSize(STAGE_W, STAGE_H)
  stage:SetPoint("TOPLEFT", 12, -40)
  stage:SetClipsChildren(true)
  buildRoom()

  blobs.gate = makeBlob(0)
  model = CreateFrame("PlayerModel", nil, stage)
  model:SetAllPoints()
  model:SetFrameLevel(stage:GetFrameLevel() + 1)

  -- Start from the last Pick, if there is one (session 15: the user's saved combination).
  local saved = review().pick
  local defaults = {
    { index = 1, speed = 40, size = 320 }, { index = 13, speed = -25, size = 240 }, { index = 16, speed = 0, size = 360 },
  }
  if saved and not saved.own then
    restoreModel(saved.model)
    restoreScene(saved.scene)
    for n = 1, 3 do
      local r = saved.rings and saved.rings[n]
      defaults[n].shown = r ~= nil
      if r then
        defaults[n] = { index = indexOf(TEXTURES, r.fileID) or defaults[n].index, speed = r.speed or 0,
          size = r.size or 240, tint = indexOf(TINTS, r.tint) or 1, add = r.add, shown = true }
      end
    end
  end
  layers[1] = makeLayer(1, -174, defaults[1])
  layers[2] = makeLayer(2, -224, defaults[2])
  layers[3] = makeLayer(3, -274, defaults[3])

  blobs.you = makeBlob(9)
  you = CreateFrame("DressUpModel", nil, stage)
  you:SetSize(180, 260)
  you:SetPoint("BOTTOM", 0, offs.you)
  you:SetFrameLevel(stage:GetFrameLevel() + 10)
  you:SetUnit("player")
  you:Hide()

  local x0 = STAGE_W + 24
  panel.modelText = panel:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
  panel.modelText:SetPoint("TOPLEFT", x0, -40)
  panel.modelText:SetWidth(440)
  panel.modelText:SetJustifyH("LEFT")
  panel.camText = panel:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
  panel.camText:SetPoint("TOPLEFT", x0, -98)

  local mrow1 = {
    { "On/off", 56, function() model:SetShown(not model:IsShown()) end },
    { "< Prev", 60, function() showModel(modelIndex - 1) end },
    { "Next >", 60, function() showModel(modelIndex + 1) end },
    { "Works", 52, function() modelVerdict("works") end },
    { "Fails", 46, function() modelVerdict("fails") end },
  }
  local mrow2 = {
    { "Zoom-", 52, function() cam.zoom = math.max(0.1, cam.zoom - 0.1); applyCam() end },
    { "Zoom+", 52, function() cam.zoom = cam.zoom + 0.1; applyCam() end },
    { "Turn", 44, function() cam.facing = (cam.facing + math.pi / 8) % (2 * math.pi); applyCam() end },
    { "Up", 34, function() cam.y = cam.y + 0.25; applyCam() end },
    { "Down", 44, function() cam.y = cam.y - 0.25; applyCam() end },
    { "Near", 42, function() cam.z = cam.z + 0.5; applyCam() end },
    { "Far", 34, function() cam.z = cam.z - 0.5; applyCam() end },
    { "Reset", 46, function() cam = newCam(); applyCam() end },
  }
  local step = math.pi / 16
  local mrow3 = {
    { "Pitch-", 52, function() cam.pitch = cam.pitch - step; applyCam() end },
    { "Pitch+", 52, function() cam.pitch = cam.pitch + step; applyCam() end },
    { "Roll-", 46, function() cam.roll = cam.roll - 0.025; applyCam() end }, -- fine steps (user)
    { "Roll+", 46, function() cam.roll = cam.roll + 0.025; applyCam() end },
    { "Left", 40, function() cam.x = cam.x - 0.25; applyCam() end },
    { "Right", 46, function() cam.x = cam.x + 0.25; applyCam() end },
    { "Far x4", 54, function() cam.z = cam.z - 2; applyCam() end },
    { "Zoom x2", 60, function() cam.zoom = cam.zoom * 2; applyCam() end },
  }
  for r, row in ipairs({ mrow1, mrow2, mrow3 }) do
    local prev
    for _, b in ipairs(row) do
      local btn = ns.Button(panel, b[1], b[2], b[3])
      if prev then btn:SetPoint("LEFT", prev, "RIGHT", 2, 0) else btn:SetPoint("TOPLEFT", x0, ({ -70, -114, -138 })[r]) end
      prev = btn
    end
  end

  local youBtn = ns.Button(panel, "You in front", 100, function() you:SetShown(not you:IsShown()) end)
  youBtn:SetPoint("TOPLEFT", x0, -334)
  local pickBtn = ns.Button(panel, "Pick this combination", 170, pick)
  pickBtn:SetPoint("LEFT", youBtn, "RIGHT", 8, 0)
  local own = ns.Button(panel, "None: our own art", 140, function()
    review().pick = { own = true, at = time() }
    ns.Print("gate: our own ring art.")
  end)
  own:SetPoint("LEFT", pickBtn, "RIGHT", 8, 0)

  fpsText = panel:CreateFontString(nil, "OVERLAY", "GameFontNormal")
  fpsText:SetPoint("TOPLEFT", x0, -368)
  local acc = 0
  panel:SetScript("OnUpdate", function(_, dt)
    acc = acc + dt
    if acc < 0.5 then return end
    acc = 0
    fpsText:SetText(("FPS %.0f  (toggle layers off for a baseline)"):format(GetFramerate()))
  end)

  panel.sceneText = panel:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
  panel.sceneText:SetPoint("TOPLEFT", x0, -394)
  panel.sceneText:SetWidth(440)
  panel.sceneText:SetJustifyH("LEFT")
  local srow1 = {
    { "Room/Screen", 90, function() scene.room = not scene.room; layoutRoom() end },
    { "Floor", 46, function() scene.floor = scene.floor % #FLOORS + 1; layoutRoom() end },
    { "Wall", 42, function() scene.wall = scene.wall % #WALLS + 1; layoutRoom() end },
    { "Horizon-", 66, function() scene.horizon = math.max(40, scene.horizon - 10); layoutRoom() end },
    { "Horizon+", 66, function() scene.horizon = math.min(STAGE_H - 40, scene.horizon + 10); layoutRoom() end },
    { "Tile-", 42, function() scene.tile = math.max(16, scene.tile - 8); layoutRoom() end },
    { "Tile+", 42, function() scene.tile = scene.tile + 8; layoutRoom() end },
  }
  local srow2 = {
    { "Wall tile-", 70, function() scene.wallTile = math.max(16, scene.wallTile - 8); layoutRoom() end },
    { "Wall tile+", 70, function() scene.wallTile = scene.wallTile + 8; layoutRoom() end },
    { "Shade", 50, function() scene.wallShade = scene.wallShade >= 0.9 and 0.3 or scene.wallShade + 0.1; layoutRoom() end },
    { "Rings up", 64, function() moveRings(10) end },
    { "Rings down", 78, function() moveRings(-10) end },
    { "You up", 54, function() moveYou(10) end },
    { "You down", 66, function() moveYou(-10) end },
  }
  for r, row in ipairs({ srow1, srow2 }) do
    local prev
    for _, b in ipairs(row) do
      local btn = ns.Button(panel, b[1], b[2], b[3])
      if prev then btn:SetPoint("LEFT", prev, "RIGHT", 2, 0) else btn:SetPoint("TOPLEFT", x0, ({ -424, -448 })[r]) end
      prev = btn
    end
  end
  layoutRoom()

  panel.shadowText = panel:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
  panel.shadowText:SetPoint("TOPLEFT", x0, -474)
  local hrow = {
    { "Shadow", 58, function() shadow.src = shadow.src % #SHADOWS + 1; layoutShadows() end },
    { "Alpha", 46, function() shadow.alpha = shadow.alpha >= 0.95 and 0.2 or shadow.alpha + 0.1; layoutShadows() end },
    { "Gate-", 46, function() shadow.gateW = math.max(40, shadow.gateW - 20); layoutShadows() end },
    { "Gate+", 46, function() shadow.gateW = shadow.gateW + 20; layoutShadows() end },
    { "Gate up", 58, function() shadow.gateY = shadow.gateY + 5; layoutShadows() end },
    { "Gate dn", 58, function() shadow.gateY = shadow.gateY - 5; layoutShadows() end },
    { "You-", 40, function() shadow.youW = math.max(20, shadow.youW - 10); layoutShadows() end },
    { "You+", 40, function() shadow.youW = shadow.youW + 10; layoutShadows() end },
  }
  local hprev
  for _, b in ipairs(hrow) do
    local btn = ns.Button(panel, b[1], b[2], b[3])
    if hprev then btn:SetPoint("LEFT", hprev, "RIGHT", 2, 0) else btn:SetPoint("TOPLEFT", x0, -490) end
    hprev = btn
  end
  layoutShadows()

  panel.info:SetText("Pick saves to AssetProbeDB.review.gate; /reload or log out to write it to disk.")
end

ns.commands.gate = function()
  if not panel then build() end
  panel:Show()
  showModel(modelIndex)
  if modelHidden then model:Hide() end
end
