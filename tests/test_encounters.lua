-- Fight budgets in Actions to kill (session 10), on the real Balance numbers: a retune that
-- pushes a group off budget should fail here.

local wow = require("wow_stub")
local ns = wow.loadFiles({}, "Core/RNG.lua", "Data/Balance.lua", "Data/Specs/FrostMage.lua", "Data/Monsters.lua",
  "Game/MapGen.lua", "Game/Pathfinding.lua", "Game/FOV.lua", "Game/State.lua", "Game/Combat.lua", "Game/AI.lua",
  "Game/Turn.lua", "Game/Unraveling.lua")
local C, B = ns.Combat, ns.Balance

test("kill costs: Swarmer 1; Caster, Skirmisher and Echo 2; Brute and Warden 3", function()
  eq(C.KillCost("swarmer"), 1)
  for _, k in ipairs({ "caster", "skirmisher", "echo" }) do eq(C.KillCost(k), 2, k) end
  eq(C.KillCost("brute"), 3); eq(C.KillCost("warden"), 3)
end)

test("a kill cost counts the Shatter, at the enemy's own freeze threshold", function()
  local saved = B.monsters.brute.hp
  B.monsters.brute.hp = 32
  eq(C.KillCost("brute"), 3, "8 + 8 + Shatter 16")
  B.monsters.brute.hp = 33
  eq(C.KillCost("brute"), 4)
  B.monsters.brute.hp = saved
  eq(C.KillCost("necromancer"), 4, "freezes at 3: 8 + 8 + 8 + Shatter")
end)

test("Frost Nova, Shatter, Frostbolt kills a Brute exactly; plain Frostbolts take 4 (D117)", function()
  local f = C.New({ arena = { x = 1, y = 1, w = 12, h = 9 }, seed = 1,
    heroes = { { spec = "frost", x = 5, y = 5 } }, enemies = { { kind = "brute", x = 6, y = 5 } } })
  ok(C.Do(f, { op = "use", ability = "frostnova" }))
  ok(C.Do(f, { op = "end" }))
  ok(C.Do(f, { op = "use", ability = "icelance", target = 2 }))
  eq(f.units[2].hp, B.abilities.frostbolt.damage, "exactly one Frostbolt left")
  ok(C.Do(f, { op = "end" }))
  ok(C.Do(f, { op = "use", ability = "frostbolt", target = 2 }))
  eq(f.phase, "won")
  eq(math.ceil(B.monsters.brute.hp / B.abilities.frostbolt.damage), 4)
end)

test("a Warden guarding a melee enemy costs 1 more; guarding a Caster doesn't", function()
  eq(C.GroupCost({ "warden", "caster" }), 5)
  eq(C.GroupCost({ "warden", "skirmisher" }), 6)
  eq(C.GroupCost({ "warden", "caster", "swarmer" }), 6)
  eq(C.GroupCost({ "warden" }), 3)
end)

test("every normal group fits some floor's budget and a room's spots; elites fit theirs", function()
  for _, g in ipairs(ns.Encounters.normal) do
    local cost, fits = C.GroupCost(g), false
    for _, band in ipairs(B.encounters.budget) do
      if cost >= band[1] and cost <= band[2] then fits = true end
    end
    ok(fits, table.concat(g, "+") .. " costs " .. cost)
    ok(#g <= B.encounters.spots, table.concat(g, "+") .. " fits the room")
  end
  for _, g in ipairs(ns.Encounters.elite) do
    local cost = C.GroupCost(g)
    ok(cost >= B.encounters.elite[1] and cost <= B.encounters.elite[2], table.concat(g, "+") .. " costs " .. cost)
  end
end)

test("every floor has at least 5 groups, at least half of them with 3 enemies", function()
  for floorIndex = 1, B.run.floorsPerAct do
    local groups, three = ns.State.Groups(floorIndex), 0
    for _, g in ipairs(groups) do if #g >= 3 then three = three + 1 end end
    ok(#groups >= 5, "floor " .. floorIndex)
    ok(three >= #groups / 2, "floor " .. floorIndex .. ": " .. three .. " of " .. #groups)
  end
end)

test("real fights stay on their floor's budget, with nobody cut", function()
  for i = 1, 60 do
    local run = ns.State.NewRun("budget" .. i)
    run.floorIndex = (i - 1) % 3 + 1
    local game = ns.State.Load(run)
    local group = {}
    for _, e in ipairs(game:FightGroup(2)) do group[#group + 1] = e.kind end
    local cost, band = C.GroupCost(group), B.encounters.budget[run.floorIndex]
    ok(cost >= band[1] and cost <= band[2], table.concat(group, "+") .. " on floor " .. run.floorIndex)
  end
end)
