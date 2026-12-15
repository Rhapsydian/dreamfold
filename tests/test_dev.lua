-- The dev add-on (Tools/DreamfoldDev, D176): it stays out of the game, and testing with it never
-- touches your own run.

local wow = require("wow_stub")

local function copy(t)
  if type(t) ~= "table" then return t end
  local c = {}
  for k, v in pairs(t) do c[k] = copy(v) end
  return c
end

-- A client with both add-ons, from saved tables (nil: fresh). Instant speed: no playback to wait for.
local function boot(db, runDB, devDB)
  wow.install()
  DreamfoldDB, DreamfoldRunDB, DreamfoldDevDB = db, runDB, devDB
  local ns = wow.loadAddon()
  wow.fire("ADDON_LOADED", "Dreamfold")
  local dev = wow.loadDevAddon()
  ns.db.settings.speed = "instant"
  wow.slash("")
  ns.GridRenderer.viewport:SetSize(600, 440)
  ns.GridRenderer.Rebuild()
  return ns, dev
end

-- A logout or /reload, as the client does it: the event, then the saved tables as written.
local function reload()
  wow.fire("PLAYER_LOGOUT")
  return copy(DreamfoldDB), copy(DreamfoldRunDB), copy(DreamfoldDevDB)
end

-- Your own run, with things of its own to lose. Returns copies of all a test could change.
local function ownRun(ns)
  ns.Explore.StartRun("mine")
  local run = ns.runDB.run
  run.gold, run.hp, run.talents[1] = 77, 41, "arcticreach"
  ns.db.lastSummary = { title = "mine", lines = {} }
  ns.db.meta.hintsSeen = { intents = true }
  return { run = copy(run), summary = copy(ns.db.lastSummary), meta = copy(ns.db.meta) }
end

local function same(mine, db, runDB)
  deepEq(runDB.run, mine.run, "the run")
  deepEq(db.lastSummary, mine.summary, "the last summary")
  deepEq(db.meta, mine.meta, "hints and tutorial")
end

-- Walks a test run into its first fight and loses it.
local function die(ns)
  local game = ns.Explore.GetGame()
  ns.State.SkipTalents(game.run)
  game.run.player = { x = game.floor.rooms[2].x, y = game.floor.rooms[2].y }
  game:StartFight(2)
  ns.Fight.Begin()
  ns.Combat.Hero(game:Fight()).hp = 1
  for _ = 1, 60 do
    if not ns.runDB.run then break end
    ns.Fight.Send({ op = "end" })
  end
  ns.UI.EndFade()
  eq(ns.runDB.run, nil, "the test run died")
end

test("the game alone has only players' commands: debug ones belong in Tools/DreamfoldDev", function()
  wow.install()
  local ns = wow.loadAddon()
  local allowed = {}
  for w in ("help summary mirror tiles speed chrome minimap assets abandon"):gmatch("%S+") do allowed[w] = true end
  allowed[""] = true
  for name in pairs(ns.commands) do ok(allowed[name], "/dreamfold " .. name .. " ships with the game") end
  for key in pairs(ns.L) do ok(not key:find("^dev%u"), "string " .. key .. " ships with the game") end
end)

