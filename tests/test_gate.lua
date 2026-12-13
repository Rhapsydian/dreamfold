-- The Slumbering Gate (session 15, D152, UI/Gate.lua): the screen between runs.

local wow = require("wow_stub")

local function boot(runDB)
  wow.install()
  DreamfoldRunDB = runDB
  local ns = wow.loadAddon()
  wow.fire("ADDON_LOADED", "Dreamfold")
  return ns
end

local function open(ns)
  wow.slash("")
  ns.GridRenderer.viewport:SetSize(600, 440)
  ns.GridRenderer.Rebuild()
end

test("with no run the Gate fills the window and the run's blocks hide", function()
  local ns = boot()
  open(ns)
  eq(ns.Gate.IsShown(), true)
  local b = ns.UI.blocks
  eq(b.grid:IsShown(), false); eq(b.column:IsShown(), false); eq(b.bar:IsShown(), false)
  eq(DreamfoldEnterButton:IsShown(), true)
  eq(DreamfoldGatePortal._model, ns.GateArt.portal.model)
end)

test("Enter starts a run in the selected spec and swaps the Gate for the grid", function()
  local ns = boot()
  open(ns)
  DreamfoldEnterButton:Click()
  ok(ns.Explore.GetGame(), "a run started")
  eq(ns.Explore.GetGame().run.spec, "frost")
  eq(ns.Gate.IsShown(), false)
  local b = ns.UI.blocks
  eq(b.grid:IsShown(), true); eq(b.column:IsShown(), true); eq(b.bar:IsShown(), true)
  eq(DreamfoldEnterButton:IsShown(), false)
end)

test("only Frost can be selected; the beta's other specs are locked", function()
  local ns = boot()
  open(ns)
  eq(ns.Gate.SelectedSpec(), "frost")
  eq(ns.Gate.Select("arms"), false)
  eq(ns.Gate.Select("affliction"), false)
  eq(ns.Gate.SelectedSpec(), "frost")
  eq(DreamfoldGateSpec_arms:IsEnabled(), false)
  eq(DreamfoldGateSpec_frost:IsEnabled(), true)
  eq(ns.Gate.Select("frost"), true)
  eq(ns.db.meta.spec, "frost")
  eq(DreamfoldGateSpec_frost.ring:IsShown(), true)
  eq(DreamfoldGateSpec_arms.ring:IsShown(), false)
end)

test("a saved spec that isn't playable falls back to Frost", function()
  local ns = boot()
  open(ns)
  ns.db.meta.spec = "arms"
  eq(ns.Gate.SelectedSpec(), "frost")
end)

test("your character wears the selected spec's T0.5 set", function()
  local ns = boot()
  open(ns)
  eq(DreamfoldGateYou._unit, "player")
  local outfit = ns.Specs.frost.outfit
  eq(#DreamfoldGateYou._tried, #outfit)
  eq(DreamfoldGateYou._tried[1], "item:" .. outfit[1])
end)

test("the Journal and Lucidity links are there, but locked", function()
  local ns = boot()
  open(ns)
  eq(DreamfoldGateJournal:IsEnabled(), false)
  eq(DreamfoldGateLucidity:IsEnabled(), false)
end)

test("the last run's line and summary come back on the Gate", function()
  local ns = boot()
  open(ns)
  local f = ns.Gate.frame
  eq(f.last.text:GetText(), ns.L.gateNoRun)
  eq(DreamfoldGateSummary:IsShown(), false)
  local run = ns.State.NewRun("last")
  run.endedAt = { floor = 2, where = "path", path = 1, round = 3, kind = "normal" }
  ns.db.lastSummary = ns.Summary.Build(run, "fell")
  ns.Gate.Refresh()
  eq(f.last.text:GetText(), ns.L.gateLastRun:format(ns.L.summaryFellPath:format(2, 1, 3)))
  eq(DreamfoldGateSummary:IsShown(), true)
  DreamfoldGateSummary:Click()
  eq(ns.Summary.IsShown(), true)
  eq(DreamfoldEnterButton:IsShown(), false, "the summary's own Enter stands in")
  DreamfoldSummaryClose:Click()
  eq(ns.Gate.IsShown(), true); eq(DreamfoldEnterButton:IsShown(), true)
end)

test("a resumed run opens on the grid, not the Gate", function()
  local ns = boot()
  open(ns)
  ns.Explore.StartRun("again")
  local saved = DreamfoldRunDB
  local ns2 = boot(saved)
  open(ns2)
  ok(ns2.Explore.GetGame())
  eq(ns2.Gate.IsShown(), false)
end)

test("abandoning a run brings the Gate back", function()
  local ns = boot()
  open(ns)
  ns.Explore.StartRun("bye")
  wow.slash("abandon")
  eq(ns.Gate.IsShown(), true)
end)
