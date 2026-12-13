-- Merrow's hints and the teaching floor (session 14, D71, D150): UI/Hints.lua, the teaching run
-- in Game/State.lua, and its start in UI/Explore.lua.

local wow = require("wow_stub")

local function boot(db)
  wow.install()
  DreamfoldRunDB = nil
  DreamfoldDB = db
  local ns = wow.loadAddon()
  wow.fire("ADDON_LOADED", "Dreamfold")
  wow.slash("")
  return ns
end

local function logHas(ns, text)
  for _, line in ipairs(ns.UI.logLines) do if line:find(text, 1, true) then return true end end
end

test("every hint has a line", function()
  local ns = boot()
  eq(#ns.Hints.IDS, 14)
  for _, id in ipairs(ns.Hints.IDS) do ok(type(ns.L.hints[id]) == "string", id) end
end)

test("a hint shows once, only in the bubble, and stays seen after a reload", function()
  local ns = boot()
  eq(ns.Hints.Fire("chill"), true)
  eq(ns.Hints.IsShown(), true)
  ok(DreamfoldHint.text:GetText():find(ns.L.hints.chill, 1, true))
  eq(logHas(ns, ns.L.hints.chill), nil, "bubble only, not the log")
  eq(ns.Hints.Fire("chill"), false, "only once")
  local saved = DreamfoldDB
  local ns2 = boot(saved)
  eq(ns2.Hints.Fire("chill"), false, "still seen after /reload")
  eq(ns2.Hints.Fire("frozen"), true)
end)

test("hints fired together queue up; the × and the fade move on", function()
  local ns = boot()
  ns.Hints.Fire("rations"); ns.Hints.Fire("camp")
  eq(ns.Hints.current, "rations"); eq(#ns.Hints.queue, 1)
  DreamfoldHintClose:Click()
  eq(ns.Hints.current, "camp"); eq(ns.Hints.IsShown(), true)
  ns.Hints.OnAction() -- your next action starts the fade
  wow.tick()
  eq(ns.Hints.IsShown(), false); eq(ns.Hints.current, nil)
end)

test("hints off silences them; Replay tutorial brings them and the teaching floor back", function()
  local ns = boot()
  ns.Hints.Fire("talent")
  ns.Hints.SetEnabled(false)
  eq(ns.Hints.IsShown(), false)
  eq(ns.Hints.Fire("vendor"), false)
  ns.Hints.SetEnabled(true)
  ns.db.meta.tutorialDone = true
  ns.Hints.Reset()
  eq(ns.Hints.Seen("talent"), false); eq(ns.db.meta.tutorialDone, false)
  eq(ns.Hints.Fire("talent"), true)
end)

test("the account's first run is a teaching run; later and seeded runs aren't", function()
  local ns = boot()
  ns.Explore.StartRun()
  eq(ns.Explore.GetGame().run.teaching, true)
  eq(ns.db.meta.tutorialDone, true)
  ns.Explore.Abandon()
  ns.Explore.StartRun()
  eq(ns.Explore.GetGame().run.teaching, nil)
  ns.db.meta.tutorialDone = false
  ns.Explore.StartRun("chosen")
  eq(ns.Explore.GetGame().run.teaching, nil, "a /dreamfold seed run")
end)

test("the teaching floor: one chest room and fixed fights; floor 2 is normal", function()
  local ns = boot()
  local T = ns.MapGen.T
  for _, seed in ipairs({ "teach1", "teach2", "teach3", "teach4", "teach5" }) do
    local game = ns.State.Load(ns.State.NewRun(seed, { teaching = true }))
    local sides = {}
    for _, r in ipairs(game.floor.rooms) do if r.kind == "side" then sides[#sides + 1] = r end end
    eq(#sides, 1, seed); eq(sides[1].icon, "chest", seed)
    local g1, g2 = game:FightGroup(2), game:FightGroup(3)
    eq(#g1, 1); eq(g1[1].kind, "brute")
    eq(#g2, 3); eq(g2[1].kind, "brute"); eq(g2[2].kind, "swarmer"); eq(g2[3].kind, "swarmer")
    eq(game.floor.tiles[game.floor.index(game.floor.exit.x, game.floor.exit.y)], T.EXIT)
    -- Floor 2 is generated as usual.
    game.run.floorIndex = 2
    game:enterFloor(true)
    eq(game:IsTeachingFloor(), false)
    local normal = ns.State.Load(ns.State.NewRun(seed))
    normal.run.floorIndex = 2
    normal:enterFloor(true)
    eq(#game.floor.rooms, #normal.floor.rooms, "same floor 2 as a normal run")
  end
end)

test("Chill and Frozen on an enemy give their hints; on you they don't", function()
  local ns = boot()
  ns.Fight.Report({ units = { { side = "enemy" } } }, { { type = "chill", unit = 1 } })
  ok(ns.Hints.Seen("chill"))
  ns.Fight.Report({ units = { { side = "friend" } } }, { { type = "frozen", unit = 1 } })
  eq(ns.Hints.Seen("frozen"), false, "you being rooted isn't the Shatter hint")
end)
