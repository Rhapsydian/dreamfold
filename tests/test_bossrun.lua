-- The act 1 boss in a run (session 11): his floor, the door, the fight, winning, saves, sims.

local wow = require("wow_stub")
local ns = wow.loadFiles({}, "Core/RNG.lua", "Data/Balance.lua", "Data/Specs/FrostMage.lua", "Data/Monsters.lua",
  "Game/MapGen.lua", "Game/Pathfinding.lua", "Game/FOV.lua", "Game/State.lua", "Game/Combat.lua", "Game/AI.lua",
  "Game/Turn.lua", "Game/Unraveling.lua", "Game/Boss.lua", "Game/Heart.lua")
local C, State, T = ns.Combat, ns.State, ns.MapGen.T

local function has(events, typ)
  for _, e in ipairs(events or {}) do if e.type == typ then return e end end
end

-- A run standing at the boss door.
local function atDoor(seed)
  local run = State.NewRun(seed or "boss")
  run.floorIndex, run.stage = 3, "bossDoor"
  State.SkipTalents(run) -- talents have their own tests (test_talents.lua)
  local game = State.Load(run)
  game.realFights = true
  return game
end

-- Walks from the antechamber into the hall; returns the events of the last step.
local function walkIn(game)
  for _ = 1, 20 do
    local moved, events = game:Step(1, 0)
    ok(moved)
    if game:Fight() then return events end
  end
end

