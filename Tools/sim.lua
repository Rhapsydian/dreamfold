-- Headless balance sim (D63). Plays seeded fights with no client, under the bundled Lua 5.1:
--   Tools\lua\lua5.1.exe Tools\sim.lua [fights=200] [bot=both|basic|blind|decent|good|all] [slip=0.5] [elite|boss] [boss: starting HP] [jobs=<n>]
-- Faster: Tools\luajit\luajit.exe in place of lua5.1.exe (3-4x, the same reports; built from
-- source, not committed). Batches split across worker processes (Tools/par.lua).
-- Run from the repository root. Fights come from real generated floors (room 2 of floors 1-3 in turn
-- for seeds sim1..simN), entered from a doorway at full HP, exactly as State starts them.
--
-- Two bots, both playing only through Combat.Do and judging only through the game's own
-- Combat.Preview (one judgement):
--   Basic  Ice Lance anything Frozen, else Frostbolt the weakest enemy in reach, else walk
--          toward the nearest, stopping where Frostbolt's Move cost (D86) still lets it cast
--          if it can. Never dodges.
--   Good   searches every Move tile x every Action (move before or after it), scores each by
--          previewing the whole enemy phase, then tries adding Blink.
--   Decent the Good bot ignoring every intent on half its turns (D105, Sim.Decent).
--   Blind  the Good bot ignoring every intent on every turn: tactics without reading.
--
-- Targets (D56, D62): the Good bot clears normal fights in 3-5 rounds, losing about 15-25%
-- HP; the Basic bot should still clear act 1 fights.
-- Sweeps: the DREAMFOLD_SET environment variable overrides Balance numbers for one process
-- (both sims), e.g. DREAMFOLD_SET="freezeAt=3,monsters.brute.hp=28".
-- Loaded with loadfile(...)("lib") it returns the bots and helpers instead of running.

local mode = ...
package.path = "tests/?.lua;" .. package.path
local write = io.write
local wow = require("wow_stub")
local ns = wow.loadFiles({}, "Core/RNG.lua", "Data/Balance.lua", "Data/Items.lua", "Data/Specs/FrostMage.lua", "Data/Specs/ArmsWarrior.lua", "Data/Monsters.lua",
  "Game/MapGen.lua", "Game/Pathfinding.lua", "Game/FOV.lua", "Game/State.lua", "Game/Economy.lua", "Game/Combat.lua", "Game/AI.lua",
  "Game/Turn.lua", "Game/Unraveling.lua", "Game/Boss.lua", "Game/Heart.lua")
local C = ns.Combat

local Par = dofile("Tools/par.lua")
local Sim = { ns = ns, Par = Par }

-- Overrides existing Balance numbers from "path.to.key=number,..."; an unknown path is an error,
-- so a typo can't pass as a sweep result. bossHp.<spec>.<boss kind> starts empty, so its entries
-- are made (a boss kind is still checked against Monsters).
function Sim.Set(spec)
  for path, value in spec:gmatch("([^=,%s]+)=([^,%s]+)") do
    local t, key = ns.Balance, nil
    local make = path:match("^bossHp%.[^.]+%.([^.]+)$")
    assert(not make or ns.Monsters[make], "no boss: " .. path)
    for part in path:gmatch("[^.]+") do
      part = tonumber(part) or part -- phaseAt.2
      if key then t = t[key] end
      key = part
      if make and type(t) == "table" and t[key] == nil then t[key] = key == make and 1 or {} end
      assert(type(t) == "table" and t[key] ~= nil, "no Balance number: " .. path)
    end
    if type(t[key]) == "string" and ns.Monsters[t[key]] then -- a kind of add: adds.kinds.1=archer
      assert(ns.Monsters[value], "no monster: " .. path .. "=" .. value)
      t[key] = value
    else
      assert(type(t[key]) == "number" and tonumber(value), "not a number: " .. path .. "=" .. value)
      t[key] = tonumber(value)
    end
  end
end
local overrides = os.getenv("DREAMFOLD_SET")
if overrides then
  Sim.Set(overrides)
  write("Balance overrides: " .. overrides .. "\n")
end

---------------------------------------------------------------------------
-- Fights
---------------------------------------------------------------------------

-- A fight from a real floor (1 by default): the run's seed, room 2, entered through its first
-- doorway.
function Sim.Fight(seed, hp, floorIndex)
  local run = ns.State.NewRun(seed, { spec = Sim.spec })
  if hp then run.hp = hp end
  run.floorIndex = floorIndex or run.floorIndex
  ns.State.SkipTalents(run) -- talentless fights; runsim picks talents
  local game = ns.State.Load(run)
  game.realFights = true
  return Sim.Enter(game, 2), game
