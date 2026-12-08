-- Creature display probe (automatic part). For each display candidate, eight
-- slots work in parallel:
--   * a live model frame: SetDisplayInfo, wait for OnModelLoaded (or a timeout),
--     then GetModelFileID(); a missing display gives no model file.
--   * a static portrait: SetPortraitTextureFromCreatureDisplayID, if this client
--     has it, which renders a 2D portrait into an ordinary texture at runtime
--     (nothing from Blizzard is shipped with the add-on).
-- The model gallery for checking by eye comes in CP3.

local ADDON, ns = ...

local SLOTS = 8
local SIZE = 44
local TIMEOUT = 3     -- seconds to wait for OnModelLoaded
local SETTLE = 0.3    -- extra wait after load before reading results
local BAD_DISPLAY = 999999

local portraitApi = _G.SetPortraitTextureFromCreatureDisplayID

local slots = {}
local function getSlot(i)
  if slots[i] then return slots[i] end
  local s = {}
  s.model = CreateFrame("PlayerModel", nil, ns.window)
  s.model:SetSize(SIZE, SIZE)
  s.model:SetPoint("TOPLEFT", ns.window, "TOPLEFT", 10 + (i - 1) * (SIZE + 1), -32)
  s.portrait = ns.window:CreateTexture(nil, "ARTWORK")
  s.portrait:SetSize(SIZE, SIZE)
  s.portrait:SetPoint("TOPLEFT", ns.window, "TOPLEFT", 10 + (i - 1) * (SIZE + 1), -32 - SIZE - 4)
  s.model:SetScript("OnModelLoaded", function()
    if s.current and not s.loadedEvent then
      s.loadedEvent = true
      if s.timer then s.timer:Cancel() end
      s.timer = C_Timer.NewTimer(SETTLE, function() s.finish() end)
    end
  end)
  slots[i] = s
  return s
end

local function setPortrait(tex, displayID)
  if not portraitApi then return "no-api" end
  local ok, err = pcall(portraitApi, tex, displayID)
  return ok and true or ("error: " .. tostring(err))
end

local function readSlot(s)
  local fileID = s.model:GetModelFileID()
  return {
    modelFileID = fileID or false,
    loadedEvent = s.loadedEvent and true or false,
    portraitCall = s.portraitCall,
    portraitTexture = tostring(s.portrait:GetTexture()),
    portraitLoaded = s.portrait.IsObjectLoaded and (s.portrait:IsObjectLoaded() and true or false) or "n/a",
  }
end

-- Runs one display in slot s and calls onResult(result) when it's settled.
local function start(s, displayID, onResult)
  s.current, s.loadedEvent = displayID, false
  s.model:ClearModel()
  s.model:SetDisplayInfo(displayID)
  s.model:SetPortraitZoom(1)
  s.portrait:SetTexture(nil)
  s.portraitCall = setPortrait(s.portrait, displayID)
  s.finish = function()
    if not s.current then return end
    local result = readSlot(s)
    s.current = nil
    onResult(result)
  end
  s.timer = C_Timer.NewTimer(TIMEOUT, function() s.finish() end)
end

ns.steps.models = function(done)
  ns.SetStatus("Models: self-check")
  AssetProbeDB.selfcheck = AssetProbeDB.selfcheck or {}
  AssetProbeDB.selfcheck.portraitApi = portraitApi and true or false

  start(getSlot(1), BAD_DISPLAY, function(bad)
    AssetProbeDB.selfcheck.model = { badDisplay = bad }
    ns.Print(("model self-check: nonsense display gave model file %s; portrait API %s.")
      :format(tostring(bad.modelFileID), portraitApi and "present" or "MISSING"))

    local list = ns.DisplayList(ns.autoRound2)
    -- Merge into earlier results (round 2 must not wipe round 1's).
    AssetProbeDB.displays = AssetProbeDB.displays or {}
    local out = AssetProbeDB.displays
    local nextIndex, finished = 1, 0

    local function feed(s)
      local c = list[nextIndex]
      if not c then return end
      nextIndex = nextIndex + 1
      start(s, c[1], function(result)
        out[c[1]] = result
        finished = finished + 1
        ns.SetStatus(("Models: %d / %d"):format(finished, #list))
        if finished == #list then
          for i = 1, SLOTS do getSlot(i).model:ClearModel(); getSlot(i).portrait:SetTexture(nil) end
          ns.Print(("models: %d displays checked."):format(#list))
          done()
        else
          feed(s)
        end
      end)
    end
    for i = 1, math.min(SLOTS, #list) do feed(getSlot(i)) end
  end)
end
