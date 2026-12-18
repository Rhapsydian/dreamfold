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
local function boot(db, runDB, devDB, closed)
  wow.install()
  DreamfoldDB, DreamfoldRunDB, DreamfoldDevDB = db, runDB, devDB
  local ns = wow.loadAddon()
  wow.fire("ADDON_LOADED", "Dreamfold")
  local dev = wow.loadDevAddon()
  ns.db.settings.speed = "instant"
  if closed then return ns, dev end -- the game's window not opened yet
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
  -- Two of its own, so there is always something to sort.
  for i = 1, 2 do table.insert(dev.REPORTS, { id = "test-" .. i, from = "Test", title = "Item " .. i, look = "" }) end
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
  local list = dev.Reports.Sorted()
  eq(list[#list], first, "confirmed last"); eq(list[#list - 1], second, "to discuss just above")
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
  local subs = page.subs
  subs[1].tiers[1].buttons[1]:Click(); subs[1].tiers[2].buttons[1]:Click()
  eq(dev.Session.Active(), true, "the first change starts a test run")
  page.menu.buttons[2]:Click()
  eq(subs[2]:IsShown(), true); eq(subs[1]:IsShown(), false)
  local gear = subs[2].gear
  gear.weapon.base:Of("wand"):Click(); gear.weapon.quality.buttons[3]:Click()
  gear.armor.quality.buttons[3]:Click()
  eq(gear.weapon.base:Of("wand").on, true); eq(gear.weapon.base:Of("staff").on, false)
  page.menu.buttons[3]:Click()
  local revs = subs[3].reveries
  revs:Of("mantle"):Click(); revs:Of("opening"):Click(); revs:Of("opening"):Click()
  eq(revs:Of("mantle").on, true); eq(revs:Of("opening").on, false)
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
  local row = tabPage(dev, "Loadout").subs[1].tiers[2]
  row.buttons[#row.buttons]:Click()
  eq(game:DueTier(), 2)
end)

test("loadout: tier 6 offers the picked capstone's upgrades, and drops one that no longer fits", function()
  local ns, dev = boot()
  ownRun(ns)
  dev.GoTo({ act = 3, place = "floor3", spec = "frost" })
  wow.slash("dev")
  local sub = tabPage(dev, "Loadout").subs[1]
  local function options(tier)
    local ids = {}
    for _, b in ipairs(sub.tiers[tier].buttons) do if ns.Talents[b.value] then ids[#ids + 1] = b.value end end
    return table.concat(ids, ",")
  end
  local function pick(tier, id)
    for _, b in ipairs(sub.tiers[tier].buttons) do if b.value == id then b:Click() return end end
    error("no " .. id)
  end
  eq(options(6), "arcticmastery", "no capstone yet")
  pick(4, "icyveins"); eq(options(6), "veinsofice,lastingveins,arcticmastery")
  pick(6, "lastingveins")
  local run = ns.runDB.run
  eq(run.talents[6], "lastingveins")
  pick(4, "blizzard")
  eq(run.talents[6], nil); eq(options(6), "deepfreeze,movingstorm,arcticmastery")
  pick(6, "arcticmastery"); pick(4, "icyveins")
  eq(run.talents[6], "arcticmastery", "the shared one stays")
end)

test("loadout: nothing changes during a fight or without a run", function()
  local ns, dev = boot()
  wow.slash("dev")
  local page = tabPage(dev, "Loadout")
  page.menu.buttons[4]:Click()
  local first = page.subs[4].controls[1]
  eq(first:IsEnabled(), false); eq(dev.Loadout.Gold(10), false)
  eq(dev.Session.Active(), false)
  ownRun(ns)
  dev.Panel.Update()
  eq(first:IsEnabled(), true)
  local game = ns.Explore.GetGame()
  game:StartFight(2)
  dev.Panel.Update()
  eq(first:IsEnabled(), false); eq(dev.Loadout.Gold(10), false)
  eq(ns.runDB.run.gold, 77); eq(dev.Session.Active(), false)
end)

test("loadout: Show all lists every spec's gear, trinkets, relics and Reveries", function()
  local ns, dev = boot()
  ownRun(ns)
  wow.slash("dev")
  local page = tabPage(dev, "Loadout")
  local function shown(grid)
    local out = {}
    for _, b in ipairs(grid.buttons) do if b:IsShown() then out[b.value] = true end end
    return out
  end
  page.menu.buttons[2]:Click()
  eq(shown(page.subs[2].gear.weapon.base).axe, nil, "a Frost run: no axe")
  page.all:Click()
  eq(dev.Loadout.showAll, true)
  ok(shown(page.subs[2].gear.weapon.base).axe); ok(shown(page.subs[2].trinket).diamondflask)
  page.menu.buttons[3]:Click()
  ok(shown(page.subs[3].reveries).momentum); ok(shown(page.subs[3].relics).creed)
  page.all:Click()
  eq(dev.Loadout.showAll, false)
  eq(shown(page.subs[3].reveries).momentum, nil)
end)

test("loadout: every page opens, and shows a tooltip for each icon, locked or not", function()
  local ns, dev = boot()
  ownRun(ns)
  wow.slash("dev")
  local page = tabPage(dev, "Loadout")
  local function hoverAll()
    local n = 0
    for _, grid in ipairs({ page.subs[2].gear.weapon.base, page.subs[2].gear.armor.base, page.subs[3].reveries, page.subs[3].relics }) do
      for _, b in ipairs(grid.buttons) do
        b:GetScript("OnEnter")(b)
        ok(#GameTooltip._lines >= 3, tostring(b.value)); ok(b.icon:GetTextureFileID(), tostring(b.value)); n = n + 1
        ok(b:GetMotionScriptsWhileDisabled(), "a tooltip while locked")
      end
    end
    return n
  end
  for i in ipairs(page.subs) do page.menu.buttons[i]:Click(); eq(page.subs[i]:IsShown(), true) end
  eq(hoverAll(), #ns.Specs.frost.gear.weapon + #ns.Specs.frost.gear.armor + #ns.Reveries.order + #ns.Relics.order + 1)
  ns.Explore.GetGame():StartFight(2)
  dev.Panel.Update()
  hoverAll()
end)

test("icon grid: wraps, and a shorter list hides the rest", function()
  local _, dev = boot()
  local picked
  local g = dev.IconGrid(UIParent, 0, 0, { per = 3, size = 30, icon = function() return 1 end,
    tip = function() end, pick = function(v) picked = v end })
  eq(g:Fill({ "a", "b", "c", "d" }), 68, "two lines")
  g:Of("d"):Click(); eq(picked, "d")
  eq(g:Fill({ "x" }), 34)
  eq(g:Of("b"), nil); ok(g:Of("x"))
end)

test("scroll page: stays within its content", function()
  local _, dev = boot()
  local s = dev.ScrollPage(UIParent, 100)
  s:SetSize(100, 200); s:Fit(250)
  local wheel = s:GetScript("OnMouseWheel")
  for _ = 1, 5 do wheel(s, -1) end
  eq(s.at, 50)
  s:Fit(150); eq(s.at, 0, "shorter content comes back up")
  wheel(s, 1); eq(s.at, 0)
end)

---------------------------------------------------------------------------
-- The fight lab
---------------------------------------------------------------------------

-- Walks from outside the door until the fight starts, as a click on the room would.
local function walkIn(ns)
  local game = ns.Explore.GetGame()
  local r = game.floor.rooms[game.run.lab.room]
  local path = ns.Pathfinding.Find(function(x, y) return game:IsWalkable(x, y) end, game.floor.w,
    game.run.player.x, game.run.player.y, r.x + math.floor(r.w / 2), r.y + math.floor(r.h / 2))
  for i, t in ipairs(path) do
    ns.Explore.Step(t.x - game.run.player.x, t.y - game.run.player.y)
    if game:Fight() then return game:Fight(), i end
  end
  error("no fight started")
end

local function kinds(f)
  local list = {}
  for _, u in ipairs(f.units) do if u.side == "enemy" then list[#list + 1] = u.kind end end
  table.sort(list)
  return table.concat(list, " ")
end

local function sorted(list)
  local c = copy(list)
  table.sort(c)
  return table.concat(c, " ")
end

test("lab: the enemies asked for are there, at the act's rank, a step or two inside the door", function()
  local ns, dev = boot()
  local mine = ownRun(ns)
  for _, o in ipairs({
    { act = 1, enemies = { "brute" } },
    { act = 2, enemies = { "archer", "archer", "archer", "archer" } },
    { act = 3, enemies = { "warden", "caster", "swarmer" } },
    { act = 2, enemies = { "skirmisher", "necromancer", "brute", "echo" } },
    { act = 3, enemies = { "swarmer", "moroes", "caster", "brute" } },
  }) do
    for n = 1, 5 do
      eq(dev.FightLab.Start({ act = o.act, enemies = o.enemies, seed = "lab" .. n, quick = true }), true)
      local f, steps = walkIn(ns)
      eq(kinds(f), sorted(o.enemies)); ok(steps <= 3, "steps " .. steps)
      local at = {}
      for _, u in ipairs(f.units) do
        for y = u.y, u.y + (u.size or 1) - 1 do for x = u.x, u.x + (u.size or 1) - 1 do
          ok(not at[y * 1000 + x], "two units on a tile"); at[y * 1000 + x] = true
          ok(ns.Combat.InArena(f, x, y), "outside the room")
        end end
        if u.side == "enemy" and u.tier == "normal" then eq(u.rank or 1, o.act, u.kind) end
      end
      eq(f.kind, ({ necromancer = "elite", moroes = "boss" })[o.enemies[2]] or "normal")
    end
  end
  wow.slash("back")
  same(mine, ns.db, ns.runDB)
end)

test("a report's loadout is worn in its fight, on top of the run's own things", function()
  local ns, dev = boot()
  local mine = ownRun(ns)
  table.insert(dev.REPORTS, { id = "test-loadout", from = "Test", title = "Worn", look = "",
    lab = { act = 2, enemies = { "brute" }, loadout = { talents = { "icebarrier" },
      gear = { weapon = { base = "dagger", q = 2 } }, reveries = { "opening" } } } })
  eq(dev.Reports.Start("test-loadout"), true)
  local run = ns.runDB.run
  eq(run.gear.weapon.base, "dagger"); eq(run.gear.armor.base, "robe", "what it doesn't name stays")
  eq(run.talents[1], "arcticreach"); eq(run.talents[2], "icebarrier")
  eq(run.hp, ns.State.MaxHp(run))
  run.gear.weapon.q = 3
  eq(dev.REPORTS[#dev.REPORTS].lab.loadout.gear.weapon.q, 2, "a copy")
  local hero = ns.Combat.Hero(walkIn(ns))
  eq(hero.mods.firstHit, ns.Balance.reveries.opening.damage); ok(ns.Combat.HasAbility(hero, "icebarrier"))
  wow.slash("back")
  same(mine, ns.db, ns.runDB)
end)

test("lab: it leaves the game's own groups alone", function()
  local ns, dev = boot()
  local before = copy(ns.Encounters)
  dev.FightLab.Start({ act = 1, enemies = { "echo" }, seed = "same" })
  local game = ns.Explore.GetGame()
  eq(game:FightGroup(2)[1].kind, "echo")
  local other = copy(game:FightGroup(3))
  deepEq(ns.Encounters, before)
  dev.GoTo({ act = 1, seed = "same" })
  eq(ns.runDB.run.lab, nil)
  deepEq(ns.Explore.GetGame():FightGroup(3), other)
end)

test("lab: Restart gives the same fight, mid-fight and after a death", function()
  local ns, dev = boot()
  ownRun(ns)
  dev.FightLab.Start({ act = 2, enemies = { "brute", "caster" }, quick = true })
  dev.Loadout.Hp(-20)
  local first = copy(walkIn(ns))
  ns.Fight.Send({ op = "end" })
  eq(dev.FightLab.Restart(), true)
  deepEq(copy(walkIn(ns)), first)
  ns.Combat.Hero(ns.runDB.run.fight).hp = 1
  for _ = 1, 60 do if not ns.runDB.run then break end ns.Fight.Send({ op = "end" }) end
  ns.UI.EndFade()
  eq(ns.runDB.run, nil, "died")
  eq(dev.FightLab.Restart(), true)
  deepEq(copy(walkIn(ns)), first)
end)

test("lab: can't die shows true damage and refills; off, or on your own run, you die as usual", function()
  local ns, dev = boot()
  ownRun(ns)
  dev.FightLab.Start({ act = 1, enemies = { "brute", "swarmer" }, quick = true, me = true, them = true })
  local f = walkIn(ns)
  local hero, e = ns.Combat.Hero(f), f.units[2]
  local events = {}
  eq(ns.Combat.Damage(f, hero, hero.hp + 7, events), hero.maxHp + 7)
  eq(hero.hp, hero.maxHp); eq(hero.dead, nil); eq(events[1].amount, hero.maxHp + 7)
  ns.Combat.Damage(f, e, 5, {}); eq(e.hp, e.maxHp - 5, "an ordinary hit stays")
  ns.Combat.Damage(f, e, 999, {}); eq(e.hp, e.maxHp); eq(f.phase, "player")
  dev.FightLab.CantDie("enemy", false)
  ns.Combat.Damage(f, e, 999, {}); eq(e.dead, true)
  wow.slash("back")
  local game = ns.Explore.GetGame()
  game:StartFight(2)
  local h = ns.Combat.Hero(game:Fight())
  ns.Combat.Damage(game:Fight(), h, 999, {}); eq(h.dead, true, "your own run can still end")
end)

test("lab: HP, cooldowns, refill and the next phase", function()
  local ns, dev = boot()
  local Lab = dev.FightLab
  eq(Lab.Refill(), false, "no fight")
  Lab.Start({ act = 1, enemies = { "moroes" }, quick = true, me = true, them = true })
  local f = walkIn(ns)
  local hero, e = ns.Combat.Hero(f), ns.Boss.Find(f)
  Lab.Hp(e.id, -10); eq(e.hp, e.maxHp - 10)
  Lab.Hp(hero.id, -999); eq(hero.hp, 1)
  Lab.Hp(hero.id); eq(hero.hp, hero.maxHp)
  hero.cd.blink, hero.moveLeft, hero.action, hero.instant, e.roarAt = 3, 0, true, true, 1
  Lab.Cooldowns(); eq(next(hero.cd), nil); eq(e.roarAt, nil); ok(e.x, "nothing else is cleared")
  Lab.Refill(); eq(hero.moveLeft, ns.Balance.move); eq(hero.action, false); eq(hero.instant, false)
  for phase = 2, ns.Boss.PHASES do
    eq(Lab.NextPhase(), true)
    eq(e.hp, ns.Boss.PhaseHp(e, phase))
    eq(e.intent.kind, "phase", "announced at once"); eq(e.intent.phase, phase)
    ns.Fight.Send({ op = "end" })
    eq(e.phase, phase)
  end
  eq(Lab.NextPhase(), false, "no phase left")
  Lab.Restart()
  f = walkIn(ns); e = ns.Boss.Find(f)
  Lab.NextPhase(); Lab.NextPhase()
  eq(e.hp, ns.Boss.PhaseHp(e, 3)); eq(e.intent.phase, 3, "twice: straight to the last")
  ns.Fight.Send({ op = "end" })
  eq(e.phase, 3); eq(#ns.Combat.Living(f, "enemy"), 1, "no guests")
end)

test("reports: every Start button's fight starts and plays three rounds", function()
  local ns, dev = boot()
  -- One of its own, so the button is tested even when no listed item has a fight.
  table.insert(dev.REPORTS, { id = "test-lab", from = "Test", title = "A fight", look = "",
    lab = { act = 2, enemies = { "brute", "archer" }, me = true, them = true } })
  ownRun(ns)
  wow.slash("dev")
  local page, n = tabPage(dev, "Reports"), 0
  for _, item in ipairs(dev.REPORTS) do
    dev.Reports.Choose(item.id)
    eq(page.start:IsEnabled(), (item.lab or item.go) ~= nil, item.id)
    if item.go then
      page.start:Click()
      local floor = tonumber(item.go.place:match("^floor(%d)$"))
      eq(ns.runDB.run.stage, floor and "floor" or item.go.place, item.id)
      if floor then eq(ns.runDB.run.floorIndex, floor, item.id) end
      eq(ns.Act.restPanel:IsShown(), item.go.place == "rest", item.id)
    elseif item.lab then
      n = n + 1
      page.start:Click()
      local f = walkIn(ns)
      eq(kinds(f), sorted(item.lab.enemies), item.id)
      eq(ns.runDB.run.spec or "frost", item.lab.spec or ns.runDB.run.spec or "frost", item.id .. ": its spec")
      for _, t in ipairs((item.lab.loadout or {}).talents or {}) do
        eq(ns.runDB.run.talents[ns.Talents[t].tier], t, item.id .. ": " .. t)
      end
      for _ = 1, 3 do ns.Fight.Send({ op = "end" }) end
      ok(not item.lab.me or f.round == 4, item.id)
    end
  end
  ok(n > 0, "some item has a test")
end)

test("the Fight lab tab: pick, take out, ready-made groups, Start", function()
  local ns, dev = boot()
  wow.slash("dev")
  local page = tabPage(dev, "Fight lab")
  page.kinds.brute:Click(); page.kinds.archer:Click(); page.kinds.echo:Click()
  page.slots[1]:Click()
  page.act.buttons[2]:Click(); page.start:Click()
  ns.State.SkipTalents(ns.runDB.run) -- act 2 asks for the picks first, as in play
  eq(kinds(walkIn(ns)), "archer echo"); eq(ns.runDB.run.act, 2)
  dev.Panel.Update()
  page.hp[2]:Click()
  local f = ns.runDB.run.fight
  eq(f.units[2].hp, f.units[2].maxHp - 1, "the first enemy is the target")
  page.me:Click(); ok(page.me:GetText():find("can't", 1, true))
  page.restart:Click(); eq(ns.runDB.run.fight, nil)
  page.ready:Click(); page.start:Click()
  eq(kinds(walkIn(ns)), sorted(dev.FightLab.GROUPS[1]))
end)

test("the panel comes back after a reload on its tab, not after a logout or when closed", function()
  local ns, dev = boot()
  wow.slash("dev")
  tabPage(dev, "Reports")
  local selected = dev.Panel.selected
  local db, runDB, devDB = reload()
  local _, again = boot(db, runDB, copy(devDB), true)
  wow.fire("PLAYER_ENTERING_WORLD", false, true); wow.flushTimers()
  eq(DreamfoldDevPanel:IsShown(), true); eq(again.Panel.selected, selected)
  eq(DreamfoldNS.UI.IsShown(), true, "the game's window too")
  wow.slash("dev")
  local _, _, closed = reload()
  eq(closed.reopen, nil)
  local _, fresh = boot(db, runDB, copy(devDB))
  wow.fire("PLAYER_ENTERING_WORLD", true, false); wow.flushTimers()
  eq(fresh.Panel.frame, nil)
end)

test("Hobble on you shows the net, an Echo's root the freeze", function()
  local ns, dev = boot()
  dev.FightLab.Start({ act = 3, enemies = { "skirmisher" }, quick = true })
  local f = walkIn(ns)
  local hero = ns.Combat.Hero(f)
  local function rooted()
    local got
    ns.GridRenderer.DrawFightUnits(f, function(_, _, _, _, _, info) if info.friendly then got = info.rooted end end)
    return got
  end
  ns.Combat.Freeze(f, hero, {}, "hobble"); eq(rooted(), "hobble")
  ns.Combat.Freeze(f, hero, {}); eq(rooted(), nil)
end)

test("loadout: relics, the Ember and a Legendary go on and come off (session 22)", function()
  local ns, dev = boot()
  ownRun(ns)
  local L, run = dev.Loadout, nil
  L.Relic("slippers", true); run = ns.runDB.run
  eq(run.relics[1], "slippers"); eq(ns.State.MaxHp(run) < 60 + 18, true)
  L.Relic("slippers", false); eq(#run.relics, 0)
  L.Relic("ember", true); eq(run.ember, true); L.Relic("ember", false); eq(run.ember, nil)
  L.Gear("weapon", nil, 5); eq(run.gear.weapon.base, "atiesh"); eq(run.gear.weapon.q, 5)
  L.Gear("weapon", nil, 2); eq(run.gear.weapon.base, "staff"); eq(run.gear.weapon.q, 2)
  L.Gear("armor", nil, 5); eq(run.gear.armor.base, "shroud")
  L.Gear("armor", "garb"); eq(run.gear.armor.base, "garb"); eq(run.gear.armor.q, 4)
end)
