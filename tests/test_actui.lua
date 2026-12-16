-- The between-fight UI (UI/Act.lua, M4 session 08): the status line, Eat / Camp / Conjure,
-- the shield on YOU, the rest site and the boss door, against the stubbed client.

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

local function copy(t)
  if type(t) ~= "table" then return t end
  local c = {}
  for k, v in pairs(t) do c[k] = copy(v) end
  return c
end

local function started(seed)
  local ns = boot()
  open(ns)
  ns.Explore.StartRun(seed or "actui")
  ns.State.SkipTalents(ns.Explore.GetGame().run) -- the pick screen has its own tests
  return ns, ns.Explore.GetGame()
end

local function logHas(ns, text)
  return (table.concat(ns.UI.logLines, "\n") or ""):find(text, 1, true) ~= nil
end

-- Walks onto the exit of a floor whose path fights are already cleared.
local function takeExit(ns, game)
  game.run.cleared[2], game.run.cleared[3] = true, true
  local e = game.floor.exit
  game.run.player = { x = e.x - 1, y = e.y }
  ns.Explore.Step(1, 0)
end

test("a run shows its gold and rations in YOU", function()
  local ns = started()
  eq(ns.UI.blocks.you.status:GetText(), ns.L.goldPrefix:format(0) .. ns.L.actStatus:format(2, 3))
end)

test("with no run the status line is the empty one and the buttons hide", function()
  local ns = boot()
  open(ns)
  eq(ns.UI.blocks.you.status:GetText(), ns.L.goldRationsNone)
  eq(DreamfoldEat:IsShown(), false); eq(DreamfoldCamp:IsShown(), false)
end)

test("Eat and Conjure are greyed at full HP; Camp works", function()
  local ns = started()
  eq(DreamfoldEat:IsShown(), true); eq(DreamfoldEat:IsEnabled(), false)
  eq(DreamfoldCamp:IsEnabled(), true); eq(DreamfoldConjure:IsEnabled(), false)
end)

