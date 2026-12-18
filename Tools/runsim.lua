-- Full-run sim (D63, M4 session 08): plays whole runs (3 acts since B1) with the fight sim's bots.
--   Tools\lua\lua5.1.exe Tools\runsim.lua [runs=100] [bot=both|basic|good] [drop=0|sweep|<p>] [build=random|none|shards+cone|...] [acts=<n>] [jobs=<n>]
-- acts=<n> stops runs after n acts (default all, Balance.run.acts). Act 1's report and targets
-- are as before; later acts get a line each, counted from the runs that started them.
-- Faster: Tools\luajit\luajit.exe in place of lua5.1.exe (3-4x, the same reports; built from
-- source, not committed). Batches split across worker processes (Tools/par.lua).
-- Run from the repository root. Each run is a real State: 3 floors x 2 path fights, entered
-- from a doorway, played through State:FightCommand so HP carries over for real, with the
-- bot's between-fight policy, then the rest site and the boss door (open-questions §6).
--
-- Between-fight policies (sim parameters, not game rules):
--   Basic  Conjures and eats on the same rule (D168); camps before each floor's first fight; eats while HP <= 50%.
--   Good   Conjures and eats on the same rule (D168); camps before each floor's first fight; eats while a whole
--          ration's heal fits under max HP (nothing wasted).
--   Blind, Decent  the Good bot's policy; they slip only inside fights (D105).
--   All    take whichever rest-site choice is worth more HP: Rest's heal vs a ration's, or
--          Temper when Rest would mostly be wasted (session 13).
-- The economy (session 13, D136-D143; econ=off skips side rooms for a baseline). After a
-- floor's path fights every bot visits its side rooms: chests and vendors always, a plain
-- fight side room at 60%+ HP, an elite side room at 80%+ (after eating). It wears better
-- gear, bags the rest and sells the bag at vendors, buys upgrades first, then a Reverie, then
-- rations, and picks Reveries by a fixed value table (Run.REVERIE_VALUE).
-- The path targets are about reaching the boss door (session 08, decision 1). The report also
-- gives HP at the door, raw and "effective" (HP plus every ration left, eaten up to max).
-- Then every bot eats what still heals and fights the boss (session 11, D121).
-- Loaded with loadfile(...)("lib") it returns its helpers instead of running.

local mode = ...
local write = io.write
local Sim = loadfile("Tools/sim.lua")("lib")
local ns = Sim.ns
local C, State, B = ns.Combat, ns.State, ns.Balance

local Par = dofile("Tools/par.lua")
local Run = { Sim = Sim, Par = Par }

-- Puts the hero on one of the room's doorways and steps inside; the fight starts.
function Run.EnterRoom(game, roomId)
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
  error("no doorway into room " .. roomId)
end

