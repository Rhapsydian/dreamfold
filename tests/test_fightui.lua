-- Fights in the window (UI/Fight.lua, GridRenderer fight layers) against the stubbed client.

local wow = require("wow_stub")

local function boot(runDB)
  wow.install()
  DreamfoldRunDB = runDB
  local ns = wow.loadAddon()
  -- The M3 groups these UI tests were written against, so new enemy types and groups
  -- (tested in test_ai.lua) don't change which fight a seed draws here.
  ns.Encounters.normal = {
    { "brute", "caster" }, { "brute", "swarmer", "swarmer" }, { "caster", "swarmer", "swarmer" },
    { "brute", "caster", "swarmer" }, { "swarmer", "swarmer", "swarmer" },
  }
  wow.fire("ADDON_LOADED", "Dreamfold")
  ns.db.settings.hints = false -- these tests read the 3-line log; Merrow's hints have their own (test_hints)
  wow.slash("")
  ns.GridRenderer.viewport:SetSize(600, 440)
  ns.GridRenderer.Rebuild()
  return ns
end

local function cellFor(GR, x, y)
  local col, row = x - GR.camX, y - GR.camY
  if col < 0 or row < 0 or col >= GR.cols or row >= GR.rows then return nil end
  return GR.cells[row * GR.cols + col + 1]
end

local function logHas(ns, text)
  return table.concat(ns.UI.logLines, "\n"):find(text, 1, true) ~= nil
end

local function press(key) _G[wow.bindings[key]]:Click() end

-- Lets an enemy-phase playback run to its end, one beat per tick.
local function settle(ns)
  for _ = 1, 500 do
    if not ns.Fight.IsPlaying() then return end
    wow.tick()
  end
  error("playback never ended")
end

-- Starts a run and walks through fight room 2's doorway: a fight begins.
local function intoFight(ns, seed)
  ns.Explore.StartRun(seed or "fightui")
  local game = ns.Explore.GetGame()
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
          ns.GridRenderer.Advance(10) -- finish the camera's glide over to the room
          return game, game:Fight()
        end
      end
    end
  end
end

-- Moves every enemy next to the hero (test setup) and refreshes intents and the board.
local function crowd(ns, fight)
  local C = ns.Combat
  local h = C.Hero(fight)
  for _, e in ipairs(C.Living(fight, "enemy")) do
    local x, y = ns.Unraveling.NearestFree(fight, h.x, h.y)
    e.x, e.y = x, y
  end
  ns.AI.Refresh(fight, {})
  ns.GridRenderer.Refresh()
end

test("crossing the threshold starts a fight: hero and enemies drawn with badges", function()
  local ns = boot()
  local game, fight = intoFight(ns)
  ok(fight, "fight on"); ok(ns.Fight.Active())
  ok(logHas(ns, ns.L.logFightStart))
  local GR = ns.GridRenderer
  local enemies = #ns.Combat.Living(fight, "enemy")
  eq(GR.unitsShown, 1 + enemies)
  local withBadge = 0
  for i = 1, GR.unitsShown do
    local u = GR.units[i]
    ok(u.hpBg:IsShown(), "HP bar on every unit")
    if u.badge:IsShown() then withBadge = withBadge + 1 end
  end
  eq(withBadge, enemies, "every enemy shows its intent")
end)

test("reachable tiles are lit; a click moves there and Backspace undoes it", function()
  local ns = boot()
  local game, fight = intoFight(ns)
  local GR, C = ns.GridRenderer, ns.Combat
  local h = C.Hero(fight)
  local target
  for _, t in ipairs(ns.AI.Reachable(fight, h, h.moveLeft)) do
    if t.steps == 2 then target = t; break end
  end
  ok(target, "a tile two steps away")
  local c = cellFor(GR, target.x, target.y)
  ok(c and c.tele:IsShown(), "lit"); ok(c.markKind == "reach" or c.markKind ~= nil)
  local sx, sy = h.x, h.y
  GR.onClick(target.x, target.y, "LeftButton")
  eq(h.x, target.x); eq(h.y, target.y); eq(h.moveLeft, 2)
  press("BACKSPACE")
  eq(h.x, sx); eq(h.y, sy); eq(h.moveLeft, 4)
end)

test("End Turn asks again while the Action is unused (D72)", function()
  local ns = boot()
  local game, fight = intoFight(ns)
  press("SPACE")
  eq(fight.round, 1); ok(logHas(ns, ns.L.logEndConfirm))
  press("SPACE")
  eq(fight.round, 2)
end)

test("clicking an enemy Frostbolts it; a refusal is logged", function()
  local ns = boot()
  local game, fight = intoFight(ns)
  crowd(ns, fight)
  local e = ns.Combat.Living(fight, "enemy")[1]
  e.hp = 20 -- survives the bolt, whatever group this seed draws
  local hp = e.hp
  ns.GridRenderer.onClick(e.x, e.y, "LeftButton")
  eq(e.hp, hp - 8); eq(ns.Combat.Hero(fight).action, true)
  ns.GridRenderer.onClick(e.x, e.y, "LeftButton")
  ok(logHas(ns, ns.L.fightRefused.slot))
end)

test("winning hands back to exploring with the room cleared", function()
  local ns = boot()
  local game, fight = intoFight(ns)
  for _ = 1, 6 do
    if not ns.Fight.Active() then break end
    crowd(ns, fight)
    local e = ns.Combat.Living(fight, "enemy")[1]
    e.hp = 1
    ns.GridRenderer.onClick(e.x, e.y, "LeftButton")
    if ns.Fight.Active() then press("SPACE") end
  end
  ok(ns.Fight.IsPlaying(), "the last kill plays out on the fight's board")
  ok(ns.GridRenderer.marks, "still drawn as a fight")
  settle(ns)
  ok(not ns.Fight.Active(), "fight over")
  ok(game.run.cleared[2]); ok(game.run.hp > 0)
  ok(logHas(ns, "The echoes scatter"))
  eq(ns.GridRenderer.units[1]:IsShown(), true)
  ok(not ns.GridRenderer.units[1].hpBg:IsShown(), "exploring units have no fight extras")
end)

test("dying ends the run: the grid says so and offers a new one", function()
  local ns = boot()
  local game, fight = intoFight(ns)
  crowd(ns, fight)
  ns.Combat.Hero(fight).hp = 1
  press("SPACE"); press("SPACE")
  ok(ns.Fight.IsPlaying(), "the killing blow plays out first")
  settle(ns)
  eq(DreamfoldRunDB.run, nil, "saved at once, before the fade")
  ns.UI.EndFade() -- the fade through black (session 16; the stub runs no OnUpdate)
  eq(ns.Explore.GetGame(), nil)
  eq(ns.UI.blocks.grid.empty:GetText(), ns.L.gridFell)
  ok(logHas(ns, ns.L.logFell))
  -- You drop back through the portal, land and cry, then the summary (session 15); Enter waits.
  eq(ns.Gate.IsWaking(), true); eq(DreamfoldGateYou._anim, 40, "falling"); eq(ns.Summary.IsShown(), false)
  eq(DreamfoldEnterButton:IsShown(), false)
  wow.tick(); eq(DreamfoldGateYou._anim, 39, "landing")
  wow.tick(); eq(DreamfoldGateYou._anim, 77, "crying")
  wow.tick(); eq(DreamfoldGateYou._anim, 0, "standing")
  wow.tick(); eq(ns.Gate.IsWaking(), false)
  eq(ns.Summary.IsShown(), true); eq(DreamfoldEnterButton:IsShown(), false)
  eq(ns.Summary.panel.title:GetText(), ns.L.summaryTitleFell)
  ok(ns.db.lastSummary.copy:find("fell A1F1 fight1", 1, true), ns.db.lastSummary.copy)
  DreamfoldSummaryClose:Click()
  eq(ns.Summary.IsShown(), false); ok(DreamfoldEnterButton:IsShown())
end)

test("Instant animation speed plays a command out at once; Fast halves the beats", function()
  local ns = boot()
  eq(ns.Fight.SpeedFactor(), 1)
  wow.slash("speed fast"); eq(ns.db.settings.speed, "fast"); eq(ns.Fight.SpeedFactor(), 0.5)
  wow.slash("speed nonsense"); eq(ns.db.settings.speed, "fast", "a bad value changes nothing")
  wow.slash("speed instant"); eq(ns.Fight.SpeedFactor(), 0)
  local game, fight = intoFight(ns)
  crowd(ns, fight)
  ns.Combat.Hero(fight).hp = 1
  press("SPACE"); press("SPACE")
  eq(ns.Fight.IsPlaying(), false, "nothing left to watch")
  eq(ns.Explore.GetGame(), nil, "the run ended at once")
end)

