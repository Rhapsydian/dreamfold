-- The seed-replay test (M3, §11.3): a fight is fully determined by its spec (with its seed)
-- plus the command log, so replaying the log reproduces the exact final state.

local wow = require("wow_stub")
local ns = wow.loadAddon()
local C = ns.Combat

local function spec(seed)
  return {
    arena = { x = 4, y = 3, w = 12, h = 9 }, seed = seed, blocked = { { 9, 6 } },
    heroes = { { spec = "frost", x = 5, y = 7, hp = 52 } },
    enemies = { { kind = "brute", x = 12, y = 7 }, { kind = "caster", x = 14, y = 4 },
                { kind = "swarmer", x = 13, y = 10 }, { kind = "swarmer", x = 14, y = 10 } },
  }
end

-- A simple scripted player: Frostbolt the lowest-HP enemy in reach, step back, end turn.
-- It logs every command it tries, valid or not.
local function play(fight, log)
  local guard = 0
  while fight.phase == "player" and guard < 40 do
    guard = guard + 1
    local h = C.Hero(fight)
    local target
    for _, e in ipairs(C.Living(fight, "enemy")) do
      if C.CanUse(fight, nil, "frostbolt", e.id) and (not target or e.hp < target.hp) then target = e end
    end
    local cmds = {}
    if target and target.frozen then cmds[#cmds + 1] = { op = "use", ability = "icelance", target = target.id }
    elseif target then cmds[#cmds + 1] = { op = "use", ability = "frostbolt", target = target.id } end
    cmds[#cmds + 1] = { op = "step", dx = -1, dy = guard % 2 == 0 and 1 or -1 }
    cmds[#cmds + 1] = { op = "end" }
    for _, cmd in ipairs(cmds) do
      log[#log + 1] = cmd
      C.Do(fight, cmd)
    end
  end
end

test("replaying a fight's command log reproduces the exact final state", function()
  local log = {}
  local a = C.New(spec("DF-replay-1"))
  play(a, log)
  ok(#log > 6, "a real fight was played")
  local b = C.New(spec("DF-replay-1"))
  for _, cmd in ipairs(log) do C.Do(b, cmd) end
  deepEq(b, a)
end)

test("the same spec and seed always build the same fight", function()
  deepEq(C.New(spec("x")), C.New(spec("x")))
end)

test("fight seeds differ by run, floor and room", function()
  local s = C.FightSeed("DF1", 2, 3)
  ok(s ~= C.FightSeed("DF1", 2, 2)); ok(s ~= C.FightSeed("DF1", 3, 3)); ok(s ~= C.FightSeed("DF2", 2, 3))
end)

test("replay holds through the Unraveling's seeded picks", function()
  ns.Balance.unraveling = true -- set aside in play (D156)
  local function stall()
    local s = spec("DF-replay-long")
    s.heroes[1].hp, s.heroes[1].maxHp = 2000, 2000
    return C.New(s)
  end
  local a, log = stall(), {}
  for i = 1, 14 do
    for _, cmd in ipairs({ { op = "step", dx = i % 3 - 1, dy = (i + 1) % 3 - 1 }, { op = "end" } }) do
      log[#log + 1] = cmd
      C.Do(a, cmd)
    end
  end
  ok(a.unravel and a.unravel.fired >= 6, "the Unraveling fired")
  local b = stall()
  for _, cmd in ipairs(log) do C.Do(b, cmd) end
  ns.Balance.unraveling = false
  deepEq(b, a)
end)
