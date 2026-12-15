-- The talent pick screen and talents in the fight UI (UI/Talents.lua, session 12).

local wow = require("wow_stub")

local function boot(runDB)
  wow.install()
  DreamfoldRunDB = runDB
  local ns = wow.loadAddon()
  wow.fire("ADDON_LOADED", "Dreamfold")
  wow.loadDevAddon() -- for its jumps (Tools/DreamfoldDev)
  wow.slash("")
  ns.GridRenderer.viewport:SetSize(600, 440)
  ns.GridRenderer.Rebuild()
  return ns
end

local function logHas(ns, text)
  return (table.concat(ns.UI.logLines, "\n") or ""):find(text, 1, true) ~= nil
end

local function count(set) local n = 0 for _ in pairs(set) do n = n + 1 end return n end

local function takeExit(ns, game)
  game.run.cleared[2], game.run.cleared[3] = true, true
  local e = game.floor.exit
  game.run.player = { x = e.x - 1, y = e.y }
  ns.Explore.Step(1, 0)
end

-- Starts a run with these talents and walks into fight room 2.
local function intoFight(ns, talents, seed)
  ns.Explore.StartRun(seed or "talentui")
  local game = ns.Explore.GetGame()
  game.run.talents = talents
  local f = game.floor
  for _, i in ipairs(wow.sortedKeys(f.doors)) do local d = f.doors[i]
    if d.room == 2 then
      local x, y = (i - 1) % f.w + 1, math.floor((i - 1) / f.w) + 1
      local r = f.rooms[2]
      for _, dir in ipairs({ { 1, 0 }, { -1, 0 }, { 0, 1 }, { 0, -1 } }) do
        local nx, ny = x + dir[1], y + dir[2]
        if nx >= r.x and ny >= r.y and nx < r.x + r.w and ny < r.y + r.h then
          game.run.player = { x = x, y = y }
          game:updateSight()
          ns.Explore.Step(dir[1], dir[2])
          ns.GridRenderer.Advance(10)
          return game, game:Fight()
        end
      end
    end
  end
end