test("Conjure heals on the spot, adds no ration, then greys out for the act (D168)", function()
  local ns, game = started()
  game.run.hp = 30
  ns.Act.Update()
  DreamfoldConjure:Click()
  eq(#game.run.rations, 2); eq(game.run.hp, 40)
  eq(ns.UI.blocks.you.status:GetText(), ns.L.goldPrefix:format(0) .. ns.L.actStatus:format(2, 3))
  eq(DreamfoldConjure:IsEnabled(), false)
  ok(logHas(ns, ns.L.logConjured:format(10)))
end)

test("a greyed-out button still shows its tooltip, with the reason (session 18)", function()
  local ns = started()
  for _, n in ipairs({ "DreamfoldEat", "DreamfoldCamp", "DreamfoldConjure", "DreamfoldGearButton" }) do
    ok(_G[n]:GetMotionScriptsWhileDisabled(), n .. " keeps its mouse-over while disabled")
  end
  eq(DreamfoldEat:IsEnabled(), false)
  DreamfoldEat:GetScript("OnEnter")(DreamfoldEat)
  local found = false
  for _, l in ipairs(GameTooltip._lines) do if l == ns.L.refusal.full then found = true end end
  ok(found, "Eat's tooltip says why")
end)

test("Eat heals and the YOU bar follows", function()
  local ns, game = started()
  game.run.hp = 30
  ns.Act.Update()
  eq(DreamfoldEat:IsEnabled(), true)
  DreamfoldEat:Click()
  eq(game.run.hp, 50)
  eq(ns.UI.blocks.you.hp.text:GetText(), ns.L.barValue:format(50, 60))
  ok(logHas(ns, ns.L.logAte:format(20)))
end)

test("hovering Eat or Conjure shows on YOU's bar what it would add, never past full", function()
  local ns, game = started()
  local bar = ns.UI.blocks.you.hp
  local function hover(b) b:GetScript("OnEnter")(b) end
  local function leave(b) b:GetScript("OnLeave")(b) end
  game.run.hp = 30
  ns.Act.Update()
  eq(bar.gain:IsShown(), false)
  hover(DreamfoldEat)
  ok(bar.gain:IsShown()); eq(bar.gain:GetWidth(), 20 * 216 / 60)
  eq(bar.text:GetText(), "30 -> 50 / 60")
  DreamfoldEat:Click() -- 50 of 60 now: the next one would be cut short
  ok(bar.gain:IsShown()); eq(bar.gain:GetWidth(), 10 * 216 / 60)
  eq(bar.text:GetText(), "50 -> 60 / 60", "never past full")
  leave(DreamfoldEat)
  eq(bar.gain:IsShown(), false); eq(bar.text:GetText(), "50 / 60")
  hover(DreamfoldConjure)
  ok(bar.gain:IsShown()); eq(bar.gain:GetWidth(), 10 * 216 / 60)
  DreamfoldConjure:Click() -- full, and used up
  eq(bar.gain:IsShown(), false)
end)

test("Camp shows the pending Warm Glow shield on YOU", function()
  local ns, game = started()
  DreamfoldCamp:Click()
  eq(game.run.shield, 6)
  eq(ns.UI.blocks.you.hp.text:GetText(), ns.L.barValue:format(60, 60) .. ns.L.shieldSuffix:format(6))
  eq(DreamfoldCamp:IsEnabled(), false)
end)

test("a fight hides the buttons and shows the shield on the hero", function()
  local ns, game = started()
  DreamfoldCamp:Click()
  for i = 1, game.floor.w * game.floor.h do game.run.explored[i] = true end
  local r = game.floor.rooms[2]
  ns.GridRenderer.onClick(r.x + math.floor(r.w / 2), r.y + math.floor(r.h / 2), "LeftButton")
  wow.tick(200)
  ok(game:Fight(), "a fight started")
  eq(DreamfoldEat:IsShown(), false); eq(DreamfoldCamp:IsShown(), false)
  ok(ns.UI.blocks.you.hp.text:GetText():find(ns.L.shieldSuffix:format(6), 1, true), "shield after the HP")
end)

test("floor 3's exit opens the rest site; Rest heals and leads to the boss door", function()
  local ns, game = started()
  takeExit(ns, game); takeExit(ns, game)
  eq(game.run.floorIndex, 3)
  eq(ns.UI.blocks.you.status:GetText(), ns.L.goldPrefix:format(0) .. ns.L.actStatus:format(2, 3))
  game.run.hp = 20
  takeExit(ns, game)
  eq(game.run.stage, "rest")
  eq(ns.Act.restPanel:IsShown(), true)
  ok(logHas(ns, ns.L.logRestSite))
  eq(DreamfoldCamp:IsShown(), false, "no camping at the rest site")
  eq(DreamfoldRestRest.text:GetText(), ns.L.restRestText:format(24))
  DreamfoldRestRest:Click()
  eq(game.run.hp, 44)
  eq(ns.Act.restPanel:IsShown(), false); eq(ns.Act.doorPanel:IsShown(), true)
  eq(ns.UI.blocks.you.status:GetText(), ns.L.goldPrefix:format(0) .. ns.L.actStatus:format(2, 3))
end)

test("Forage at the rest site adds a ration", function()
  local ns, game = started()
  game.run.floorIndex = 3
  game:enterFloor(true)
  takeExit(ns, game)
  DreamfoldRestForage:Click()
  eq(#game.run.rations, 3)
  eq(ns.Act.doorPanel:IsShown(), true)
end)

test("the boss door's Enter leads into the antechamber", function()
  local ns, game = started()
  game.run.stage = "bossDoor"
  ns.Act.Update()
  DreamfoldBossDoorEnter:Click()
  eq(game.run.stage, "boss")
  eq(ns.Act.doorPanel:IsShown(), false)
end)

test("after /reload the rest site is still waiting", function()
  local ns, game = started("restsave")
  game.run.floorIndex = 3
  game:enterFloor(true)
  takeExit(ns, game)
  local saved = copy(DreamfoldRunDB)
  local ns2 = boot(saved)
  open(ns2)
  eq(ns2.Explore.GetGame().run.stage, "rest")
  eq(ns2.Act.restPanel:IsShown(), true)
end)

test("Save & Reload UI (the cog menu) stops walking and reloads; the run is the saved table", function()
  local ns, game = started("savereload")
  local before = wow.reloads
  ns.UI.SaveReload()
  eq(wow.reloads, before + 1)
  ok(DreamfoldRunDB.run == game.run)
end)

test("after Save & Reload UI the window comes back up by itself", function()
  local ns = started("reopen")
  ns.UI.SaveReload()
  local db, run = DreamfoldDB, DreamfoldRunDB
  wow.install()
  DreamfoldDB, DreamfoldRunDB = db, run
  local ns2 = wow.loadAddon()
  wow.fire("ADDON_LOADED", "Dreamfold")
  wow.flushTimers()
  ok(not (ns2.UI.frame and ns2.UI.frame:IsShown()), "not before the world is in")
  wow.fire("PLAYER_ENTERING_WORLD", false, true)
  wow.flushTimers()
  ok(ns2.UI.frame and ns2.UI.frame:IsShown(), "reopened")
  eq(DreamfoldDB.reopen, nil, "only once")
  ok(ns2.Explore.GetGame(), "the run is back")
end)

test("between fights the bar's icons sit right-aligned at its edge (session 16)", function()
  local ns = started()
  local bar = ns.UI.blocks.bar
  eq(bar.instruction:GetText(), "", "no ability picked: no instruction")
  eq(select(2, DreamfoldConjure:GetPoint(1)), -10, "at the bar's right edge")
  -- Conjure (Frost has it) sits rightmost, then Camp, Eat and Gear to its left.
  local x = {}
  for _, n in ipairs({ "DreamfoldConjure", "DreamfoldCamp", "DreamfoldEat", "DreamfoldGearButton" }) do
    ok(_G[n]:IsShown(), n)
    x[#x + 1] = select(2, _G[n]:GetPoint(1))
  end
  for i = 2, #x do eq(x[i], x[i - 1] - ns.UI.ICON - ns.Act.ICON_GAP) end
  ns.Explore.Abandon()
  eq(bar.instruction:GetText(), "")
end)
