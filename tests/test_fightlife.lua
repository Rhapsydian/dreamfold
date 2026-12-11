-- A fight's life inside a run (Game/State.lua): start at the threshold, win or lose, HP
-- carry-over, and saving mid-fight. M3 CP3.

local wow = require("wow_stub")
local ns = wow.loadFiles({}, "Core/RNG.lua", "Data/Balance.lua", "Data/Specs/FrostMage.lua", "Data/Monsters.lua",
  "Game/MapGen.lua", "Game/Pathfinding.lua", "Game/FOV.lua", "Game/State.lua", "Game/Combat.lua", "Game/AI.lua",
  "Game/Turn.lua", "Game/Unraveling.lua")
local C, State = ns.Combat, ns.State

-- A run whose player stands on fight room 2's doorway; returns game and the step inside.
local function atDoor(seed, hp)
  local run = State.NewRun(seed or "life")
  if hp then run.hp = hp end
  local game = State.Load(run)
  game.realFights = true
  local f = game.floor
  for _, i in ipairs(wow.sortedKeys(f.doors)) do local d = f.doors[i]
    if d.room == 2 then
      local x, y = (i - 1) % f.w + 1, math.floor((i - 1) / f.w) + 1
      local r = f.rooms[2]
      for _, dir in ipairs(ns.Pathfinding.DIRS) do
        local nx, ny = x + dir[1], y + dir[2]
        if nx >= r.x and ny >= r.y and nx < r.x + r.w and ny < r.y + r.h and dir[1] * dir[2] == 0 then
          run.player = { x = x, y = y }
          return game, dir[1], dir[2]
        end
      end
    end
  end
  error("no door")
end

local function has(events, typ)
  for _, e in ipairs(events) do if e.type == typ then return e end end
end