test("a fight resumes after /reload, mid-way", function()
  local ns = boot()
  local game, fight = intoFight(ns, "reload")
  press("SPACE"); press("SPACE")
  local saved = DreamfoldRunDB
  local ns2 = boot(saved)
  ok(ns2.Fight.Active(), "still fighting")
  eq(ns2.Fight.Get().round, 2)
  eq(ns2.GridRenderer.unitsShown, 1 + #ns2.Combat.Living(ns2.Fight.Get(), "enemy"))
end)

test("collapsed tiles draw as void; Unraveling marks have a shape", function()
  local ns = boot()
  local game, fight = intoFight(ns)
  local GR, C = ns.GridRenderer, ns.Combat
  local h = C.Hero(fight)
  fight.void[C.Key(h.x + 1, h.y)] = true
  fight.unravel = { step = 1, fired = 0, pending = { kind = "collapse", tiles = { { x = h.x, y = h.y + 1 } } } }
  GR.Refresh()
  local v = cellFor(GR, h.x + 1, h.y)
  ok(v.tele:IsShown() and not v.ground:IsShown(), "void")
  local m = cellFor(GR, h.x, h.y + 1)
  eq(m.markKind, "collapse"); ok(m.mark:IsShown())
end)

-- CP2: the bar, targeting, tooltips ----------------------------------------------

test("the bar: abilities always (to read between fights), Undo and End Turn only in a fight", function()
  local ns = boot()
  ns.Explore.StartRun("bar")
  for i = 1, 4 do ok(_G["DreamfoldAbility" .. i]:IsShown(), "ability " .. i .. " while exploring") end
  ok(not DreamfoldAbility1.icon:IsDesaturated(), "full colour between fights")
  ok(not DreamfoldEndTurn:IsShown()); ok(not DreamfoldUndoMove:IsShown())
  intoFight(ns, "bar2")
  for i = 1, 4 do ok(_G["DreamfoldAbility" .. i]:IsShown(), "ability " .. i) end
  ok(DreamfoldEndTurn:IsShown()); ok(DreamfoldUndoMove:IsShown())
end)

test("the bar puts Actions first, then a divider, then Instants; keys follow it (session 18)", function()
  local ns = boot()
  local game, fight = intoFight(ns)
  local h = ns.Combat.Hero(fight)
  h.abilities = { "frostbolt", "blink", "icelance", "coneofcold" }
  local ids = ns.FightPanels.BarIds(fight)
  eq(table.concat(ids, ","), "frostbolt,icelance,coneofcold,blink")
  ns.FightPanels.Update()
  ok(ns.FightPanels.divider:IsShown(), "a divider before the Instants")
  eq(DreamfoldAbility4.abilityId, "blink")
  h.abilities = { "frostbolt", "icelance" }
  ns.FightPanels.Update()
  ok(not ns.FightPanels.divider:IsShown(), "no Instants, no divider")
end)

test("the End Turn button asks again with the Action unused, then ends the turn", function()
  local ns = boot()
  local game, fight = intoFight(ns)
  DreamfoldEndTurn:Click()
  eq(fight.round, 1); eq(DreamfoldEndTurn:GetText(), ns.L.endTurnArmed)
  DreamfoldEndTurn:Click()
  eq(fight.round, 2); eq(DreamfoldEndTurn:GetText(), ns.L.skipPlayback)
  settle(ns)
  eq(DreamfoldEndTurn:GetText(), ns.L.endTurn)
end)

test("key 1 picks Frostbolt, lights valid targets; a click casts it", function()
  local ns = boot()
  local game, fight = intoFight(ns)
  crowd(ns, fight)
  press("1")
  eq(ns.Fight.targeting, "frostbolt"); ok(DreamfoldAbility1.selected:IsShown())
  local e = ns.Combat.Living(fight, "enemy")[1]
  eq(cellFor(ns.GridRenderer, e.x, e.y).markKind, "target")
  local hp = e.hp
  ns.GridRenderer.onClick(e.x, e.y, "LeftButton")
  eq(e.hp, hp - 8); eq(ns.Fight.targeting, nil)
  press("2")
  ok(logHas(ns, ns.L.fightRefused.slot), "the Action is spent")
end)

test("right-click cancels targeting; picking the same ability again cancels too", function()
  local ns = boot()
  local game, fight = intoFight(ns)
  press("1"); ns.GridRenderer.onClick(1, 1, "RightButton")
  eq(ns.Fight.targeting, nil)
  press("1"); press("1")
  eq(ns.Fight.targeting, nil)
end)

test("Frost Nova: key 3 shows its area, key 3 again casts it", function()
  local ns = boot()
  local game, fight = intoFight(ns)
  crowd(ns, fight)
  local h = ns.Combat.Hero(fight)
  press("3")
  local ring = ns.Combat.AreaTiles(fight, h, "frostnova") -- the hero stands in a corner here
  ok(#ring > 0 and #ring < 8, "walls cut the ring")
  for _, t in ipairs(ring) do eq(cellFor(ns.GridRenderer, t.x, t.y).markKind, "area") end
  local inRing = {}
  for _, t in ipairs(ring) do inRing[t.y * 1000 + t.x] = true end
  for _, d in ipairs(ns.Pathfinding.DIRS) do -- tiles the walls cut off show no area mark
    local x, y = h.x + d[1], h.y + d[2]
    local c = cellFor(ns.GridRenderer, x, y)
    if c and not inRing[y * 1000 + x] then ok(c.markKind ~= "area", "not on the wall") end
  end
  press("3")
  eq(h.action, true)
  local frozen = 0
  for _, e in ipairs(ns.Combat.Living(fight, "enemy")) do if e.frozen then frozen = frozen + 1 end end
  ok(frozen >= 1, "adjacent enemies frozen")
end)

test("Blink: key 4, then a lit tile; it uses the Instant, not the Action", function()
  local ns = boot()
  local game, fight = intoFight(ns)
  local h = ns.Combat.Hero(fight)
  press("4")
  local GR = ns.GridRenderer
  local tx, ty
  for y = h.y - 3, h.y + 3 do
    for x = h.x - 3, h.x + 3 do
      local c = cellFor(GR, x, y)
      if not tx and c and c.markKind == "target" and ns.Combat.Dist(x, y, h.x, h.y) >= 2 then tx, ty = x, y end
    end
  end
  ok(tx, "a blink tile is lit")
  GR.onClick(tx, ty, "LeftButton")
  eq(h.x, tx); eq(h.y, ty); eq(h.instant, true); eq(h.action, false)
end)

test("hovering a unit shows its tooltip; intents read in words", function()
  local ns = boot()
  local game, fight = intoFight(ns)
  crowd(ns, fight)
  local GR = ns.GridRenderer
  for i = 1, GR.unitsShown do
    local u = GR.units[i]
    u:GetScript("OnEnter")(u)
  end
  for _, e in ipairs(ns.Combat.Living(fight, "enemy")) do
    local text = ns.FightPanels.IntentText(fight, e)
    ok(type(text) == "string" and #text > 0, "intent text for " .. e.kind)
  end
  DreamfoldAbility1:GetScript("OnEnter")(DreamfoldAbility1)
end)

test("clicking a unit's frame acts on its tile", function()
  local ns = boot()
  local game, fight = intoFight(ns)
  crowd(ns, fight)
  local GR = ns.GridRenderer
  for i = 1, GR.unitsShown do
    local u = GR.units[i]
    if u.unitId and fight.units[u.unitId].side == "enemy" then
      local e = fight.units[u.unitId]
      local hp = e.hp
      u:GetScript("OnMouseUp")(u, "LeftButton")
      eq(e.hp, hp - 8)
      break
    end
  end
end)

test("fight keys listen for key-down clicks, as bindings send them (regression)", function()
  local ns = boot()
  for _, key in ipairs({ "SPACE", "PERIOD", "BACKSPACE", "1", "4" }) do
    local name = wow.bindings[key]
    ok(name, key .. " is bound")
    local clicks = _G[name]:GetRegisteredClicks()
    ok(clicks and clicks[1] == "AnyDown", key .. " fires on key down")
  end
end)

test("YOU shows HP, Mana, the ceiling marker and spent pips", function()
  local ns = boot()
  local game, fight = intoFight(ns)
  local you = ns.UI.blocks.you
  local h = ns.Combat.Hero(fight)
  ok(you.hp:IsShown() and you.pips:IsShown()); ok(you.mana:IsShown(), "Frost has Mana (D198)")
  eq(you.hp.text:GetText(), ("%d / %d"):format(h.hp, h.maxHp))
  eq(you.pipMove:GetText(), "Move " .. h.moveLeft)
  h.ceiling = h.maxHp - 10; h.hp = h.ceiling - 5
  ns.FightPanels.Update()
  ok(you.hp.marker:IsShown(), "D54 ceiling marked")
  h.action = true
  ns.FightPanels.Update()
  local r = select(1, you.pipAction:GetTextColor())
  ok(r < 0.5, "spent Action greys out")
end)

test("TARGET follows hover, Tab cycles enemies, and it empties when the fight ends", function()
  local ns = boot()
  local game, fight = intoFight(ns)
  local FP, t = ns.FightPanels, ns.UI.blocks.target
  local first = FP.TargetUnit(fight)
  ok(first and first.side == "enemy")
  ok(t.name:IsShown()); eq(t.name:GetText(), ns.Fight.Name(fight, first))
  ok((t.intent:GetText() or "") ~= "", "intent in words")
  local order = ns.Turn.EnemyOrder(fight)
  if #order > 1 then
    press("TAB")
    ok(FP.TargetUnit(fight).id ~= first.id, "Tab moves on")
  end
  local GR = ns.GridRenderer
  for i = 1, GR.unitsShown do
    local u = GR.units[i]
    if u.unitId ~= first.id and fight.units[u.unitId].side == "enemy" then
      u:GetScript("OnEnter")(u)
      eq(FP.TargetUnit(fight).id, u.unitId, "hover wins")
      u:GetScript("OnLeave")(u)
      eq(FP.TargetUnit(fight).id, u.unitId, "and it stays there when the mouse leaves (D185)")
      GR.onUnitEnter(u, ns.Combat.Hero(fight).id); GR.onUnitLeave(u, ns.Combat.Hero(fight).id)
      eq(FP.TargetUnit(fight).id, u.unitId, "hovering yourself doesn't change it")
      GR.playing = true
      GR.onUnitEnter(u, first.id); GR.onUnitLeave(u, first.id)
      GR.playing = nil
      eq(FP.TargetUnit(fight).id, u.unitId, "nor an enemy sliding under the mouse")
      break
    end
  end
  for _, e in ipairs(ns.Combat.Living(fight, "enemy")) do e.hp = 0; e.dead = true end
  ns.FightPanels.Update()
  ok(not t.name:IsShown())
end)

test("the Unraveling bar counts calm rounds, then reads Unraveling", function()
  local ns = boot()
  ns.Balance.unraveling = true -- set aside in play (D156)
  local game, fight = intoFight(ns)
  local u = ns.UI.blocks.strip.unravel
  ok(u:IsShown())
  local calm = ns.Unraveling.Calm(fight)
  eq(u.text:GetText(), "Calm " .. calm)
  fight.round = calm + 1
  ns.FightPanels.Update()
  eq(u.text:GetText(), "Unraveling")
end)

test("exploring: YOU shows the run's HP; no fight widgets", function()
  local ns = boot()
  ns.Explore.StartRun("youpanel")
  ns.FightPanels.Update()
  local b = ns.UI.blocks
  ok(b.you.hp:IsShown()); ok(b.you.mana:IsShown(), "full, for the next fight"); ok(not b.strip.unravel:IsShown())
  ok(not b.target.name:IsShown())
end)

-- CP4: hover previews, threat zones, move danger, Alt inspect

local function unitFrame(ns, id)
  local GR = ns.GridRenderer
  for i = 1, GR.unitsShown do if GR.units[i].unitId == id then return GR.units[i] end end
end

test("picking Frostbolt and hovering an enemy previews the hit on the board and in TARGET", function()
  local ns = boot()
  local game, fight = intoFight(ns)
  crowd(ns, fight)
  local e = ns.Combat.Living(fight, "enemy")[1]
  local hpBefore = e.hp
  ns.Fight.Select("frostbolt")
  ns.FightHover.Set(e.x, e.y, false)
  local s = ns.FightHover.state
  ok(s and s.mode == "target", "target preview")
  local pv = ns.FightHover.UnitPreview(e.id)
  ok(pv and pv.damage and pv.damage > 0, "damage previewed")
  eq(e.hp, hpBefore, "the real fight is untouched")
  local u = unitFrame(ns, e.id)
  ok(u.hpLoss:IsShown() or u.kill:IsShown(), "lost HP or a skull on the unit")
  ns.FightPanels.hoverId = e.id; ns.FightPanels.UpdatePanels()
  ok((ns.UI.blocks.target.preview:GetText() or ""):find("Frostbolt", 1, true), "TARGET says what it does")
end)

test("a lethal hit shows the skull", function()
  local ns = boot()
  local game, fight = intoFight(ns)
  crowd(ns, fight)
  local e = ns.Combat.Living(fight, "enemy")[1]
  e.hp = 1
  ns.Fight.Select("frostbolt")
  ns.FightHover.Set(e.x, e.y, false)
  ok(ns.FightHover.UnitPreview(e.id).kill)
  ok(unitFrame(ns, e.id).kill:IsShown())
end)

test("hovering an enemy shows its threat zone; Alt dims everything else", function()
  local ns = boot()
  local game, fight = intoFight(ns)
  local e -- one in Frostbolt's reach, so the default click has a preview
  for _, u in ipairs(ns.Combat.Living(fight, "enemy")) do
    if not e and ns.Combat.CanUse(fight, nil, "frostbolt", u.id) then e = u end
  end
  if not e then -- none in reach from this doorway: bring the first one in
    e = ns.Combat.Living(fight, "enemy")[1]
    local h = ns.Combat.Hero(fight)
    e.x, e.y = ns.Unraveling.NearestFree(fight, h.x, h.y)
    ns.AI.Refresh(fight, {}); ns.GridRenderer.Refresh()
  end
  ns.FightHover.Set(e.x, e.y, false)
  eq(ns.FightHover.state.mode, "enemy")
  local zone = 0
  for _ in pairs(ns.GridRenderer.marks.threat) do zone = zone + 1 end
  ok(zone > 0, "threat tiles marked")
  ok(ns.FightHover.state.preview, "the default click (Frostbolt) is previewed too")
  ns.FightHover.Set(e.x, e.y, true)
  eq(ns.FightHover.Inspecting(), e.id)
  local hero = unitFrame(ns, ns.Combat.Hero(fight).id)
  ok(hero:GetAlpha() < 0.5, "others dim")
  ok(unitFrame(ns, e.id):GetAlpha() > 0.9, "the inspected one doesn't")
end)

test("the danger on a Move tile matches what the enemy phase really does there", function()
  local ns = boot()
  local game, fight = intoFight(ns)
  local hero, a = ns.Combat.Hero(fight), fight.arena
  -- Mid-room, so a crowd of 3 can't box the hero into a corner with nowhere to step.
  hero.x, hero.y = ns.Unraveling.NearestFree(fight, a.x + math.floor(a.w / 2), a.y + math.floor(a.h / 2))
  crowd(ns, fight)
  local tx, ty
  for k in pairs(ns.GridRenderer.marks.reach) do
    tx, ty = k % 1000, math.floor(k / 1000) -- Combat.Key: y * 1000 + x
    break
  end
  ok(tx, "some reachable tile")
  ns.FightHover.Set(tx, ty, false)
  local d = ns.FightHover.state and ns.FightHover.state.danger
  ok(d, "danger worked out")
  eq(ns.FightHover.Danger({ op = "move", x = tx, y = ty }), d, "cached")
  local hpBefore = hero.hp
  ns.Fight.Send({ op = "move", x = tx, y = ty })
  ok(ns.FightHover.state == nil or ns.FightHover.state.danger ~= d, "a command drops the cache")
  ns.Fight.Send({ op = "end" })
  local hero2 = ns.Combat.Hero(game:Fight() or fight)
  ok(d.total > 0, "crowded: the tile is dangerous")
  eq(hpBefore - hero2.hp, d.total, "one judgement")
end)

test("the mouse leaving the board clears the hover", function()
  local ns = boot()
  local game, fight = intoFight(ns)
  local e = ns.Combat.Living(fight, "enemy")[1]
  ns.FightHover.Set(e.x, e.y, false)
  ok(ns.FightHover.state)
  ns.FightHover.Poll() -- the stub's viewport never reports the mouse over it
  eq(ns.FightHover.state, nil)
end)

test("closing the window mid-fight drops the tile tooltip; hovering its place shows none", function()
  local ns = boot()
  local game, fight = intoFight(ns)
  local GR, vp, hero = ns.GridRenderer, ns.GridRenderer.viewport, ns.Combat.Hero(fight)
  local over, tile = vp.IsMouseOver, GR.TileAtCursor
  vp.IsMouseOver = function() return true end -- WoW says yes over a hidden frame's place too
  local tx, ty = ns.Combat.NearestFree(fight, hero.x + 1, hero.y)
  GR.TileAtCursor = function() return tx, ty end
  ns.FightHover.Poll()
  ok(ns.FightHover.state and ns.FightHover.ownTooltip, "open: the tile's tooltip shows")
  ns.UI.Hide()
  ns.FightHover.Poll()
  eq(ns.FightHover.state, nil); eq(ns.FightHover.ownTooltip, false)
  ns.FightHover.Poll()
  eq(ns.FightHover.state, nil, "and it doesn't come back")
  vp.IsMouseOver, GR.TileAtCursor = over, tile
end)

-- CP5: enemy-phase playback

test("the enemy phase plays back step by step, with input locked", function()
  local ns = boot()
  local game, fight = intoFight(ns)
  local mover, path
  for _, e in ipairs(ns.Combat.Living(fight, "enemy")) do
    if e.intent and e.intent.path and #e.intent.path >= 2 and not e.intent.retreat then mover, path = e, e.intent.path break end
  end
  ok(mover, "some enemy walks more than one tile")
  local start = { x = mover.x, y = mover.y }
  press("SPACE"); press("SPACE")
  ok(ns.Fight.IsPlaying() and ns.Fight.busy)
  -- Input is locked: clicks, abilities and undo do nothing.
  local hero = ns.Combat.Hero(fight)
  local hx, hy = hero.x, hero.y
  ns.Fight.Click(hx + 1, hy, "LeftButton")
  ns.Fight.Select("frostbolt")
  eq(ns.Fight.targeting, nil); eq(hero.x, hx)
  eq(ns.FightPanels.endTurn:GetText(), ns.L.skipPlayback, "End Turn becomes Skip")
  -- The walker is seen on every tile of its path, in order, not just at the end.
  local seen, at = {}, nil
  for _ = 1, 500 do
    local v = ns.GridRenderer.positions and ns.GridRenderer.positions[mover.id]
    if v and (not at or at.x ~= v.x or at.y ~= v.y) then
      at = { x = v.x, y = v.y }; seen[#seen + 1] = at
    end
    if not ns.Fight.IsPlaying() then break end
    wow.tick()
  end
  eq(seen[1].x, start.x); eq(seen[1].y, start.y)
  eq(#seen, #path + 1, "one stop per tile")
  eq(seen[2].x, path[1].x); eq(seen[2].y, path[1].y)
  ok(not ns.Fight.busy); eq(ns.GridRenderer.positions, nil)
  eq(ns.FightPanels.endTurn:GetText(), ns.L.endTurn)
end)

test("hits flash their tile and float the damage; End Turn skips the rest", function()
  local ns = boot()
  local game, fight = intoFight(ns)
  crowd(ns, fight)
  local hero = ns.Combat.Hero(fight)
  press("SPACE"); press("SPACE")
  local flashed, floated = false, false
  for _ = 1, 500 do
    if not ns.Fight.IsPlaying() then break end
    local GR = ns.GridRenderer
    if GR.flash and next(GR.flash) then flashed = true end
    for i = 1, GR.unitsShown do if GR.units[i].float:IsShown() then floated = true end end
    if flashed and floated then break end
    wow.tick()
  end
  ok(flashed, "a hit tile flashed"); ok(floated, "damage floated")
  local shownHp = ns.GridRenderer.positions[hero.id].hp
  ok(ns.UI.blocks.you.hp.text:GetText():find("^" .. shownHp .. " /"), "YOU follows the playback")
  ok(ns.Fight.IsPlaying(), "still going")
  press("SPACE")
  ok(not ns.Fight.IsPlaying(), "skipped to the end")
  ok(logHas(ns, "hits you"), "every hit still logged")
  for i = 1, ns.GridRenderer.unitsShown do ok(not ns.GridRenderer.units[i].float:IsShown()) end
end)

-- CP6: your own moves and spells play back too

-- A tile your Move reaches in exactly n steps, or nil.
local function reachIn(ns, fight, n)
  local hero = ns.Combat.Hero(fight)
  for _, t in ipairs(ns.AI.Reachable(fight, hero, hero.moveLeft)) do
    if t.steps == n then return t end
  end
end

test("clicking a tile walks you there one tile at a time; the next click finishes it first", function()
  local ns = boot()
  local game, fight = intoFight(ns)
  local hero = ns.Combat.Hero(fight)
  local start = { x = hero.x, y = hero.y }
  local t = reachIn(ns, fight, 2)
  ok(t, "a tile two steps away")
  ns.Fight.Click(t.x, t.y, "LeftButton")
  ok(ns.Fight.OwnPlaying())
  local v = ns.GridRenderer.positions[hero.id]
  eq(v.x, t.path[1].x); eq(v.y, t.path[1].y) -- the first step shows at once
  eq(ns.FightPanels.endTurn:GetText(), ns.L.endTurn, "not locked like the enemy phase")
  -- Another input finishes the walk, then goes through.
  ns.Fight.Undo()
  ok(not ns.Fight.IsPlaying()); eq(hero.x, start.x); eq(hero.y, start.y)
end)

test("Frostbolt flies to its target, then the hit lands", function()
  local ns = boot()
  local game, fight = intoFight(ns)
  crowd(ns, fight)
  local hero = ns.Combat.Hero(fight)
  local e = ns.Combat.Living(fight, "enemy")[1]
  ns.Fight.Click(e.x, e.y, "LeftButton")
  local fl = ns.GridRenderer.flight
  ok(fl, "a missile in flight"); eq(fl.m.icon, "ability.frostbolt")
  eq(fl.m.from.x, hero.x); eq(fl.m.to.x, e.x); eq(fl.m.to.y, e.y)
  ok(ns.GridRenderer.missileFrame:IsShown())
  wow.tick() -- it arrives
  ok(ns.GridRenderer.flash[ns.Combat.Key(e.x, e.y)] or ns.GridRenderer.floats[e.id], "the hit lands")
  settle(ns)
  ok(not ns.GridRenderer.missileFrame:IsShown())
end)

test("Frost Nova rings you in frost; Blink fades you out and in", function()
  local ns = boot()
  local game, fight = intoFight(ns)
  local hero = ns.Combat.Hero(fight)
  ns.Fight.Select("frostnova"); ns.Fight.Select("frostnova")
  ok(ns.Fight.OwnPlaying())
  local t1 = ns.Combat.AreaTiles(fight, hero, "frostnova")[1]
  eq(ns.GridRenderer.flash[ns.Combat.Key(t1.x, t1.y)], "frost")
  settle(ns)
  local t = reachIn(ns, fight, 2) or reachIn(ns, fight, 1)
  ns.Fight.Select("blink")
  ns.Fight.Click(t.x, t.y, "LeftButton")
  ok(ns.Fight.OwnPlaying(), "Blink plays")
  eq(ns.GridRenderer.positions[hero.id].alpha, 0.15, "fading out")
  wow.tick()
  eq(ns.GridRenderer.positions[hero.id].x, t.x, "arrives")
  settle(ns)
  eq(hero.x, t.x)
end)

test("a caster's bolt flies from the caster to its marked tile before it lands", function()
  local ns = boot()
  local caster
  for seed = 1, 40 do
    local game, fight = intoFight(ns, "bolt" .. seed)
    if fight then
      for _, e in ipairs(ns.Combat.Living(fight, "enemy")) do
        if ns.Monsters[e.kind].archetype == "caster" then caster = e break end
      end
    end
    if caster then break end
  end
  ok(caster, "a fight with a caster")
  local fight = ns.Fight.Get()
  local tile = { x = ns.Combat.Hero(fight).x, y = ns.Combat.Hero(fight).y }
  caster.lock = tile -- a locked bolt fires this enemy phase (D50)
  ns.AI.Refresh(fight, {})
  eq(caster.intent.kind, "bolt")
  local cx, cy = caster.x, caster.y
  press("SPACE"); press("SPACE")
  local flew
  for _ = 1, 200 do
    local fl = ns.GridRenderer.flight
    if fl and fl.m.icon == "intent.bolt" then
      flew = fl; break
    end
    if not ns.Fight.IsPlaying() then break end
    wow.tick()
  end
  ok(flew, "the bolt flew")
  eq(flew.m.from.x, cx); eq(flew.m.from.y, cy)
  eq(flew.m.to.x, tile.x); eq(flew.m.to.y, tile.y)
  wow.tick()
  ok(ns.GridRenderer.flash and ns.GridRenderer.flash[ns.Combat.Key(tile.x, tile.y)], "then it lands")
  settle(ns)
end)

test("each moving enemy's route is drawn from its tile to where it stops", function()
  local ns = boot()
  local game, fight = intoFight(ns)
  local GR = ns.GridRenderer
  local mover
  for _, e in ipairs(ns.Combat.Living(fight, "enemy")) do
    if e.intent and e.intent.path and #e.intent.path > 0 and not e.intent.retreat and not e.intent.ward then mover = e break end
  end
  ok(mover, "an enemy on the move")
  local size = ns.db.settings.tileSize
  local segs = {}
  for i = 1, GR.linesShown do
    if GR.lines[i].unitId == mover.id then segs[#segs + 1] = GR.lines[i] end
  end
  eq(#segs, #mover.intent.path, "one segment per step")
  eq(segs[1]._start.x, (mover.x - GR.camX + 0.5) * size, "starts at the enemy")
  local last = mover.intent.path[#mover.intent.path]
  eq(segs[#segs]._end.x, (last.x - GR.camX + 0.5) * size, "ends where it stops")
  eq(segs[#segs]._end.y, -(last.y - GR.camY + 0.5) * size)
  press("SPACE"); press("SPACE")
  eq(GR.linesShown, 0, "hidden while the enemy phase plays")
  settle(ns)
end)

-- The Move outline (session 18) ---------------------------------------------------

test("a blue outline runs round where your Move can take you, over every wash", function()
  local ns = boot()
  local game, fight = intoFight(ns)
  local GR, h = ns.GridRenderer, ns.Combat.Hero(fight)
  local K = ns.Combat.Key
  local inside = { [K(h.x, h.y)] = true }
  for _, t in ipairs(ns.AI.Reachable(fight, h, ns.Combat.WalkLeft(h))) do inside[K(t.x, t.y)] = true end
  -- Count the sides where the area meets a tile outside it.
  local want = 0
  for k in pairs(inside) do
    local x, y = k % 1000, math.floor(k / 1000)
    for _, d in ipairs({ { 0, -1 }, { 0, 1 }, { -1, 0 }, { 1, 0 } }) do
      if not inside[K(x + d[1], y + d[2])] then want = want + 1 end
    end
    for _, d in ipairs({ { -1, -1 }, { 1, -1 }, { -1, 1 }, { 1, 1 } }) do -- inside corners
      if inside[K(x + d[1], y)] and inside[K(x, y + d[2])] and not inside[K(x + d[1], y + d[2])] then want = want + 1 end
    end
  end
  ok(want > 0)
  eq(GR.edgesShown, want, "one line per boundary side, one square per inside corner")
  for _, e in ipairs(GR.ReachEdges(fight, GR.marks)) do
    ok(inside[K(e.x, e.y)], "every edge belongs to a tile you can reach")
  end
  local e1, size = GR.edges[1], ns.db.settings.tileSize
  ok(e1:IsShown())
  ok((e1._GetWidth == size and e1._GetHeight == GR.REACH_EDGE_PX) or (e1._GetWidth == GR.REACH_EDGE_PX and e1._GetHeight == size),
    "a thin line one tile long")
end)

test("a tile you can't reach inside the area (an enemy) gets its corners closed", function()
  local ns = boot()
  local game, fight = intoFight(ns)
  local GR, h, K = ns.GridRenderer, ns.Combat.Hero(fight), ns.Combat.Key
  local px, py = h.x + 2, h.y -- the hole, in a 3x3 block east of you
  local reach = {}
  for y = py - 1, py + 1 do
    for x = px - 1, px + 1 do if not (x == px and y == py) then reach[K(x, y)] = true end end
  end
  local got = {}
  for _, e in ipairs(GR.ReachEdges(fight, { reach = reach })) do got[e.x .. "," .. e.y .. e.side] = true end
  for _, c in ipairs({ { -1, -1, "SE" }, { 1, -1, "SW" }, { -1, 1, "NE" }, { 1, 1, "NW" } }) do
    ok(got[(px + c[1]) .. "," .. (py + c[2]) .. c[3]], "corner " .. c[3] .. " beside the hole")
  end
  for _, s in ipairs({ { 0, -1, "S" }, { 0, 1, "N" }, { -1, 0, "E" }, { 1, 0, "W" } }) do
    ok(got[(px + s[1]) .. "," .. (py + s[2]) .. s[3]], "the side facing the hole")
  end
  local t = { ClearAllPoints = function() end, SetPoint = function(self, a, r, b, x, y) self.x, self.y = x, y end,
              SetSize = function(self, w, hh) self.w, self.h = w, hh end }
  GR.PlaceEdge(t, nil, 0, 0, "SE", 40, 2)
  eq(t.x, 38); eq(t.y, -38); eq(t.w, 2); eq(t.h, 2)
  GR.PlaceEdge(t, nil, 0, 0, "S", 40, 2)
  eq(t.x, 0); eq(t.y, -38); eq(t.w, 40); eq(t.h, 2)
end)

test("the outline's sides on your own tile are drawn on your token, over its corner patches", function()
  local ns = boot()
  local game, fight = intoFight(ns)
  local GR, h = ns.GridRenderer, ns.Combat.Hero(fight)
  local want = {}
  for _, e in ipairs(GR.ReachEdges(fight, GR.marks)) do
    if e.x == h.x and e.y == h.y then want[e.side] = true end
  end
  local c
  for i = 1, #GR.units do
    if GR.units[i]:IsShown() and GR.HeroCoversOf(GR.units[i]) and GR.units[i].unitId == h.id then c = GR.HeroCoversOf(GR.units[i]) end
  end
  ok(c, "your token has its patches")
  for _, side in ipairs({ "N", "S", "W", "E" }) do
    eq(c.edges[side]:IsShown() and true or false, want[side] and true or false, side)
  end
  -- Standing at the outline's west edge (as in a doorway): that side shows on the token.
  local real = GR.ReachEdges
  GR.ReachEdges = function(f, m)
    local list = real(f, m)
    list[#list + 1] = { x = h.x, y = h.y, side = "W" }
    return list
  end
  GR.Refresh()
  eq(c.edges.W:IsShown(), true, "west side on the token")
  eq(c.edges.W._GetWidth, GR.REACH_EDGE_PX)
  GR.ReachEdges = real
  h.moveLeft = 0
  GR.Refresh()
  for _, side in ipairs({ "N", "S", "W", "E" }) do eq(c.edges[side]:IsShown(), false, "no Move: none") end
end)

test("no Move left, or the enemy phase playing: no outline", function()
  local ns = boot()
  local game, fight = intoFight(ns)
  local GR, h = ns.GridRenderer, ns.Combat.Hero(fight)
  ok(GR.edgesShown > 0)
  h.moveLeft = 0
  GR.Refresh()
  eq(GR.edgesShown, 0, "out of Move")
  h.moveLeft = 4
  GR.Refresh()
  ok(GR.edgesShown > 0, "back")
  press("SPACE"); press("SPACE")
  eq(GR.edgesShown, 0, "hidden while the enemy phase plays")
  settle(ns)
end)

-- Bolt tracking zone (D85) and cast-time Move cost (D86) -------------------------

test("a Caster's bolt washes its whole tracking zone; the icon stays on the centre", function()
  local ns = boot()
  local game, fight = intoFight(ns)
  local C = ns.Combat
  local h = C.Hero(fight)
  local c = C.Living(fight, "enemy")[1]
  c.intent = { kind = "bolt", tile = { x = h.x, y = h.y }, target = h.id, track = 1, damage = 9 }
  local m = ns.GridRenderer.FightMarks(fight)
  ok(m.bolt[C.Key(h.x, h.y)], "centre")
  local n = 0
  for _ in pairs(m.boltZone) do n = n + 1 end
  eq(n, 9, "3x3 zone")
  ok(m.boltZone[C.Key(h.x + 1, h.y - 1)])
end)

test("Frostbolt's tooltip shows its Move cost; at 1 Move it greys out and says why", function()
  local ns = boot()
  local game, fight = intoFight(ns)
  local lines = {}
  local add = GameTooltip.AddLine
  GameTooltip.AddLine = function(self, text) lines[#lines + 1] = text end
  local btn = DreamfoldAbility1
  btn:GetScript("OnEnter")(btn)
  local all = table.concat(lines, "\n")
  ok(all:find("2 Move", 1, true), "cost line names the Move")
  ok(not all:find("Needs", 1, true), "affordable at full Move")
  local h = ns.Combat.Hero(fight)
  eq(ns.UI.blocks.you.pipMove:GetText(), "Move " .. h.moveLeft .. " > " .. (h.moveLeft - 2), "hover previews the spend")
  btn:GetScript("OnLeave")(btn)
  eq(ns.UI.blocks.you.pipMove:GetText(), "Move " .. h.moveLeft)
  h.moveLeft = 1
  ns.FightPanels.Update()
  ok(btn.icon._desaturated, "greyed")
  lines = {}
  btn:GetScript("OnEnter")(btn)
  ok(table.concat(lines, "\n"):find(ns.L.abilityNeedsMove:format(2, 1), 1, true))
  lines = {}
  DreamfoldAbility2:GetScript("OnEnter")(DreamfoldAbility2)
  ok(not table.concat(lines, "\n"):find("Move", 1, true), "Ice Lance shows no Move cost")
  GameTooltip.AddLine = add
end)

test("clicking an enemy with too little Move left refuses the Frostbolt", function()
  local ns = boot()
  local game, fight = intoFight(ns)
  crowd(ns, fight)
  local e = ns.Combat.Living(fight, "enemy")[1]
  local hp = e.hp
  ns.Combat.Hero(fight).moveLeft = 1
  ns.GridRenderer.onClick(e.x, e.y, "LeftButton")
  eq(e.hp, hp)
  ok(logHas(ns, ns.L.fightRefused.move))
end)

test("entering a fight glides the camera over to the room, no snap", function()
  local ns = boot()
  local GR = ns.GridRenderer
  ns.Explore.StartRun("fightui")
  local game = ns.Explore.GetGame()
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
          GR.Follow(true)
          local x0, y0 = GR.posX, GR.posY
          ns.Explore.Step(dir[1], dir[2])
          local tx, ty = GR.RoomCamera(game:Fight())
          if tx and (tx ~= x0 or ty ~= y0) then
            ok(GR.IsGliding(), "gliding"); eq(GR.posX, x0); eq(GR.posY, y0)
            GR.Advance(10)
            eq(GR.posX, tx); eq(GR.posY, ty)
          end
          return
        end
      end
    end
  end
end)

-- The Vault elite (session 10) -----------------------------------------------------

local function intoRoom(ns, seed, roomId)
  ns.Explore.StartRun(seed)
  local game = ns.Explore.GetGame()
  local f = game.floor
  for _, i in ipairs(wow.sortedKeys(f.doors)) do local d = f.doors[i]
    if d.room == roomId then
      local x, y = (i - 1) % f.w + 1, math.floor((i - 1) / f.w) + 1
      local r = f.rooms[roomId]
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

local function eliteRoomId(game)
  for id, r in ipairs(game.floor.rooms) do
    if r.kind == "side" and r.icon == "elite" then return id end
  end
end

test("an elite fight draws its bones, the raise mark and the Necromancer's name", function()
  local ns = boot({})
  ns.Explore.StartRun("elite4")
  local id = eliteRoomId(ns.Explore.GetGame())
  local game, fight = intoRoom(ns, "elite4", id)
  ok(fight and fight.kind == "elite", "the elite fight started")
  local necro
  for _, u in ipairs(fight.units) do if u.kind == "necromancer" then necro = u end end
  eq(ns.Fight.Name(fight, necro), "Bone Choir Necromancer")
  local m = ns.GridRenderer.FightMarks(fight)
  local bones = 0
  for _ in pairs(m.corpse) do bones = bones + 1 end
  ok(bones >= 1, "bone piles are marked")
  local i = necro.intent
  if i.kind == "raise" then
    ok(m.raise[fight.units[1] and ns.Combat.Key(i.tile.x, i.tile.y)], "the raise tile is marked")
    ok(ns.FightPanels.IntentText(fight, necro):find("raise", 1, true), "the intent says it will raise")
  end
end)

test("a raise plays out: a skeleton rises with a log line, or the raise is blocked", function()
  local ns = boot({})
  ns.Explore.StartRun("elite4")
  local id = eliteRoomId(ns.Explore.GetGame())
  local game, fight = intoRoom(ns, "elite4", id)
  local necro
  for _, u in ipairs(fight.units) do if u.kind == "necromancer" then necro = u end end
  ok(necro.intent.kind == "raise", "it opens with a raise")
  press("SPACE"); press("SPACE") -- End Turn asks again while the Action is unused (D72)
  settle(ns)
  ok(logHas(ns, "raises the dead") or logHas(ns, "the bones are covered"), "the raise is in the log")
end)

test("an Echo's copied Nova shows its route's end and the ring at its spot, with its text", function()
  local ns = boot()
  local C, T = ns.Combat, ns.Turn
  local f = C.New({ arena = { x = 2, y = 2, w = 10, h = 8 }, seed = 7,
    heroes = { { spec = "frost", x = 3, y = 5 } },
    enemies = { { kind = "echo", x = 6, y = 5 }, { kind = "brute", x = 11, y = 9 } } })
  ok(C.Use(f, nil, "frostnova"))
  T.EndTurn(f)
  local e = f.units[2]
  e.x, e.y = 6, 5; ns.AI.Announce(f, {})
  local i = e.intent
  eq(i.kind, "area")
  local m = ns.GridRenderer.FightMarks(f)
  ok(m.ends[C.Key(i.dest.x, i.dest.y)], "where it stops")
  for _, t in ipairs(i.tiles) do eq(m.echoArea[C.Key(t.x, t.y)], "frostnova") end
  eq(next(m.echoAreaIcon), nil, "a ring has no middle line: no icon on its tiles")
  local text = ns.FightPanels.IntentBody(f, e)
  ok(text:find("Frost Nova") and text:find("marked tiles") and text:find("roots you"), text)
end)

test("an Echo's copied Cone puts the Cone icon on the shape's middle line", function()
  local ns = boot()
  local C, T = ns.Combat, ns.Turn
  local f = C.New({ arena = { x = 2, y = 2, w = 12, h = 9 }, seed = 7,
    heroes = { { spec = "frost", x = 4, y = 6, talents = { "coneofcold" } } },
    enemies = { { kind = "echo", x = 10, y = 6 }, { kind = "brute", x = 13, y = 10 } } })
  ok(C.Use(f, nil, "coneofcold", { x = 5, y = 6 }))
  T.EndTurn(f)
  local e = f.units[2]
  local m = ns.GridRenderer.FightMarks(f)
  local icons = 0
  for _ in pairs(m.echoAreaIcon) do icons = icons + 1 end
  eq(icons, 3)
  ok(ns.FightPanels.IntentBody(f, e):find("1 Chill"))
end)

test("the picked ability's how-to is the bar's instruction, not a log line (session 16)", function()
  local ns = boot()
  intoFight(ns)
  local line = ns.UI.blocks.bar.instruction
  eq(line:GetText(), "")
  press("1")
  local id = ns.Fight.targeting
  ok(id, "an ability is picked")
  local name = ns.L.abilityNames[id]
  local kind = ns.Abilities[id].target
  local want = (kind == "self" and ns.L.targetSelf or kind == "dir" and ns.L.targetAim or ns.L.targetPick):format(name)
  eq(line:GetText(), want)
  ok(not logHas(ns, want), "not in the log")
  ns.Fight.Cancel()
  eq(line:GetText(), "")
  -- In a fight, Gear sits left of the Undo Move / End Turn column.
  eq(DreamfoldEat:IsShown(), false); ok(DreamfoldGearButton:IsShown())
  eq(select(2, DreamfoldGearButton:GetPoint(1)), -(10 + 110 + 12))
end)

test("rank II tricks: charge, pounce and twin-bolt marks; intent text; rank on the kind line (B1)", function()
  local ns = boot()
  local C, T = ns.Combat, ns.Turn
  local f = C.New({ arena = { x = 2, y = 2, w = 12, h = 9 }, seed = 7, rank = 2,
    heroes = { { spec = "frost", x = 4, y = 6 } },
    enemies = { { kind = "brute", x = 7, y = 6 }, { kind = "skirmisher", x = 8, y = 10 }, { kind = "caster", x = 10, y = 6 },
                { kind = "warden", x = 13, y = 2 } } })
  local brute, skirm, caster = f.units[2], f.units[3], f.units[4]
  eq(brute.intent.kind, "charge"); eq(skirm.intent.kind, "pounce"); ok(caster.intent.tile2 ~= nil)
  local m = ns.GridRenderer.FightMarks(f)
  for _, t in ipairs(brute.intent.tiles) do ok(m.charge[C.Key(t.x, t.y)], "the charge line is marked") end
  ok(m.pounce[C.Key(skirm.intent.tile.x, skirm.intent.tile.y)], "the pounce tile is marked")
  ok(m.bolt[C.Key(caster.intent.tile2.x, caster.intent.tile2.y)], "the second bolt tile is marked")
  ok(ns.FightPanels.IntentText(f, brute):find("Charges down the marked line and hits you for"), ns.FightPanels.IntentText(f, brute))
  ok(ns.FightPanels.IntentText(f, skirm):find("Pounces onto the marked tile"))
  ok(ns.FightPanels.IntentText(f, caster):find("Bolts both marked tiles"))
  eq(ns.FightPanels.KindText(brute), ns.L.monsterKinds.brute .. " II")
  eq(#ns.FightPanels.TrickLines(brute), 1)
  eq(#ns.FightPanels.TrickLines(f.units[5]), 1, "the Warden's shot")
  local w = f.units[5]
  ok(w.intent.ranged and w.intent.range == 3, "the Warden shows its shot")
  eq(next(m.shotZone), nil, "an ordinary shot's range isn't shaded (D183)")
  ok(ns.FightPanels.IntentText(f, w):find("Will shoot") or ns.FightPanels.IntentText(f, w):find("shoot you"), ns.FightPanels.IntentText(f, w))
  local _, ev = T.EndTurn(f)
  ns.Fight.Report(f, ev)
  ok(logHas(ns, "charges!"), table.concat(ns.UI.logLines, "\n"))
end)

test("an Emerald Bloom under an enemy telegraph keeps its icon in the tile's corner (session 18)", function()
  local ns = boot()
  local game, fight = intoFight(ns)
  local GR, C = ns.GridRenderer, ns.Combat
  local a, covered, bare = fight.arena
  for y = a.y, a.y + a.h - 1 do
    for x = a.x, a.x + a.w - 1 do
      local _, kind = GR.WashAt(x, y)
      if not covered and (kind == "ends" or kind == "bolt") then covered = { x = x, y = y } end
      if not bare and kind == "reach" then bare = { x = x, y = y } end
    end
  end
  ok(covered and bare, "a telegraphed tile and a plain reachable one")
  fight.flowers = { [C.Key(covered.x, covered.y)] = true, [C.Key(bare.x, bare.y)] = true }
  GR.Refresh()
  local c = cellFor(GR, covered.x, covered.y)
  ok(c.markKind ~= "flower", "the telegraph keeps the tile"); eq(c.bloom:IsShown(), true)
  local b = cellFor(GR, bare.x, bare.y)
  eq(b.markKind, "flower"); eq(b.bloom:IsShown(), false, "no corner icon when the bloom has the tile")
  -- Under a mark with no icon of its own (a hovered threat zone), it stays full size in the middle.
  GR.marks.threat[C.Key(bare.x, bare.y)] = true
  GR.DrawFightCell(b, bare.x, bare.y)
  eq(b.markKind, "threat"); eq(b.bloom:IsShown(), false); eq(b.mark:IsShown(), true)
end)

test("every enemy portrait has a name, not just its type (session 18)", function()
  local ns = boot()
  for _, kind in ipairs({ "brute", "caster", "swarmer", "skirmisher", "warden", "echo" }) do
    for _, id in ipairs(ns.CreatureData["creature.vault." .. kind]) do
      ok(ns.L.creatureNames[id], kind .. " display " .. id .. " has a name")
    end
  end
end)

test("an enemy's shield shows on its HP bar and the target panel; the log names who shields whom (session 18)", function()
  local ns = boot()
  local game, fight = intoFight(ns)
  local GR, C, L = ns.GridRenderer, ns.Combat, ns.L
  local e = C.Living(fight, "enemy")[1]
  C.AddShield(fight, e, 5, "round")
  GR.Refresh()
  local shown = false
  for i = 1, GR.unitsShown do if GR.units[i].hpShield:IsShown() then shown = true end end
  ok(shown, "a pale strip on its HP bar")
  ns.Fight.Report(fight, { { type = "shield", unit = e.id, source = e.id, amount = 5, copy = "icebarrier" },
                           { type = "shield", unit = C.Hero(fight).id, source = C.Hero(fight).id, amount = 10 },
                           { type = "shieldLost", unit = C.Hero(fight).id } })
  local log = table.concat(ns.UI.logLines, "\n")
  ok(log:find(L.logShieldCopy:format(ns.Fight.Name(fight, e), L.abilityNames.icebarrier, 5), 1, true))
  ok(log:find(L.logShieldSelf:format(10), 1, true)); ok(log:find(L.logShieldLostYou, 1, true))
  ok(not log:find("yourself", 1, true) or log:find("You shield yourself", 1, true), "never \"<enemy> shield yourself\"")
end)

test("between fights an ability's tooltip says it's only usable in combat (session 18)", function()
  local ns = boot()
  ns.Explore.StartRun("bar")
  DreamfoldAbility1:GetScript("OnEnter")(DreamfoldAbility1)
  local found = false
  for _, l in ipairs(GameTooltip._lines) do if l == ns.L.abilityCombatOnly then found = true end end
  ok(found)
end)

test("rank III tricks: Ward and Roar intents and marks, Sunder and Hobble text, log lines (CP3)", function()
  local ns = boot()
  local C, T, L = ns.Combat, ns.Turn, ns.L
  local f = C.New({ arena = { x = 2, y = 2, w = 12, h = 9 }, seed = 7, rank = 3,
    heroes = { { spec = "frost", x = 4, y = 6 } },
    enemies = { { kind = "warden", x = 8, y = 6 }, { kind = "caster", x = 10, y = 9 }, { kind = "swarmer", x = 13, y = 10 },
                { kind = "brute", x = 4, y = 7 } } })
  local warden, caster, swarm, brute = f.units[2], f.units[3], f.units[4], f.units[5]
  swarm.hp = 1
  ns.AI.Announce(f, {})
  eq(warden.intent.kind, "roar"); eq(caster.intent.kind, "ward")
  local m = ns.GridRenderer.FightMarks(f)
  local last = warden.intent.tiles[#warden.intent.tiles]
  ok(m.pullTo[C.Key(last.x, last.y)], "where you'd land is marked")
  ok(ns.FightPanels.IntentText(f, warden):find("Roars"), ns.FightPanels.IntentText(f, warden))
  ok(ns.FightPanels.IntentText(f, caster):find("instead of attacking"), ns.FightPanels.IntentText(f, caster))
  ok(ns.FightPanels.IntentText(f, brute):find("Sunders you"), ns.FightPanels.IntentText(f, brute))
  eq(ns.FightPanels.KindText(brute), L.monsterKinds.brute .. " III")
  eq(#ns.FightPanels.TrickLines(brute), 2, "Charge and Sunder")
  local _, ev = T.EndTurn(f)
  ns.Fight.Report(f, ev)
  ns.FightPanels.UpdatePanels()
  ok(logHas(ns, "roars, pulling you"), table.concat(ns.UI.logLines, "\n"))
end)

test("the Archer: Aim and Disengage intents, the Disengage mark, inspect lines, log lines (CP3b)", function()
  local ns = boot()
  local C, T, L = ns.Combat, ns.Turn, ns.L
  local f = C.New({ arena = { x = 2, y = 2, w = 12, h = 9 }, seed = 7, rank = 3,
    heroes = { { spec = "frost", x = 4, y = 6 } },
    enemies = { { kind = "archer", x = 7, y = 6 }, { kind = "archer", x = 5, y = 6, rank = 2 } } })
  local far, near = f.units[2], f.units[3]
  eq(far.intent.kind, "aim")
  ok(ns.FightPanels.IntentText(f, far):find("Aiming"), ns.FightPanels.IntentText(f, far))
  ok(near.intent.disengage)
  ok(ns.FightPanels.IntentText(f, near):find("Jumps back"), ns.FightPanels.IntentText(f, near))
  local m = ns.GridRenderer.FightMarks(f)
  ok(m.disengageTo[C.Key(near.intent.dest.x, near.intent.dest.y)], "where it jumps is marked")
  ok(next(m.shotZone) ~= nil, "Aimed Shot's range is shaded while it aims")
  eq(ns.FightPanels.KindText(far), L.monsterKinds.archer .. " III")
  eq(#ns.FightPanels.TrickLines(far), 3, "shot, Disengage, Aimed Shot")
  local _, ev = T.EndTurn(f)
  ns.Fight.Report(f, ev)
  ok(logHas(ns, "takes aim"), table.concat(ns.UI.logLines, "\n"))
  ok(logHas(ns, "disengages"), table.concat(ns.UI.logLines, "\n"))
  ok(ns.FightPanels.IntentText(f, far):find("Aimed Shot"), ns.FightPanels.IntentText(f, far))
  ok(next(ns.GridRenderer.FightMarks(f).shotZone) ~= nil, "and on the turn it fires")
  C.Damage(f, far, 999, {}); ns.AI.Refresh(f, {})
  eq(next(ns.GridRenderer.FightMarks(f).shotZone), nil, "not for a rank II Archer's shots")
end)

test("a Split Echo wears its parent's portrait and is named for it (session 18)", function()
  local ns = boot()
  local C = ns.Combat
  local f = C.New({ arena = { x = 2, y = 2, w = 12, h = 9 }, seed = 7, rank = 3,
    heroes = { { spec = "frost", x = 4, y = 6 } }, enemies = { { kind = "echo", x = 9, y = 6 } } })
  local e = f.units[2]
  C.Damage(f, e, e.maxHp - 2, {})
  local s = f.units[3]
  eq(s.splitFrom, e.id)
  eq(ns.GridRenderer.DisplayFor(f, s), ns.GridRenderer.DisplayFor(f, e))
  eq(ns.Fight.Name(f, s), ns.Fight.Name(f, e) .. " Shard")
end)

test("debuff icons in YOU and TARGET, each with its tooltip; Move shows what Hamstring took (D184)", function()
  local ns = boot()
  local _, f = intoFight(ns)
  local C, T, FP, L = ns.Combat, ns.Turn, ns.FightPanels, ns.L
  local you, t = ns.UI.blocks.you, ns.UI.blocks.target
  local h, e = C.Hero(f), C.Living(f, "enemy")[1]
  local function shown(row)
    local s = {}
    for _, b in ipairs(row.icons) do if b:IsShown() then s[#s + 1] = b.status.id end end
    return table.concat(s, " ")
  end
  FP.selectedId = e.id
  FP.UpdatePanels()
  eq(shown(you.debuffs), ""); eq(shown(t.debuffs), "", "nothing on either")
  h.hamstrung = 1
  T.StartPlayerPhase(f, {})
  C.Sunder(f, h, 2, {})
  FP.UpdatePanels()
  eq(shown(you.debuffs), "hamstrung sundered")
  ok(FP.Statuses(f, h)[2].text:find("2 more damage"), "the number is in the tooltip")
  eq(you.pipMove:GetText(), L.pipMoveLess:format(h.moveLeft, 1))
  ok(not you.hp.text:GetText():find("Sundered"), "the icon replaces the words")
  for _, st in ipairs(FP.Statuses(f, h)) do ok(L.statusNames[st.id] and st.text and ns.Assets.Get("status." .. st.id)) end
  C.AddChill(f, h, 1, {}); FP.UpdatePanels()
  eq(shown(you.debuffs), "hamstrung sundered chill")
  eq(you.pipMove:GetText(), L.pipMoveLess:format(h.moveLeft, 2))
  C.Freeze(f, h, {}, "hobble"); FP.UpdatePanels()
  eq(shown(you.debuffs), "hamstrung sundered rooted")
  h.rootedBy = nil; FP.UpdatePanels()
  eq(shown(you.debuffs), "hamstrung sundered frozen")
  T.StartPlayerPhase(f, {})
  eq(h.hamstrungNow, nil, "Hamstring lasts one turn")
  C.AddChill(f, e, 1, {}); e.rallied = 2; FP.UpdatePanels()
  eq(shown(t.debuffs), "chill rally")
  e.tier = "elite"; FP.UpdatePanels()
  eq(shown(t.debuffs), "chill rally")
  eq(FP.Statuses(f, e)[1].text, L.foeChill:format(1, C.FreezeAt(e), 1))
  C.Freeze(f, e, {}); FP.UpdatePanels()
  eq(shown(t.debuffs), "frozen rally")
  eq(FP.Statuses(f, e)[1].text, L.unitFrozen)
  f.round = f.round + 1
  eq(FP.Statuses(f, e)[1].text, L.unitFrozenThaws, "it says when it thaws first")
end)

-- Trinkets on the bar (session 22) -------------------------------------------------

-- A fight with trinket id on the bar, the enemies next to the hero.
local function withTrinket(id, q)
  local ns = boot()
  local game, fight = intoFight(ns)
  local h = ns.Combat.Hero(fight)
  h.mods = h.mods or {}
  h.mods.trinket = { id = id, q = q or 1 }
  h.abilities[#h.abilities + 1] = id
  h.hp, h.maxHp = 500, 500
  crowd(ns, fight)
  ns.FightPanels.Update()
  return ns, fight, h, ns.Combat.Living(fight, "enemy")[1]
end

test("key T picks the trinket after the Instants; again casts one with no target", function()
  local ns, fight, h = withTrinket("wardingcharm", 2)
  local b = ns.FightPanels.trinket
  ok(b:IsShown()); ok(b.plus:IsShown()); eq(b.abilityId, "wardingcharm")
  press("T"); eq(ns.Fight.targeting, "wardingcharm")
  press("T"); eq(h.shield, 12); eq(h.instant, true)
  ns.FightPanels.Update()
  eq(b.cd:GetText(), "6"); ok(b.icon:IsDesaturated())
  ns.FightPanels.AbilityTooltip(UIParent, "wardingcharm")
  local tip = table.concat(GameTooltip._lines, "\n")
  ok(tip:find(ns.L.trinketSlot, 1, true)); ok(tip:find("12 damage", 1, true), tip)
  -- The last button still ends before Undo on the default bar.
  ns.Combat.Hero(fight).abilities = { "frostbolt", "icelance", "frostnova", "coneofcold", "blink", "wardingcharm" }
  ns.FightPanels.Update()
  local last = select(2, b:GetPoint(1))
  ok(last <= 10 + 5 * (ns.FightPanels.BUTTON + 5) + 20, "six fit close together: " .. tostring(last))
end)

test("no trinket: no button, and T does nothing", function()
  local ns = boot()
  intoFight(ns)
  eq(ns.FightPanels.trinket:IsShown(), false)
  press("T"); eq(ns.Fight.targeting, nil)
end)

test("a swap plays with both units ending in each other's place", function()
  local ns, fight, h, e = withTrinket("mirror")
  local hx, hy, ex, ey = h.x, h.y, e.x, e.y
  press("T"); ns.GridRenderer.onClick(ex, ey, "LeftButton")
  settle(ns)
  eq(h.x, ex); eq(h.y, ey); eq(e.x, hx); eq(e.y, hy)
  ok(logHas(ns, "trade places"))
end)

test("a stunned enemy says so on the board, in TARGET and in the log", function()
  local ns, fight, h, e = withTrinket("tidalcharm")
  press("T"); ns.FightHover.Set(e.x, e.y, false)
  local text = ns.FightPanels.PreviewText(fight, e)
  ok(text:find("stuns it", 1, true) and text:find(ns.L.intentStunned, 1, true), text)
  ns.GridRenderer.onClick(e.x, e.y, "LeftButton")
  settle(ns)
  ok(logHas(ns, "is stunned"))
  local found
  for _, s in ipairs(ns.FightPanels.Statuses(fight, e)) do if s.id == "stunned" then found = true end end
  ok(found, "in its statuses")
end)

test("a hit a shield takes part of shows both numbers", function()
  local ns = boot()
  eq(ns.L.floatShielded:format(-5, 7), "-5 (7 shielded)")
  eq(ns.L.floatShielded:format(-0, 12), "0 (12 shielded)")
  local _, fight = intoFight(ns)
  local beats = ns.Fight.Beats(fight, { { type = "damage", unit = 1, amount = 5, absorbed = 7 } }, ns.Fight.Snapshot(fight), false)
  local seen
  for _, b in ipairs(beats) do for _, fx in ipairs(b.fx) do if fx.kind == "hp" then seen = fx.absorbed end end end
  eq(seen, 7)
end)

-- Session 22's Reveries on screen ----------------------------------------------------

test("an extra Action shows on the pip, and End Turn asks again while it's unused", function()
  local ns = boot()
  local _, fight = intoFight(ns)
  local h = ns.Combat.Hero(fight)
  h.extraActions = 1
  ns.FightPanels.UpdatePanels()
  eq(ns.UI.blocks.you.pipAction:GetText(), ns.L.pipActions:format(2))
  h.action = true
  ns.FightPanels.UpdatePanels()
  eq(ns.UI.blocks.you.pipAction:GetText(), ns.L.pipAction)
  DreamfoldEndTurn:Click(); eq(fight.round, 1)
  h.extraActions = nil
  DreamfoldEndTurn:Click(); eq(fight.round, 2)
end)

test("a mana mote shows on its tile, in the corner under another mark", function()
  local ns = boot()
  local _, fight = intoFight(ns)
  local h = ns.Combat.Hero(fight)
  local GR = ns.GridRenderer
  fight.motes = { [ns.Combat.Key(h.x, h.y)] = true }
  GR.Refresh()
  local c = cellFor(GR, h.x, h.y)
  ok(c.markKind == "mote" or c.mote:IsShown(), tostring(c.markKind))
end)

test("a domino's leftover damage flies on to the next enemy and is logged", function()
  local ns = boot()
  local _, fight = intoFight(ns)
  crowd(ns, fight)
  local h, list = ns.Combat.Hero(fight), ns.Combat.Living(fight, "enemy")
  h.mods = h.mods or {}; h.mods.overkill, h.mods.killAction = 9, 1
  list[1].hp = 1
  press("1"); ns.GridRenderer.onClick(list[1].x, list[1].y, "LeftButton")
  settle(ns)
  ok(logHas(ns, "Falling Dominoes")); ok(logHas(ns, "another Action"))
end)
