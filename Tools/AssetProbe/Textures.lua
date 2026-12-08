-- Texture probe. We don't know in advance which signal tells us a texture really
-- exists in this client, so a self-check first compares a known-good and a
-- nonsense file on every available signal. Then every candidate is tried by
-- file ID and by path, and all raw signals are saved; the offline converter
-- (Tools/convert_probe.lua) uses the self-check to decide which signal to trust.
--
-- Signals per attempt:
--   ret     the value SetTexture returned
--   fileID  GetTextureFileID() afterwards (for a path: did it resolve to an ID?)
--   loaded  IsObjectLoaded() after LOAD_WAIT seconds

local ADDON, ns = ...

local GOOD_ID, GOOD_PATH = 134400, "Interface\\ICONS\\INV_Misc_QuestionMark"
local BAD_ID, BAD_PATH = 999999999, "Interface\\ICONS\\AssetProbe_Does_Not_Exist"
local BATCH = 100       -- candidates per batch (2 textures each: by ID and by path)
local LOAD_WAIT = 0.5   -- seconds to wait before reading IsObjectLoaded

local pool = {}
local function getTexture(i)
  if not pool[i] then
    local t = ns.window:CreateTexture(nil, "ARTWORK")
    t:SetSize(1, 1)
    t:SetPoint("BOTTOMLEFT", ns.window, "BOTTOMLEFT", 0, 0)
    t:SetAlpha(0.01) -- drawn (so it loads) but effectively invisible
    pool[i] = t
  end
  return pool[i]
end

local function setFile(tex, file)
  local ok, ret = pcall(tex.SetTexture, tex, file)
  -- Spelled out rather than `ok and ret or "error"`, which would turn a returned false into "error".
  if not ok then ret = "error" elseif ret == nil then ret = "nil" end
  local fileID = tex.GetTextureFileID and tex:GetTextureFileID() or nil
  return { ret = ret, fileID = fileID or false }
end

local function readLoaded(tex, result)
  if tex.IsObjectLoaded then result.loaded = tex:IsObjectLoaded() and true or false
  else result.loaded = "n/a" end
end

-- Self-check: four attempts side by side, then read IsObjectLoaded.
local function selfCheck(done)
  local cases = {
    { key = "goodID", file = GOOD_ID }, { key = "badID", file = BAD_ID },
    { key = "goodPath", file = GOOD_PATH }, { key = "badPath", file = BAD_PATH },
  }
  local results = {}
  for i, c in ipairs(cases) do results[c.key] = setFile(getTexture(i), c.file) end
  C_Timer.After(LOAD_WAIT * 2, function()
    for i, c in ipairs(cases) do readLoaded(getTexture(i), results[c.key]) end
    AssetProbeDB.selfcheck = AssetProbeDB.selfcheck or {}
    AssetProbeDB.selfcheck.texture = results
    local g, b = results.goodID, results.badID
    ns.Print(("texture self-check: SetTexture returned %s for a real ID, %s for a nonsense ID; loaded %s vs %s.")
      :format(tostring(g.ret), tostring(b.ret), tostring(g.loaded), tostring(b.loaded)))
    done()
  end)
end

local function probeAll(done)
  local list = ns.TextureList(ns.autoRound2)
  -- Merge into earlier results (round 2 must not wipe round 1's).
  AssetProbeDB.textures = AssetProbeDB.textures or {}
  local out = AssetProbeDB.textures
  local index = 1
  local function nextBatch()
    if index > #list then return done() end
    local last = math.min(index + BATCH - 1, #list)
    local pending = {}
    for n = index, last do
      local c = list[n]
      local slot = (n - index) * 2
      local texID, texPath = getTexture(slot + 1), getTexture(slot + 2)
      pending[#pending + 1] = { c = c, texID = texID, texPath = texPath,
        byID = setFile(texID, c[1]), byPath = setFile(texPath, c[2]) }
    end
    ns.SetStatus(("Textures: %d / %d"):format(last, #list))
    C_Timer.After(LOAD_WAIT, function()
      for _, p in ipairs(pending) do
        readLoaded(p.texID, p.byID)
        readLoaded(p.texPath, p.byPath)
        -- { idRet, idLoaded, pathRet, pathFileID, pathLoaded }
        out[p.c[1]] = { p.byID.ret, p.byID.loaded, p.byPath.ret, p.byPath.fileID, p.byPath.loaded }
      end
      index = last + 1
      nextBatch()
    end)
  end
  nextBatch()
end

ns.steps.textures = function(done)
  ns.SetStatus("Textures: self-check")
  selfCheck(function()
    probeAll(function()
      for _, t in ipairs(pool) do t:SetTexture(nil) end
      ns.Print(("textures: %d candidates tried by ID and by path."):format(#ns.TextureList(ns.autoRound2)))
      done()
    end)
  end)
end
