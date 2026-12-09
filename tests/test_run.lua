-- Runs, walking, keys and saving (UI/Explore.lua, UI/Input.lua) against the stubbed client.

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

-- Round-trips a table the way SavedVariables would between sessions.
local function copy(t)
  if type(t) ~= "table" then return t end
  local c = {}
  for k, v in pairs(t) do c[k] = copy(v) end
  return c
end

-- A tile in the first fight room, and the first tile of the path there that's explored.
local function fightRoomTile(game)
  local r = game.floor.rooms[2]
  local x, y = r.x + math.floor(r.w / 2), r.y + math.floor(r.h / 2)
  -- The middle tile may hold a prop (Restless Furnishings): take the nearest walkable one.
  for d = 0, 3 do
    for dy = -d, d do
      for dx = -d, d do
        if game:IsWalkable(x + dx, y + dy) then return x + dx, y + dy end
      end
    end
  end
  return x, y
end

test("with no run the grid offers 'Enter the fold'", function()
  local ns = boot()
  open(ns)
  eq(DreamfoldEnterButton:IsShown(), true)
  eq(ns.Explore.GetGame(), nil)
  eq(ns.UI.blocks.strip.location:GetText(), ns.L.locationNone)
end)

test("entering the fold starts a saved run on floor 1", function()
  local ns = boot()
  open(ns)
  DreamfoldEnterButton:Click()
  local game = ns.Explore.GetGame()
  ok(game, "a game is running")
  eq(DreamfoldEnterButton:IsShown(), false)
  ok(DreamfoldRunDB.run == game.run, "the saved table IS the live run")
  eq(DreamfoldRunDB.run.floorIndex, 1)
  eq(ns.UI.blocks.strip.location:GetText(), ns.L.locationRun:format(1, 1, ns.L.biomeVault))
  ok(ns.UI.blocks.bar.log:GetText():find(ns.L.logEnterFold, 1, true), "log line")
end)

test("a click walks the path one tile per tick", function()
  local ns = boot()
  open(ns)
  ns.Explore.StartRun("walk")
  local game = ns.Explore.GetGame()
  local r = game.floor.rooms[1]
  local start = { x = game.run.player.x, y = game.run.player.y }
  local tx, ty = r.x, r.y -- a corner of the entry room: explored from the start
  local steps = math.max(math.abs(tx - start.x), math.abs(ty - start.y))
  ns.GridRenderer.onClick(tx, ty, "LeftButton")
  local p = game.run.player
  eq(math.max(math.abs(p.x - start.x), math.abs(p.y - start.y)), 1, "first step at once")
  wow.tick(steps - 1)
  eq(p.x, tx); eq(p.y, ty)
end)

test("a new click changes course mid-walk", function()
  local ns = boot()
  open(ns)
  ns.Explore.StartRun("walk")
  local game = ns.Explore.GetGame()
  local r = game.floor.rooms[1]
  ns.GridRenderer.onClick(r.x, r.y, "LeftButton")
  ns.GridRenderer.onClick(r.x + r.w - 1, r.y + r.h - 1, "LeftButton")
  wow.tick(20)
  eq(game.run.player.x, r.x + r.w - 1); eq(game.run.player.y, r.y + r.h - 1)
end)

test("walking stops at a fight room's threshold and a fight starts (M3)", function()
  local ns = boot()
  open(ns)
  ns.Explore.StartRun("walk")
  local game = ns.Explore.GetGame()
  -- Reveal the way (as if explored) so click-to-move can path into the fight room.
  for i = 1, game.floor.w * game.floor.h do game.run.explored[i] = true end
  local tx, ty = fightRoomTile(game)
  ns.GridRenderer.onClick(tx, ty, "LeftButton")
  wow.tick(200)
  ok(game:Fight(), "a real fight is on"); eq(game:Fight().room, 2)
  ok(not game.run.cleared[2], "not cleared until it's won")
  ok(not (game.run.player.x == tx and game.run.player.y == ty), "stopped at the threshold, not the target")
  ok(ns.UI.blocks.bar.log:GetText():find(ns.L.logFightStart, 1, true))
end)

