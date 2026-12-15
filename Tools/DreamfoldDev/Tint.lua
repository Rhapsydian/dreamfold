-- /probe tint (M0b): the Mana Rift's look and what it costs (enemies.md, D31).
-- The Mana Rift reuses Dream and Moonglade ground, desaturated and tinted violet,
-- with additive glow layered on top. This page draws a fight-sized floor (15 x 11
-- tiles at 40 px, as Dreamfold draws it) four ways:
--   1 plain     the ground as Dreamfold draws any biome today
--   2 tint      desaturated plus a violet vertex colour
--   3 glow      2, plus one additive glow texture per tile, pulsing
--   4 glow+24   3, plus 24 static creature portraits on top (a busy fight)
-- "Run cost" times each mode like /probe cost: a baseline with the floor hidden at
-- the start and the end, WARMUP seconds to settle, MEASURE seconds counted.
-- The buttons below let you judge the look and pick a tint.
-- Results: AssetProbeDB.tint = { rows = { {mode, fps, minFps}, ... }, at, label }
--          AssetProbeDB.review.tint = { verdict, tint = { r, g, b }, ground = { id, ... } }

local ADDON, ns = ...

local COLS, ROWS, TILE = 15, 11, 40
local REPEAT = 4                -- one texture repeat spans 4 tiles (D1)
local WARMUP, MEASURE = 1.5, 5
local MODES = { "plain", "tint", "glow", "glow+24" }
local TINTS = {                 -- candidate violets; cycled with the Tint button
  { 0.70, 0.50, 1.00 }, { 0.60, 0.40, 0.90 }, { 0.80, 0.65, 1.00 }, { 0.55, 0.55, 1.00 },
}
-- Dream and Moonglade ground (round-1 verified tiles): grass, moss, dirt, rock.
local GROUNDS = { 188639, 186836, 188636, 188643 }

local panel, floor, tiles, glows, portraits
local state = { mode = 1, tint = 1, ground = 1 }
local pulseTime = 0

local function applyMode()
  local mode = MODES[state.mode]
  local tint = TINTS[state.tint]
  local tinted = mode ~= "plain"
  local glow = mode == "glow" or mode == "glow+24"
  for i, t in ipairs(tiles) do
    t:SetTexture(GROUNDS[state.ground], "REPEAT", "REPEAT")
    t:SetTexCoord(unpack(t.coords)) -- reapplied after SetTexture, as Ground.lua does
    t:SetDesaturated(tinted)
    if tinted then t:SetVertexColor(tint[1], tint[2], tint[3]) else t:SetVertexColor(1, 1, 1) end
    glows[i]:SetShown(glow)
  end
  for _, p in ipairs(portraits) do p:SetShown(mode == "glow+24") end
  floor:SetScript("OnUpdate", glow and function(_, elapsed)
    -- A slow pulse across the floor; each tile is offset so the glow drifts.
    pulseTime = pulseTime + elapsed
    for i, g in ipairs(glows) do g:SetAlpha(0.15 + 0.15 * math.sin(pulseTime * 1.5 + i * 0.37)) end
  end or nil)
  local review = ns.Review("tint")
  review.tint, review.ground = { tint[1], tint[2], tint[3] }, GROUNDS[state.ground]
  panel.info:SetText(("Mode %d: %s | tint %d (%.2f, %.2f, %.2f) | ground %d"):format(
    state.mode, mode, state.tint, tint[1], tint[2], tint[3], GROUNDS[state.ground]))
end

