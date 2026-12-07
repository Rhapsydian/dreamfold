-- Sound probe. PlaySoundFile returns willPlay (false when the file is missing)
-- and a handle, which we stop at once. To keep this quiet, the master volume is
-- set to 0 for the run and restored afterwards. The original volume is kept in
-- AssetProbeDB, so an interrupted run (crash, /reload mid-probe) is undone on
-- the next load by ns.RestoreSound().
--
-- The self-check runs muted first. If muting makes even a real sound report
-- willPlay = false, the bulk run falls back to unmuted (short clipped blips).

local ADDON, ns = ...

local GOOD_ID, GOOD_PATH = 567431, "Sound\\INTERFACE\\LevelUp.ogg"
local BAD_ID, BAD_PATH = 999999999, "Sound\\INTERFACE\\AssetProbe_Does_Not_Exist.ogg"
local PER_TICK = 25

local function try(file)
  local ok, willPlay, handle = pcall(PlaySoundFile, file, "Master")
  if ok and handle then StopSound(handle, 0) end
  if not ok then return "error" end
  return willPlay and true or false
end

local function mute()
  if AssetProbeDB.savedVolume == nil then
    AssetProbeDB.savedVolume = GetCVar("Sound_MasterVolume")
  end
  SetCVar("Sound_MasterVolume", "0")
end

function ns.RestoreSound()
  if AssetProbeDB and AssetProbeDB.savedVolume ~= nil then
    SetCVar("Sound_MasterVolume", AssetProbeDB.savedVolume)
    AssetProbeDB.savedVolume = nil
  end
end

ns.steps.sounds = function(done)
  ns.SetStatus("Sounds: self-check")
  mute()
  local check = {
    mutedGoodID = try(GOOD_ID), mutedBadID = try(BAD_ID),
    mutedGoodPath = try(GOOD_PATH), mutedBadPath = try(BAD_PATH),
  }
  local useMute = check.mutedGoodID == true and check.mutedBadID ~= true
  if not useMute then
    ns.RestoreSound()
    check.unmutedGoodID, check.unmutedBadID = try(GOOD_ID), try(BAD_ID)
    ns.Print("sound check doesn't work muted; running unmuted (you may hear short blips).")
  end
  check.usedMute = useMute
  AssetProbeDB.selfcheck = AssetProbeDB.selfcheck or {}
  AssetProbeDB.selfcheck.sound = check

  local out = {}
  AssetProbeDB.sounds = out
  local list = AssetProbe_Candidates.sounds
  ns.RunBatched("Sounds", list, PER_TICK, function(c)
    out[c[1]] = { try(c[1]), try(c[2]) } -- { byID, byPath }
  end, function()
    ns.RestoreSound()
    ns.Print(("sounds: %d candidates tried by ID and by path."):format(#list))
    done()
  end)
end
