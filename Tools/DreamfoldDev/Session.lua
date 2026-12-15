-- Test runs (D176): your own run is set aside while you test, and comes back untouched.
--
-- `real` holds what testing could change: the run, the last summary and the meta table (hints
-- seen, the tutorial). The game works on copies until Session.Back puts the originals back.
-- At logout or /reload the originals go into Dreamfold's saved data and the test's go into
-- DreamfoldDevDB.test; the next load swaps them again. So Dreamfold's save file only ever holds
-- your own run, even if this add-on is turned off in between.

local ADDON, ns = ...
local D = ns.game

local Session = {}
ns.Session = Session

local real -- { run, lastSummary, meta } while testing, else nil

local function take()
  return { run = D.runDB.run, lastSummary = D.db.lastSummary, meta = D.db.meta }
end

local function put(s)
  D.runDB.run, D.db.lastSummary, D.db.meta = s.run, s.lastSummary, s.meta
end

function Session.Active() return real ~= nil end

-- Can the board be swapped now? Says why not. Your own playback and a wake are finished first;
-- a fade or the enemies' turn still has the old run in its hands, so those must end.
function Session.Ready()
  if InCombatLockdown() then ns.Say("Leave combat first.") return false end
  if D.Fight.busy and D.Fight.OwnPlaying() then D.Fight.Skip() end
  if D.Gate.IsWaking() then D.Gate.FinishWake() end
  if D.Fight.busy or D.UI.IsFading() or D.Gate.IsDeparting() or D.Explore.winning or D.Explore.advancing then
    ns.Say("Wait for the animation to finish.")
    return false
  end
  return true
end

-- Closes what belongs to the run on the board, before another takes its place.
local function clearBoard()
  D.Fight.targeting = nil
  if D.Summary.IsShown() then D.Summary.Dismiss(false) end
  D.UI.ClearLog()
end

-- Sets your run aside (once) and goes on with a copy of it, so a test keeps its gear and talents.
-- Call Session.Ready first.
function Session.Begin()
  if not D.UI.IsShown() then D.UI.Show() end
  if real then return end
  clearBoard()
  real = take()
  D.db.meta = D.Combat.Clone(real.meta)
  D.Explore.SwitchRun(D.Combat.Clone(real.run))
  ns.Say("Test run. Your own run is set aside: /dreamfold back returns to it.")
end

-- Back to your own run (or the Gate, if you had none). The test run is gone.
function Session.Back()
  if not real then ns.Say("This is your own run.") return false end
  if not Session.Ready() then return false end
  clearBoard()
  local mine = real
  real = nil
  put(mine)
  D.Explore.SwitchRun(mine.run)
  D.GridRenderer.Follow(true)
  ns.Say(mine.run and "Back on your own run." or "Back at the Gate. You had no run going.")
  return true
end

table.insert(ns.onLoad, function()
  local test = ns.db.test
  if not test then return end
  ns.db.test = nil
  real = take()
  put(test)
  ns.Say("Still on a test run. /dreamfold back returns to your own.")
end)

local out = CreateFrame("Frame")
out:RegisterEvent("PLAYER_LOGOUT")
out:SetScript("OnEvent", function()
  if not real then return end
  ns.db.test = take()
  put(real)
  real = nil
end)

D.commands.back = function() Session.Back() end