test("the dev add-on adds its commands and its help line", function()
  local ns = boot()
  for w in ("dev act floor boss seed back goblin planks anim wake"):gmatch("%S+") do ok(ns.commands[w], w) end
  wow.slash("help")
  ok(wow.printed[#wow.printed]:find("act <n>", 1, true))
end)

test("a jump, a death and Back leave your own run exactly as it was", function()
  local ns, dev = boot()
  local mine = ownRun(ns)
  wow.slash("act 2")
  eq(dev.Session.Active(), true)
  eq(ns.runDB.run.act, 2); eq(ns.runDB.run.gold, 77, "a test starts from a copy of your run")
  ns.runDB.run.gold = 5
  die(ns)
  ok(ns.db.lastSummary.title ~= "mine", "the test's own summary")
  wow.slash("act 3")
  eq(ns.runDB.run.act, 3, "still testing after a death")
  wow.slash("back")
  eq(dev.Session.Active(), false)
  same(mine, ns.db, ns.runDB)
  ok(ns.Explore.GetGame().run == ns.runDB.run, "and it's on the board")
end)

test("a /reload mid-test: the save holds your own run, and the test goes on", function()
  local ns = boot()
  local mine = ownRun(ns)
  wow.slash("act 2 rest")
  local seed = ns.runDB.run.seed
  local db, runDB, devDB = reload()
  same(mine, db, runDB)
  local ns2, dev2 = boot(db, runDB, devDB)
  eq(dev2.Session.Active(), true)
  eq(ns2.Explore.GetGame().run.seed, seed); eq(ns2.Explore.GetGame().run.stage, "rest")
  wow.slash("back")
  same(mine, ns2.db, ns2.runDB)
end)

test("turning the dev add-on off mid-test leaves you on your own run", function()
  local ns = boot()
  local mine = ownRun(ns)
  wow.slash("act 2")
  local db, runDB = reload()
  wow.install()
  DreamfoldDB, DreamfoldRunDB = db, runDB
  local alone = wow.loadAddon()
  wow.fire("ADDON_LOADED", "Dreamfold")
  same(mine, alone.db, alone.runDB)
end)

test("testing from the Gate goes back to the Gate", function()
  local ns = boot()
  wow.slash("act 2")
  ok(ns.Explore.GetGame())
  wow.slash("back")
  eq(ns.Explore.GetGame(), nil); eq(ns.runDB.run, nil)
end)

test("no jump in combat or while the enemies play", function()
  local ns, dev = boot()
  ownRun(ns)
  wow.inCombat = true
  eq(dev.GoTo({ act = 2 }), false)
  wow.inCombat = false
  ns.Fight.busy = true
  eq(dev.GoTo({ act = 2 }), false)
  ns.Fight.busy = false
  eq(dev.Session.Active(), false); eq(ns.runDB.run.seed, "mine")
end)

test("every act and place can be reached, with the seed asked for", function()
  local ns, dev = boot()
  for act = 1, ns.Balance.run.acts do
    for _, p in ipairs(dev.PLACES) do
      eq(dev.GoTo({ act = act, place = p.id, seed = "s" .. act }), true, p.id)
      local run = ns.Explore.GetGame().run
      eq(run.act, act); eq(run.stage, p.stage); eq(run.seed, "s" .. act)
      eq(run.floorIndex, p.floor or ns.Balance.run.floorsPerAct)
    end
  end
  eq(dev.GoTo({ act = 4 }), false)
end)

test("the panel: Go jumps, Back returns, and it says when you're testing", function()
  local ns, dev = boot()
  local mine = ownRun(ns)
  wow.slash("dev")
  local f = DreamfoldDevPanel
  eq(f:IsShown(), true); eq(f.back:IsEnabled(), false)
  local page = dev.Panel.tabs[1].page
  page.act.buttons[3]:Click(); page.place.buttons[2]:Click()
  page.go:Click()
  eq(ns.runDB.run.act, 3); eq(ns.runDB.run.floorIndex, 2)
  ok(f.title:GetText():find("TEST RUN", 1, true))
  f.back:Click()
  ok(not f.title:GetText():find("TEST RUN", 1, true))
  same(mine, ns.db, ns.runDB)
  for i in ipairs(dev.Panel.tabs) do dev.Panel.Select(i) end
  wow.slash("dev")
  eq(f:IsShown(), false)
end)

test("reports: ids are unique, and every item says what to look for", function()
  local _, dev = boot()
  local seen = {}
  for _, item in ipairs(dev.REPORTS) do
    ok(not seen[item.id], "duplicate " .. item.id); seen[item.id] = true
    ok(item.title and item.from and item.look and item.look ~= "", item.id)
  end
end)

test("reports: a mark and a note are saved, outside test runs; confirmed ones sink", function()
  local ns, dev = boot()
  ownRun(ns)
  wow.slash("act 2")
  wow.slash("dev")
  local page
  for i, t in ipairs(dev.Panel.tabs) do if t.label == "Reports" then dev.Panel.Select(i); page = t.page end end
  local open = dev.Reports.Count()
  local first, second = page.rows[1].item, page.rows[2].item
  page.rows[1]:Click()
  page.note:SetText("looks right")
  page.note:GetScript("OnTextChanged")(page.note, true)
  page.state.buttons[2]:Click()
  eq(page.rows[1].item, second, "the confirmed one left the top")
  page.rows[1]:Click()
  eq(page.note:GetText(), "", "the next item's own note")
  page.state.buttons[3]:Click()
  local left, discuss = dev.Reports.Count()
  eq(left, open - 2); eq(discuss, 1)
  wow.slash("back")
  local _, _, devDB = reload()
  eq(devDB.reports[first.id].state, "ok"); eq(devDB.reports[first.id].note, "looks right")
  eq(devDB.reports[second.id].state, "discuss")
end)

local function tabPage(dev, label)
  for i, t in ipairs(dev.Panel.tabs) do if t.label == label then dev.Panel.Select(i) return t.page end end
end

test("loadout: talents, gear and Reveries reach the next fight; your own run keeps its own", function()
  local ns, dev = boot()
  local mine = ownRun(ns)
  wow.slash("dev")
  local page = tabPage(dev, "Loadout")
  page.tiers[1].buttons[1]:Click(); page.tiers[2].buttons[1]:Click()
  eq(dev.Session.Active(), true, "the first change starts a test run")
  page.gear.weapon.base:Click(); page.gear.weapon.quality.buttons[3]:Click()
  page.gear.armor.quality.buttons[3]:Click()
  page.reveries.mantle:Click(); page.reveries.opening:Click(); page.reveries.opening:Click()
  local run = ns.runDB.run
  eq(run.talents[1], "iceshards"); eq(run.talents[2], "coneofcold")
  eq(run.gear.weapon.base, "wand"); eq(run.gear.weapon.q, 3)
  deepEq(run.reveries, { "mantle" })
  local gain = ns.Balance.economy.quality[3].hp + ns.Balance.reveries.mantle.hp
  eq(run.hp, mine.run.hp + gain, "HP moves with max HP")
  dev.GoTo({ act = 2, keep = true })
  local game = ns.Explore.GetGame()
  game:StartFight(2)
  local hero = ns.Combat.Hero(game:Fight())
  eq(hero.mods.damage, ns.Balance.economy.quality[3].damage)
  eq(hero.abilities[#hero.abilities], "coneofcold")
  eq(hero.maxHp, ns.State.MaxHp(game.run))
  wow.slash("back")
  same(mine, ns.db, ns.runDB)
end)

test("loadout: gold, rations and HP stay within the game's limits", function()
  local ns, dev = boot()
  ownRun(ns)
  local L = dev.Loadout
  for _ = 1, 10 do L.Gold(-10) L.Rations(1) end
  local run = ns.runDB.run
  eq(run.gold, 0); eq(#run.rations, ns.Balance.run.ration.cap)
  for _ = 1, 10 do L.Rations(-1) L.Hp(-10) end
  eq(#run.rations, 0); eq(run.hp, 1)
  L.Hp(10); eq(run.hp, 11)
  L.Hp(); eq(run.hp, ns.State.MaxHp(run))
end)

test("loadout: a tier can be skipped, or handed back to the pick screen", function()
  local ns, dev = boot()
  ownRun(ns)
  dev.GoTo({ act = 2 })
  local game = ns.Explore.GetGame()
  eq(game:DueTier(), 2)
  dev.Loadout.Talent(2, ns.State.NO_TALENT)
  eq(game:DueTier(), nil)
  wow.slash("dev")
  local row = tabPage(dev, "Loadout").tiers[2]
  row.buttons[#row.buttons]:Click()
  eq(game:DueTier(), 2)
end)

test("loadout: nothing changes during a fight or without a run", function()
  local ns, dev = boot()
  wow.slash("dev")
  local page = tabPage(dev, "Loadout")
  eq(page.buttons[1]:IsEnabled(), false); eq(dev.Loadout.Gold(10), false)
  eq(dev.Session.Active(), false)
  ownRun(ns)
  local game = ns.Explore.GetGame()
  game:StartFight(2)
  dev.Panel.Update()
  eq(page.buttons[1]:IsEnabled(), false); eq(dev.Loadout.Gold(10), false)
  eq(ns.runDB.run.gold, 77); eq(dev.Session.Active(), false)
end)