-- Steps onto a tile from an inside neighbour (a chest room's find).
function Run.StepOnto(game, at)
  for _, dir in ipairs({ { 1, 0 }, { -1, 0 }, { 0, 1 }, { 0, -1 } }) do
    local x, y = at.x - dir[1], at.y - dir[2]
    if game:tile(x, y) == ns.MapGen.T.FLOOR then
      game.run.player = { x = x, y = y }
      return game:Step(dir[1], dir[2])
    end
  end
  error("no way onto the tile")
end

-- Plays the live fight to its end through State:FightCommand. Returns "won", "lost" or
-- "stalled" (still going after 30 rounds).
function Run.PlayFight(game, botName)
  local function send(cmd)
    if game:Fight() and game:Fight().phase == "player" and game:FightCommand(cmd)
      and game.tally and cmd.op == "use" and ns.Abilities[cmd.ability].trinket then
      game.tally.trinkets = game.tally.trinkets or {}
      game.tally.trinkets[cmd.ability] = (game.tally.trinkets[cmd.ability] or 0) + 1
    end
  end
  local dry, rounds, kind = 0, 0, game:Fight() and game:Fight().kind
  while game:Fight() and game:Fight().round <= 30 do
    local f = game:Fight()
    local h = C.Hero(f)
    rounds = f.round
    if h.mana and h.mana < (C.Stat(h, "frostbolt").cost or 0) then dry = dry + 1 end -- no Frostbolt this turn
    if h.rage and h.rage < (C.Stat(h, "mortalstrike").cost or 0) then dry = dry + 1 end -- no Mortal Strike (Arms)
    if botName == "basic" then
      local cmds, after = Sim.Basic(f)
      for _, cmd in ipairs(cmds) do send(cmd) end
      if game:Fight() then for _, cmd in ipairs(after(game:Fight())) do send(cmd) end end
    else
      for _, cmd in ipairs(Sim.Commands(f, botName)) do send(cmd) end
    end
    send({ op = "end" })
  end
  if game.tally and kind then
    local t = game.tally[kind] or { fights = 0, rounds = 0, dryFights = 0, dryTurns = 0 }
    game.tally[kind] = t
    t.fights, t.rounds, t.dryTurns = t.fights + 1, t.rounds + rounds, t.dryTurns + dry
    if dry > 0 then t.dryFights = t.dryFights + 1 end
  end
  if game:Fight() then return "stalled" end
  return game.run.dead and "lost" or "won"
end

-- Between fights: eat by the bot's rule. Returns rations eaten.
function Run.EatPolicy(game, botName)
  local run, eaten = game.run, 0
  local max = State.MaxHp(run)
  -- Conjure first (a free half Eat, once per act, D168), on the same rule as a ration.
  if game:CanConjure() then
    local want
    if botName == "basic" then want = run.hp <= max * 0.5
    else want = max - run.hp >= State.RationHeal(run, "conjured") end
    if want then game:Conjure() end
  end
  while game:CanEat() do
    local _, kind = game:NextRation()
    local want
    if botName == "basic" then want = run.hp <= max * 0.5
    else want = max - run.hp >= State.RationHeal(run, kind) end
    if not want then break end
    game:Eat()
    eaten = eaten + 1
  end
  return eaten
end

-- HP plus every ration left, eaten up to max.
function Run.EffectiveHp(run)
  local hp = run.hp
  for _, kind in ipairs(run.rations) do hp = hp + State.RationHeal(run, kind) end
  if not run.conjured then hp = hp + State.RationHeal(run, "conjured") end -- Conjure still to use
  return math.min(hp, State.MaxHp(run))
end

-- One act-1 run. Returns a result table.
-- Talent picks (session 12) at T1 (after floor 1) and T2 (the rest site). Run.build:
--   "random"  (the default) each tier's star talents, picked by the run's own seed
--   "none"    every tier passed over: the talentless baseline Moroes was tuned on (D121)
--   "shards+cone", "reach+barrier", ...  one build for every run (build=... on the command line)
Run.build = "random"
Run.SHORT = { shards = "iceshards", reach = "arcticreach", cone = "coneofcold", barrier = "icebarrier",
  rend = "rend", wm = "weaponmaster", ham = "hamstring", sweep = "sweepingstrikes",
  fingers = "fingersoffrost", calc = "coldcalculation", thrill = "bloodthrill", tactical = "tacticalmastery",
  veins = "icyveins", blizz = "blizzard", exec = "execute", reck = "recklessness",
  brain = "brainfreeze", rime = "dreamrime", wounds = "deepwounds", anger = "angermanagement",
  voi = "veinsofice", lveins = "lastingveins", deep = "deepfreeze", moving = "movingstorm", arctic = "arcticmastery",
  sudden = "suddendeath", heads = "headsman", lreck = "lastingrecklessness", abandon = "recklessabandon", arms = "armsmastery" }
Run.NAME = {}
for k, v in pairs(Run.SHORT) do Run.NAME[v] = k end

function Run.Picks(game)
  local run = game.run
  if Run.build == "none" then State.SkipTalents(run) end
  while game:DueTier() do
    local tier = game:DueTier()
    local ids = {}
    for _, o in ipairs(State.TalentOptions(run, tier)) do if o.available then ids[#ids + 1] = o.id end end
    local pick
    if Run.build == "random" then
      pick = ns.RNG.new(tostring(run.seed) .. "/talent" .. tier):pick(ids)
    else
      for word in Run.build:gmatch("[^+]+") do
        local id = Run.SHORT[word] or word
        assert(ns.Talents[id], "build " .. Run.build .. ": no talent called " .. word)
        for _, o in ipairs(ids) do if o == id then pick = id end end
      end
    end
    -- A build that names no talent of this tier leaves it to the run's seed.
    pick = pick or ns.RNG.new(tostring(run.seed) .. "/talent" .. tier):pick(ids)
    assert(pick and game:PickTalent(pick), "build " .. Run.build .. " has no pick for tier " .. tier)
  end
end

-- A run's build as a short name: "shards+cone+fingers"; "-" for a tier passed over or not reached.
function Run.BuildName(run)
  local parts = {}
  for tier = 1, #ns.Specs[run.spec or "frost"].talents do
    local id = run.talents and run.talents[tier]
    parts[tier] = (id and id ~= State.NO_TALENT) and (Run.NAME[id] or id) or "-"
  end
  while #parts > 2 and parts[#parts] == "-" do parts[#parts] = nil end -- act 1's report ends at T2
  return table.concat(parts, "+")
end

---------------------------------------------------------------------------
-- The economy's bot policy (session 13). Sim parameters, not game rules.
---------------------------------------------------------------------------

Run.economy = true -- econ=off: no side rooms (offers and finds are still settled)
Run.REVERIE_VALUE = { opening = 5, frayed = 5, quickened = 4, mantle = 4, bloom = 3, appetite = 3, purse = 2,
  lucid = 5, dominoes = 3, clearwater = 3, motes = 3, moment = 3, sleeper = 2, harvest = 4, momentum = 3, lingering = 3 }
Run.RELIC_VALUE = { ember = 6, vial = 5, signet = 5, watch = 4, slippers = 3, crystal = 2, urn = 1, creed = 5, boilingblood = 3 } -- one is always taken
Run.SIDE_HP = { fight = 0.75, elite = 0.9 } -- take a side fight at this share of max HP or more

-- Settles a waiting Reverie pick (the most valued) and a found item: wear it if it beats the
-- worn piece, else bag it if there's room, else leave it.
function Run.Settle(game)
  local run = game.run
  if run.offer and run.offer.relics then
    local best
    for _, id in ipairs(run.offer.ids) do
      if not best or Run.RELIC_VALUE[id] > Run.RELIC_VALUE[best] then best = id end
    end
    assert(game:PickRelic(best))
  elseif run.offer then
    local best
    for _, id in ipairs(run.offer.ids) do
      if not best or (Run.REVERIE_VALUE[id] or 0) > (Run.REVERIE_VALUE[best] or 0) then best = id end
    end
    assert(game:PickReverie(best))
  end
  if run.pending then
    local item = run.pending.item
    local worn = run.gear[ns.Economy.Slot(item)]
    if ns.Economy.Match(run, item) then assert(game:TakePending("merge"))
    elseif not worn or item.q > worn.q then assert(game:TakePending("equip"))
    elseif not game:BagFull() then assert(game:TakePending("bag"))
    else assert(game:TakePending("leave")) end
  end
  -- Whatever matches merges (D208), then the best of each slot goes on.
  local i = 1
  while run.bag[i] do
    if game:Merge(i) then i = 1 else i = i + 1 end
  end
  for j = 1, #run.bag do
    local item = run.bag[j] -- wearing a first trinket takes it out of the bag
    local worn = item and run.gear[ns.Economy.Slot(item)]
    if item and (not worn or item.q > worn.q) then assert(game:Equip(j)) end
  end
end

-- At a vendor: sell the bag, then buy upgrades, a Reverie, rations, while the gold lasts.
function Run.Shop(game, res)
  local run = game.run
  while #run.bag > 0 do assert(game:Sell(1)) end
  local stock = game:Shop(game:VendorRoom())
  local function buy(i)
    local before = run.gold
    if game:Buy(i) then
      res.spent = res.spent + (before - run.gold)
      Run.Settle(game)
      return true
    end
  end
  for i, e in ipairs(stock) do
    local worn = e.kind == "item" and run.gear[ns.Economy.Slot(e.item)]
    if e.kind == "item" and (not worn or e.item.q > worn.q
      or ns.Economy.IsTrinket(e.item) and ns.Economy.Match(run, e.item)) then buy(i) end
  end
  for i, e in ipairs(stock) do if e.kind == "reverie" then buy(i) end end
  for i, e in ipairs(stock) do if e.kind == "ration" then while buy(i) do end end end
end

-- Visits the floor's side rooms in id order. Returns "lost"/"stalled" if a side fight ended the run.
function Run.SideRooms(game, botName, res)
  local run = game.run
  for id, r in ipairs(game.floor.rooms) do
    if r.kind == "side" and not run.cleared[id] then
      if r.icon == "chest" then
        for _, t in ipairs(game:LootTiles(id)) do Run.StepOnto(game, t) end
        res.chests = res.chests + 1
        Run.Settle(game)
      elseif r.icon == "vendor" then
        local x, y, dy = game:CounterFront(id) -- up to the counter
        game.run.player = { x = x, y = y - dy }
        game:Step(0, dy)
        res.vendors = res.vendors + 1
        Run.Shop(game, res)
      elseif Run.SIDE_HP[r.icon] then
        res.eaten = res.eaten + Run.EatPolicy(game, botName)
        if run.hp >= State.MaxHp(run) * Run.SIDE_HP[r.icon] then
          Run.EnterRoom(game, id)
          local outcome = Run.PlayFight(game, botName)
          res.sideFights = res.sideFights + 1
          if outcome ~= "won" then return outcome end
          Run.Settle(game)
        end
      end
    end
  end
end

-- The rest site: Temper when Rest would heal less than half its worth (the weapon first),
-- else the bigger of Rest's heal and a ration's.
function Run.RestPick(game)
  local run = game.run
  for _, slot in ipairs(ns.Items.slots) do if run.urnDone ~= "temper" and ns.Economy.Kindles(run, slot) then return "temper", slot end end -- a Legendary
  if ns.Economy.HasRelic(run, "urn") then -- both, and no Rest
    if run.urnDone ~= "temper" then
      for _, slot in ipairs(ns.Items.worn) do if game:CanTemper(slot) then return "temper", slot end end
    end
    return "forage"
  end
  local missing = State.MaxHp(run) - run.hp
  local restWorth = math.min(State.RestHeal(run), missing)
  local forageWorth = #run.rations < B.run.ration.cap and State.RationHeal(run, "normal") or 0
  if Run.economy and restWorth < State.RestHeal(run) / 2 then
    for _, slot in ipairs(ns.Items.worn) do
      if game:CanTemper(slot) then return "temper", slot end
    end
  end
  return restWorth >= forageWorth and "rest" or "forage"
end

-- One act's record (B1): the fields act 1's report has always read.
function Run.NewAct()
  return { fights = 0, eaten = 0, hpLost = {}, door = false, spent = 0, chests = 0, vendors = 0, sideFights = 0, tally = {} }
end

Run.acts = B.run.acts -- acts=<n>

-- A whole run: act 1's record is the result itself (so act 1's report reads it as before), and
-- later acts' records are in res.later. After a Heart falls: the next act, then its picks.
function Run.Play(seed, botName)
  local run = State.NewRun(seed, { spec = Sim.spec })
  local game = State.Load(run)
  game.realFights = true
  local res = Run.NewAct()
  res.later = {}
  local act = res
  while true do
    Run.PlayAct(game, botName, act)
    if not (act.boss and act.boss.won) or run.act >= Run.acts then break end
    Run.Settle(game) -- the Heart's relics
    assert(game:NextAct())
    Run.Picks(game) -- T2 at act 2's start (D158)
    act = Run.NewAct()
    res.later[#res.later + 1] = act
  end
  res.runWon = run.stage == "won"
  res.kept = { relics = run.relics, atiesh = run.gear.weapon.base == "atiesh" or run.gear.weapon.base == "gorehowl", shroud = run.gear.armor.base == "shroud",
               graceUsed = run.graceUsed, ember = run.emberTaken }
  return res
end

-- Plays the run's current act into res: its path, side rooms, the rest site and its boss.
function Run.PlayAct(game, botName, res)
  local run = game.run
  game.tally = res.tally
  for floor = 1, B.run.floorsPerAct do
    for _, roomId in ipairs({ 2, 3 }) do
      res.eaten = res.eaten + Run.EatPolicy(game, botName)
      if roomId == 2 then game:Camp() end
      local before = run.hp
      Run.EnterRoom(game, roomId)
      local outcome = Run.PlayFight(game, botName)
      res.fights = res.fights + 1
      res.hpLost[#res.hpLost + 1] = before - run.hp
      if outcome ~= "won" then
        res.outcome, res.diedAt = outcome, res.fights
        return res
      end
      Run.Settle(game) -- an elite's Reverie pick
    end
    if Run.economy then
      local outcome = Run.SideRooms(game, botName, res)
      if outcome then
        res.outcome, res.diedAt = outcome, "side"
        return res
      end
    end
    -- Both path fights won: take the exit.
    run.cleared[2], run.cleared[3] = true, true
    local e = game.floor.exit
    run.player = { x = e.x - 1, y = e.y }
    game:Step(1, 0)
    Run.Picks(game) -- T1 after act 1's floor 1
  end
  assert(run.stage == "rest", "the act should end at the rest site")
  res.eaten = res.eaten + Run.EatPolicy(game, botName)
  local slot
  res.rest, slot = Run.RestPick(game)
  assert(game:RestChoice(res.rest, slot))
  while run.stage == "rest" do assert(game:RestChoice(Run.RestPick(game))) end -- the Blackened Urn gives both
  res.eaten = res.eaten + Run.EatPolicy(game, botName)
  res.door, res.outcome = true, "door"
  res.build = Run.BuildName(run)
  res.hp, res.effective, res.unused = run.hp, Run.EffectiveHp(run), #run.rations
  res.gold, res.gear, res.reveries = run.gold, run.gear.weapon.q .. run.gear.armor.q, #run.reveries
  -- The boss (D121). It's the act's last fight, so every bot eats whatever still heals first;
  -- those rations aren't in res.eaten, which measures the path (D104).
  assert(game:EnterBoss())
  game:Camp() -- Warm Glow for the boss too (session 18)
  while game:CanEat() do game:Eat() end
  res.bossHp = run.hp
  local f = Run.EnterRoom(game, 2)
  local outcome = Run.PlayFight(game, botName)
  res.boss = { won = outcome == "won", stalled = outcome == "stalled", rounds = f.round,
               phase = f.units[2].phase, hp = run.hp }
  return res
end

-- n runs, split across worker processes (Tools/par.lua). A worker rebuilds the batch from
-- these settings; anything else it needs (DREAMFOLD_SET) comes through the environment.
function Run.Batch(n, botName)
  return Par.Batch(n, function(i) return Run.Play("run" .. i, botName) end, "Tools/runsim.lua",
    { botName, Sim.slip, Sim.blind, B.run.rationDrop, Run.build, Run.economy and "on" or "off", Run.acts, Sim.spec })
end

local function pct(n, d) return d > 0 and math.floor(n / d * 100 + 0.5) or 0 end
local function quantile(list, q)
  if #list == 0 then return 0 end
  table.sort(list)
  return list[math.max(1, math.ceil(#list * q))]
end

-- The boss fights among these runs.
function Run.BossStats(results)
  local b = { n = 0, wins = 0, stalled = 0, inBand = 0, rounds = {}, hpIn = {}, hpOut = {}, died = { 0, 0, 0 } }
  for _, r in ipairs(results) do
    if r.boss then
      b.n = b.n + 1
      b.hpIn[#b.hpIn + 1] = r.bossHp
      if r.boss.won then
        b.wins = b.wins + 1
        b.rounds[#b.rounds + 1], b.hpOut[#b.hpOut + 1] = r.boss.rounds, r.boss.hp
        if r.boss.rounds >= 8 and r.boss.rounds <= 12 then b.inBand = b.inBand + 1 end
      else
        b.died[r.boss.phase] = b.died[r.boss.phase] + 1
        if r.boss.stalled then b.stalled = b.stalled + 1 end
      end
    end
  end
  return b
end

-- Fight length by kind, and with Mana (D198) how often a turn starts too low for a Frostbolt.
function Run.FightLines(act, list)
  local used, ids = {}, {}
  for _, rec in ipairs(list) do
    for id, n in pairs(rec.tally and rec.tally.trinkets or {}) do
      if not used[id] then ids[#ids + 1] = id end
      used[id] = (used[id] or 0) + n
    end
  end
  table.sort(ids)
  for i, id in ipairs(ids) do ids[i] = id .. " " .. used[id] end
  if #ids > 0 then write(("  trinkets used: act %d  %s\n"):format(act, table.concat(ids, ", "))) end
  for _, kind in ipairs({ "normal", "elite", "boss" }) do
    local s = { fights = 0, rounds = 0, dryFights = 0, dryTurns = 0 }
    for _, rec in ipairs(list) do
      for k, v in pairs(rec.tally and rec.tally[kind] or {}) do s[k] = s[k] + v end
    end
    if s.fights > 0 then
      write(("  fights: act %d %-6s  %4d, %.1f rounds; dry in %d%%, %.1f dry turns a fight\n"):format(
        act, kind, s.fights, s.rounds / s.fights, pct(s.dryFights, s.fights), s.dryTurns / s.fights))
    end
  end
end

function Run.Report(results, label)
  local n, door, deaths, stalled = #results, 0, { side = 0 }, 0
  local earned, spent, sideFights, chests, vendors, reveries, gear = {}, 0, 0, 0, 0, 0, {}
  local hp, eff, eaten, unused, rest, forage, lossByFight = {}, {}, 0, 0, 0, 0, {}
  for i = 1, 6 do deaths[i], lossByFight[i] = 0, { sum = 0, n = 0 } end
  for _, r in ipairs(results) do
    eaten = eaten + r.eaten
    spent, sideFights = spent + (r.spent or 0), sideFights + (r.sideFights or 0)
    chests, vendors = chests + (r.chests or 0), vendors + (r.vendors or 0)
    if r.door then
      earned[#earned + 1] = (r.gold or 0) + (r.spent or 0)
      reveries = reveries + (r.reveries or 0)
      if r.gear then gear[r.gear] = (gear[r.gear] or 0) + 1 end
    end
    for i, l in ipairs(r.hpLost) do
      lossByFight[i].sum, lossByFight[i].n = lossByFight[i].sum + l, lossByFight[i].n + 1
    end
    if r.door then
      door = door + 1
      hp[#hp + 1], eff[#eff + 1] = r.hp, r.effective
      unused = unused + r.unused
      if r.rest == "rest" then rest = rest + 1 elseif r.rest == "forage" then forage = forage + 1 end
    else
      deaths[r.diedAt] = deaths[r.diedAt] + 1
      if r.outcome == "stalled" then stalled = stalled + 1 end
    end
  end
  local maxHp = State.MaxHp({ spec = Sim.spec })
  write(("%s bot, %d runs\n"):format(label, n))
  write(("  reached the boss door  %d%%\n"):format(pct(door, n)))
  local d = {}
  for i = 1, 6 do d[i] = ("%d:%d"):format(i, deaths[i]) end
  d[#d + 1] = ("side:%d"):format(deaths.side)
  write(("  deaths by fight        %s%s\n"):format(table.concat(d, " "),
    stalled > 0 and ("  (%d stalled)"):format(stalled) or ""))
  local l = {}
  for i = 1, 6 do
    local s = lossByFight[i]
    l[i] = s.n > 0 and ("%d"):format(math.floor(s.sum / s.n + 0.5)) or "-"
  end
  write(("  mean HP lost, fight 1-6  %s  (of %d)\n"):format(table.concat(l, " / "), maxHp))
  write(("  rations eaten / run    %.1f\n"):format(eaten / n))
  if door > 0 then
    write(("  at the door: HP median %d, p10 %d; effective median %d, p10 %d; rations left %.1f\n"):format(
      quantile(hp, 0.5), quantile(hp, 0.1), quantile(eff, 0.5), quantile(eff, 0.1), unused / door))
    write(("  rest site: Rest %d%%, Forage %d%%, Temper %d%%\n"):format(pct(rest, door), pct(forage, door),
      pct(door - rest - forage, door)))
    local gl = {}
    for k, v in pairs(gear) do gl[#gl + 1] = ("%s:%d%%"):format(k, pct(v, door)) end
    table.sort(gl)
    write(("  economy: gold earned median %d, spent %.0f/run; side fights %.1f, chests %.1f, vendors %.1f /run\n"):format(
      quantile(earned, 0.5), spent / n, sideFights / n, chests / n, vendors / n))
    write(("    at the door: Reveries %.1f; gear quality (weapon armor) %s\n"):format(reveries / door, table.concat(gl, " ")))
  end
  local boss = Run.BossStats(results)
  if boss.n > 0 then
    write(("  boss: won %d%% of %d (act cleared in %d%% of runs)%s\n"):format(pct(boss.wins, boss.n), boss.n,
      pct(boss.wins, n), boss.stalled > 0 and ("  (%d stalled)"):format(boss.stalled) or ""))
    write(("    HP going in: median %d, p10 %d; losses by phase 1:%d 2:%d 3:%d\n"):format(
      quantile(boss.hpIn, 0.5), quantile(boss.hpIn, 0.1), boss.died[1], boss.died[2], boss.died[3]))
    if boss.wins > 0 then
      write(("    wins: rounds median %d, p10 %d, p90 %d (in 8-12: %d%%); HP left median %d\n"):format(
        quantile(boss.rounds, 0.5), quantile(boss.rounds, 0.1), quantile(boss.rounds, 0.9),
        pct(boss.inBand, boss.wins), quantile(boss.hpOut, 0.5)))
    end
  end
  -- By build, when the runs picked different ones (a run that died before T2 isn't counted).
  local builds, order = {}, {}
  for _, r in ipairs(results) do
    if r.build then
      if not builds[r.build] then builds[r.build] = {}; order[#order + 1] = r.build end
      local list = builds[r.build]
      list[#list + 1] = r
    end
  end
  if #order > 1 then
    table.sort(order)
    write("  by build (runs reaching the door):\n")
    for _, name in ipairs(order) do
      local bs = Run.BossStats(builds[name])
      local hpd = {}
      for _, r in ipairs(builds[name]) do hpd[#hpd + 1] = r.hp end
      write(("    %-15s %3d runs  door HP median %d  boss won %d%%  rounds median %d\n"):format(name, #builds[name],
        quantile(hpd, 0.5), pct(bs.wins, bs.n), quantile(bs.rounds, 0.5)))
    end
  end
  -- Later acts (B1): each counted from the runs that started it (D163's targets, from CP7).
  local later = {}
  for _, r in ipairs(results) do
    for a, rec in ipairs(r.later or {}) do
      later[a] = later[a] or {}
      local list = later[a]
      list[#list + 1] = rec
    end
  end
  Run.FightLines(1, results)
  local runWins = 0
  for _, r in ipairs(results) do if r.runWon then runWins = runWins + 1 end end
  for a, list in ipairs(later) do
    local doorN, hpd = 0, {}
    for _, rec in ipairs(list) do
      if rec.door then doorN = doorN + 1; hpd[#hpd + 1] = rec.hp end
    end
    local bs = Run.BossStats(list)
    write(("  act %d: %d runs started; reached the door %d%% (HP median %d); Heart won %d%% of %d%s\n"):format(
      a + 1, #list, pct(doorN, #list), quantile(hpd, 0.5), pct(bs.wins, bs.n), bs.n,
      bs.wins > 0 and (" (medians: %d rounds, HP %d -> %d)"):format(quantile(bs.rounds, 0.5), quantile(bs.hpIn, 0.5),
        quantile(bs.hpOut, 0.5)) or ""))
    Run.FightLines(a + 1, list)
  end
  local kept, ids = {}, {} -- boss relics and Legendaries (D205, D207): how many runs held each, and won
  for _, r in ipairs(results) do
    local k, held = r.kept or { relics = {} }, {}
    for _, id in ipairs(k.relics) do held[#held + 1] = id end
    for _, id in ipairs({ "ember", "atiesh", "shroud", "graceUsed" }) do if k[id] then held[#held + 1] = id end end
    for _, id in ipairs(held) do
      if not kept[id] then kept[id] = { 0, 0 }; ids[#ids + 1] = id end
      kept[id][1], kept[id][2] = kept[id][1] + 1, kept[id][2] + (r.runWon and 1 or 0)
    end
  end
  table.sort(ids)
  for i, id in ipairs(ids) do ids[i] = ("%s %d (%d)"):format(id, kept[id][1], kept[id][2]) end
  if #ids > 0 then write("  relics: runs holding each (and won)  " .. table.concat(ids, ", ") .. "\n") end
  if Run.acts == B.run.acts and Run.acts > 1 then
    write(("  whole run won  %d%%\n"):format(pct(runWins, n)))
  end
  local lossSum, lossN = 0, 0
  for i = 1, 6 do lossSum, lossN = lossSum + lossByFight[i].sum, lossN + lossByFight[i].n end
  return { n = n, door = door, boss = boss, eaten = eaten / n, lossPerFight = lossN > 0 and lossSum / lossN / maxHp or 0 }
end

-- The run-level targets (D108, session 10; replaces D94's Basic band and D96's floor),
-- checked on the required path at 0% ration drops. Reading intents is the skill (D105):
-- one who reads every other turn should clear reliably. Blind is a check that not reading is
-- punished, so it has a ceiling and no floor (D112): the game isn't tuned to let it through.
-- Basic is a report line only.
function Run.Targets(blind, decent, good)
  local checks = {}
  local function check(name, pass) checks[#checks + 1] = { name = name, pass = pass } end
  if blind then
    check("Blind bot reaches the boss door at most 35% (not reading is punished)", blind.door / blind.n <= 0.35)
  end
  if decent then
    check("Decent bot reaches the boss door 90%+", decent.door / decent.n >= 0.90)
    local won = decent.boss.n > 0 and decent.boss.wins / decent.boss.n or 0
    check("Decent bot beats the boss 70-80% of the time it reaches him (D121)", won >= 0.70 and won <= 0.80)
  end
  if good then
    check("Good bot reaches the boss door 90%+", good.door / good.n >= 0.90)
    -- The Good bot is the perfect-play ceiling (D104): its HP lost per fight is a guard.
    check("Good bot eats at least 1 ration per act", good.eaten >= 1)
    check("Good bot loses at most 25% HP per fight (guard)", good.lossPerFight <= 0.25)
    -- D95's stricter form starts every fight from the p10 HP going in: sim.lua ... boss <HP>.
    check("Good bot beats the boss 90%+", good.boss.n > 0 and good.boss.wins / good.boss.n >= 0.90)
    check("Good bot: most boss wins take 8-12 rounds (D56)", good.boss.inBand * 2 > good.boss.wins)
  end
  return checks
end

if mode == "lib" then return Run end

if arg and arg[1] == "__worker" then -- a worker's share of one batch (Par.Batch)
  local k, jobs, n, botName, slip, blind, drop, build, econ, acts, spec = unpack(arg, 2)
  Sim.spec = spec or "frost"
  Sim.slip, Sim.blind, B.run.rationDrop, Run.build = tonumber(slip), blind, tonumber(drop), build
  Run.economy = econ ~= "off"
  Run.acts = tonumber(acts) or Run.acts
  Par.Worker(k, jobs, n, function(i) return Run.Play("run" .. i, botName) end)
end
Par.TakeArg(arg)
Sim.TakeSpec(arg) -- spec=arms (session 23)

-- build=<name> may come anywhere on the command line (see Run.build).
for i = #(arg or {}), 1, -1 do
  local b = arg[i]:match("^build=(.+)$")
  local a = arg[i]:match("^acts=(%d+)$")
  if b then Run.build = b; table.remove(arg, i)
  elseif a then Run.acts = math.max(1, math.min(B.run.acts, tonumber(a))); table.remove(arg, i)
  elseif arg[i] == "econ=off" then Run.economy = false; table.remove(arg, i) end
end
local n = tonumber(arg and arg[1]) or 100
local which = arg and arg[2] or "all"
local dropArg = arg and arg[3] or "0"
local drops = dropArg == "sweep" and { 0, 0.25, 0.5 } or { tonumber(dropArg) or 0 }
local slipArg = arg and arg[4] or tostring(Sim.slip)
local slips = { 0.15, 0.25, 0.35 }
if slipArg ~= "sweep" then
  slips = {}
  for v in slipArg:gmatch("[^,]+") do slips[#slips + 1] = tonumber(v) end
end
Sim.blind = arg and arg[5] or Sim.blind
local function wants(bot)
  if which == "all" then return true end
  if which == "both" then return bot == "basic" or bot == "good" end
  return which == bot
end
write(("spec %s; talent builds: %s; economy %s; acts %d; %d worker process%s\n"):format(Sim.spec, Run.build, Run.economy and "on" or "off",
  Run.acts, Par.jobs, Par.jobs == 1 and "" or "es"))
local t0, w0 = os.clock(), os.time()
local failed = 0
for _, p in ipairs(drops) do
  B.run.rationDrop = p
  write(("== ration drop %d%% ==\n"):format(math.floor(p * 100 + 0.5)))
  local basic, blind, decent, good
  if wants("basic") then basic = Run.Report(Run.Batch(n, "basic"), "Basic") end
  if wants("blind") then blind = Run.Report(Run.Batch(n, "blind"), "Blind"); io.flush() end
  if wants("decent") then
    for _, s in ipairs(slips) do
      Sim.slip = s
      local r = Run.Report(Run.Batch(n, "decent"), ("Decent (slip %d%%, blind %s)"):format(math.floor(s * 100 + 0.5), Sim.blind))
      if #slips == 1 then decent = r end
      io.flush()
    end
  end
  if wants("good") then good = Run.Report(Run.Batch(n, "good"), "Good") end
  if p == 0 then -- the targets are set on the required path with no drops (D94)
    write("Targets (D108)\n")
    for _, c in ipairs(Run.Targets(blind, decent, good)) do
      write(("  %s  %s\n"):format(c.pass and "PASS" or "FAIL", c.name))
      if not c.pass then failed = failed + 1 end
    end
  end
  io.flush()
end
write(("(%d s)\n"):format(Par.jobs > 1 and os.difftime(os.time(), w0) or math.floor(os.clock() - t0 + 0.5)))
os.exit(failed == 0 and 0 or 1)
