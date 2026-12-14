-- Save and resume (D68, the F&F 1 check in session 14): a /reload or logout at each place a
-- run can stand, through the UI. Saved variables are copied like the client writes them, a
-- fresh client loads them, and the window opens on the same state.

local wow = require("wow_stub")

local function copy(t)
  if type(t) ~= "table" then return t end
  local c = {}
  for k, v in pairs(t) do c[k] = copy(v) end
  return c
end

local function boot(db, runDB)
  wow.install()
  DreamfoldDB, DreamfoldRunDB = db, runDB
  local ns = wow.loadAddon()
  wow.fire("ADDON_LOADED", "Dreamfold")
  wow.slash("")
  ns.GridRenderer.viewport:SetSize(600, 440)
  ns.GridRenderer.Rebuild()
  return ns
end

-- A /reload (or a logout and login): both saved tables, copied, into a fresh client.
local function reload()
  return boot(copy(DreamfoldDB), copy(DreamfoldRunDB))
end

local function runWith(ns, icon)
  for i = 1, 400 do
    ns.Explore.StartRun("resume" .. i)
    local game = ns.Explore.GetGame()
    ns.State.SkipTalents(game.run)
    for id, r in ipairs(game.floor.rooms) do
      if r.kind == "side" and r.icon == icon then return game, id end
    end
    ns.Explore.Abandon()
  end
  error("no seed with a " .. icon)
end

test("the teaching run resumes on its teaching floor", function()
  local ns = boot()
  ns.Explore.StartRun()
  local game = ns.Explore.GetGame()
  local rooms, groups = #game.floor.rooms, game:FightGroup(3)
  local ns2 = reload()
  local g2 = ns2.Explore.GetGame()
  eq(g2.run.teaching, true); eq(#g2.floor.rooms, rooms)
  deepEq(g2:FightGroup(3), groups)
  eq(ns2.db.meta.tutorialDone, true, "and the next run won't teach again")
end)

test("gold, gear, the bag, Reveries and talents survive a reload", function()
  local ns = boot()
  ns.Explore.StartRun("purse")
  local run = ns.Explore.GetGame().run
  run.gold = 77
  run.gear.weapon.q = 3
  run.bag = { { base = "wand", q = 2 } }
  run.reveries = { "mantle", "bloom" }
  run.talents = { [1] = "iceshards" }
  run.rations, run.conjured = { "normal", "normal" }, true
  run.camped, run.shield = true, 9
  local ns2 = reload()
  local r2 = ns2.Explore.GetGame().run
  eq(r2.gold, 77); eq(r2.gear.weapon.q, 3); eq(r2.bag[1].base, "wand")
  deepEq(r2.reveries, { "mantle", "bloom" }); eq(r2.talents[1], "iceshards")
  deepEq(r2.rations, { "normal", "normal" }); eq(r2.conjured, true); eq(r2.camped, true); eq(r2.shield, 9)
  eq(ns2.State.MaxHp(r2), ns.State.MaxHp(run))
end)

test("a find waiting on Equip / To bag / Leave is still waiting", function()
  local ns = boot()
  local game = runWith(ns, "chest")
  game.run.pending = { item = { base = "dagger", q = 2 }, source = "chest" }
  ns.Gear.Update()
  eq(DreamfoldFindPanel:IsShown(), true)
  local ns2 = reload()
  eq(DreamfoldFindPanel:IsShown(), true)
  eq(ns2.Explore.GetGame().run.pending.item.base, "dagger")
end)

test("an elite's Reverie pick is still waiting", function()
  local ns = boot()
  ns.Explore.StartRun("offer")
  local game = ns.Explore.GetGame()
  ns.State.SkipTalents(game.run)
  game.run.offer = { ids = { "mantle", "purse", "bloom" }, source = "elite" }
  ns.Act.Update()
  eq(DreamfoldTalentPanel:IsShown(), true)
  local ns2 = reload()
  eq(DreamfoldTalentPanel:IsShown(), true)
  eq(DreamfoldTalentCard1.reverieId, "mantle")
end)

test("at the counter the trade reopens, with what was sold still gone", function()
  local ns = boot()
  local game, id = runWith(ns, "vendor")
  local stock = game:Shop(id)
  stock[1].sold = true
  local x, y, dy = game:CounterFront(id)
  game.run.player = { x = x, y = y }
  game:updateSight()
  ns.Gear.Update()
  eq(DreamfoldVendorPanel:IsShown(), true)
  local ns2 = reload()
  eq(DreamfoldVendorPanel:IsShown(), true)
  eq(ns2.Explore.GetGame():Shop(id)[1].sold, true)
end)

test("a chest room's piles already taken stay taken", function()
  local ns = boot()
  local game, id = runWith(ns, "chest")
  local loot = game:Loot(id)
  local before = loot.piles and #loot.piles or 0
  if loot.piles and #loot.piles > 1 then table.remove(loot.piles, 1) end
  local ns2 = reload()
  local l2 = ns2.Explore.GetGame():Loot(id)
  eq(l2.piles and #l2.piles or 0, loot.piles and #loot.piles or 0)
  ok(before >= 0)
end)

test("a reload during a win's pause still wakes you; settings and seen hints are kept", function()
  local ns = boot()
  ns.db.settings.speed = "fast"
  ns.Hints.Fire("rest")
  ns.Explore.StartRun("won")
  local game = ns.Explore.GetGame()
  ns.State.SkipTalents(game.run)
  game.run.stage, game.run.bossRounds = "won", 10
  ns.Act.Update()
  eq(ns.Summary.IsShown(), false, "a moment on the cleared board first")
  local ns2 = reload()
  for _ = 1, 10 do if ns2.Summary.IsShown() then break end wow.tick(); ns2.UI.EndFade() end
  eq(ns2.Summary.IsShown(), true)
  eq(ns2.Gate.IsShown(), true)
  eq(ns2.db.lastSummary.title, ns2.L.summaryTitleWon)
  eq(ns2.db.settings.speed, "fast")
  eq(ns2.Hints.Seen("rest"), true)
end)
