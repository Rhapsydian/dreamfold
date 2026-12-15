-- /probe cost <label>: the render-cost test that settles Decision 1 (DESIGN.md §11.4).
-- Run it once in a city and once in an open zone: /probe cost city, /probe cost zone.
-- Stand still and don't touch the camera while it runs (about 2.5 minutes).
--
-- Each configuration shows N creatures in a grid, waits WARMUP seconds for them
-- to load, then measures for MEASURE seconds:
--   fps    = frames drawn / time
--   minFps = 1 / the slowest single frame
-- Configurations: baseline (nothing shown) at the start and the end, then
--   live models:      N = 1,4,8,16,24  x  25/40 px  x  animation on/frozen
--   static portraits: N = 1,4,8,16,24  x  25/40 px
-- Pass bar (decided in planning): live models at N = 8, frozen, 25 px lose under
-- 10% fps against the baseline, and nothing leaks outside its clip box (/probe clip).
-- Results: AssetProbeDB.cost[label] = { at, freezeMethod, rows = { ... } }

local ADDON, ns = ...

local COUNTS = { 1, 4, 8, 16, 24 }
local SIZES = { 25, 40 }
local WARMUP, MEASURE = 1.5, 3
local COLS = 6

local arena, models, portraits, freezeMethod

local function build()
  arena = CreateFrame("Frame", "AssetProbeCostArena", UIParent)
  arena:SetSize(COLS * 48, 4 * 48)
  arena:SetPoint("CENTER", 0, -60)
  models, portraits = {}, {}
  for i = 1, 24 do
    models[i] = CreateFrame("PlayerModel", nil, arena)
    portraits[i] = arena:CreateTexture(nil, "ARTWORK")
  end
end

local function place(region, i, size)
  local col, row = (i - 1) % COLS, math.floor((i - 1) / COLS)
  region:ClearAllPoints()
  region:SetSize(size, size)
  region:SetPoint("TOPLEFT", col * (size + 8), -row * (size + 8))
end

-- Stops a model's animation. Which API works in this client is recorded once.
local function freeze(m)
  if m.FreezeAnimation and pcall(m.FreezeAnimation, m, 0, 0, 0) then
    freezeMethod = freezeMethod or "FreezeAnimation"
  elseif m.SetPaused and pcall(m.SetPaused, m, true) then
    freezeMethod = freezeMethod or "SetPaused"
  else
    freezeMethod = "none"
  end
end

local function clearAll()
  for i = 1, 24 do
    models[i]:ClearModel(); models[i]:Hide()
    portraits[i]:SetTexture(nil); portraits[i]:Hide()
  end
end

local function setup(cfg)
  clearAll()
  local displays = ns.UniqueDisplays()
  for i = 1, cfg.n do
    local c = displays[i]
    if cfg.kind == "model" then
      local m = models[i]
      place(m, i, cfg.size)
      m:Show()
      m:SetDisplayInfo(c[1])
      m:SetPortraitZoom(1)
      if cfg.anim == "frozen" then freeze(m) end
    else
      local t = portraits[i]
      place(t, i, cfg.size)
      t:Show()
      pcall(SetPortraitTextureFromCreatureDisplayID, t, c[1])
    end
  end
end

local function configs()
  local list = { { kind = "baseline", n = 0, size = 0, anim = "-" } }
  for _, size in ipairs(SIZES) do
    for _, anim in ipairs({ "on", "frozen" }) do
      for _, n in ipairs(COUNTS) do list[#list + 1] = { kind = "model", n = n, size = size, anim = anim } end
    end
  end
  if _G.SetPortraitTextureFromCreatureDisplayID then
    for _, size in ipairs(SIZES) do
      for _, n in ipairs(COUNTS) do list[#list + 1] = { kind = "portrait", n = n, size = size, anim = "static" } end
    end
  end
  list[#list + 1] = { kind = "baseline", n = 0, size = 0, anim = "-" }
  return list
end

local function measure(onResult)
  local frames, elapsedTotal, worst = 0, 0, 0
  arena:SetScript("OnUpdate", function(_, elapsed)
    frames = frames + 1
    elapsedTotal = elapsedTotal + elapsed
    if elapsed > worst then worst = elapsed end
    if elapsedTotal >= MEASURE then
      arena:SetScript("OnUpdate", nil)
      onResult(frames / elapsedTotal, worst > 0 and 1 / worst or 0)
    end
  end)
end

local function report(result)
  local base, target = {}, nil
  for _, r in ipairs(result.rows) do
    if r.kind == "baseline" then base[#base + 1] = r.fps end
    if r.kind == "model" and r.n == 8 and r.size == 25 and r.anim == "frozen" then target = r end
  end
  local baseline = 0
  for _, f in ipairs(base) do baseline = baseline + f / #base end
  if target and baseline > 0 then
    local drop = (1 - target.fps / baseline) * 100
    ns.Print(("cost [%s]: baseline %.0f fps; 8 frozen models at 25 px %.0f fps (%.1f%% drop, pass bar < 10%%).")
      :format(result.label, baseline, target.fps, drop))
  end
end

ns.commands.cost = function(label)
  if ns.running then return ns.Print("something is already running.") end
  label = (label and label ~= "") and label or "unlabeled"
  if not arena then build() end
  ns.running = true
  freezeMethod = nil
  arena:Show()
  local list = configs()
  local result = { label = label, at = time(), rows = {} }
  AssetProbeDB.cost = AssetProbeDB.cost or {}
  ns.Print(("cost test [%s] started: %d configurations, about %d seconds. Stand still and leave the camera alone.")
    :format(label, #list, math.ceil(#list * (WARMUP + MEASURE))))
  local index = 0
  local function nextConfig()
    index = index + 1
    local cfg = list[index]
    if not cfg then
      clearAll()
      arena:Hide()
      result.freezeMethod = freezeMethod or "not needed"
      AssetProbeDB.cost[label] = result
      ns.running = false
      report(result)
      ns.SetStatus("Cost test done. Type /reload to save the results to disk.")
      return
    end
    ns.SetStatus(("Cost [%s] %d/%d: %s N=%d %dpx %s"):format(label, index, #list, cfg.kind, cfg.n, cfg.size, cfg.anim))
    setup(cfg)
    C_Timer.After(WARMUP, function()
      measure(function(fps, minFps)
        result.rows[#result.rows + 1] = { kind = cfg.kind, n = cfg.n, size = cfg.size, anim = cfg.anim, fps = fps, minFps = minFps }
        nextConfig()
      end)
    end)
  end
  nextConfig()
end