-- A blunt bot: Ice Lance the Frozen, else Frostbolt the weakest in reach, else walk at the
-- nearest; then end the turn. Plays through State:FightCommand only.
local function bot(game, maxRounds)
  local all = {}
  local function send(cmd)
    local _, ev = game:FightCommand(cmd)
    if type(ev) == "table" then for _, e in ipairs(ev) do all[#all + 1] = e end end
  end
  for _ = 1, maxRounds or 30 do
    local f = game:Fight()
    if not f then break end
    local h = C.Hero(f)
    local target
    for _, e in ipairs(C.Living(f, "enemy")) do
      if C.CanUse(f, nil, "frostbolt", e.id) and (not target or e.hp < target.hp) then target = e end
    end
    if not target then
      local near = C.Living(f, "enemy")[1]
      for _, x in ipairs(ns.AI.Reachable(f, h, h.moveLeft)) do
        if C.Dist(x.x, x.y, near.x, near.y) < C.Dist(h.x, h.y, near.x, near.y) then
          send({ op = "move", x = x.x, y = x.y }); break
        end
      end
      for _, e in ipairs(C.Living(game:Fight() or f, "enemy")) do
        if C.CanUse(f, nil, "frostbolt", e.id) then target = e end
      end
    end
    if target and game:Fight() then
      send({ op = "use", ability = target.frozen and "icelance" or "frostbolt", target = target.id })
    end
    if game:Fight() then send({ op = "end" }) end
  end
  return all
end

test("crossing a fight room's threshold starts a real fight there", function()
  local game, dx, dy = atDoor("life", 50)
  local _, ev = game:Step(dx, dy)
  ok(has(ev, "fightStart"))
  local f = game:Fight()
  ok(f, "run.fight is set"); eq(f.room, 2); eq(f.kind, "normal")
  local n = #C.Living(f, "enemy")
  ok(n >= 2 and n <= 3, "2-3 enemies, got " .. n)
  local h = C.Hero(f)
  eq(h.hp, 50); eq(h.ceiling, 50); eq(h.maxHp, 60)
  eq(h.x, game.run.player.x); eq(h.y, game.run.player.y)
  for _, e in ipairs(C.Living(f, "enemy")) do
    local spot = false
    for _, s in ipairs(game.floor.rooms[2].spots) do if s.x == e.x and s.y == e.y then spot = true end end
    ok(spot, "enemies stand on the room's spots")
  end
end)

test("you can't walk the floor during a fight", function()
  local game, dx, dy = atDoor()
  game:Step(dx, dy)
  local okStep = game:Step(dx, dy)
  ok(not okStep)
end)

test("the same room always holds the same group", function()
  local g1, dx, dy = atDoor("same")
  g1:Step(dx, dy)
  local g2, dx2, dy2 = atDoor("same")
  g2:Step(dx2, dy2)
  deepEq(g2:Fight(), g1:Fight())
end)

test("winning clears the room, keeps the HP you ended on and moves you there", function()
  local game, dx, dy = atDoor("win")
  game:Step(dx, dy)
  for _, e in ipairs(C.Living(game:Fight(), "enemy")) do e.hp = 1 end
  local ev = bot(game)
  ok(has(ev, "fightWon"), "won")
  eq(game:Fight(), nil)
  ok(game.run.cleared[2])
  ok(game.run.hp > 0 and game.run.hp <= 60)
  local okStep = game:Step(dx, dy) or game:Step(-dx, -dy)
  ok(okStep, "walking again")
end)

test("HP lost in a fight carries over to the next (D20)", function()
  local game, dx, dy = atDoor("carry", 40)
  game:Step(dx, dy)
  local f = game:Fight()
  C.Damage(f, C.Hero(f), 12, {})
  for _, e in ipairs(C.Living(f, "enemy")) do e.hp = 1 end
  bot(game)
  ok(game.run.hp <= 28, "at most 28, got " .. game.run.hp)
end)

test("dying ends the run", function()
  local game, dx, dy = atDoor("die", 1)
  game:Step(dx, dy)
  local f = game:Fight()
  for _, e in ipairs(C.Living(f, "enemy")) do e.hp = 999 end
  local ev = bot(game, 40)
  ok(has(ev, "runLost"), "lost")
  ok(game.run.dead); eq(game.run.hp, 0); eq(game:Fight(), nil)
  ok(not game:Step(1, 0), "a dead run doesn't walk")
end)

-- SavedVariables can hold only plain values: write the run as Lua source and read it back.
local function serialize(v)
  if type(v) == "table" then
    local parts = {}
    for k, x in pairs(v) do
      local kk = type(k) == "string" and ("[%q]"):format(k) or ("[" .. tostring(k) .. "]")
      parts[#parts + 1] = kk .. "=" .. serialize(x)
    end
    return "{" .. table.concat(parts, ",") .. "}"
  elseif type(v) == "string" then
    return ("%q"):format(v)
  elseif type(v) == "number" or type(v) == "boolean" then
    return tostring(v)
  end
  error("not saveable: " .. type(v))
end

test("a fight saved mid-way resumes exactly where it was", function()
  local game, dx, dy = atDoor("resume", 60)
  game:Step(dx, dy)
  bot(game, 2) -- two rounds in
  ok(game:Fight(), "still fighting")
  local saved = loadstring("return " .. serialize(game.run))()
  local resumed = State.Load(saved)
  resumed.realFights = true
  deepEq(resumed.run, game.run)
  bot(game, 3); bot(resumed, 3)
  deepEq(resumed.run, game.run)
end)

test("M2 runs gain spec and HP when the run DB migrates to version 2", function()
  local all = wow.loadFiles({}, "Core/RNG.lua", "Data/Balance.lua", "Game/MapGen.lua", "Game/State.lua")
  all.onLoad, all.Print, all.L = {}, function() end, {}
  wow.loadFiles(all, "Core/Save.lua")
  local db = all.Save.Upgrade({ schemaVersion = 1, run = { seed = "old", floorIndex = 2 } },
    all.Save.migrations.DreamfoldRunDB, all.Save.defaults.DreamfoldRunDB)
  eq(db.schemaVersion, #all.Save.migrations.DreamfoldRunDB); eq(db.run.spec, "frost"); eq(db.run.hp, 60)
end)
