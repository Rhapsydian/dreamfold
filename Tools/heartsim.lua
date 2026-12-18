-- Tunes one act's Heart on saved runs (session 24; the method is session 19's). runsim reaches
-- act 3's Heart too rarely with the Decent bot to judge it, so:
--   luajit Tools/heartsim.lua save <file> [runs=200] [act=3] [spec=arms]   the Good bot plays whole runs; each
--                                       that gets to that act's boss door is saved there
--   luajit Tools/heartsim.lua play <file> <good|decent> [fights=100] [spec=arms]   plays only the Heart fight from them
--   luajit Tools/heartsim.lua rooms <file> <good|decent> [fights=100] [spec=arms]   plays the act's last
--                                       floor's two path fights instead, each at full HP
-- swap=<talent>[+<talent>...] with play or rooms: every saved run carries these instead of its own picks
-- for their tiers (names as runsim's build=, or none<tier> to leave that tier empty), so talents of one tier meet the same runs (session 25).
-- Every setting (DREAMFOLD_SET) then meets the same runs. The doors are the Good bot's, so a Decent
-- result is a little kind: its own runs arrive with less. Run from the repository root.

local Run = loadfile("Tools/runsim.lua")("lib")
local Sim, Par = Run.Sim, Run.Par
local ns = Sim.ns
local State, AI = ns.State, ns.AI
local DOOR = {} -- thrown to stop a run at the door

local function saveOne(i, act)
  local enter, saved = State.EnterBoss, nil
  State.EnterBoss = function(game)
    if game.run.act ~= act then return enter(game) end
    saved = Par.Serialize(game.run)
    error(DOOR, 0)
  end
  local ok, err = pcall(Run.Play, "run" .. i, "good")
  State.EnterBoss = enter
  if not ok and err ~= DOOR then error(err, 0) end
  return saved or false
end

-- A saved run with the swapped talents; a capstone upgrade left without its capstone is an error.
local function doorRun(text, swap)
  local run = assert(loadstring("return " .. text))()
  for word in (swap or ""):gmatch("[^+]+") do
    local none = tonumber(word:match("^none(%d)$"))
    if none then run.talents[none] = State.NO_TALENT
    else
      local t = assert(ns.Talents[Run.SHORT[word] or word], "no talent called " .. word)
      run.talents[t.tier] = t.id
    end
  end
  for _, id in pairs(run.talents) do
    local t = ns.Talents[id]
    assert(not (t and t.needs) or State.HasTalent(run, t.needs), tostring(id) .. " without its capstone: swap tier 6 too")
  end
  return run
end

-- The two path fights of the act's last floor, each from full HP, as one result.
local function playRooms(text, botName, swap)
  local res = { won = 0, lost = 0, rounds = 0 }
  for _, room in ipairs({ 2, 3 }) do
    local run = doorRun(text, swap)
    run.stage, run.floorIndex, run.camped, run.player, run.fight = "floor", ns.Balance.run.floorsPerAct, false, nil, nil
    run.explored, run.cleared, run.shops, run.loot, run.offer, run.pending, run.shield = {}, {}, {}, {}, nil, nil, 0
    run.hp = State.MaxHp(run)
    local game = State.Load(run)
    game.realFights = true
    local full, f = run.hp, Run.EnterRoom(game, room)
    if Run.PlayFight(game, botName) == "won" then
      res.won, res.rounds, res.lost = res.won + 1, res.rounds + f.round, res.lost + (full - run.hp) / full
    end
  end
  return res
end

local function playOne(text, botName, swap)
  local game = State.Load(doorRun(text, swap))
  game.realFights = true
  assert(game:EnterBoss())
  game:Camp()
  while game:CanEat() do game:Eat() end
  local res = { hpIn = game.run.hp, did = {}, hurt = {}, cast = {} }
  local act = AI.Act
  AI.Act = function(fight, e, events) -- counts the real fight's moves, not the bots' previews
    if fight ~= game:Fight() then return act(fight, e, events) end
    local hero = ns.Combat.Hero(fight)
    local hp, lock = hero.hp, e.lock and e.lock.move -- "attack" or "charge": what a melee Heart meant to do
    local far, held = ns.Combat.DistTo(e, hero.x, hero.y), e.frozen and "rooted" or e.stunned and "stunned" or ""
    local plan = act(fight, e, events)
    local name = (ns.Monsters[e.kind].heart and "heart" or e.kind) .. "." .. tostring(plan and plan.kind)
    if lock == "charge" and plan.kind ~= "charge" then -- why it didn't rush
      name = "heart.charge>" .. plan.kind .. (held ~= "" and "/" .. held or far <= 1 and "/beside" or far > 5 and "/far" or "/noline")
    end
    res.did[name] = (res.did[name] or 0) + 1
    if hero.hp < hp then
      res.hurt[name] = (res.hurt[name] or 0) + hp - hero.hp
      res.hits = (res.hits or 0) + 1
    end
    return plan
  end
  local f = Run.EnterRoom(game, 2)
  local command = game.FightCommand -- counts what the hero casts
  game.FightCommand = function(self, cmd)
    if cmd.op == "use" then res.cast[cmd.ability] = (res.cast[cmd.ability] or 0) + 1 end
    return command(self, cmd)
  end
  res.outcome = Run.PlayFight(game, botName)
  AI.Act = act
  res.rounds, res.phase, res.hpOut = f.round, f.units[2].phase, game.run.hp
  return res
end

local function load(file)
  return assert(loadfile(file))()
end

if arg[1] == "__worker" then
  local k, jobs, n, what, file, bot, act, spec, swap = unpack(arg, 2)
  Sim.spec = spec
  local doors = what ~= "save" and load(file)
  Par.Worker(k, jobs, n, function(i)
    if what == "save" then return saveOne(i, tonumber(act)) end
    return (what == "rooms" and playRooms or playOne)(doors[i], bot, swap)
  end)
end

Par.TakeArg(arg)
Sim.TakeSpec(arg)
Sim.spec = Sim.spec or "frost"
local act, n, swap = 3, nil, ""
for i = #arg, 1, -1 do
  local a, r = arg[i]:match("^act=(%d+)$"), arg[i]:match("^%a+=(%d+)$")
  local s = arg[i]:match("^swap=(.+)$")
  if s then swap = s; table.remove(arg, i)
  elseif a then act = tonumber(a); table.remove(arg, i)
  elseif r then n = tonumber(r); table.remove(arg, i) end
end
local what, file, bot = arg[1], arg[2], arg[3] or "good"
local t0 = os.time()

if what == "save" then
  n = n or 200
  local out = Par.Batch(n, function(i) return saveOne(i, act) end, "Tools/heartsim.lua", { what, file, bot, act, Sim.spec })
  local doors = {}
  for i = 1, n do if out[i] then doors[#doors + 1] = out[i] end end
  local h = assert(io.open(file, "wb"))
  h:write("return ", Par.Serialize(doors), "\n")
  h:close()
  print(("%s: %d of %d runs reached act %d's boss door (%d s)"):format(Sim.spec, #doors, n, act, os.time() - t0))
  return
end

local doors = load(file)
n = math.min(n or 100, #doors)
local out = Par.Batch(n, function(i) return (what == "rooms" and playRooms or playOne)(doors[i], bot, swap) end,
  "Tools/heartsim.lua", { what, file, bot, act, Sim.spec, swap })
local label = Sim.spec .. " " .. bot .. (swap ~= "" and " " .. swap or "")
if what == "rooms" then
  local w, r, l = 0, 0, 0
  for _, x in ipairs(out) do w, r, l = w + x.won, r + x.rounds, l + x.lost end
  print(("%s rooms: won %d%% of %d; wins: %.1f rounds, %d%% of HP lost (%d s)"):format(label, math.floor(w / (2 * n) * 100 + 0.5), 2 * n,
    r / math.max(1, w), math.floor(l / math.max(1, w) * 100 + 0.5), os.time() - t0))
  return
end
local wins, hit, stalled, died, hpIn, hpOut, share, rounds, did, hurt, cast = 0, 0, 0, { 0, 0, 0 }, {}, {}, {}, {}, {}, {}, {}
for _, r in ipairs(out) do
  if r.hits then hit = hit + 1 end
  if r.outcome == "stalled" then stalled = stalled + 1 end
  if r.outcome == "won" then
    wins = wins + 1
    hpIn[#hpIn + 1], hpOut[#hpOut + 1], rounds[#rounds + 1] = r.hpIn, r.hpOut, r.rounds
    share[#share + 1] = (r.hpIn - r.hpOut) / r.hpIn
  else died[r.phase] = died[r.phase] + 1 end
  for k, v in pairs(r.cast) do cast[k] = (cast[k] or 0) + v end
  for k, v in pairs(r.did) do did[k] = (did[k] or 0) + v end
  for k, v in pairs(r.hurt) do hurt[k] = (hurt[k] or 0) + v end
end
local function median(l) table.sort(l) return l[math.max(1, math.ceil(#l / 2))] or 0 end
print(("%s %s: won %d%% of %d; hit in %d%%; wins: HP %d -> %d, median loss %d%%, %d rounds; losses by phase %d/%d/%d%s (%d s)"):format(
  label, "heart", math.floor(wins / n * 100 + 0.5), n, math.floor(hit / n * 100 + 0.5), median(hpIn), median(hpOut),
  math.floor(median(share) * 100 + 0.5), median(rounds), died[1], died[2], died[3],
  stalled > 0 and ("; %d stalled"):format(stalled) or "", os.time() - t0))
local names = {}
for k in pairs(did) do names[#names + 1] = k end
table.sort(names)
for i, k in ipairs(names) do names[i] = ("%s %.1f (%.0f HP)"):format(k, did[k] / n, (hurt[k] or 0) / n) end
print("  a fight, on average: " .. table.concat(names, ", "))
names = {}
for k in pairs(cast) do names[#names + 1] = k end
table.sort(names)
for i, k in ipairs(names) do names[i] = ("%s %.2f"):format(k, cast[k] / n) end
print("  the hero casts: " .. table.concat(names, ", "))