test("the window binds the arrows and numpad; hiding releases them", function()
  local ns = boot()
  open(ns)
  eq(wow.bindings.UP, "DreamfoldKey_UP")
  eq(wow.bindings.NUMPAD7, "DreamfoldKey_NUMPAD7")
  wow.slash("") -- close
  eq(next(wow.bindings), nil)
end)

test("a key press steps once; holding repeats; release stops", function()
  local ns = boot()
  open(ns)
  ns.Explore.StartRun("keys")
  local game = ns.Explore.GetGame()
  local r = game.floor.rooms[1]
  game.run.player.x, game.run.player.y = r.x, r.y + math.floor(r.h / 2) -- left edge of the entry room
  local key = _G.DreamfoldKey_RIGHT
  key:GetScript("OnClick")(key, "LeftButton", true)  -- key down
  eq(game.run.player.x, r.x + 1, "one step on press")
  wow.tick(1) -- the repeat delay passes; the ticker starts
  wow.tick(1) -- one repeat
  eq(game.run.player.x, r.x + 2, "repeats while held")
  key:GetScript("OnClick")(key, "LeftButton", false) -- key up
  wow.tick(3)
  eq(game.run.player.x, r.x + 2, "stops on release")
end)

test("numpad diagonals step diagonally", function()
  local ns = boot()
  open(ns)
  ns.Explore.StartRun("keys")
  local game = ns.Explore.GetGame()
  local r = game.floor.rooms[1]
  game.run.player.x, game.run.player.y = r.x, r.y
  local key = _G.DreamfoldKey_NUMPAD3
  key:GetScript("OnClick")(key, "LeftButton", true)
  key:GetScript("OnClick")(key, "LeftButton", false)
  eq(game.run.player.x, r.x + 1); eq(game.run.player.y, r.y + 1)
end)

test("combat stops walking and releases the keys", function()
  local ns = boot()
  open(ns)
  ns.Explore.StartRun("walk")
  local game = ns.Explore.GetGame()
  local r = game.floor.rooms[1]
  ns.GridRenderer.onClick(r.x, r.y, "LeftButton")
  local before = { x = game.run.player.x, y = game.run.player.y }
  wow.fire("PLAYER_REGEN_DISABLED")
  eq(next(wow.bindings), nil, "keys released")
  wow.tick(10)
  eq(game.run.player.x, before.x); eq(game.run.player.y, before.y)
end)

test("after /reload the run resumes on the exact tile (D2)", function()
  local ns = boot()
  open(ns)
  ns.Explore.StartRun("resume")
  local game = ns.Explore.GetGame()
  local r = game.floor.rooms[1]
  ns.GridRenderer.onClick(r.x, r.y, "LeftButton")
  wow.tick(20)
  local saved = copy(DreamfoldRunDB)

  local ns2 = boot(saved)
  open(ns2)
  local again = ns2.Explore.GetGame()
  ok(again, "resumed without pressing Enter")
  eq(again.run.player.x, r.x); eq(again.run.player.y, r.y)
  eq(again.run.seed, "resume")
  eq(DreamfoldEnterButton:IsShown(), false)
  ok(ns2.UI.blocks.bar.log:GetText():find("remembers", 1, true))
end)

test("a broken saved run is cleared instead of erroring", function()
  local ns = boot({ schemaVersion = 1, run = { seed = "x", floorIndex = "not a number" } })
  open(ns)
  eq(DreamfoldRunDB.run, nil)
  eq(DreamfoldEnterButton:IsShown(), true)
end)

test("/dreamfold abandon drops the run", function()
  local ns = boot()
  open(ns)
  ns.Explore.StartRun("bye")
  wow.slash("abandon")
  eq(DreamfoldRunDB.run, nil)
  eq(DreamfoldEnterButton:IsShown(), true)
end)