test("the boss floor: an antechamber, a doorway, a 13x9 hall within the screen's limit, no exit", function()
  local f = ns.MapGen.BossFloor()
  eq(#f.rooms, 2); eq(f.rooms[1].kind, "entry"); eq(f.rooms[2].kind, "boss")
  local hall = f.rooms[2]
  eq(hall.w, 13); eq(hall.h, 9); ok(hall.w <= 15 and hall.h <= 11, "D67")
  eq(f.exit, nil)
  for _, code in ipairs(f.tiles) do ok(code ~= T.EXIT) end
  local s = hall.spots[1]
  for y = s.y, s.y + 1 do for x = s.x, s.x + 1 do eq(f.tiles[f.index(x, y)], T.FLOOR) end end
  for x = 1, f.w do eq(f.tiles[f.index(x, 1)], T.VOID); eq(f.tiles[f.index(x, f.h)], T.VOID) end
end)

test("Enter works only at the boss door, and puts you in the antechamber", function()
  local game = State.Load(State.NewRun("early"))
  local no, why = game:EnterBoss()
  eq(no, false); eq(why, "stage")
  game = atDoor()
  local done, ev = game:EnterBoss()
  ok(done); ok(has(ev, "bossFloor")); eq(game.run.stage, "boss")
  eq(game.run.player.x, game.floor.entry.x); eq(game.floor.roomAt[game:index(game.run.player.x, game.run.player.y)], 1)
  eq(game:EnterBoss(), false, "only once")
end)

test("in the antechamber you can eat and Camp, even after Camping on floor 3, and he waits in the hall", function()
  local game = atDoor()
  game.run.camped = true
  game:EnterBoss()
  game.run.hp = 20
  ok(game:Eat())
  ok((game:Camp()), "the boss floor is a floor of its own")
  local no, why = game:Camp()
  eq(no, false); eq(why, "used")
  local list = game:Enemies()
  eq(#list, 1); eq(list[1].kind, "moroes")
end)

test("crossing into the hall starts the boss fight, with your HP and him where you saw him", function()
  local game = atDoor()
  game:EnterBoss()
  game.run.hp = 41
  local seen = game:Enemies()[1]
  ok(has(walkIn(game), "fightStart"))
  local f = game:Fight()
  eq(f.kind, "boss"); eq(C.Hero(f).hp, 41)
  eq(f.units[2].kind, "moroes"); eq(f.units[2].tier, "boss"); eq(f.units[2].size, 2)
  eq(f.units[2].x, seen.x); eq(f.units[2].y, seen.y)
end)

-- Beats the boss of the run's current act with one Frostbolt; returns the events.
local function slay(game)
  game:EnterBoss(); walkIn(game)
  game:Fight().units[2].hp = 1
  C.Hero(game:Fight()).x = game:Fight().units[2].x - 3
  local done, ev = game:FightCommand({ op = "use", ability = "frostbolt", target = 2 })
  ok(done)
  return ev
end

test("beating him in act 1 ends the act (B1): stage 'actDone', with no drops, until NextAct", function()
  local game = atDoor()
  local rations = #game.run.rations
  local ev = slay(game)
  local won = has(ev, "actWon")
  eq(won.rounds, 1); eq(won.act, 1); eq(won.final, false)
  eq(game.run.stage, "actDone"); eq(game.run.bossRounds, 1)
  eq(game:Fight(), nil); eq(#game.run.rations, rations)
  eq(game:Step(1, 0), false, "nowhere to go but on")
end)

test("NextAct: act 2's floor 1 at full HP; Conjure is ready again (D160)", function()
  local game = atDoor()
  game.run.hp = 5
  ok(game:Conjure())
  game.run.camped = true
  eq(select(2, game:NextAct()), "stage", "not before the Heart falls")
  slay(game)
  game.run.hp = 5
  local okNext, ev = game:NextAct()
  ok(okNext); eq(has(ev, "actStart").act, 2)
  local run = game.run
  eq(run.act, 2); eq(run.floorIndex, 1); eq(run.stage, "floor")
  eq(run.hp, State.MaxHp(run)); eq(run.conjured, false); eq(run.camped, false); eq(run.bossRounds, nil)
  eq(run.player.x, game.floor.entry.x); eq(run.player.y, game.floor.entry.y)
  eq(select(2, game:NextAct()), "stage", "once")
end)

test("the last act's Heart wins the run: stage 'won'", function()
  local game = atDoor()
  game.run.act = 3
  local won = has(slay(game), "actWon")
  eq(won.act, 3); eq(won.final, true); eq(game.run.stage, "won")
  eq(select(2, game:NextAct()), "stage")
end)

test("act 1 keeps its seeds; acts 2 and 3 get their own floors and fights", function()
  local a1 = State.Load(State.NewRun("acts"))
  eq(State.FloorKey(a1.run), 1); eq(a1:FightSeed(2), C.FightSeed("acts", 1, 2))
  local run2 = State.NewRun("acts"); run2.act = 2
  local a2 = State.Load(run2)
  eq(State.FloorKey(run2), "a2f1"); ok(a2:FightSeed(2) ~= a1:FightSeed(2))
  eq(State.RunFloor(run2), 4)
  local door = atDoor("acts"); door:EnterBoss()
  eq(door:FightSeed(2), C.FightSeed("acts", "boss", 2))
  local door2 = atDoor("acts"); door2.run.act = 2; door2:EnterBoss()
  eq(door2:FightSeed(2), C.FightSeed("acts", "a2boss", 2))
end)

test("a save from before B1 has no act: it loads in act 1", function()
  local run = State.NewRun("old"); run.act = nil
  local game = State.Load(run)
  eq(game.run.act, 1)
end)

test("dying to him ends the run like any other death", function()
  local game = atDoor()
  game:EnterBoss(); walkIn(game)
  C.Hero(game:Fight()).hp = 1
  local lost
  for _ = 1, 20 do
    if not game:Fight() then break end
    local _, ev = game:FightCommand({ op = "end" })
    lost = lost or has(ev, "runLost")
  end
  ok(lost); ok(game.run.dead); eq(game.run.stage, "boss")
end)

test("a run saved at the door, in the antechamber, mid-fight or after the win loads back", function()
  local game = atDoor()
  local function reload()
    local g = State.Load(C.Clone(game.run))
    g.realFights = true
    eq(g.run.stage, game.run.stage); eq(g.floor.w, game.floor.w)
    eq(g.run.player.x, game.run.player.x)
    return g
  end
  reload()
  game:EnterBoss(); game:Step(1, 0); game = reload()
  walkIn(game)
  for _ = 1, 3 do game:FightCommand({ op = "end" }) end
  local copy = reload()
  deepEq(copy:Fight(), game:Fight())
  game:FightCommand({ op = "end" }); copy:FightCommand({ op = "end" })
  deepEq(copy:Fight(), game:Fight(), "and plays on the same")
  game.run.fight, game.run.stage = nil, "won"
  reload()
end)

test("his fight has its own seed, not the last floor's room 2", function()
  local game = atDoor()
  local path = game:FightSeed(2)
  game:EnterBoss()
  ok(game:FightSeed(2) ~= path)
end)

-- The sims --------------------------------------------------------------------

local Sim = loadfile("Tools/sim.lua")("lib")

test("every bot plays the boss fight to an end, from the HP it's given", function()
  eq(Sim.ns.Combat.Hero(Sim.BossFight("sim1", 33)).hp, 33)
  for _, bot in ipairs({ "basic", "blind", "decent", "good" }) do
    local r = Sim.Batch(1, bot, "boss")[1]
    ok(r.bossPhase >= 1 and r.bossPhase <= 3); ok(r.rounds >= 1 and r.rounds <= 31)
  end
end)

test("a marked Vanish is a threat a bot can miss; a slip misses the chimes too", function()
  local f = Sim.BossFight("sim1")
  Sim.ns.Combat.Do(f, { op = "end" })
  eq(f.units[2].intent.kind, "vanish"); eq(#Sim.Threats(f), 1)
  -- In phase 3 with only a chime threatening, Blind stays put where Good steps off the lane.
  local h = Sim.ns.Combat.Hero(f)
  f.units[2].phase, f.units[2].lock, f.units[2].vanishNext = 3, nil, nil
  f.units[2].frozen, f.units[2].frozenRound = true, f.round
  f.chimes = { { axis = "col", at = h.x } }
  Sim.ns.AI.Refresh(f, {})
  eq(#Sim.Threats(f), 0)
  local _, missed = Sim.Decent(f, 1, "all")
  eq(missed, 2, "a slip, even with no enemy threatening")
  eq(#f.chimes, 1, "the real fight keeps its marks")
  local c = Sim.ns.Combat.Clone(f)
  for _, cmd in ipairs(Sim.Good(c)) do Sim.ns.Combat.Do(c, cmd) end
  ok(Sim.ns.Combat.Hero(c).x ~= h.x, "Good reads the lane and leaves it")
end)

test("the full-run sim fights the boss after the door", function()
  local Run = loadfile("Tools/runsim.lua")("lib")
  local r = Run.Play("run1", "good")
  ok(r.door); ok(r.boss); ok(r.bossHp >= r.hp)
  local b = Run.BossStats({ r })
  eq(b.n, 1); eq(b.wins + b.died[1] + b.died[2] + b.died[3], 1)
end)
