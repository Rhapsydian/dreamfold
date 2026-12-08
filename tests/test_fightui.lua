-- Fights in the window (UI/Fight.lua, GridRenderer fight layers) against the stubbed client.

local wow = require("wow_stub")

local function boot(runDB)
  wow.install()
  DreamfoldRunDB = runDB
  local ns = wow.loadAddon()
  wow.fire("ADDON_LOADED", "Dreamfold")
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
  return ns.UI.blocks.bar.log:GetText():find(text, 1, true) ~= nil
end

local function press(key) _G[wow.bindings[key]]:Click() end

-- Starts a run and walks through fight room 2's doorway: a fight begins.
local function intoFight(ns, seed)
  ns.Explore.StartRun(seed or "fightui")
  local game = ns.Explore.GetGame()
  local f = game.floor
  for i, d in pairs(f.doors) do
    if d.room == 2 then
      local x, y = (i - 1) % f.w + 1, math.floor((i - 1) / f.w) + 1
      local r = f.rooms[2]
      for _, dir in ipairs({ { 1, 0 }, { -1, 0 }, { 0, 1 }, { 0, -1 } }) do
        local nx, ny = x + dir[1], y + dir[2]
        if nx >= r.x and ny >= r.y and nx < r.x + r.w and ny < r.y + r.h then
          game.run.player = { x = x, y = y }
          game:updateSight()
          ns.Explore.Step(dir[1], dir[2])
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
  local hp = e.hp
  ns.GridRenderer.onClick(e.x, e.y, "LeftButton")
  eq(e.hp, hp - 8); eq(ns.Combat.Hero(fight).mana, 90)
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
  eq(ns.Explore.GetGame(), nil); eq(DreamfoldRunDB.run, nil)
  ok(DreamfoldEnterButton:IsShown())
  eq(ns.UI.blocks.grid.empty:GetText(), ns.L.gridFell)
  ok(logHas(ns, ns.L.logFell))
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
