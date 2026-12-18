-- The headless balance sim (Tools/sim.lua, D63) runs, and its bots finish fights.
-- A small smoke batch only; the full report is `Tools\lua\lua5.1.exe Tools\sim.lua 200`.

local Sim = loadfile("Tools/sim.lua")("lib")

test("the sim plays real fights to the end with both bots", function()
  for _, bot in ipairs({ "basic", "blind", "decent", "good" }) do
    local results = Sim.Batch(4, bot)
    eq(#results, 4)
    for i, r in ipairs(results) do
      ok(r.won ~= nil and r.rounds >= 1, bot .. " fight " .. i .. " finished")
    end
  end
end)

test("the full-run sim plays act 1 to the boss door or a death", function()
  local Run = loadfile("Tools/runsim.lua")("lib")
  for _, bot in ipairs({ "basic", "good" }) do
    for _, r in ipairs(Run.Batch(2, bot)) do
      ok(r.fights >= 1 and r.fights <= 6, bot .. " played " .. r.fights .. " fights")
      if r.door then
        eq(r.fights, 6); ok(r.rest == "rest" or r.rest == "forage" or r.rest == "temper")
      else
        ok(r.diedAt, bot .. " run ended without a death or the door")
      end
    end
  end
end)

test("an Arms bot (session 23): it shouts, hits in melee and wins its fights", function()
  Sim.spec = "arms"
  local results = Sim.Batch(4, "good")
  Sim.spec = "frost"
  local wins = 0
  for _, r in ipairs(results) do if r.won then wins = wins + 1 end end
  eq(wins, 4)
  Sim.spec = "arms"
  local f = Sim.Fight("armsbot")
  local cmds = Sim.Good(f)
  Sim.spec = "frost"
  eq(cmds[1].ability, "battleshout", "the opening first")
end)

test("the Good bot wins its smoke batch", function()
  for _, r in ipairs(Sim.Batch(4, "good")) do ok(r.won, "won in " .. r.rounds .. " rounds") end
end)

-- The Decent bot (session 10, D105): the Good bot with intent blindness on a share of turns.
test("the Decent bot at slip 0 plays exactly like the Good bot", function()
  for i = 1, 3 do
    local a = Sim.Play(Sim.Fight("sim" .. i), "good")
    local saved = Sim.slip
    Sim.slip = 0
    local b = Sim.Play(Sim.Fight("sim" .. i), "decent")
    Sim.slip = saved
    eq(b.rounds, a.rounds); eq(b.hpLost, a.hpLost); eq(b.won, a.won)
  end
end)

test("the Decent bot replays the same fight the same way", function()
  local a = Sim.Play(Sim.Fight("sim7"), "decent")
  local b = Sim.Play(Sim.Fight("sim7"), "decent")
  eq(b.rounds, a.rounds); eq(b.hpLost, a.hpLost)
end)

test("a slip turn plans without the enemy it missed, and leaves the real fight alone", function()
  local f = Sim.Fight("sim3")
  local blind
  for _ = 1, 10 do
    if #Sim.Threats(f) > 0 then
      local cmds
      cmds, blind = Sim.Decent(f, 1)
      ok(blind ~= nil, "slip 1 with a threat always slips")
      for _, u in ipairs(f.units) do ok(not u.simIgnore, "the flag never reaches the real fight") end
      local hit = false
      for _, e in ipairs(Sim.Threats(f)) do if e.id == blind then hit = true end end
      ok(hit, "the missed enemy is one that threatens you")
      break
    end
    for _, cmd in ipairs(Sim.Good(f)) do if f.phase == "player" then Sim.ns.Combat.Do(f, cmd) end end
    if f.phase == "player" then Sim.ns.Combat.Do(f, { op = "end" }) end
  end
  ok(blind, "found a turn with a threat")
end)

test("an ignored enemy sits out a cloned enemy phase", function()
  local f = Sim.Fight("sim3")
  local C = Sim.ns.Combat
  local e = C.Living(f, "enemy")[1]
  local view = C.Clone(f)
  view.units[e.id].simIgnore = true
  local plan = Sim.ns.AI.Act(view, view.units[e.id], {})
  eq(plan.kind, "idle")
end)

test("sweep overrides change a Balance number and refuse an unknown one", function()
  local b = Sim.ns.Balance
  local hp = b.monsters.brute.hp
  Sim.Set("monsters.brute.hp=99")
  eq(b.monsters.brute.hp, 99)
  Sim.Set("monsters.brute.hp=" .. hp)
  ok(not pcall(Sim.Set, "monsters.brut.hp=20"))
  ok(not pcall(Sim.Set, "monsters.brute.hpp=20"))
end)

-- Parallel batches (Tools/par.lua, session 12) ----------------------------------------

test("par: results survive the trip through a worker's output", function()
  local Par = dofile("Tools/par.lua")
  local v = { won = true, rounds = 7, hp = 0.1 + 0.2, name = 'a "b"\n', list = { 3, 1, { x = false } } }
  local back = loadstring("return " .. Par.Serialize(v))()
  eq(back.won, true); eq(back.rounds, 7); eq(back.hp, 0.1 + 0.2, "exact doubles"); eq(back.name, v.name)
  eq(back.list[3].x, false)
end)

test("par: the workers' shares cover every run once", function()
  local Par = dofile("Tools/par.lua")
  local seen = {}
  for k = 1, 3 do for _, i in ipairs(Par.Indexes(k, 3, 10)) do seen[i] = (seen[i] or 0) + 1 end end
  for i = 1, 10 do eq(seen[i], 1) end
end)

test("par: a batch split across 2 workers matches the serial one", function()
  local Sim = loadfile("Tools/sim.lua")("lib")
  local serial = Sim.Batch(2, "basic")
  Sim.Par.jobs = 2
  local okRun, split = pcall(Sim.Batch, 2, "basic")
  Sim.Par.jobs = 1
  ok(okRun, tostring(split))
  for i = 1, 2 do
    eq(split[i].won, serial[i].won); eq(split[i].rounds, serial[i].rounds); eq(split[i].hpLost, serial[i].hpLost)
  end
end)

-- The later talents (session 25): what the Good bot does with them in one turn.
local function botFight(spec, talents, enemies)
  local list = {}
  for _, e in ipairs(enemies) do list[#list + 1] = { kind = e[1], x = e[2], y = e[3] } end
  local f = Sim.ns.Combat.New({ arena = { x = 2, y = 2, w = 12, h = 9 }, seed = 11, enemies = list,
    heroes = { { spec = spec, x = 4, y = 6, hp = 70, maxHp = 70, talents = talents } } })
  for _, u in ipairs(f.units) do if u.side == "enemy" then u.hp, u.maxHp = 60, 60 end end
  return f, f.units[1]
end
local function casts(f)
  local ids = {}
  for _, c in ipairs(Sim.Good(f)) do if c.op == "use" then ids[c.ability] = c.target or true end end
  return ids
end

test("the Good bot puts a Blizzard on a group, where it catches the most", function()
  local f = botFight("frost", { "blizzard" }, { { "brute", 9, 5 }, { "brute", 9, 6 }, { "brute", 9, 7 } })
  local at = Sim.StormSpots(f, "blizzard")[1]
  eq(#Sim.ns.Combat.UnitsOn(f, Sim.ns.Combat.StormTiles(f, at.x, at.y), "enemy"), 3)
  ok(casts(f).blizzard)
end)

test("the Good bot casts Recklessness and Icy Veins with a long fight ahead, and Execute on a hurt enemy", function()
  ok(casts(botFight("arms", { "recklessness" }, { { "brute", 5, 6 }, { "brute", 5, 7 } })).recklessness)
  ok(casts(botFight("frost", { "icyveins" }, { { "brute", 8, 6 }, { "brute", 9, 7 } })).icyveins)
  local f, h = botFight("arms", { "execute" }, { { "brute", 5, 6 } })
  f.units[2].hp, h.rage = 20, 4
  ok(casts(f).execute)
end)

test("the Good bot spends Brain Freeze as its Instant, on top of its Action", function()
  local f, h = botFight("frost", { "brainfreeze" }, { { "brute", 8, 6 } })
  h.brainReady = true
  local n = 0
  for _, c in ipairs(Sim.Good(f)) do if c.op == "use" and (c.ability == "frostbolt" or c.ability == "icelance") then n = n + 1 end end
  eq(n, 2)
end)

test("every talent has a short name for the sims, and the names are real", function()
  local Run = loadfile("Tools/runsim.lua")("lib")
  for short, id in pairs(Run.SHORT) do ok(Sim.ns.Talents[id], short) end
  for id, t in pairs(Sim.ns.Talents) do if t.star then ok(Run.NAME[id], id) end end
end)
