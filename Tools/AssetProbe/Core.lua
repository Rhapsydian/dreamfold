-- AssetProbe core: saved data, status window, batching helper, slash command.
-- Dev-only tool for Dreamfold M0 (DESIGN.md §11.4). Results go to AssetProbeDB,
-- which WoW writes to disk on /reload or logout.

local ADDON, ns = ...

ns.steps = {}        -- name -> function(done) registered by the probe files
ns.commands = {}     -- name -> function(args) for the review screens (CP3)
ns.running = false

function ns.Print(msg)
  print("|cff9f7fffAssetProbe|r: " .. msg)
end

---------------------------------------------------------------------------
-- Status window (also hosts the model slots used by Models.lua)
---------------------------------------------------------------------------
local window = CreateFrame("Frame", "AssetProbeWindow", UIParent)
window:SetSize(380, 130)
window:SetPoint("TOP", UIParent, "TOP", 0, -120)
window:SetFrameStrata("DIALOG")
window:SetMovable(true)
window:EnableMouse(true)
window:RegisterForDrag("LeftButton")
window:SetScript("OnDragStart", window.StartMoving)
window:SetScript("OnDragStop", window.StopMovingOrSizing)
window:Hide()

local bg = window:CreateTexture(nil, "BACKGROUND")
bg:SetAllPoints()
bg:SetColorTexture(0, 0, 0, 0.8)

local status = window:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
status:SetPoint("TOPLEFT", 10, -10)
status:SetPoint("TOPRIGHT", -10, -10)
status:SetJustifyH("LEFT")

ns.window = window

function ns.SetStatus(text)
  window:Show()
  status:SetText(text)
end

---------------------------------------------------------------------------
-- Batching: process `list` a few items per frame so the client never stalls.
-- fn(item, index) does the work; onDone() runs after the last item.
---------------------------------------------------------------------------
function ns.RunBatched(label, list, perTick, fn, onDone)
  local i, total = 1, #list
  local ticker
  ticker = C_Timer.NewTicker(0, function()
    local last = math.min(i + perTick - 1, total)
    for n = i, last do fn(list[n], n) end
    i = last + 1
    ns.SetStatus(("%s: %d / %d"):format(label, last, total))
    if i > total then
      ticker:Cancel()
      onDone()
    end
  end)
end

---------------------------------------------------------------------------
-- Saved data setup
---------------------------------------------------------------------------
local loader = CreateFrame("Frame")
loader:RegisterEvent("ADDON_LOADED")
loader:SetScript("OnEvent", function(self, event, name)
  if name ~= ADDON then return end
  self:UnregisterEvent("ADDON_LOADED")
  AssetProbeDB = AssetProbeDB or {}
  local db = AssetProbeDB
  db.schemaVersion = 1
  local version, build, buildDate, interface = GetBuildInfo()
  db.meta = { version = version, build = build, buildDate = buildDate, interface = interface }
  if ns.RestoreSound then ns.RestoreSound() end -- undo a mute left by an interrupted run
  ns.Print(("loaded. Client %s (build %s), interface %s. Type /probe for commands.")
    :format(tostring(version), tostring(build), tostring(interface)))
end)

---------------------------------------------------------------------------
-- /probe
---------------------------------------------------------------------------
local AUTO_STEPS = { "textures", "sounds", "models" }

local function runSteps(names, index)
  index = index or 1
  local name = names[index]
  if not name then
    ns.running = false
    AssetProbeDB.meta.autoFinishedAt = time()
    ns.SetStatus("Done. Type /reload to save the results to disk.")
    ns.Print("done. Type /reload to save the results to disk.")
    return
  end
  ns.steps[name](function() runSteps(names, index + 1) end)
end

SLASH_ASSETPROBE1 = "/probe"
SlashCmdList.ASSETPROBE = function(msg)
  local cmd = strtrim(msg or ""):lower()
  if cmd == "auto" then
    if ns.running then return ns.Print("already running.") end
    if InCombatLockdown() then return ns.Print("leave combat first.") end
    ns.running = true
    AssetProbeDB.meta.autoStartedAt = time()
    runSteps(AUTO_STEPS)
  elseif ns.commands[cmd:match("^(%S+)") or ""] then
    if InCombatLockdown() then return ns.Print("leave combat first.") end
    local name, rest = cmd:match("^(%S+)%s*(.*)$")
    ns.commands[name](rest)
  elseif cmd == "hide" then
    window:Hide()
  elseif cmd == "reset" then
    if ns.running then return ns.Print("can't reset while running.") end
    local meta = AssetProbeDB.meta
    wipe(AssetProbeDB)
    AssetProbeDB.schemaVersion, AssetProbeDB.meta = 1, meta
    ns.Print("results cleared.")
  else
    ns.Print("commands: /probe auto | models | portraits | tiles | cost <city|zone> | clip | ground | hide | reset")
  end
end
