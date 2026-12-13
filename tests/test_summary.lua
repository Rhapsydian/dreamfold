-- The end-of-run summary (session 14, UI/Summary.lua): the placeholder for the waking screens,
-- with a one-line copy for bug reports, kept across /reload.

local wow = require("wow_stub")

local function boot()
  wow.install()
  DreamfoldRunDB = nil
  local ns = wow.loadAddon()
  wow.fire("ADDON_LOADED", "Dreamfold")
  wow.slash("")
  return ns
end

local function sampleRun(ns)
  local run = ns.State.NewRun("summary")
  run.talents = { [1] = "iceshards", [2] = "coneofcold" }
  run.gear.weapon.q = 2
  run.reveries = { "mantle", "opening" }
  run.gold = 42
  run.rations = { "normal" }
  return run
end

test("a death's summary says where it happened, and its copy line is plain", function()
  local ns = boot()
  local run = sampleRun(ns)
  run.floorIndex = 2
  run.endedAt = { floor = 2, where = "path", path = 2, round = 4, kind = "normal" }
  local d = ns.Summary.Build(run, "fell")
  eq(d.title, ns.L.summaryTitleFell)
  eq(d.lines[2], ns.L.summaryFellPath:format(1, 2, 2, 4))
  ok(d.lines[3]:find("Ice Shards, Cone of Cold", 1, true), d.lines[3])
  ok(d.lines[4]:find("Uncommon", 1, true), d.lines[4])
  ok(d.lines[5]:find("Dreamer's Mantle", 1, true), d.lines[5])
  eq(d.lines[6], ns.L.summaryPurse:format(42, 1, 3))
  eq(d.copy:find("|c", 1, true), nil, "no color codes")
  ok(d.copy:find("seed summary", 1, true))
  ok(d.copy:find("fell A1F2 fight2 R4", 1, true), d.copy)
  ok(d.copy:find("talents iceshards,coneofcold", 1, true))
  ok(d.copy:find("staff:2", 1, true))
  ok(d.copy:find("reveries mantle,opening", 1, true))
end)

test("deaths in a side room, an elite's room and the boss fight read differently", function()
  local ns = boot()
  local run = sampleRun(ns)
  run.endedAt = { floor = 1, where = "side", kind = "elite", round = 3 }
  local d = ns.Summary.Build(run, "fell")
  eq(d.lines[2], ns.L.summaryFellSide:format(1, 1, ns.L.summaryElite, 3))
  ok(d.copy:find("fell A1F1 elite R3", 1, true))
  run.endedAt = { floor = 3, where = "boss", kind = "boss", phase = 2, round = 7 }
  d = ns.Summary.Build(run, "fell")
  eq(d.lines[2], ns.L.summaryFellBoss:format(1, 2, 7))
  ok(d.copy:find("fell A1 boss P2 R7", 1, true))
end)

test("an empty run says none, not blanks", function()
  local ns = boot()
  local run = ns.State.NewRun("bare")
  local d = ns.Summary.Build(run, "fell")
  eq(d.lines[3], ns.L.summaryTalents:format(ns.L.summaryNone))
  eq(d.lines[5], ns.L.summaryReveries:format(ns.L.summaryNone))
  ok(d.copy:find("talents -", 1, true))
end)

test("the last summary is saved and /dreamfold summary reopens it after a reload", function()
  local ns = boot()
  ns.Summary.Show(ns.Summary.Build(sampleRun(ns), "won"), true)
  local saved = DreamfoldDB
  -- /reload: a fresh client with the same saved variables.
  wow.install()
  DreamfoldDB = saved
  local ns2 = wow.loadAddon()
  wow.fire("ADDON_LOADED", "Dreamfold")
  wow.slash("summary")
  eq(ns2.Summary.IsShown(), true)
  eq(ns2.Summary.panel.title:GetText(), ns2.L.summaryTitleWon)
  eq(DreamfoldSummaryCopy:GetText(), saved.lastSummary.copy)
end)

test("Enter the fold on the summary starts a new run", function()
  local ns = boot()
  ns.Summary.Show(ns.Summary.Build(sampleRun(ns), "fell"), true)
  DreamfoldSummaryEnter:Click()
  eq(ns.Summary.IsShown(), false)
  wow.tick(2) -- at the Gate, you depart first (session 15)
  ns.UI.EndFade() -- the fade through black (session 16; the stub runs no OnUpdate)
  ok(ns.Explore.GetGame() ~= nil)
end)

test("with no finished run, /dreamfold summary says so", function()
  local ns = boot()
  ns.db.lastSummary = nil
  wow.slash("summary")
  ok(wow.printed[#wow.printed]:find(ns.L.summaryNoneYet, 1, true))
end)
