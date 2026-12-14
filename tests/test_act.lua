-- Act 1's required path between fights (Game/State.lua, M4 session 08): rations, Conjure,
-- Camp's Warm Glow shield, the act ending after floor 3 at the rest site and the boss door,
-- and ration drops rolled from the fight's seed.

local wow = require("wow_stub")
local ns = wow.loadFiles({}, "Core/RNG.lua", "Data/Balance.lua", "Data/Specs/FrostMage.lua", "Data/Monsters.lua",
  "Game/MapGen.lua", "Game/Pathfinding.lua", "Game/FOV.lua", "Game/State.lua", "Game/Combat.lua", "Game/AI.lua",
  "Game/Turn.lua", "Game/Unraveling.lua")
local C, State, B = ns.Combat, ns.State, ns.Balance

local function has(events, typ)
  for _, e in ipairs(events or {}) do if e.type == typ then return e end end
end

-- The act's flow without talent picks in the way (they're tested in test_talents.lua).
local function newGame(seed)
  local run = State.NewRun(seed or "act")
  State.SkipTalents(run)
  return State.Load(run)
end

-- Clears the floor's path fights (the M2 stub rule) and steps onto the exit.
local function takeExit(game)
  game.run.cleared[2], game.run.cleared[3] = true, true
  local e = game.floor.exit
  game.run.player = { x = e.x - 1, y = e.y }
  local _, ev = game:Step(1, 0)
  return ev
end