local function tooltipOf(btn)
  local lines, add = {}, GameTooltip.AddLine
  GameTooltip.AddLine = function(self, text) lines[#lines + 1] = text end
  btn:GetScript("OnEnter")(btn)
  btn:GetScript("OnLeave")(btn)
  GameTooltip.AddLine = add
  return table.concat(lines, "\n")
end

test("after floor 1 the T1 cards cover the grid: two to choose, the third locked", function()
  local ns = boot()
  ns.Explore.StartRun("talentui")
  local game = ns.Explore.GetGame()
  eq(DreamfoldTalentPanel:IsShown(), false, "nothing due on floor 1")
  takeExit(ns, game)
  eq(DreamfoldTalentPanel:IsShown(), true)
  ok(logHas(ns, ns.L.logTalentDue))
  eq(DreamfoldTalentCard1.name:GetText(), "Ice Shards")
  eq(DreamfoldTalentCard2.name:GetText(), "Arctic Reach")
  ok(DreamfoldTalentCard2.text:GetText():find("6 to 7", 1, true), "Arctic Reach names its range")
  eq(DreamfoldTalentCard3.available, false); ok(DreamfoldTalentCard3.icon._desaturated)
  DreamfoldTalentCard3:Click()
  eq(game.run.talents[1], nil, "a locked card does nothing")
  DreamfoldTalentCard1:Click()
  eq(game.run.talents[1], "iceshards"); eq(DreamfoldTalentPanel:IsShown(), false)
  ok(logHas(ns, "Ice Shards"))
end)

test("act 1's rest site has no pick; act 2 opens with the T2 cards (D158)", function()
  local ns = boot()
  ns.Explore.StartRun("talentui")
  local game = ns.Explore.GetGame()
  game.run.talents[1] = "arcticreach"
  game.run.floorIndex = ns.Balance.run.floorsPerAct
  game:enterFloor(true)
  takeExit(ns, game)
  eq(game.run.stage, "rest")
  eq(DreamfoldTalentPanel:IsShown(), false); eq(ns.Act.restPanel:IsShown(), true)
  wow.slash("act 2")
  game = ns.Explore.GetGame()
  eq(game.run.act, 2)
  eq(DreamfoldTalentPanel:IsShown(), true)
  eq(DreamfoldTalentCard1.name:GetText(), "Cone of Cold"); eq(DreamfoldTalentCard2.name:GetText(), "Ice Barrier")
  DreamfoldTalentCard2:Click()
  eq(game.run.talents[2], "icebarrier")
  eq(DreamfoldTalentPanel:IsShown(), false)
end)

test("a pick that teaches an ability puts it on the bar at once, no fight or reload needed", function()
  local ns = boot()
  ns.Explore.StartRun("talentui")
  local game = ns.Explore.GetGame()
  game.run.talents[1] = "arcticreach"
  wow.slash("act 2")
  local onBar = function()
    for _, b in ipairs(ns.FightPanels.abilities) do
      if b.abilityId == "coneofcold" and b:IsShown() then return true end
    end
    return false
  end
  eq(onBar(), false, "not yet learned")
  DreamfoldTalentCard1:Click()
  eq(ns.Explore.GetGame().run.talents[2], "coneofcold")
  ok(onBar(), "Cone of Cold is on the bar")
end)

test("a pick that's due is still waiting after /reload", function()
  local ns = boot()
  ns.Explore.StartRun("talentui")
  takeExit(ns, ns.Explore.GetGame())
  local saved = ns.Combat.Clone(DreamfoldRunDB)
  ns = boot(saved)
  eq(DreamfoldTalentPanel:IsShown(), true)
end)

test("a learned spell takes the 5th button and key 5; talentless runs keep 4", function()
  local ns = boot()
  local game, fight = intoFight(ns, { [1] = ns.State.NO_TALENT, [2] = "icebarrier" })
  ok(fight, "a fight")
  eq(DreamfoldAbility5:IsShown(), true); eq(DreamfoldAbility5.abilityId, "icebarrier")
  ok(tooltipOf(DreamfoldAbility5):find(tostring(ns.Balance.abilities.icebarrier.shield), 1, true), "the shield in its text")
  local h = ns.Combat.Hero(fight)
  _G[wow.bindings["5"]]:Click() -- key 5 picks it; again casts it, as for Frost Nova
  eq(ns.Fight.targeting, "icebarrier")
  _G[wow.bindings["5"]]:Click()
  eq(h.shield, ns.Balance.abilities.icebarrier.shield); eq(h.cd.icebarrier, ns.Balance.abilities.icebarrier.cooldown)
  ns = boot()
  intoFight(ns, {})
  eq(DreamfoldAbility5:IsShown(), false)
end)

test("Cone of Cold: its aims are marked, hovering one shows the cone, a click casts it", function()
  local ns = boot()
  local game, fight = intoFight(ns, { [2] = "coneofcold" })
  local C, h = ns.Combat, ns.Combat.Hero(fight)
  ns.Fight.Select("coneofcold")
  eq(ns.Fight.targeting, "coneofcold")
  ok(ns.UI.blocks.bar.instruction:GetText():find("beside you", 1, true), "the bar says how to aim")
  local aims = {}
  for _, d in ipairs(C.AIMS) do
    local t = { x = h.x + d[1], y = h.y + d[2] }
    if C.CanUse(fight, nil, "coneofcold", t) then aims[#aims + 1] = t end
  end
  ok(#aims >= 1)
  eq(count(ns.GridRenderer.marks.target), #aims, "one mark per aim")
  local aim = aims[1]
  ns.FightHover.Set(aim.x, aim.y, false)
  eq(ns.FightHover.state.mode, "target")
  local tiles = C.AreaTiles(fight, h, "coneofcold", aim)
  eq(count(ns.GridRenderer.marks.area), #tiles - 1, "the cone beyond the aim tile")
  ns.Fight.Click(aim.x, aim.y, "LeftButton")
  ok(h.cd.coneofcold and h.cd.coneofcold > 0, "cast: on cooldown")
end)

test("Arctic Reach shows in Frostbolt's range; Ice Shards adds its line", function()
  local ns = boot()
  intoFight(ns, { [1] = "arcticreach" })
  local tip = tooltipOf(DreamfoldAbility1)
  ok(tip:find("Range 7 (Arctic Reach)", 1, true), tip)
  ns = boot()
  intoFight(ns, { [1] = "iceshards" })
  tip = tooltipOf(DreamfoldAbility1)
  ok(tip:find("Ice Shards:", 1, true), tip)
end)

test("hovering a Frostbolt target with Ice Shards previews the splash on its neighbour", function()
  local ns = boot()
  local game, fight = intoFight(ns, { [1] = "iceshards" })
  local C, h = ns.Combat, ns.Combat.Hero(fight)
  local list = C.Living(fight, "enemy")
  -- Two enemies side by side, in sight of the hero.
  local a, b = list[1], list[2]
  ok(a and b, "two enemies")
  for _, e in ipairs(list) do e.x, e.y = 1, 1 end
  local placed
  for y = fight.arena.y, fight.arena.y + fight.arena.h - 1 do
    for x = fight.arena.x, fight.arena.x + fight.arena.w - 2 do
      if not placed and C.Open(fight, x, y) and C.Open(fight, x + 1, y) and not C.UnitAt(fight, x, y)
        and not C.UnitAt(fight, x + 1, y) and C.Dist(x, y, h.x, h.y) >= 2 then
        a.x, a.y, b.x, b.y = x, y, x + 1, y
        if C.CanUse(fight, nil, "frostbolt", a.id) then placed = true end
      end
    end
  end
  for i = 3, #list do list[i].dead = true end
  ok(placed, "found a spot")
  ns.AI.Refresh(fight, {}); ns.GridRenderer.Refresh()
  ns.FightHover.Set(a.x, a.y, false)
  local pb = ns.FightHover.UnitPreview(b.id)
  ok(pb and pb.damage, "the splashed enemy shows its damage")
  local m = ns.GridRenderer.marks
  eq(count(m.splash), 1, "the splash target is marked"); eq(m.splashIcon, "talent.iceshards")
  ok(not m.splash[ns.Combat.Key(a.x, a.y)], "not the bolt's own target")
  -- Cast it: the log names the shard, and playback flies one to the neighbour.
  local missiles = {}
  ns.Fight.Click(a.x, a.y, "LeftButton")
  for _ = 1, 200 do
    if ns.GridRenderer.missile then missiles[ns.GridRenderer.missile.icon] = true end
    if not ns.Fight.IsPlaying() then break end
    wow.tick()
  end
  ok(missiles["talent.iceshards"], "a shard flies in playback")
  ok(logHas(ns, "a shard strikes"), "the log names it")
  eq(b.chill, 1, "the neighbour is Chilled")
end)

test("no neighbour, no splash mark", function()
  local ns = boot()
  local game, fight = intoFight(ns, { [1] = "iceshards" })
  local C, h = ns.Combat, ns.Combat.Hero(fight)
  local list = C.Living(fight, "enemy")
  for i = 2, #list do list[i].dead = true end
  local a = list[1]
  ns.AI.Refresh(fight, {}); ns.GridRenderer.Refresh()
  ns.FightHover.Set(a.x, a.y, false)
  eq(count(ns.GridRenderer.marks.splash), 0)
end)

test("/dreamfold act rolls a fresh seed each jump; keep stays on the run's seed", function()
  local ns = boot()
  ns.Explore.StartRun("actseed")
  wow.slash("act 2")
  local s1 = ns.Explore.GetGame().run.seed
  ok(s1 ~= "actseed")
  wow.slash("act 2")
  local s2 = ns.Explore.GetGame().run.seed
  ok(s2 ~= s1, "two jumps in the same second still differ")
  wow.slash("act 2 boss keep")
  local g = ns.Explore.GetGame()
  eq(g.run.seed, s2); eq(g.run.stage, "bossDoor")
  wow.slash("act 2 rest rest")
  eq(ns.Explore.GetGame().run.stage, "bossDoor", "bad usage changes nothing")
end)
