-- Inspecting a room's enemies from outside it (D195): the preview fight, its tooltip and TARGET.

local wow = require("wow_stub")

-- A run in the window, standing in fight room 2 (so its enemies are in sight) with no fight on.
local function boot(act)
  wow.install()
  DreamfoldDB, DreamfoldRunDB = nil, nil
  local ns = wow.loadAddon()
  wow.fire("ADDON_LOADED", "Dreamfold")
  wow.slash("")
  ns.Explore.StartRun("77")
  local GR = ns.GridRenderer
  GR.viewport:SetSize(600, 440)
  GR.Rebuild()
  local game = GR.GetGame()
  if act then game.run.act = act end
  local r = game.floor.rooms[2]
  game.run.player.x, game.run.player.y = r.x, r.y
  game:updateSight()
  GR.Follow(true)
  return ns, GR, game
end

local function tokens(GR)
  local list = {}
  for i = 1, GR.unitsShown do
    local p = GR.units[i].preview
    if p and p.room == 2 then list[#list + 1] = GR.units[i] end
  end
  return list
end

local function enter(token) token:GetScript("OnEnter")(token) end
local function leave(token) token:GetScript("OnLeave")(token) end
local function tip() return table.concat(GameTooltip._lines, "\n") end
local function has(text, part) return text:find(part, 1, true) ~= nil end

local function sameEnemies(ns, game, roomId, msg)
  local copy = ns.Combat.Clone(game.run)
  local preview = game:BuildFight(roomId, true)
  deepEq(game.run, copy, msg .. ": the run is untouched")
  local fight = game:StartFight(roomId)
  eq(#preview.units, #fight.units, msg)
  for i, u in ipairs(fight.units) do
    if u.side == "enemy" then
      local p = preview.units[i]
      eq(p.intent, nil, msg .. ": no intent yet")
      for _, k in ipairs({ "id", "kind", "tier", "rank", "hp", "maxHp", "x", "y", "size" }) do
        eq(p[k], u[k], msg .. ": " .. k)
      end
    end
  end
  return fight
end

test("a preview shows the very enemies the fight starts with, and leaves the run alone", function()
  for act = 1, 3 do
    local ns, _, game = boot(act)
    local f = sameEnemies(ns, game, 2, "act " .. act)
    eq(f.units[2].rank, act > 1 and act or nil)
  end
end)

test("a preview counts Frayed Echoes and doesn't spend Warm Glow", function()
  local ns, _, game = boot()
  local full = game:BuildFight(2, true).units[2].hp
  game.run.reveries = { "frayed" }
  ok(ns.State.HasReverie(game.run, "frayed"))
  game.run.shield = 9
  ok(game:BuildFight(2, true).units[2].hp < full)
  eq(game.run.shield, 9)
  sameEnemies(ns, game, 2, "frayed")
  eq(game.run.shield, 0, "the real fight spends it")
end)

test("mousing over an enemy from outside shows everything but what needs a fight", function()
  local ns, GR, game = boot(3)
  local L, FP = ns.L, ns.FightPanels
  local list = tokens(GR)
  eq(#list, #game:FightGroup(2))
  for _, token in ipairs(list) do
    enter(token)
    local f, u = FP.PreviewUnit()
    eq(u.id, token.preview.id)
    local text = tip()
    ok(has(text, ns.Fight.Name(f, u)), "name"); ok(has(text, FP.KindText(u)), "type and rank")
    ok(has(text, L.unitHp:format(u.hp, u.maxHp)), "HP")
    for _, line in ipairs(FP.TrickLines(u)) do ok(has(text, line), line) end
    ok(has(text, L.inspectFreeze:format(ns.Combat.FreezeAt(u))))
    for _, k in ipairs({ "unitClickHint", "inspectHint", "inspectZone", "intentSurprised" }) do
      ok(not has(text, L[k]), k)
    end
  end
end)

test("TARGET shows the previewed enemy, keeps it, and forgets it out of sight", function()
  local ns, GR, game = boot()
  local t = ns.UI.blocks.target
  eq(t.name:IsShown(), false, "blank before")
  local token = tokens(GR)[1]
  enter(token)
  local f, u = ns.FightPanels.PreviewUnit()
  ok(t.name:IsShown()); eq(t.name:GetText(), ns.Fight.Name(f, u)); eq(t.kind:GetText(), ns.FightPanels.KindText(u))
  eq(t.intent:GetText(), "", "no intent yet"); eq(t.order:GetText(), "")
  leave(token)
  ok(t.name:IsShown(), "stays after the mouse leaves (D185)")
  game.run.player.x, game.run.player.y = game.floor.entry.x, game.floor.entry.y
  game:updateSight(); GR.Refresh()
  if #tokens(GR) == 0 then
    eq(ns.FightPanels.previewed, nil); eq(t.name:IsShown(), false, "out of sight")
  end
  game.visible = {}; GR.Refresh()
  eq(ns.FightPanels.previewed, nil); eq(t.name:IsShown(), false)
end)

test("it is still your TARGET when its own fight starts, but not another room's", function()
  for _, room in ipairs({ 2, 3 }) do
    local ns, GR, game = boot()
    local list = tokens(GR)
    local token = list[#list]
    enter(token)
    local id = token.preview.id
    game:StartFight(room)
    ns.Fight.Begin()
    GR.Refresh()
    eq(ns.FightPanels.selectedId, room == 2 and id or nil, "room " .. room)
    eq(ns.FightPanels.previewed, nil)
    eq(#tokens(GR), 0, "fight tokens carry no preview")
    if room == 2 then eq(ns.FightPanels.TargetUnit(game:Fight()).id, id) end
  end
end)

test("an open tooltip closes when its token stops being that enemy", function()
  local ns, GR, game = boot()
  local token = tokens(GR)[1]
  enter(token)
  eq(GR.previewOwner, token)
  game.visible = {}; GR.Refresh()
  eq(GR.previewOwner, nil); eq(GameTooltip:IsShown(), false)
end)

test("the bosses can be read from their antechamber", function()
  for act = 1, 2 do
    local ns, GR, game = boot(act)
    game.run.floorIndex, game.run.stage = 3, "bossDoor"
    ns.State.SkipTalents(game.run)
    game = ns.State.Load(game.run); game.realFights = true
    ok((game:EnterBoss()))
    local f = game:BuildFight(2, true)
    local u = f.units[2]
    eq(u.tier, "boss"); eq(u.intent, nil)
    ns.FightPanels.ShowUnit(UIParent, f, u, true, true)
    ok(has(tip(), tostring(ns.Boss.PhaseHp(u, 2))), "where phase 2 begins")
  end
end)

test("in a fight the tooltip still has its intent and hints", function()
  local ns, _, game = boot()
  game:StartFight(2); ns.Fight.Begin()
  local f = game:Fight()
  ns.FightPanels.UnitTooltip(UIParent, 2)
  ok(has(tip(), ns.FightPanels.IntentText(f, f.units[2]))); ok(has(tip(), ns.L.inspectHint))
  ns.FightPanels.UnitTooltip(UIParent, 2, true)
  ok(has(tip(), ns.L.inspectZone))
end)

test("an elite room and a boss hall preview as they start", function()
  local done = false
  for seed = 1, 30 do
    if done then break end
    local ns, _, game = boot(2)
    game = ns.State.Load(ns.State.NewRun("elite" .. seed)); game.run.act = 2
    for id in ipairs(game.floor.rooms) do
      if not done and game:IsElite(id) then
        eq(sameEnemies(ns, game, id, "elite").kind, "elite")
        done = true
      end
    end
  end
  ok(done, "no elite room in 30 seeds")
  for act = 1, 2 do
    local ns, _, game = boot(act)
    game.run.floorIndex, game.run.stage = 3, "bossDoor"
    ns.State.SkipTalents(game.run)
    game = ns.State.Load(game.run)
    ok((game:EnterBoss()))
    eq(sameEnemies(ns, game, 2, "boss " .. act).kind, "boss")
  end
end)