end

-- Steps into room roomId from its first doorway; returns the fight that starts.
function Sim.Enter(game, roomId)
  local f = game.floor
  local doors = {}
  for i, d in pairs(f.doors) do if d.room == roomId then doors[#doors + 1] = i end end
  table.sort(doors)
  local r = f.rooms[roomId]
  for _, i in ipairs(doors) do
    local x, y = (i - 1) % f.w + 1, math.floor((i - 1) / f.w) + 1
    for _, dir in ipairs({ { 1, 0 }, { -1, 0 }, { 0, 1 }, { 0, -1 } }) do
      local nx, ny = x + dir[1], y + dir[2]
      if nx >= r.x and ny >= r.y and nx < r.x + r.w and ny < r.y + r.h then
        game.run.player = { x = x, y = y }
        game:Step(dir[1], dir[2])
        return game:Fight()
      end
    end
  end
end

---------------------------------------------------------------------------
-- Bots: each returns the command list for one player phase, given the fight.
---------------------------------------------------------------------------

local function inReach(f, id)
  local best
  for _, e in ipairs(C.Living(f, "enemy")) do
    local ab = e.frozen and "icelance" or "frostbolt"
    if C.CanUse(f, nil, ab, e.id) and (not best or e.frozen or e.hp < best.hp) then
      if not (best and best.frozen and not e.frozen) then best = e end
    end
  end
  return best
end

function Sim.Basic(f)
  local cmds = {}
  local target = inReach(f, nil)
  if not target then
    local h, near = C.Hero(f), nil
    for _, e in ipairs(C.Living(f, "enemy")) do
      if not near or C.DistTo(e, h.x, h.y) < C.DistTo(near, h.x, h.y) then near = e end
    end
    local fb = ns.Balance.abilities.frostbolt
    local spare = h.moveLeft - (fb.moveCost or 0)
    local best, bestCast
    for _, t in ipairs(ns.AI.Reachable(f, h, C.WalkLeft(h))) do
      local d = C.DistTo(near, t.x, t.y)
      if not best or d < best.d then best = { x = t.x, y = t.y, d = d } end
      -- Closest tile that still leaves Move to Frostbolt someone from it.
      if t.steps <= spare then
        for _, e in ipairs(C.Living(f, "enemy")) do
          if C.CanReach(f, t.x, t.y, e, fb.range)
            and (not bestCast or d < bestCast.d) then bestCast = { x = t.x, y = t.y, d = d } end
        end
      end
    end
    best = bestCast or best
    if best and (best.x ~= h.x or best.y ~= h.y) then cmds[#cmds + 1] = { op = "move", x = best.x, y = best.y } end
  end
  return cmds, function(after) -- second pass once the move is applied
    local t = inReach(after, nil)
    if t then return { { op = "use", ability = t.frozen and "icelance" or "frostbolt", target = t.id } } end
    return {}
  end
end

-- What a turn of Icy Veins or Recklessness still to come is worth to the Good bot, in its score's
-- points (10 a point of damage).
Sim.BUFF = { veins = 20, reckless = 30 }

-- Scores a fight state after a whole round (your phase and the enemy phase).
local function score(before, after)
  local h0, h1 = C.Hero(before), C.Hero(after)
  if after.phase == "won" then return 1e6 - (h0.hp - h1.hp) * 100 end
  if after.phase == "lost" then return -1e6 end
  local s = 0
  for _, e in ipairs(before.units) do
    if e.side == "enemy" and not e.dead then
      local a = after.units[e.id]
      s = s + (e.hp - a.hp) * 10
      if a.dead then s = s + 60 end
      if a.frozen then s = s + 12 end
      s = s + (a.chill or 0) * 3
    end
  end
  s = s - (h0.hp - h1.hp) * 14
  -- Enemies that joined this round (a Necromancer's raise, an Unraveling echo) count
  -- against the plan, so standing on a marked corpse to block a raise is worth something.
  for id = #before.units + 1, #after.units do
    if not after.units[id].dead then s = s - 40 end
  end
  -- Next round's threat, from the intents the enemies just announced.
  for _, e in ipairs(C.Living(after, "enemy")) do
    local i = e.intent
    if i and i.kind == "attack" then s = s - (i.damage or 0) * 6 end
    -- Tracked bolts (D85) cost about 2 Move to dodge, which competes with Frostbolt (D86).
    -- So does walking clear of a Vanish (D119).
    if i and (i.kind == "bolt" or i.kind == "vanish" or i.kind == "burst" or i.kind == "wave") then s = s - i.damage * (i.tile3 and 5 or i.tile2 and 4 or 3) end
    -- A rank II charge or pounce (B1) is dodged like a bolt: by getting out of its reach.
    if i and (i.kind == "charge" or i.kind == "pounce") and i.hit then s = s - i.damage * 3 end
    s = s - C.DistTo(e, h1.x, h1.y) * 0.5 -- fights end faster up close
  end
  if h1.mana then s = s + h1.mana / h1.maxMana * 10 end -- a full pool is worth one damage
  -- Arms (session 23): Rage is Mortal Strike's fuel, and a lit Overpower or a waiting Victory
  -- Rush is a free hit or heal next turn.
  if h1.rage then s = s + h1.rage * 1.5 end
  if h1.litUntil then s = s + 6 end
  if h1.rushUntil then s = s + 4 end
  -- The later talents (session 25): charges held, a bleed still to tick, and what outlasts the round
  -- the bot looks ahead: a storm's strikes to come and a buff's turns. A buff counts only for the
  -- turns there's still HP to spend it on, so it isn't cast to finish a fight that's over.
  if h1.fingersReady then s = s + 8 end
  if h1.brainReady then s = s + 6 end
  local left = 0
  for _, e in ipairs(C.Living(after, "enemy")) do
    left = left + e.hp
    if e.wounds then s = s + e.wounds.left * 8 end
  end
  for _, storm in ipairs(after.storms or {}) do s = s + storm.left * 40 end
  local turns = left / 20
  s = s + math.min(turns, C.BuffLeft(after, h1, "veinsUntil")) * Sim.BUFF.veins
  s = s + math.min(turns, C.BuffLeft(after, h1, "recklessUntil")) * Sim.BUFF.reckless
  if h1.mods and h1.mods.trinket and h1.mods.trinket.id == "hourglass" then -- only this one makes it matter
    for id, n in pairs(h1.cd) do if not ns.Abilities[id].trinket then s = s - n * 4 end end
  end
  return s
end

-- Applies cmds to a quiet clone; nil if any fails.
local function run(f, cmds)
  local c = C.Clone(f)
  c.quiet = true
  for _, cmd in ipairs(cmds) do
    if not C.Do(c, cmd) then return nil end
  end
  return c
end

-- The hero's Actions worth searching, from its bar by delivery (session 12), so a new ability
-- needs no bot code: unaimed areas that hit someone, then bolts per enemy in bar order, then
-- aimed areas per aim that hits someone. (The old kit keeps its old search order.)
local function actions(f)
  local list = { false }
  local h = C.Hero(f)
  local bar = (h.abilities and #h.abilities > 0) and h.abilities or ns.Specs[h.kind].abilities
  local function act(id, kind)
    local ab = ns.Abilities[id]
    return ab.slot == "action" and ab.delivery == kind
  end
  for _, id in ipairs(bar) do
    if act(id, "area") and not C.SHAPES[ns.Abilities[id].shape].aimed and C.CanUse(f, nil, id)
      and #C.AreaVictims(f, h, id) > 0 then
      list[#list + 1] = { op = "use", ability = id }
    end
  end
  for _, e in ipairs(C.Living(f, "enemy")) do
    for _, id in ipairs(bar) do
      if (act(id, "bolt") or act(id, "melee")) and C.CanUse(f, nil, id, e.id) then -- melee: Arms (session 23)
        list[#list + 1] = { op = "use", ability = id, target = e.id }
      end
    end
  end
  for _, id in ipairs(bar) do
    if act(id, "area") and C.SHAPES[ns.Abilities[id].shape].aimed then
      for _, d in ipairs(C.AIMS) do
        local aim = { x = h.x + d[1], y = h.y + d[2] }
        if C.CanUse(f, nil, id, aim) and #C.AreaVictims(f, h, id, aim) > 0 then
          list[#list + 1] = { op = "use", ability = id, target = aim }
        end
      end
    end
  end
  for _, id in ipairs(bar) do
    if act(id, "storm") and C.Ready(f, nil, id) then
      for _, at in ipairs(Sim.StormSpots(f, id)) do list[#list + 1] = { op = "use", ability = id, target = at } end
    end
  end
  return list
end

-- Where a storm (Blizzard) is worth trying: the middles that catch the most enemies, at most 3.
function Sim.StormSpots(f, id)
  local spots, seen = {}, {}
  for _, e in ipairs(C.Living(f, "enemy")) do
    for y = e.y - 1, e.y + (e.size or 1) do
      for x = e.x - 1, e.x + (e.size or 1) do
        local k = C.Key(x, y)
        if not seen[k] and C.CanUse(f, nil, id, { x = x, y = y }) then
          seen[k] = true
          spots[#spots + 1] = { x = x, y = y, hit = #C.UnitsOn(f, C.StormTiles(f, x, y), "enemy"), n = #spots }
        end
      end
    end
  end
  table.sort(spots, function(a, b) if a.hit ~= b.hit then return a.hit > b.hit end return a.n < b.n end)
  local out = {}
  for i = 1, math.min(3, #spots) do out[i] = { x = spots[i].x, y = spots[i].y } end
  return out
end

-- The Instants cast on an enemy (Charge, Overpower: Arms, session 23) usable now, as commands.
local function enemyInstants(f)
  local list, h = {}, C.Hero(f)
  local bar = (h.abilities and #h.abilities > 0) and h.abilities or ns.Specs[h.kind].abilities
  for _, id in ipairs(bar) do
    local ab = ns.Abilities[id]
    if C.SlotOf(h, id) == "instant" and ab.target == "enemy" and not ab.trinket then -- Brain Freeze's Frostbolt too
      for _, e in ipairs(C.Living(f, "enemy")) do
        if C.CanUse(f, nil, id, e.id) then list[#list + 1] = { op = "use", ability = id, target = e.id } end
      end
    end
  end
  return list
end

function Sim.Good(f)
  local h = C.Hero(f)
  -- An opening ability (Battle Shout, D221): always, first, while it can be used.
  local opening = ns.Abilities.battleshout
  if h.shoutReady and opening and C.CanUse(f, nil, "battleshout") then
    local cmd = { op = "use", ability = "battleshout" }
    local shouted = run(f, { cmd })
    if shouted then
      local rest = Sim.Good(shouted)
      table.insert(rest, 1, cmd)
      return rest
    end
  end
  local best, bestScore
  local consider
  -- A buff that changes the whole turn (Icy Veins, Recklessness): cast it first, then plan again.
  local function buffFirst()
    for _, id in ipairs({ "icyveins", "recklessness" }) do
      if C.HasAbility(h, id) and ns.Abilities[id] and C.CanUse(f, nil, id) then
        local cmd = { op = "use", ability = id }
        local on = run(f, { cmd })
        if on then consider({ cmd, unpack(Sim.Good(on)) }) end
      end
    end
  end
  function consider(cmds, price)
    local c = run(f, cmds)
    if not c then return end
    local done = c.phase ~= "player" and c or run(c, { { op = "end" } })
    if not done then return end
    local s = score(f, done) - (price or 0)
    if not bestScore or s > bestScore then best, bestScore = cmds, s end
  end
  local tiles = ns.AI.Reachable(f, h, C.WalkLeft(h))
  -- Move, then act.
  for _, t in ipairs(tiles) do
    local mv = (t.steps > 0) and { op = "move", x = t.x, y = t.y } or nil
    local moved = mv and run(f, { mv }) or f
    if moved then
      for _, a in ipairs(actions(moved)) do
        local cmds = {}
        if mv then cmds[#cmds + 1] = mv end
        if a then cmds[#cmds + 1] = a end
        consider(cmds)
      end
    end
  end
  -- Act, then move (D80: the Move budget splits around the Action).
  for _, a in ipairs(actions(f)) do
    if a then
      local acted = run(f, { a })
      if acted and acted.phase == "player" then
        for _, t in ipairs(ns.AI.Reachable(acted, C.Hero(acted), C.WalkLeft(C.Hero(acted)))) do
          if t.steps > 0 then consider({ a, { op = "move", x = t.x, y = t.y } }) end
        end
      end
    end
  end
  -- Atiesh (D207): Blink first, then the spell it makes free and casts twice.
  if h.mods and h.mods.empower then
    local b = ns.Balance.abilities.blink.range
    for y = h.y - b, h.y + b do
      for x = h.x - b, h.x + b do
        local cmd = { op = "use", ability = "blink", target = { x = x, y = y } }
        local blinked = C.CanUse(f, nil, "blink", cmd.target) and run(f, { cmd })
        for _, a in ipairs(blinked and actions(blinked) or {}) do if a then consider({ cmd, a }) end end
      end
    end
  end
  -- An extra Action (Lucid Instant, D206; the Pocket Watch), from where the plan ends or a tile it can still reach.
  local first = run(f, best or {})
  if first and first.phase == "player" and (C.Hero(first).extraActions or 0) > 0 then
    local plan = best or {}
    for _, t in ipairs(ns.AI.Reachable(first, C.Hero(first), C.WalkLeft(C.Hero(first)))) do
      local mv = (t.steps > 0) and { op = "move", x = t.x, y = t.y } or nil
      local moved = mv and run(first, { mv }) or first
      for _, a in ipairs(moved and actions(moved) or {}) do
        if a then
          local cmds = {}
          for i, c in ipairs(plan) do cmds[i] = c end
          if mv then cmds[#cmds + 1] = mv end
          cmds[#cmds + 1] = a
          consider(cmds)
        end
      end
    end
  end
  -- An Instant on an enemy first (Charge in, Overpower), then an Action from there, maybe after a move.
  for _, ic in ipairs(enemyInstants(f)) do
    local after1 = run(f, { ic })
    if after1 and after1.phase == "player" then
      consider({ ic })
      for _, a in ipairs(actions(after1)) do if a then consider({ ic, a }) end end
      if ic.ability ~= "charge" then
        for _, t in ipairs(ns.AI.Reachable(after1, C.Hero(after1), C.WalkLeft(C.Hero(after1)))) do
          if t.steps > 0 then
            local mv = { op = "move", x = t.x, y = t.y }
            local moved = run(after1, { mv })
            for _, a in ipairs(moved and actions(moved) or {}) do if a then consider({ ic, mv, a }) end end
          end
        end
      end
    end
  end
  -- Or one on top of the best plan (Overpower after the Action's kill).
  do
    local plan = best or {}
    local at = run(f, plan)
    if at and at.phase == "player" then
      for _, ic in ipairs(enemyInstants(at)) do
        local cmds = {}
        for i, c in ipairs(plan) do cmds[i] = c end
        cmds[#cmds + 1] = ic
        consider(cmds)
      end
    end
  end
  -- Then Blink, if it helps.
  local base = best or {}
  local after = run(f, base)
  if after and after.phase == "player" then
    local ah = C.Hero(after)
    local b = ns.Abilities.blink and C.HasAbility(ah, "blink") and ns.Balance.abilities.blink.range or -1
    for y = ah.y - b, ah.y + b do
      for x = ah.x - b, ah.x + b do
        local cmd = { op = "use", ability = "blink", target = { x = x, y = y } }
        if C.CanUse(after, nil, "blink", cmd.target) then
          local cmds = {}
          for i, c in ipairs(base) do cmds[i] = c end
          cmds[#cmds + 1] = cmd
          consider(cmds)
        end
      end
    end
  end
  -- Then any Instant cast on yourself (Ice Barrier, session 12) on top of the best plan. Its
  -- shield is only worth the HP it saves this round, so it waits for a round that hurts.
  local plan = best or {}
  local final = run(f, plan)
  if final and final.phase == "player" then
    local fh = C.Hero(final)
    local bar = (fh.abilities and #fh.abilities > 0) and fh.abilities or ns.Specs[fh.kind].abilities
    for _, id in ipairs(bar) do
      local ab = ns.Abilities[id]
      if ab.slot == "instant" and ab.delivery == "self" and not ab.trinket and not ab.noCopy and C.CanUse(final, nil, id) then
        local cmds = {}
        for i, c in ipairs(plan) do cmds[i] = c end
        cmds[#cmds + 1] = { op = "use", ability = id }
        consider(cmds)
        consider({ { op = "use", ability = id }, unpack(plan) }) -- or first (Sweeping Strikes before the hit)
      end
    end
  end
  buffFirst()
  -- The trinket (D204) on top of the plan from before Blink, as both take the Instant: last, or
  -- before moving and acting. It has a price, so it isn't spent on next to nothing: a
  -- once-a-fight one the most.
  local trinket = h.mods and h.mods.trinket and h.mods.trinket.id
  if trinket then
    local price = ns.Balance.abilities[trinket].once and 60 or (trinket == "manaruby" or trinket == "diamondflask") and 2 or 15 -- Mana scores low: a full pool is worth 10
    local function with(cmd, first)
      local cmds = first and { cmd } or {}
      for _, c in ipairs(base) do cmds[#cmds + 1] = c end
      if not first then cmds[#cmds + 1] = cmd end
      consider(cmds, price)
    end
    for i, at in ipairs({ f, after or false }) do
      if at and at.phase == "player" then
        if ns.Abilities[trinket].target == "enemy" then
          for _, e in ipairs(C.Living(at, "enemy")) do
            if C.CanUse(at, nil, trinket, e.id) then with({ op = "use", ability = trinket, target = e.id }, i == 1) end
          end
        elseif C.CanUse(at, nil, trinket) then with({ op = "use", ability = trinket }, i == 1) end
      end
    end
  end
  return best or {}
end

-- Decent and Blind (session 10, D105): the Good bot with intent blindness. On a slip turn
-- (chance slip) it plans as if enemies sat out the enemy phase (AI.Act honours u.simIgnore,
-- set on a scoring clone only), then plays that plan for real. blind "all" misses every
-- intent that turn; "one" misses one enemy that threatens you. The slip roll has its own RNG
-- from the fight's state and round, so it never touches fight.rng and a seed still replays.
--   Decent  slip 50%, blind all: reads the board every other turn (clears ~99%, D105)
--   Blind   slip 100%, blind all: perfect tactics, never reads an intent (~37%)
Sim.slip = 0.5
Sim.blind = "all"

function Sim.Threats(f)
  local h, list = C.Hero(f), {}
  for _, e in ipairs(C.Living(f, "enemy")) do
    local i = e.intent
    local trick = (i and (i.kind == "charge" or i.kind == "pounce")) and i.hit
    if i and (i.kind == "attack" or i.kind == "bolt" or i.kind == "vanish" or i.kind == "burst" or i.kind == "wave" or trick) and i.target == h.id and (i.damage or 0) > 0 then
      list[#list + 1] = e
    end
  end
  return list
end

function Sim.Decent(f, slip, mode)
  slip, mode = slip or Sim.slip, mode or Sim.blind
  local r = ns.RNG.new(("%d/%d/%d/slip"):format(f.rng[1], f.rng[2], f.round))
  if not r:chance(slip) then return Sim.Good(f), nil end
  local threats = Sim.Threats(f)
  local missesChimes = mode == "all" and f.chimes ~= nil -- the boss's marked lanes (D118)
  if #threats == 0 and not missesChimes then return Sim.Good(f), nil end
  local blind = #threats > 0 and r:pick(threats) or ns.Boss.Find(f)
  local view = C.Clone(f)
  if mode == "all" then
    for _, e in ipairs(C.Living(view, "enemy")) do e.simIgnore = true end
    view.chimes = nil
  else
    view.units[blind.id].simIgnore = true
  end
  ns.AI.Refresh(view, {})
  return Sim.Good(view), blind.id
end

-- One player phase's commands for the searching bots.
function Sim.Commands(f, botName)
  if botName == "decent" then return (Sim.Decent(f)) end
  if botName == "blind" then return (Sim.Decent(f, 1, "all")) end
  return Sim.Good(f)
end

---------------------------------------------------------------------------
-- Playing and reporting
---------------------------------------------------------------------------

-- An elite fight (D107): the act's gatekeeper, room 3 on the last floor of the run seeded
-- by `seed`, entered through its first doorway at full HP, exactly as State starts it.
function Sim.EliteFight(seed, hp)
  local run = ns.State.NewRun(seed, { spec = Sim.spec })
  if hp then run.hp = hp end
  run.floorIndex = ns.Balance.run.floorsPerAct
  ns.State.SkipTalents(run) -- the fight sim is talentless (runsim picks them)
  local game = ns.State.Load(run)
  game.realFights = true
  return Sim.Enter(game, 3), game
end

-- The act boss (D121), entered from his antechamber with `hp` (full HP if not given).
function Sim.BossFight(seed, hp)
  local run = ns.State.NewRun(seed, { spec = Sim.spec })
  if hp then run.hp = hp end
  run.floorIndex, run.stage = ns.Balance.run.floorsPerAct, "bossDoor"
  ns.State.SkipTalents(run) -- the boss as tuned in session 11: no talents (runsim picks them)
  local game = ns.State.Load(run)
  game.realFights = true
  assert(game:EnterBoss())
  return Sim.Enter(game, 2), game
end

-- Plays one fight to the end. Returns a result table.
function Sim.Play(f, botName)
  local startHp = C.Hero(f).hp
  local group, cost = {}, nil
  for _, e in ipairs(C.Living(f, "enemy")) do group[#group + 1] = e.kind end
  table.sort(group)
  cost = C.GroupCost(group)
  -- The Frost combo: enemies frozen by Chill and by Frost Nova, and Shatters.
  local combo = { chill = 0, nova = 0, shatter = 0 }
  local function send(cmd)
    local done, events = C.Do(f, cmd)
    if not done or cmd.op ~= "use" then return end
    for _, e in ipairs(events) do
      if e.type == "shatter" then combo.shatter = combo.shatter + 1
      elseif e.type == "frozen" then
        local freezes = false -- a freeze effect (Frost Nova) rather than Chill building up
        for _, eff in ipairs(ns.Abilities[cmd.ability].effects or {}) do freezes = freezes or eff == "freeze" end
        local by = freezes and "nova" or "chill"
        combo[by] = combo[by] + 1
      end
    end
  end
  while f.phase == "player" and f.round <= 30 do
    if botName == "basic" then
      local cmds, after = Sim.Basic(f)
      for _, cmd in ipairs(cmds) do send(cmd) end
      if f.phase == "player" then for _, cmd in ipairs(after(f)) do send(cmd) end end
    else
      for _, cmd in ipairs(Sim.Commands(f, botName)) do
        if f.phase == "player" then send(cmd) end
      end
    end
    if f.phase == "player" then C.Do(f, { op = "end" }) end
  end
  local h, bossPhase = C.Hero(f), nil
  for _, u in ipairs(f.units) do if ns.Boss.Is(u) then bossPhase = u.phase end end
  return { won = f.phase == "won", rounds = f.round, hpLost = startHp - h.hp, maxHp = h.maxHp, bossPhase = bossPhase,
           unravel = f.unravel and f.unravel.fired or 0, combo = combo, cost = cost, group = table.concat(group, "+") }
end

local function pct(n, d) return d > 0 and math.floor(n / d * 100 + 0.5) or 0 end

Sim.band = { 3, 5 } -- the rounds target (D56): normal 3-5, elite 6-8 (D116)

function Sim.Report(results, label)
  local n, wins, rounds, lost, unrav, inTarget = #results, 0, {}, 0, 0, 0
  local groups = {}
  local chill, nova, shatter, shattered = 0, 0, 0, 0
  for _, r in ipairs(results) do
    chill, nova, shatter = chill + r.combo.chill, nova + r.combo.nova, shatter + r.combo.shatter
    if r.combo.shatter > 0 then shattered = shattered + 1 end
    if r.won then
      wins = wins + 1
      rounds[#rounds + 1] = r.rounds
      lost = lost + r.hpLost / r.maxHp
      if r.rounds >= Sim.band[1] and r.rounds <= Sim.band[2] then inTarget = inTarget + 1 end
    end
    if r.unravel > 0 then unrav = unrav + 1 end
    local g = groups[r.group] or { cost = r.cost, n = 0, rounds = 0, lost = 0, wins = 0 }
    groups[r.group] = g
    g.n = g.n + 1
    if r.won then g.wins = g.wins + 1; g.rounds = g.rounds + r.rounds; g.lost = g.lost + r.hpLost / r.maxHp end
  end
  table.sort(rounds)
  local mean = 0
  for _, x in ipairs(rounds) do mean = mean + x end
  mean = #rounds > 0 and mean / #rounds or 0
  write(("%s bot, %d fights\n"):format(label, n))
  write(("  win rate        %d%%\n"):format(pct(wins, n)))
  if #rounds > 0 then
    write(("  rounds          mean %.1f, median %d, p90 %d  (in %d-%d: %d%%)\n"):format(mean,
      rounds[math.ceil(#rounds / 2)], rounds[math.ceil(#rounds * 0.9)], Sim.band[1], Sim.band[2],
      pct(inTarget, wins)))
    write(("  HP lost (wins)  mean %d%% of max\n"):format(pct(lost, wins)))
  end
  if results[1] and results[1].bossPhase then
    local died = { 0, 0, 0 }
    for _, r in ipairs(results) do if not r.won then died[r.bossPhase] = died[r.bossPhase] + 1 end end
    write(("  losses by phase 1:%d 2:%d 3:%d\n"):format(died[1], died[2], died[3]))
  end
  write(("  Unraveling      fired in %d%% of fights\n"):format(pct(unrav, n)))
  write(("  Frost combo     per fight: %.2f Chill freezes, %.2f Nova freezes, %.2f Shatters  (Shatter in %d%% of fights)\n")
    :format(chill / n, nova / n, shatter / n, pct(shattered, n)))
  local names = {}
  for k in pairs(groups) do names[#names + 1] = k end
  table.sort(names)
  for _, k in ipairs(names) do
    local g = groups[k]
    write(("    %-26s cost %d  n=%-3d win %3d%%  rounds %.1f  HP lost %d%%\n"):format(k, g.cost, g.n, pct(g.wins, g.n),
      g.wins > 0 and g.rounds / g.wins or 0, g.wins > 0 and pct(g.lost, g.wins) or 0))
  end
  return { wins = wins, n = n, mean = mean, lost = wins > 0 and lost / wins or 0, inTarget = inTarget }
end

-- kind: nil for normal fights, "elite" or "boss"; hp: the hero's HP going in (boss only).
-- Fight i of a batch (seed "sim" .. i).
function Sim.PlayOne(i, botName, kind, hp)
  local f
  if kind == "boss" then f = Sim.BossFight("sim" .. i, hp)
  elseif kind == "elite" then f = Sim.EliteFight("sim" .. i)
  else f = Sim.Fight("sim" .. i, nil, (i - 1) % ns.Balance.run.floorsPerAct + 1) end
  return Sim.Play(f, botName)
end

-- n fights, split across worker processes (Tools/par.lua) from the command line.
function Sim.Batch(n, botName, kind, hp)
  return Par.Batch(n, function(i) return Sim.PlayOne(i, botName, kind, hp) end, "Tools/sim.lua",
    { botName, kind or "", hp or "", Sim.slip, Sim.blind, Sim.spec or "frost" })
end

-- The tuning targets (D56, D62 as read in session 04, D83): rounds come from the Good bot;
-- HP loss is a band between the bots, since a skilled human sits between them.
function Sim.Targets(basic, good)
  local checks = {}
  local function check(name, pass) checks[#checks + 1] = { name = name, pass = pass } end
  if good then
    check("Good bot wins every fight", good.wins == good.n)
    check("Good bot: 80%+ of fights in 3-5 rounds", good.wins > 0 and good.inTarget / good.wins >= 0.8)
    check("Good bot loses at most 25% HP", good.lost <= 0.25)
  end
  if basic then
    check("Basic bot wins 95%+", basic.wins / basic.n >= 0.95)
    check("Basic bot loses at most 50% HP", basic.lost <= 0.50)
  end
  return checks
end

-- spec=<id> anywhere on the command line: whose fights (session 23; Frost if not given).
Sim.spec = "frost"
function Sim.TakeSpec(argv)
  for i = #(argv or {}), 1, -1 do
    local s = argv[i]:match("^spec=(%a+)$")
    if s then assert(ns.Specs[s], "no spec " .. s); Sim.spec = s; table.remove(argv, i) end
  end
end

if mode == "lib" then return Sim end

if arg and arg[1] == "__worker" then -- a worker's share of one batch (Par.Batch)
  local k, jobs, n, botName, kind, hp, slip, blind, spec = unpack(arg, 2)
  Sim.slip, Sim.blind, Sim.spec = tonumber(slip), blind, spec
  kind = kind ~= "" and kind or nil
  Par.Worker(k, jobs, n, function(i) return Sim.PlayOne(i, botName, kind, tonumber(hp)) end)
end
Par.TakeArg(arg)
Sim.TakeSpec(arg)

local n = tonumber(arg and arg[1]) or 200
local which = arg and arg[2] or "both"
Sim.slip = tonumber(arg and arg[3]) or Sim.slip
local kind = arg and (arg[4] == "elite" or arg[4] == "boss") and arg[4] or nil
local hp = tonumber(arg and arg[5])
if kind == "elite" then Sim.band = { 6, 8 } end -- D116
if kind == "boss" then Sim.band = { 8, 12 } end -- D56
local t0, w0 = os.clock(), os.time()
local function elapsed()
  return Par.jobs > 1 and os.difftime(os.time(), w0) or math.floor(os.clock() - t0 + 0.5)
end
local basic, good
local function wants(bot)
  if which == "all" then return true end
  if which == "both" then return bot == "basic" or bot == "good" end
  return which == bot
end
if wants("basic") then basic = Sim.Report(Sim.Batch(n, "basic", kind, hp), "Basic") end
if wants("blind") then Sim.Report(Sim.Batch(n, "blind", kind, hp), "Blind") end
if wants("decent") then
  Sim.Report(Sim.Batch(n, "decent", kind, hp), ("Decent (slip %d%%)"):format(math.floor(Sim.slip * 100 + 0.5)))
end
if wants("good") then good = Sim.Report(Sim.Batch(n, "good", kind, hp), "Good") end
if kind then -- elite and boss numbers are a report; the run targets (runsim) are the pass or fail
  write(("(%d s)\n"):format(elapsed()))
  os.exit(0)
end
local failed = 0
write("Targets\n")
for _, c in ipairs(Sim.Targets(basic, good)) do
  write(("  %s  %s\n"):format(c.pass and "PASS" or "FAIL", c.name))
  if not c.pass then failed = failed + 1 end
end
write(("(%d s)\n"):format(elapsed()))
os.exit(failed == 0 and 0 or 1)
