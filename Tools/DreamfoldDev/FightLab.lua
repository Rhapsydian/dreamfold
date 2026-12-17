-- The Fight lab (D176): any enemies, in any act, and tools to bend the fight while it runs.
--
-- A lab fight is a test run standing outside one room whose group is yours: run.lab =
-- { act, floor, stage, room, enemies }. The game still places the enemies, starts the fight when
-- you cross the threshold and plays it; only its pick of the group is replaced (FightGroup below).
-- The room follows from the enemies: a boss gets the boss hall, an elite the gatekeeper's room
-- (act's last floor, with its bone pile), anyone else the first path room.

local ADDON, ns = ...
local D, Session = ns.game, ns.Session
local State, Combat = D.State, D.Combat

local Lab = {}
ns.FightLab = Lab

Lab.MAX = 4

-- Every enemy type, bosses and elites last. The boss's own guests arrive by themselves.
Lab.KINDS = {}
for id, m in pairs(D.Monsters) do
  if not m.guest then Lab.KINDS[#Lab.KINDS + 1] = id end
end
local TIERS = { elite = 1, boss = 2 }
table.sort(Lab.KINDS, function(a, b)
  local ta, tb = TIERS[D.Monsters[a].tier] or 0, TIERS[D.Monsters[b].tier] or 0
  if ta ~= tb then return ta < tb end
  return a < b
end)

-- The ready-made groups, as the game lists them.
Lab.GROUPS = {}
for _, list in ipairs({ D.Encounters.normal, D.Encounters.elite, D.Encounters.boss }) do
  for _, g in ipairs(list) do Lab.GROUPS[#Lab.GROUPS + 1] = g end
end
for act = 1, 3 do -- the Hearts of single acts
  for _, g in ipairs((D.Encounters.bossOf or {})[act] or {}) do Lab.GROUPS[#Lab.GROUPS + 1] = g end
end

local function tierIn(enemies, tier)
  for _, kind in ipairs(enemies) do if D.Monsters[kind].tier == tier then return true end end
  return false
end

---------------------------------------------------------------------------
-- The game's functions the lab bends
---------------------------------------------------------------------------

-- The lab setup, if roomId is its room on the floor it was made for.
local function labOf(run, roomId)
  local lab = run.lab
  if lab and lab.room == roomId and lab.act == run.act and lab.floor == run.floorIndex
    and lab.stage == run.stage then return lab end
end

-- A room has 2-4 enemy spots; a bigger group gets more, clear of the doors, the bone piles and a
-- boss's four tiles. Seeded, so a restart places them the same.
local function addSpots(game, roomId, enemies)
  local room = game.floor.rooms[roomId]
  if #room.spots >= #enemies then return end
  local taken = {}
  local function take(x, y) taken[y * 1000 + x] = true end
  for i, s in ipairs(room.spots) do
    local far = (enemies[i] and D.Monsters[enemies[i]].size or 1) - 1
    for y = s.y, s.y + far do for x = s.x, s.x + far do take(x, y) end end
  end
  for _, c in ipairs(room.corpses or {}) do take(c.x or c[1], c.y or c[2]) end
  local rng = D.RNG.new(game:FightSeed(roomId) .. "/lab")
  for gap = 2, 1, -1 do
    local free = D.MapGen.AwayFromDoors(game.floor, room, gap)
    rng:shuffle(free)
    for _, t in ipairs(free) do
      if #room.spots >= #enemies then return end
      if not taken[t.y * 1000 + t.x] then
        room.spots[#room.spots + 1] = t
        take(t.x, t.y)
      end
    end
  end
end

-- The game draws the group from a list; in the lab's room every list is just yours.
local fightGroup = State.FightGroup
function State:FightGroup(roomId)
  local lab = labOf(self.run, roomId)
  if not lab or not lab.enemies then return fightGroup(self, roomId) end
  addSpots(self, roomId, lab.enemies)
  local E, mine = D.Encounters, { lab.enemies }
  local groups, elite, boss = State.Groups, E.elite, State.BossGroups
  State.Groups, E.elite, State.BossGroups = function() return mine end, mine, function() return mine end
  local fine, result = pcall(fightGroup, self, roomId)
  State.Groups, E.elite, State.BossGroups = groups, elite, boss
  if not fine then error(result, 0) end
  return result
end

-- What Restart goes back to: the run as it crossed the threshold, put back outside the door.
local function remember(run)
  local start = Combat.Clone(run)
  start.fight = nil
  start.player = { x = run.lab.door.x, y = run.lab.door.y }
  ns.db.labStart = start
end

local startFight = State.StartFight
function State:StartFight(roomId)
  if Session.Active() and labOf(self.run, roomId) then remember(self.run) end
  local fight = startFight(self, roomId)
  local lab = Session.Active() and labOf(self.run, roomId)
  if lab and lab.foeHp then
    for _, u in ipairs(Combat.Living(fight, "enemy")) do u.hp = math.min(u.hp, lab.foeHp) end
  end
  return fight
end

-- "Can't die": { friend, enemy }, on test runs only. Hits show their true numbers, and one that
-- would kill refills HP instead. A clone takes the hit first, to see whether it would.
local function cantDie() ns.db.cantDie = ns.db.cantDie or {} return ns.db.cantDie end
local SPARE = 100000
local damage = Combat.Damage
function Combat.Damage(fight, u, amount, events, opts)
  if u.dead or not Session.Active() or not cantDie()[u.side] then return damage(fight, u, amount, events, opts) end
  local try = Combat.Clone(fight)
  damage(try, try.units[u.id], amount, {}, Combat.Clone(opts))
  if not try.units[u.id].dead then return damage(fight, u, amount, events, opts) end
  u.hp = u.hp + SPARE
  local dealt = damage(fight, u, amount, events, opts)
  u.hp = u.maxHp
  return dealt
end

---------------------------------------------------------------------------
-- Starting
---------------------------------------------------------------------------

-- The tile outside a room's door: where the way there from the entry is about to go in.
local function outside(game, roomId)
  local floor, r = game.floor, game.floor.rooms[roomId]
  local path = D.Pathfinding.Find(function(x, y) return game:IsWalkable(x, y) end, floor.w,
    floor.entry.x, floor.entry.y, r.x + math.floor(r.w / 2), r.y + math.floor(r.h / 2)) or {}
  for i, t in ipairs(path) do
    local at = floor.index(t.x, t.y)
    if floor.roomAt[at] == roomId and floor.tiles[at] == D.MapGen.T.FLOOR then
      return path[i - 2] or path[i - 1] or floor.entry
    end
  end
  return floor.entry
end

-- Sets up a fight: { act, enemies, seed, quick, me, them, loadout }.
--   enemies  up to 4 types; nil or empty: whoever the room holds
--   seed     the room's; nil rolls a new one
--   quick    skip unpicked talents, so no pick screen is in the way (a report's Start)
--   me, them whether you and they can't die; nil leaves it as it is
--   loadout  what to wear and know for it (Loadout.Apply)
--   foeHp    the enemies start with at most this much HP
--   spec     a run of this spec (a fresh one if the run is another's)
function Lab.Start(o)
  local enemies
  if o.enemies and #o.enemies > 0 then
    enemies = {}
    for i = 1, math.min(#o.enemies, Lab.MAX) do
      -- a boss goes first: the hall's own spot is his
      if D.Monsters[o.enemies[i]].boss then table.insert(enemies, 1, o.enemies[i])
      else enemies[#enemies + 1] = o.enemies[i] end
    end
  end
  local boss, elite = enemies and tierIn(enemies, "boss"), enemies and tierIn(enemies, "elite")
  local place = boss and "boss" or elite and "floor" .. D.Balance.run.floorsPerAct or "floor1"
  if not ns.GoTo({ act = o.act or 1, place = place, seed = o.seed, spec = o.spec }) then return false end
  if o.me ~= nil then cantDie().friend = o.me end
  if o.them ~= nil then cantDie().enemy = o.them end
  local game = D.Explore.GetGame()
  local run = game.run
  local room = elite and not boss and 3 or 2
  local door = outside(game, room)
  if o.loadout then ns.Loadout.Apply(run, o.loadout) end
  if o.quick then State.SkipTalents(run) end
  run.lab = { act = run.act, floor = run.floorIndex, stage = run.stage, room = room, enemies = enemies, foeHp = o.foeHp,
              door = { x = door.x, y = door.y } }
  run.player = { x = door.x, y = door.y }
  run.explored = {}
  D.Explore.SwitchRun(run)
  D.GridRenderer.Follow(true)
  remember(run)
  ns.Say("Walk through the door to start the fight.")
  return true
end

-- The last lab fight again: same room, enemies, HP and loadout. Works mid-fight and after a death.
function Lab.Restart()
  local start = ns.db.labStart
  if not start then ns.Say("Start a lab fight first.") return false end
  if not Session.Ready() then return false end
  Session.Begin()
  D.Fight.targeting = nil
  if D.Summary.IsShown() then D.Summary.Dismiss(false) end
  D.Explore.SwitchRun(Combat.Clone(start))
  D.GridRenderer.Follow(true)
  return true
end

---------------------------------------------------------------------------
-- During a fight
---------------------------------------------------------------------------

-- The fight, if it can be changed now: a test run, on your turn, with nothing playing.
function Lab.Fight()
  local f = D.Fight.Get()
  return Session.Active() and f and f.phase == "player" and not D.Fight.Locked() and f or nil
end

-- Runs fn(fight), then reworks the enemies' intents and redraws. Steps can't be undone past it.
-- What an enemy has already locked in for this round stays locked.
function Lab.Edit(fn)
  local f = Lab.Fight()
  if not f or InCombatLockdown() or D.Fight.Wait() then ns.Say("Only on your turn, in a test fight.") return false end
  fn(f)
  Combat.Hero(f).undo = nil
  D.AI.Refresh(f, {})
  D.FightHover.Invalidate()
  D.FightPanels.Update()
  D.GridRenderer.Refresh()
  return true
end

-- by: a number of HP, or nil for full. Never kills.
function Lab.Hp(id, by)
  return Lab.Edit(function(f)
    local u = f.units[id]
    if not u or u.dead then return end
    u.hp = by and math.max(1, math.min(u.maxHp, u.hp + by)) or u.maxHp
    u.ceiling = math.max(u.ceiling or 0, u.hp) -- so heals work up to it (D54)
  end)
end

-- Yours are ready now, the enemies' from their next round. An enemy keeps the round it last used
-- a trick in a field named <trick>At.
function Lab.Cooldowns()
  return Lab.Edit(function(f)
    for _, u in ipairs(f.units) do
      if u.side == "friend" then u.cd, u.spent = {}, nil
      else
        local used = {}
        for k, v in pairs(u) do if type(v) == "number" and k:find("%lAt$") then used[#used + 1] = k end end
        for _, k in ipairs(used) do u[k] = nil end
      end
    end
  end)
end

function Lab.Refill()
  return Lab.Edit(function(f)
    local h = Combat.Hero(f)
    h.moveLeft, h.action, h.instant, h.extraActions = Combat.MoveOf(h), false, false, nil
    if h.maxMana then h.mana = h.maxMana end
  end)
end

-- Drops the boss to where his next phase begins and has him announce it now, in place of what he
-- had planned; he changes when you end your turn. Pressed again, it goes on to the one after: the
-- phase in between is skipped, so phase 2's guests don't come.
function Lab.NextPhase()
  local f = Lab.Fight()
  local e = f and D.Boss.Find(f)
  local phase = e and (e.lock and e.lock.phase or e.phase or 1)
  if not e or phase >= D.Boss.PHASES then ns.Say("No boss with a phase to go.") return false end
  return Lab.Edit(function()
    e.phase, e.lock = phase, nil
    e.hp = math.min(e.hp, D.Boss.PhaseHp(e, phase + 1))
    D.Boss.Announce(f, e, {})
  end)
end

function Lab.CantDie(side, on)
  cantDie()[side] = on
  D.FightHover.Invalidate() -- previews show who'd fall
end

---------------------------------------------------------------------------
-- The tab
---------------------------------------------------------------------------

local LEFT, LINE = 62, 26
local page
local group, ready, target = {}, 0, nil -- the enemies picked, the ready-made group shown, a unit id
local lastSeed

local function nameOf(kind) return kind:sub(1, 1):upper() .. kind:sub(2) end -- the full names are too long

local function add(kind)
  if #group >= Lab.MAX then return end
  if D.Monsters[kind].boss and tierIn(group, "boss") then return end
  group[#group + 1] = kind
end

local function showReady(step)
  ready = (ready + step - 1) % #Lab.GROUPS + 1
  group = {}
  for i, kind in ipairs(Lab.GROUPS[ready]) do group[i] = kind end
end

-- The unit the HP buttons change: the one chosen, else the first enemy standing.
local function targetIn(f)
  local u = f and target and f.units[target]
  if u and not u.dead then return u end
  return f and (Combat.Living(f, "enemy")[1] or Combat.Hero(f)) or nil
end

local function nextTarget()
  local f = Lab.Fight()
  if not f then return end
  local living, now = Combat.Living(f), targetIn(f)
  for i, u in ipairs(living) do
    if u == now then target = living[i % #living + 1].id return end
  end
end

local function refresh()
  for i, b in ipairs(page.slots) do
    b:SetText(group[i] and nameOf(group[i]) or "-")
    b:SetEnabled(group[i] ~= nil)
  end
  page.hint:SetText(#group == 0 and "Empty: whoever the room holds." or "Click one to take it out.")
  local f = Lab.Fight()
  for _, b in ipairs(page.inFight) do b:SetEnabled(f ~= nil) end
  local u = targetIn(f)
  page.target:SetText(u and ("%s %d/%d"):format(D.Fight.Name(f, u), u.hp, u.maxHp) or "No fight")
  page.restart:SetEnabled(ns.db.labStart ~= nil)
  local safe = cantDie()
  page.me:SetText(safe.friend and "You: can't die" or "You: can die")
  page.them:SetText(safe.enemy and "Enemies: can't die" or "Enemies: can die")
end

ns.AddTab("Fight lab", function(p)
  page = p
  p.slots, p.inFight, p.kinds = {}, {}, {}
  local y = 0
  local function button(text, width, x, fn, inFight)
    local b = ns.Button(p, text, width, function() fn() refresh() end)
    b:SetPoint("TOPLEFT", x, y)
    if inFight then p.inFight[#p.inFight + 1] = b end
    return b
  end

  local acts = {}
  for n = 1, D.Balance.run.acts do acts[n] = { n, tostring(n) } end
  ns.Label(p, "Act", 0, y - 5)
  p.act = ns.Choices(p, LEFT, y, 40, 6, acts)
  p.act:Set(1)
  p.keep = button("Room: new", 110, 210, function()
    p.keeping = not p.keeping
    p.keep:SetText(p.keeping and "Room: same" or "Room: new")
  end)
  y = y - LINE - 6

  ns.Label(p, "Add", 0, y - 5)
  for i, kind in ipairs(Lab.KINDS) do
    p.kinds[kind] = button(nameOf(kind), 89, LEFT + ((i - 1) % 4) * 93, function() add(kind) end)
    if i % 4 == 0 or i == #Lab.KINDS then y = y - LINE end
  end
  ns.Label(p, "Group", 0, y - 5)
  for i = 1, Lab.MAX do
    p.slots[i] = button("-", 89, LEFT + (i - 1) * 93, function() table.remove(group, i) end)
  end
  y = y - LINE
  button("<", 28, LEFT, function() showReady(-1) end)
  p.ready = button("Ready-made >", 110, LEFT + 32, function() showReady(1) end)
  button("Clear", 60, LEFT + 146, function() group = {} end)
  p.start = button("Start", 96, LEFT + 272, function()
    lastSeed = p.keeping and lastSeed or ns.FreshSeed()
    Lab.Start({ act = p.act.value, enemies = group, seed = lastSeed })
  end)
  y = y - LINE
  p.hint = ns.Label(p, "", LEFT, y - 2, "GameFontDisableSmall")
  y = y - 24

  ns.Label(p, "In fight", 0, y - 5)
  p.target = button("", 178, LEFT, nextTarget, true)
  local function hp(by)
    return function() local u = targetIn(Lab.Fight()) if u then Lab.Hp(u.id, by) end end
  end
  p.hp = {}
  for i, o in ipairs({ { "-10", -10 }, { "-1", -1 }, { "+1", 1 }, { "+10", 10 }, { "Full" } }) do
    p.hp[i] = button(o[1], 36, LEFT + 182 + (i - 1) * 38, hp(o[2]), true)
  end
  y = y - LINE
  p.cooldowns = button("Cooldowns", 89, LEFT, Lab.Cooldowns, true)
  p.refill = button("Refill turn", 89, LEFT + 93, Lab.Refill, true)
  p.phase = button("Next phase", 89, LEFT + 186, Lab.NextPhase, true)
  p.restart = button("Restart", 89, LEFT + 279, Lab.Restart)
  y = y - LINE
  p.me = button("", 150, LEFT, function() Lab.CantDie("friend", not cantDie().friend) end)
  p.them = button("", 150, LEFT + 154, function() Lab.CantDie("enemy", not cantDie().enemy) end)
end, function() refresh() end, 3)