local function build()
  panel = ns.MakePanel("AssetProbeTint", COLS * TILE + 24, ROWS * TILE + 150, "Mana Rift tint")
  floor = CreateFrame("Frame", nil, panel)
  floor:SetSize(COLS * TILE, ROWS * TILE)
  floor:SetPoint("TOPLEFT", 12, -40)
  floor:SetClipsChildren(true)
  tiles, glows, portraits = {}, {}, {}
  for y = 0, ROWS - 1 do
    for x = 0, COLS - 1 do
      local t = floor:CreateTexture(nil, "BACKGROUND")
      t:SetSize(TILE, TILE)
      t:SetPoint("TOPLEFT", x * TILE, -y * TILE)
      t.coords = { x / REPEAT, (x + 1) / REPEAT, y / REPEAT, (y + 1) / REPEAT }
      tiles[#tiles + 1] = t
      -- The glow: the same ground at a different scale, drawn additively in violet.
      local g = floor:CreateTexture(nil, "BORDER")
      g:SetAllPoints(t)
      g:SetTexture(GROUNDS[3], "REPEAT", "REPEAT")
      g:SetTexCoord(x / 2, (x + 1) / 2, y / 2, (y + 1) / 2)
      g:SetDesaturated(true)
      g:SetVertexColor(0.8, 0.5, 1)
      g:SetBlendMode("ADD")
      glows[#glows + 1] = g
    end
  end
  local displays = ns.UniqueDisplays()
  for i = 1, 24 do
    local p = floor:CreateTexture(nil, "OVERLAY")
    p:SetSize(TILE - 4, TILE - 4)
    local cell = (i * 7) % (COLS * ROWS) -- spread over the floor
    p:SetPoint("TOPLEFT", (cell % COLS) * TILE + 2, -math.floor(cell / COLS) * TILE - 2)
    local c = displays[(i - 1) * 4 + 1]
    if _G.SetPortraitTextureFromCreatureDisplayID and c then pcall(SetPortraitTextureFromCreatureDisplayID, p, c[1]) end
    portraits[i] = p
  end

  -- Row 1: look
  local function cycle(key, n) state[key] = state[key] % n + 1; applyMode() end
  local row1 = {
    { "Mode", function() cycle("mode", #MODES) end },
    { "Tint", function() cycle("tint", #TINTS) end },
    { "Ground", function() cycle("ground", #GROUNDS) end },
    { "Run cost", function() ns.commands.tintcost() end },
  }
  local prev
  for _, b in ipairs(row1) do
    local btn = ns.Button(panel, b[1], 84, b[2])
    if prev then btn:SetPoint("LEFT", prev, "RIGHT", 6, 0) else btn:SetPoint("BOTTOMLEFT", 12, 64) end
    prev = btn
  end
  -- Row 2: verdict on the look
  local q = panel:CreateFontString(nil, "OVERLAY", "GameFontNormal")
  q:SetPoint("BOTTOMLEFT", 12, 44)
  q:SetText("Does mode 3 read as the Mana Rift?")
  prev = nil
  for _, v in ipairs({ { "Yes", "yes" }, { "No", "no" }, { "Too dark", "too dark" }, { "Too loud", "too loud" } }) do
    local btn = ns.Button(panel, v[1], 84, function()
      ns.Review("tint").verdict = v[2]
      ns.Print("tint: saved '" .. v[2] .. "' with the current tint and ground.")
    end)
    if prev then btn:SetPoint("LEFT", prev, "RIGHT", 6, 0) else btn:SetPoint("LEFT", q, "RIGHT", 10, 0) end
    prev = btn
  end
  panel.info:ClearAllPoints()
  panel.info:SetPoint("BOTTOMLEFT", 12, 16)
end

local function measure(onResult)
  local frames, total, worst = 0, 0, 0
  local timer = CreateFrame("Frame")
  timer:SetScript("OnUpdate", function(_, elapsed)
    frames, total = frames + 1, total + elapsed
    if elapsed > worst then worst = elapsed end
    if total >= MEASURE then
      timer:SetScript("OnUpdate", nil)
      onResult(frames / total, worst > 0 and 1 / worst or 0)
    end
  end)
end

-- Baseline (floor hidden), the four modes, baseline again. About 40 seconds.
ns.commands.tintcost = function()
  if ns.running then return ns.Print("something is already running.") end
  if not panel then build() end
  panel:Show()
  ns.running = true
  local runs = { "baseline", 1, 2, 3, 4, "baseline" }
  local result = { at = time(), tint = state.tint, ground = GROUNDS[state.ground], rows = {} }
  ns.Print(("tint cost started: %d runs, about %d seconds. Stand still and leave the camera alone.")
    :format(#runs, math.ceil(#runs * (WARMUP + MEASURE))))
  local index = 0
  local function nextRun()
    index = index + 1
    local run = runs[index]
    if not run then
      floor:Show()
      ns.running = false
      AssetProbeDB.tint = result
      local base = (result.rows[1].fps + result.rows[#result.rows].fps) / 2
      for _, r in ipairs(result.rows) do
        if r.mode ~= "baseline" then
          ns.Print(("tint cost: %-8s %.0f fps (%+.0f%% against baseline %.0f)"):format(r.mode, r.fps, (r.fps / base - 1) * 100, base))
        end
      end
      ns.SetStatus("Tint cost done. Type /reload to save the results to disk.")
      return
    end
    if run == "baseline" then
      floor:Hide()
    else
      floor:Show()
      state.mode = run
      applyMode()
    end
    local label = run == "baseline" and "baseline" or MODES[run]
    ns.SetStatus(("Tint cost %d/%d: %s"):format(index, #runs, label))
    C_Timer.After(WARMUP, function()
      measure(function(fps, minFps)
        result.rows[#result.rows + 1] = { mode = label, fps = fps, minFps = minFps }
        nextRun()
      end)
    end)
  end
  nextRun()
end

ns.commands.tint = function()
  if not panel then build() end
  panel:Show()
  applyMode()
end