test("a new run starts with 2 rations, no shield, on the floor stage", function()
  local run = State.NewRun("act")
  eq(#run.rations, 2); eq(run.rations[1], "normal")
  eq(run.conjured, false); eq(run.camped, false); eq(run.shield, 0); eq(run.stage, "floor")
end)

test("rations heal a third of max HP; conjured ones half that", function()
  local run = State.NewRun("act")
  eq(State.RationHeal(run, "normal"), 20)
  eq(State.RationHeal(run, "conjured"), 10)
  eq(State.WarmGlow(run), 6)
  eq(State.RestHeal(run), 24)
end)

test("Eat heals, uses a ration, and stops at max HP", function()
  local game = newGame()
  game.run.hp = 30
  local okE, ev = game:Eat()
  ok(okE); eq(game.run.hp, 50); eq(#game.run.rations, 1); eq(has(ev, "ate").amount, 20)
  game.run.hp = 55
  okE, ev = game:Eat()
  ok(okE); eq(game.run.hp, 60, "capped at max"); eq(has(ev, "ate").amount, 5)
  local no, why = game:Eat()
  eq(no, false); eq(why, "none")
end)

test("Eat refuses at full HP and during a fight", function()
  local game = newGame()
  local no, why = game:Eat()
  eq(no, false); eq(why, "full")
  game.run.hp = 10
  game.run.fight = { phase = "player" }
  no, why = game:Eat()
  eq(no, false); eq(why, "busy")
end)

test("Conjure is a free half-strength Eat, once per act; it uses and adds no ration (D168)", function()
  local game = newGame()
  local no, why = game:Conjure()
  eq(no, false); eq(why, "full", "nothing to heal at full HP")
  game.run.hp = 30
  local okC, ev = game:Conjure()
  ok(okC); eq(has(ev, "conjured").amount, 10); eq(game.run.hp, 40)
  eq(#game.run.rations, 2, "no ration added or used")
  no, why = game:Conjure()
  eq(no, false); eq(why, "used")
  local okE = game:Eat()
  ok(okE, "and a normal ration right after"); eq(game.run.hp, 60)
end)

test("a save holding an old conjured ration gets Conjure back instead (D168)", function()
  local run = State.NewRun("old")
  run.rations, run.conjured = { "normal", "conjured" }, true
  State.FillRunDefaults(run)
  eq(table.concat(run.rations, ","), "normal"); eq(run.conjured, false)
end)

test("Camp gives a Warm Glow shield, once per floor", function()
  local game = newGame()
  local okC, ev = game:Camp()
  ok(okC); eq(has(ev, "camped").shield, 6); eq(game.run.shield, 6)
  local no, why = game:Camp()
  eq(no, false); eq(why, "used")
end)

test("Camp refuses inside an uncleared fight room", function()
  local game = newGame()
  local r = game.floor.rooms[2]
  game.run.player = { x = r.x + 1, y = r.y + 1 }
  local no, why = game:Camp()
  eq(no, false); eq(why, "notClear")
  game.run.cleared[2] = true
  ok((game:Camp()), "fine once it's cleared")
end)

test("the shield goes into the next fight, soaks damage first, then is gone", function()
  local game = newGame()
  game:Camp()
  game.realFights = true
  local f = game:StartFight(2)
  eq(game.run.shield, 0, "spent on this fight")
  local h = C.Hero(f)
  eq(h.shield, 6)
  local ev = {}
  C.Damage(f, h, 9, ev)
  eq(h.shield, 0); eq(h.hp, 57); eq(ev[1].amount, 3); eq(ev[1].absorbed, 6)
  C.Damage(f, h, 4, ev)
  eq(h.hp, 53); eq(ev[2].absorbed, nil)
end)

test("a hero with no Camp has no shield", function()
  local game = newGame()
  game.realFights = true
  local f = game:StartFight(2)
  eq(C.Hero(f).shield, 0)
end)

test("taking an exit resets Camp for the new floor", function()
  local game = newGame()
  game:Camp()
  local ev = takeExit(game)
  ok(has(ev, "floor")); eq(game.run.floorIndex, 2); eq(game.run.camped, false)
end)

test("after floor 3 the exit leads to the rest site, not floor 4", function()
  local game = newGame()
  takeExit(game); takeExit(game)
  eq(game.run.floorIndex, 3)
  local ev = takeExit(game)
  ok(has(ev, "restSite")); eq(game.run.stage, "rest"); eq(game.run.floorIndex, 3)
  local moved = game:Step(-1, 0)
  eq(moved, false, "no walking at the rest site")
  local no, why = game:Camp()
  eq(no, false); eq(why, "stage")
end)

test("Rest heals 40% and opens the boss door", function()
  local game = newGame()
  game.run.stage = "rest"
  game.run.hp = 20
  local okR, ev = game:RestChoice("rest")
  ok(okR); eq(game.run.hp, 44); eq(has(ev, "rested").amount, 24)
  ok(has(ev, "bossDoor")); eq(game.run.stage, "bossDoor")
  local no = game:RestChoice("rest")
  eq(no, false, "only once")
end)

test("Forage adds a ration, or nothing at the cap", function()
  local game = newGame()
  game.run.stage = "rest"
  local _, ev = game:RestChoice("forage")
  eq(#game.run.rations, 3); eq(has(ev, "foraged").full, false)
  local g2 = newGame("full")
  g2.run.rations = { "normal", "normal", "normal" }
  g2.run.stage = "rest"
  _, ev = g2:RestChoice("forage")
  eq(#g2.run.rations, 3); eq(has(ev, "foraged").full, true)
end)

test("rations and Conjure still work at the boss door", function()
  local game = newGame()
  game.run.stage = "bossDoor"
  game.run.hp = 30
  ok(game:Eat()); ok(game:Conjure())
end)

test("ration drops come from the fight's own seed, and respect the cap", function()
  local saved = B.run.rationDrop
  B.run.rationDrop = 0.5
  local function winRoom2(seed)
    local game = newGame(seed)
    game.realFights = true
    local f = game:StartFight(2)
    for _, e in ipairs(C.Living(f, "enemy")) do e.hp, e.dead = 0, true end
    f.phase = "won"
    local ev = {}
    game:EndFight(ev)
    return has(ev, "rationFound"), game
  end
  local drops = 0
  for i = 1, 20 do
    local a = winRoom2("drop" .. i)
    local b = winRoom2("drop" .. i)
    eq(a ~= nil, b ~= nil, "same seed, same roll")
    if a then drops = drops + 1 end
  end
  ok(drops > 2 and drops < 18, "about half drop, got " .. drops)
  B.run.rationDrop = 0
  local none = winRoom2("drop1")
  eq(none, nil, "no drops at 0")
  B.run.rationDrop = saved
end)

test("an old saved run gains the act fields when loaded", function()
  local run = { seed = "old", floorIndex = 2, explored = {}, cleared = {}, spec = "frost", hp = 40,
                rngState = ns.RNG.new("old"):state() }
  local game = State.Load(run)
  eq(#game.run.rations, 2); eq(game.run.stage, "floor"); eq(game.run.shield, 0)
end)

-- Elite fights (session 10, D107) ----------------------------------------------

local function eliteRoom(game)
  for id, r in ipairs(game.floor.rooms) do
    if r.kind == "side" and r.icon == "elite" then return id, r end
  end
end

-- Puts the hero on a doorway of the room and steps inside.
local function enter(game, roomId)
  local f, r = game.floor, game.floor.rooms[roomId]
  local doors = {}
  for i, d in pairs(f.doors) do if d.room == roomId then doors[#doors + 1] = i end end
  table.sort(doors)
  for _, i in ipairs(doors) do
    local x, y = (i - 1) % f.w + 1, math.floor((i - 1) / f.w) + 1
    for _, dir in ipairs({ { 1, 0 }, { -1, 0 }, { 0, 1 }, { 0, -1 } }) do
      local nx, ny = x + dir[1], y + dir[2]
      if nx >= r.x and ny >= r.y and nx < r.x + r.w and ny < r.y + r.h then
        game.run.player = { x = x, y = y }
        return game:Step(dir[1], dir[2])
      end
    end
  end
end

test("an elite side room has 2 spots and its bone pile; fight rooms have bone piles too", function()
  local game = newGame("elite4")
  local id, r = eliteRoom(game)
  ok(id, "elite4 has an elite side room on floor 1")
  eq(#r.spots, 2); eq(#r.corpses, B.monsters.necromancer.corpses)
  ok(#game.floor.rooms[3].corpses >= 1, "path fight rooms carry bone piles for a gatekeeper")
end)

test("entering an elite side room starts an elite fight: Necromancer, Skirmisher, a bone pile", function()
  local game = newGame("elite4")
  game.realFights = true
  local id, r = eliteRoom(game)
  local _, ev = enter(game, id)
  ok(has(ev, "fightStart"), "the fight starts on the threshold")
  local f = game:Fight()
  eq(f.kind, "elite")
  local kinds = {}
  for _, u in ipairs(C.Living(f, "enemy")) do kinds[u.kind] = u end
  ok(kinds.necromancer and kinds.skirmisher, "the elite group")
  eq(kinds.necromancer.tier, "elite")
  local n = 0
  for _ in pairs(f.corpses) do n = n + 1 end
  eq(n, #r.corpses)
end)

test("winning an elite gives +1 ration and the relic placeholder; the exit rule is unchanged", function()
  local game = newGame("elite4")
  game.realFights = true
  local id = eliteRoom(game)
  enter(game, id)
  local before = #game.run.rations
  local f = game:Fight()
  local ev = {}
  for _, u in ipairs(C.Living(f, "enemy")) do C.Damage(f, u, 999, ev) end
  game:EndFight(ev)
  ok(has(ev, "relicPlaceholder"), "relic placeholder")
  ok(has(ev, "rationFound"), "ration event")
  eq(#game.run.rations, before + 1)
  ok(game.run.cleared[id], "the elite room is cleared")
  ok(not game:ExitOpen(), "the exit still needs both path fights")
end)

test("the last floor's second path fight is the elite gatekeeper; earlier ones aren't", function()
  local game = newGame("gate")
  ok(not game:IsElite(3), "floor 1 room 3 is a normal fight")
  ok(not game:IsElite(2), "room 2 is never the gatekeeper")
  game.run.floorIndex = B.run.floorsPerAct
  game:enterFloor(true)
  ok(game:IsElite(3), "floor 3 room 3 is the gatekeeper")
  local kinds = {}
  for _, e in ipairs(game:FightGroup(3)) do kinds[e.kind] = true end
  ok(kinds.necromancer, "it holds the elite group")
end)
