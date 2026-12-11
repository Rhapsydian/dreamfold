-- Save migrations (D12): players' saved data must survive every add-on update.

local wow = require("wow_stub")

local function fresh()
  wow.install()
  return wow.loadAddon()
end

test("a version-2 run gains rations and the act stage (M4)", function()
  wow.install()
  DreamfoldRunDB = { schemaVersion = 2, run = { seed = "v2", floorIndex = 2, explored = {}, cleared = {},
                                                spec = "frost", hp = 33 } }
  local ns = wow.loadAddon()
  wow.fire("ADDON_LOADED", "Dreamfold")
  local run = DreamfoldRunDB.run
  eq(DreamfoldRunDB.schemaVersion, 4)
  eq(#run.rations, 2); eq(run.stage, "floor"); eq(run.conjured, false); eq(run.hp, 33)
end)

test("fresh install gets both DBs at the latest version with defaults", function()
  local ns = fresh()
  wow.fire("ADDON_LOADED", "Dreamfold")
  eq(DreamfoldDB.schemaVersion, #ns.Save.migrations.DreamfoldDB)
  eq(DreamfoldRunDB.schemaVersion, #ns.Save.migrations.DreamfoldRunDB)
  eq(DreamfoldDB.settings.mirror, false)
  eq(DreamfoldDB.settings.tileSize, 40)
  eq(DreamfoldRunDB.run, nil)
  ok(ns.db == DreamfoldDB and ns.runDB == DreamfoldRunDB, "ns points at the globals")
end)

test("a current save keeps its values and unknown keys", function()
  local ns = fresh()
  DreamfoldDB = { schemaVersion = 1, settings = { mirror = true }, futureThing = { 7 } }
  wow.fire("ADDON_LOADED", "Dreamfold")
  eq(DreamfoldDB.settings.mirror, true, "value kept")
  eq(DreamfoldDB.settings.tileSize, 40, "missing default filled")
  eq(DreamfoldDB.futureThing[1], 7, "unknown key kept")
end)

test("an older save runs every migration step in order", function()
  local ns = fresh()
  local Save = ns.Save
  local steps = {}
  local chain = {
    function(db) table.insert(steps, 1) end,
    function(db) table.insert(steps, 2); db.renamed = db.old; db.old = nil end,
    function(db) table.insert(steps, 3); eq(db.schemaVersion, 2, "version stamped between steps") end,
  }
  local db, status = Save.Upgrade({ schemaVersion = 1, old = "x" }, chain, { schemaVersion = 3, extra = 5 })
  eq(status, "migrated")
  deepEq(steps, { 2, 3 }, "only steps after the saved version")
  eq(db.renamed, "x")
  eq(db.old, nil)
  eq(db.extra, 5)
  eq(db.schemaVersion, 3)
end)

test("a save without schemaVersion is treated as version 0", function()
  local ns = fresh()
  local ran = 0
  local db, status = ns.Save.Upgrade({ legacy = true }, { function() ran = ran + 1 end }, { schemaVersion = 1 })
  eq(status, "migrated")
  eq(ran, 1)
  eq(db.legacy, true)
end)

test("a save from a newer version is left untouched and flagged", function()
  local ns = fresh()
  DreamfoldRunDB = { schemaVersion = 99, run = { floor = 3 } }
  wow.fire("ADDON_LOADED", "Dreamfold")
  eq(DreamfoldRunDB.schemaVersion, 99)
  eq(DreamfoldRunDB.run.floor, 3)
  eq(ns.Save.readOnly.DreamfoldRunDB, true)
  ok(wow.printed[#wow.printed]:find("newer version", 1, true), "player warned")
  ok(ns.runDB ~= DreamfoldRunDB, "the session runs on a throwaway copy")
  eq(ns.runDB.run, nil)
  ns.runDB.run = { floor = 1 }
  eq(DreamfoldRunDB.run.floor, 3, "the newer save is still untouched")
end)

test("an unreadable save is replaced and the player is told", function()
  local ns = fresh()
  DreamfoldDB = "garbage"
  wow.fire("ADDON_LOADED", "Dreamfold")
  eq(type(DreamfoldDB), "table")
  eq(DreamfoldDB.settings.tileSize, 40)
  ok(wow.printed[#wow.printed]:find("reset", 1, true))
end)

test("defaults are copied, never shared between loads", function()
  local ns = fresh()
  wow.fire("ADDON_LOADED", "Dreamfold")
  DreamfoldDB.settings.mirror = true
  eq(ns.Save.defaults.DreamfoldDB.settings.mirror, false)
end)

test("a saved run from before talents loads with none and its due pick (session 12)", function()
  wow.install()
  DreamfoldRunDB = { schemaVersion = 3, run = { seed = "v3", floorIndex = 2, explored = {}, cleared = {},
                                                spec = "frost", hp = 41, rations = { "normal" }, stage = "floor" } }
  local ns = wow.loadAddon()
  wow.fire("ADDON_LOADED", "Dreamfold")
  local game = ns.State.Load(DreamfoldRunDB.run)
  eq(next(game.run.talents), nil); eq(game:DueTier(), 1); eq(game.run.hp, 41)
end)
