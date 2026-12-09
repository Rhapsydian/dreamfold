-- Headless balance sim (D63). Plays seeded fights with no client, under the bundled Lua 5.1:
--   Tools\lua\lua5.1.exe Tools\sim.lua [fights=200] [bot=both|basic|blind|decent|good|all] [slip=0.5] [elite]
-- Run from the repository root. Fights come from real generated floors (room 2 of floor 1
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
-- Loaded with loadfile(...)("lib") it returns the bots and helpers instead of running.

local mode = ...
package.path = "tests/?.lua;" .. package.path
local write = io.write
local wow = require("wow_stub")
local ns = wow.loadFiles({}, "Core/RNG.lua", "Data/Balance.lua", "Data/Specs/FrostMage.lua", "Data/Monsters.lua",
  "Game/MapGen.lua", "Game/Pathfinding.lua", "Game/FOV.lua", "Game/State.lua", "Game/Combat.lua", "Game/AI.lua",
  "Game/Turn.lua", "Game/Unraveling.lua")
local C = ns.Combat

local Sim = { ns = ns }

---------------------------------------------------------------------------
-- Fights
---------------------------------------------------------------------------

-- A fight from a real floor: the run's seed, room 2, entered through its first doorway.
function Sim.Fight(seed, hp)
  local run = ns.State.NewRun(seed)
  if hp then run.hp = hp end
  local game = ns.State.Load(run)
  game.realFights = true
  local f = game.floor
  local doors = {}
  for i, d in pairs(f.doors) do if d.room == 2 then doors[#doors + 1] = i end end
  table.sort(doors)
  local r = f.rooms[2]
  for _, i in ipairs(doors) do
    local x, y = (i - 1) % f.w + 1, math.floor((i - 1) / f.w) + 1
    for _, dir in ipairs({ { 1, 0 }, { -1, 0 }, { 0, 1 }, { 0, -1 } }) do
      local nx, ny = x + dir[1], y + dir[2]
      if nx >= r.x and ny >= r.y and nx < r.x + r.w and ny < r.y + r.h then
        run.player = { x = x, y = y }
        game:Step(dir[1], dir[2])
        return game:Fight(), game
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
      if not near or C.Dist(h.x, h.y, e.x, e.y) < C.Dist(h.x, h.y, near.x, near.y) then near = e end
    end
    local fb = ns.Balance.abilities.frostbolt
    local spare = h.moveLeft - (fb.moveCost or 0)
    local best, bestCast
    for _, t in ipairs(ns.AI.Reachable(f, h, h.moveLeft)) do
      local d = C.Dist(t.x, t.y, near.x, near.y)
      if not best or d < best.d then best = { x = t.x, y = t.y, d = d } end
      -- Closest tile that still leaves Move to Frostbolt someone from it.
      if t.steps <= spare then
        for _, e in ipairs(C.Living(f, "enemy")) do
          if C.Dist(t.x, t.y, e.x, e.y) <= fb.range and C.LOS(f, t.x, t.y, e.x, e.y)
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
    if i and i.kind == "attack" then s = s - i.damage * 6 end
    -- Tracked bolts (D85) cost about 2 Move to dodge, which competes with Frostbolt (D86).
    if i and i.kind == "bolt" then s = s - i.damage * 3 end
    s = s - C.Dist(e.x, e.y, h1.x, h1.y) * 0.5 -- fights end faster up close
  end
  s = s + h1.mana * 0.1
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

local function actions(f)
  local list = { false }
  local h = C.Hero(f)
  if C.CanUse(f, nil, "frostnova") then
    for _, e in ipairs(C.Living(f, "enemy")) do
      if C.Dist(h.x, h.y, e.x, e.y) == 1 then list[#list + 1] = { op = "use", ability = "frostnova" }; break end
    end
  end
  for _, e in ipairs(C.Living(f, "enemy")) do
    for _, ab in ipairs({ "frostbolt", "icelance" }) do
      if C.CanUse(f, nil, ab, e.id) then list[#list + 1] = { op = "use", ability = ab, target = e.id } end
    end
  end
  return list
end

function Sim.Good(f)
  local h = C.Hero(f)
  local best, bestScore
  local function consider(cmds)
    local c = run(f, cmds)
    if not c then return end
    local done = c.phase ~= "player" and c or run(c, { { op = "end" } })
    if not done then return end
    local s = score(f, done)
    if not bestScore or s > bestScore then best, bestScore = cmds, s end
  end
  local tiles = ns.AI.Reachable(f, h, h.moveLeft)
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
        for _, t in ipairs(ns.AI.Reachable(acted, C.Hero(acted), C.Hero(acted).moveLeft)) do
          if t.steps > 0 then consider({ a, { op = "move", x = t.x, y = t.y } }) end
        end
      end
    end
  end
  -- Then Blink, if it helps.
  local base = best or {}
  local after = run(f, base)
  if after and after.phase == "player" then
    local ah = C.Hero(after)
    local b = ns.Balance.abilities.blink.range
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
    if i and (i.kind == "attack" or i.kind == "bolt") and i.target == h.id and (i.damage or 0) > 0 then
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
  if #threats == 0 then return Sim.Good(f), nil end
  local blind = r:pick(threats)
  local view = C.Clone(f)
  if mode == "all" then
    for _, e in ipairs(C.Living(view, "enemy")) do e.simIgnore = true end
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

-- Plays one fight to the end. Returns a result table.
-- An elite fight (D107): the elite group on room 2's spots of a real floor, with the
-- Necromancer's bone piles on free interior tiles away from the doorways, entered from a
-- doorway at full HP. CP3 swaps this for the real elite side rooms.
function Sim.EliteFight(seed, hp)
  local f, game = Sim.Fight(seed, hp)
  local room = game.floor.rooms[2]
  local hero = C.Hero(f)
  local group = ns.RNG.new(seed .. "/elite"):pick(ns.Encounters.elite)
  local enemies = {}
  for i, kind in ipairs(group) do
    local sp = room.spots[i] or room.spots[1]
    enemies[i] = { kind = kind, x = sp.x, y = sp.y }
  end
  -- The Warden starts beside the Necromancer, as State places Wardens.
  for _, w in ipairs(enemies) do
    if ns.Monsters[w.kind].guard and enemies[1] ~= w then
      for _, d in ipairs(ns.Pathfinding.DIRS) do
        local x, y = enemies[1].x + d[1], enemies[1].y + d[2]
        if x >= room.x and y >= room.y and x < room.x + room.w and y < room.y + room.h
          and C.Dist(x, y, hero.x, hero.y) > 2 then w.x, w.y = x, y; break end
      end
    end
  end
  local r = ns.RNG.new(seed .. "/corpses")
  local taken, corpses = { [C.Key(hero.x, hero.y)] = true }, {}
  for _, e in ipairs(enemies) do taken[C.Key(e.x, e.y)] = true end
  local want = ns.Balance.monsters.necromancer.corpses
  for _ = 1, 50 do
    if #corpses >= want then break end
    local x, y = r:int(room.x, room.x + room.w - 1), r:int(room.y, room.y + room.h - 1)
    if not taken[C.Key(x, y)] and C.Dist(x, y, hero.x, hero.y) > 1 then
      taken[C.Key(x, y)] = true
      corpses[#corpses + 1] = { x = x, y = y }
    end
  end
  return C.New({
    kind = "elite", seed = seed .. "/elitefight", arena = f.arena,
    heroes = { { spec = "frost", x = hero.x, y = hero.y, hp = hp } },
    enemies = enemies, corpses = corpses,
  })
end

function Sim.Play(f, botName)
  local startHp = C.Hero(f).hp
  local group = {}
  for _, e in ipairs(C.Living(f, "enemy")) do group[#group + 1] = e.kind end
  table.sort(group)
  while f.phase == "player" and f.round <= 30 do
    if botName == "basic" then
      local cmds, after = Sim.Basic(f)
      for _, cmd in ipairs(cmds) do C.Do(f, cmd) end
      if f.phase == "player" then for _, cmd in ipairs(after(f)) do C.Do(f, cmd) end end
    else
      for _, cmd in ipairs(Sim.Commands(f, botName)) do
        if f.phase == "player" then C.Do(f, cmd) end
      end
    end
    if f.phase == "player" then C.Do(f, { op = "end" }) end
  end
  local h = C.Hero(f)
  return { won = f.phase == "won", rounds = f.round, hpLost = startHp - h.hp, maxHp = h.maxHp,
           unravel = f.unravel and f.unravel.fired or 0, mana = h.mana, group = table.concat(group, "+") }
end

local function pct(n, d) return d > 0 and math.floor(n / d * 100 + 0.5) or 0 end

Sim.band = { 3, 5 } -- the rounds target (D56): normal 3-5, elite 5-7

function Sim.Report(results, label)
  local n, wins, rounds, lost, unrav, inTarget = #results, 0, {}, 0, 0, 0
  local groups = {}
  for _, r in ipairs(results) do
    if r.won then
      wins = wins + 1
      rounds[#rounds + 1] = r.rounds
      lost = lost + r.hpLost / r.maxHp
      if r.rounds >= Sim.band[1] and r.rounds <= Sim.band[2] then inTarget = inTarget + 1 end
    end
    if r.unravel > 0 then unrav = unrav + 1 end
    local g = groups[r.group] or { n = 0, rounds = 0, lost = 0, wins = 0 }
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
  write(("  Unraveling      fired in %d%% of fights\n"):format(pct(unrav, n)))
  local names = {}
  for k in pairs(groups) do names[#names + 1] = k end
  table.sort(names)
  for _, k in ipairs(names) do
    local g = groups[k]
    write(("    %-26s n=%-3d win %3d%%  rounds %.1f  HP lost %d%%\n"):format(k, g.n, pct(g.wins, g.n),
      g.wins > 0 and g.rounds / g.wins or 0, g.wins > 0 and pct(g.lost, g.wins) or 0))
  end
  return { wins = wins, n = n, mean = mean, lost = wins > 0 and lost / wins or 0, inTarget = inTarget }
end

function Sim.Batch(n, botName, elite)
  local results = {}
  for i = 1, n do
    local f = elite and Sim.EliteFight("sim" .. i) or Sim.Fight("sim" .. i)
    results[#results + 1] = Sim.Play(f, botName)
  end
  return results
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

if mode == "lib" then return Sim end

local n = tonumber(arg and arg[1]) or 200
local which = arg and arg[2] or "both"
Sim.slip = tonumber(arg and arg[3]) or Sim.slip
local elite = arg and arg[4] == "elite"
if elite then Sim.band = { 5, 7 } end
local t0 = os.clock()
local basic, good
local function wants(bot)
  if which == "all" then return true end
  if which == "both" then return bot == "basic" or bot == "good" end
  return which == bot
end
if wants("basic") then basic = Sim.Report(Sim.Batch(n, "basic", elite), "Basic") end
if wants("blind") then Sim.Report(Sim.Batch(n, "blind", elite), "Blind") end
if wants("decent") then
  Sim.Report(Sim.Batch(n, "decent", elite), ("Decent (slip %d%%)"):format(math.floor(Sim.slip * 100 + 0.5)))
end
if wants("good") then good = Sim.Report(Sim.Batch(n, "good", elite), "Good") end
if elite then -- elite numbers are a report until the session 10 difficulty pass (CP5)
  write(("(%.1f s)\n"):format(os.clock() - t0))
  os.exit(0)
end
local failed = 0
write("Targets\n")
for _, c in ipairs(Sim.Targets(basic, good)) do
  write(("  %s  %s\n"):format(c.pass and "PASS" or "FAIL", c.name))
  if not c.pass then failed = failed + 1 end
end
write(("(%.1f s)\n"):format(os.clock() - t0))
os.exit(failed == 0 and 0 or 1)
