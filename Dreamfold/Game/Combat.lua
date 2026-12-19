-- The fight engine (combat.md, frost-mage.md). Pure Lua, no WoW API.
--
-- A fight is PLAIN DATA (no functions or metatables), so it saves with the run as
-- run.fight and clones cheaply for previews (D70). Everything here is a function over it.
--
-- fight = {
--   kind    "normal" | "elite" | "boss"
--   round   1, 2, ...           phase "player" | "enemy" | "won" | "lost"
--   arena   { x, y, w, h }      the room interior, in floor coordinates
--   blocked { [key] = true }    props and pillars: impassable, block sight
--   void    { [key] = true }    collapsed tiles (D81): impassable, don't block sight
--   corpses { [key] = true }    bone piles a Necromancer can raise from (session 10); only in
--                               fights that start with the table, where enemies that die
--                               (not summoned ones) leave one. Walkable; a unit on one blocks it
--   rng     { s1, s2 }          the fight's own RNG state (per-fight seed)
--   surprised  true while enemies skip their first phase (D51)
--   quiet      set on the sim bots' search clones: skips the live intent refresh, which only
--              feeds the display (enemy turns recompute their plans when they act)
--   storms  { { x, y, left, source }... }  Blizzards on the ground (T4): the middle tile and the
--              strikes still to come, one as each of your phases begins (Combat.TickStorms)
--   units   { unit... }         index = unit id; the dead stay in the list
-- }
-- unit = {
--   id, side = "friend" | "enemy", kind (spec id or monster id), tier "normal"|"elite"|"boss"
--   x, y, hp, maxHp, ceiling (D54), armor, dead
--   size    nil = 1 tile; 2 = a 2x2 boss (D34), with x, y its top-left tile. Measure to a unit
--           with DistTo / DistAt and find it with UnitAt or Covers, never by comparing x and y
--   friends: talents { id... } and abilities { id... } (the bar: the spec's kit plus learned ones),
--            mana, maxMana (nil for a spec with no resource), cd { [abilityId] = turns }, moveLeft, action, instant (slot used),
--            rage, maxRage (Arms, D200), litUntil (Overpower ready through that round: a kill readies
--            it, D224), fingers and fingersReady (Fingers of Frost: Chill counted, and its charge),
--            thrill (Bloodthrill's count), rushUntil (Victory Rush's heal waits on your next melee hit, D226), shout (Battle Shout's bonus), shoutReady,
--            spent { [abilityId] = true } (a once-per-fight ability, used),
--            brainReady (Brain Freeze: your next Frostbolt is an Instant), heldNow (no Instants this turn),
--            veinsUntil, recklessUntil (Icy Veins and Recklessness: on through that round, nil when off),
--            undo = { x, y, moveLeft } or nil   (D72 / D80: steps since the last Action/Instant)
--   enemies: chill, frozen, resolveAdd (D53), intent (Game/AI.lua), rank (1-3, B1; nil = 1),
--            bleed { damage, turns, source } (Rend), wounds { left, turns, source } (Deep Wounds: the
--            damage still to come, spread over its turns),
--            stunned ("stun" | "stagger", until its next turn is over), displaced (an aim lost, D178)
-- }
--
-- Commands return true, events or false, reason. Events are { type = ..., ... } tables for
-- the UI and the combat log: move, blink, damage, chill, frozen, shatter, heal, death, won, lost.

local ADDON, ns = ...

local Combat = {}
ns.Combat = Combat

local function B() return ns.Balance end

function Combat.Key(x, y) return y * 1000 + x end
local key = Combat.Key

function Combat.Dist(ax, ay, bx, by)
  return math.max(math.abs(ax - bx), math.abs(ay - by))
end

-- Distance from unit u to tile (tx, ty), counted from the nearest tile it occupies (D66).
-- DistAt measures as if u stood at (x, y); 0 means u covers the tile.
function Combat.DistAt(u, x, y, tx, ty)
  local far = (u.size or 1) - 1
  return math.max(x - tx, tx - x - far, y - ty, ty - y - far, 0)
end

function Combat.DistTo(u, tx, ty)
  return Combat.DistAt(u, u.x, u.y, tx, ty)
end

-- Does unit u stand on (x, y)?
function Combat.Covers(u, x, y)
  local n = u.size or 1
  return x >= u.x and y >= u.y and x < u.x + n and y < u.y + n
end

---------------------------------------------------------------------------
-- Building a fight
---------------------------------------------------------------------------

-- spec = { kind, arena = {x,y,w,h}, blocked = {{x,y}...}, seed, surprised, objective = {x,y},
--          corpses = {{x,y}...} (a fight with a Necromancer; may be empty),
--          heroes = { { spec = "frost", x, y, hp, talents = { id... } } ... },
--          enemies = { { kind = "brute", x, y, tier } ... } }
function Combat.New(spec)
  local fight = {
    kind = spec.kind or "normal", round = 1, phase = "player",
    arena = { x = spec.arena.x, y = spec.arena.y, w = spec.arena.w, h = spec.arena.h },
    blocked = {}, void = {}, units = {},
    rng = ns.RNG.new(spec.seed or 1):state(),
    surprised = spec.surprised or nil,
    objective = spec.objective, -- {x, y}: what a Warden guards first (session 09); none yet
    rank = spec.rank and spec.rank > 1 and spec.rank or nil, -- the act's enemy rank (B1)
  }
  for _, b in ipairs(spec.blocked or {}) do fight.blocked[key(b.x or b[1], b.y or b[2])] = true end
  if spec.corpses then
    fight.corpses = {}
    for _, c in ipairs(spec.corpses) do fight.corpses[key(c.x or c[1], c.y or c[2])] = true end
  end
  for _, h in ipairs(spec.heroes or {}) do Combat.AddHero(fight, h) end
  for _, e in ipairs(spec.enemies or {}) do Combat.AddEnemy(fight, e) end
  -- Frayed Echoes (session 13, D142): the fight's enemies start with less HP (at least 1).
  local loss = spec.rules and spec.rules.enemyHpLoss
  if loss then
    for _, u in ipairs(fight.units) do
      if u.side == "enemy" then u.hp = math.max(1, u.hp - loss); u.ceiling = u.hp end
    end
  end
  if ns.Turn and not spec.preview then ns.Turn.StartPlayerPhase(fight, {}) end -- preview: only a look (D195)
  return fight
end

function Combat.AddHero(fight, h)
  local stats = B().heroes[h.spec]
  local mana = (stats.mana or 0) > 0 and stats.mana or nil -- a pool of 0: no Mana
  local u = {
    id = #fight.units + 1, side = "friend", kind = h.spec, tier = "normal",
    x = h.x, y = h.y, maxHp = h.maxHp or stats.hp, armor = h.armor or 0,
    mana = mana, maxMana = mana, cd = {},
    moveLeft = B().move, action = false, instant = false,
  }
  -- Rage (D200): a spec with a Rage pool starts every fight at 0. shoutReady: the act's Battle
  -- Shout is unspent (D221; State passes shout = false once it's used).
  if (stats.rage or 0) > 0 then u.rage, u.maxRage = 0, stats.rage end
  if ns.Specs and ns.Specs[h.spec] and ns.Specs[h.spec].opening and h.shout ~= false then u.shoutReady = true end
  -- Gear and Reveries (session 13, Game/Economy.lua): generic rules, never ability ids (D141).
  --   damage    added to every damaging hit you deal      firstHit  added to your first one
  --   freeCast  your first cast with a Move cost costs none  bloom  a flower's heal (see below)
  -- firstHitUsed / freeCastUsed mark them spent for this fight.
  -- An awake item's effect (D203) is here under its name, with its numbers (Balance.items):
  --   freeSpell { every }, killMana { mana }, near { range, damage }, startShield { shield },
  --   firstMove { move } (Turn), lowShield { below, shield }; longReach: a staff in hand;
  --   trinket { id, q }: the worn trinket, an ability on the bar (D204)
  -- And Reveries of session 22 (D206): missMove (Turn: extra Move after a miss), overkill (a kill's
  --   leftover damage, this far), killAction (extra Actions, first kill), maxMana, mote (Mana
  --   from one), shatterReady (the ability a Shatter makes ready)
  -- Boss relics (D205): move (extra each turn), taken (added to enemy hits on you), startActions
  --   (extra on turn 1), holdInstants (no Instants for this many turns), regen (extra Mana back),
  --   startMana (the share you start with), easyFreeze (less Chill for elites and bosses: an
  --   enemy's easyFreeze, below), slowBlink (a movement ability's cooldown is this much longer)
  -- Legendaries (D207): empower { casts }: after a movement ability your next spell this turn is free and
  --   cast that often (u.empowered); lastStand { hp }: survives a killing blow (u.lastStandUsed)
  -- Arms (D212): lowHit { below, damage } (the Axe), firstSlow { move } (the Mace: u.maced on the enemy),
  --   missHit { damage } (the Sword: u.evadeHit, Turn), cleave { rage } (Gorehowl), startRage and
  --   hitRage (Boiling Blood), creed { damage, cost } (Executioner's Creed), carryRage (Lingering
  --   Rage: State), killRage (Red Harvest), killReady (Momentum: the ability a kill readies)
  -- manaSpells counts the spells with a Mana cost; lowShieldUsed marks that one spent.
  if h.mods then u.mods = Combat.Clone(h.mods) end
  if u.mana and u.mods and u.mods.maxMana then u.maxMana = u.maxMana + u.mods.maxMana; u.mana = u.maxMana end
  if u.mana and u.mods and u.mods.startMana then u.mana = math.floor(u.maxMana * u.mods.startMana) end
  -- Arms' items (D212): Boiling Blood's start, and Lingering Rage's carried Rage.
  if u.rage then u.rage = math.min(u.maxRage, ((u.mods and u.mods.startRage) or 0) + (h.rage or 0)) end
  -- Talents (session 12): plain id lists, so the fight still saves and clones as data.
  u.talents, u.abilities = {}, {}
  for _, id in ipairs(h.talents or {}) do u.talents[#u.talents + 1] = id end
  local kit = ns.Specs and ns.Specs[h.spec]
  for _, id in ipairs(kit and kit.abilities or {}) do u.abilities[#u.abilities + 1] = id end
  for _, id in ipairs(u.talents) do
    local t = ns.Talents and ns.Talents[id]
    if t and t.learns and ns.Abilities[t.learns] then u.abilities[#u.abilities + 1] = t.learns end
  end
  if u.mods and u.mods.trinket then u.abilities[#u.abilities + 1] = u.mods.trinket.id end
  Combat.GainRage(u, Combat.AngerRage(u)) -- Anger Management (T5), on top of Boiling Blood and Lingering Rage
  u.hp = h.hp or u.maxHp
  u.ceiling = u.hp -- D54: ability heals can't go above the HP you started the fight with
  u.shields, u.shield = {}, 0
  if (h.shield or 0) > 0 then Combat.AddShield(nil, u, h.shield, "fight") end -- Warm Glow (D59)
  if u.mods and u.mods.startShield then Combat.AddShield(nil, u, u.mods.startShield.shield, "fight") end
  fight.units[u.id] = u
  return u
end

-- An enemy's numbers at its rank (B1): its type's monsters entry, with each rank's overrides
-- from II up to its own laid over it. Rank I (and any type with no ranks) is the entry itself.
function Combat.Stats(u)
  local base = B().monsters[u.kind]
  local rank, ranks = u.rank or 1, B().ranks and B().ranks[u.kind]
  if rank <= 1 or not ranks then return base end
  local s = {}
  for k, v in pairs(base) do s[k] = v end
  for r = 2, rank do
    for k, v in pairs(ranks[r] or {}) do s[k] = v end
  end
  return s
end

-- The rank an enemy joins a fight at: its own, else the fight's (the act's), one higher for an
-- elite from act 2 on (capped at III, D62; act 1's stay rank I). Summoned and raised enemies take the fight's.
local function rankFor(fight, e, tier)
  if e.rank then return e.rank end
  local r = fight.rank or 1
  if tier == "elite" and r > 1 then r = math.min(r + 1, 3) end -- act 1's elites stay rank I (B1)
  return r
end

function Combat.AddEnemy(fight, e)
  local tier = e.tier or (ns.Monsters and ns.Monsters[e.kind] and ns.Monsters[e.kind].tier) or "normal"
  local rank = rankFor(fight, e, tier)
  local stats = Combat.Stats({ kind = e.kind, rank = rank })
  local hero = Combat.Hero(fight)
  local scale = tier == "boss" and hero and B().bossHp and B().bossHp[hero.kind] and B().bossHp[hero.kind][e.kind]
  local u = {
    id = #fight.units + 1, side = "enemy", kind = e.kind,
    tier = tier, rank = rank > 1 and rank or nil,
    x = e.x, y = e.y, maxHp = e.hp or math.floor(stats.hp * (scale or 1) + 0.5), armor = e.armor or 0,
    chill = 0, frozen = false, resolveAdd = 0, shields = {}, shield = 0, summoned = e.summoned or nil,
    raisedBy = e.raisedBy, size = e.size or (ns.Monsters and ns.Monsters[e.kind] and ns.Monsters[e.kind].size),
  }
  u.hp, u.ceiling = u.maxHp, u.maxHp
  local h = Combat.Hero(fight)
  if B().resolve[tier] and h and h.mods then u.easyFreeze = h.mods.easyFreeze end -- Unmelting Crystal
  fight.units[u.id] = u
  return u
end

-- A deep copy of plain data: previews and the sim work on clones (D70).
function Combat.Clone(t)
  if type(t) ~= "table" then return t end
  local c = {}
  for k, v in pairs(t) do c[k] = Combat.Clone(v) end
  return c
end

---------------------------------------------------------------------------
-- Queries
---------------------------------------------------------------------------

function Combat.Living(fight, side)
  local list = {}
  for _, u in ipairs(fight.units) do
    if not u.dead and (side == nil or u.side == side) then list[#list + 1] = u end
  end
  return list
end

function Combat.Hero(fight)
  for _, u in ipairs(fight.units) do
    if u.side == "friend" then return u end
  end
end

function Combat.UnitAt(fight, x, y)
  for _, u in ipairs(fight.units) do
    if not u.dead and Combat.Covers(u, x, y) then return u end
  end
end

function Combat.InArena(fight, x, y)
  local a = fight.arena
  return x >= a.x and y >= a.y and x < a.x + a.w and y < a.y + a.h
end

-- Ground you could stand on (ignoring units).
function Combat.Open(fight, x, y)
  local k = key(x, y)
  return Combat.InArena(fight, x, y) and not fight.blocked[k] and not fight.void[k]
end

-- Ground nobody stands on.
function Combat.Free(fight, x, y)
  return Combat.Open(fight, x, y) and Combat.UnitAt(fight, x, y) == nil
end

-- The same two questions for all of unit u's tiles, with u at (x, y). u never blocks itself.
function Combat.OpenFor(fight, u, x, y)
  local far = (u.size or 1) - 1
  for ty = y, y + far do
    for tx = x, x + far do
      if not Combat.Open(fight, tx, ty) then return false end
    end
  end
  return true
end

function Combat.FreeFor(fight, u, x, y)
  if not Combat.OpenFor(fight, u, x, y) then return false end
  local far = (u.size or 1) - 1
  for _, o in ipairs(fight.units) do
    if o ~= u and not o.dead then
      local n = o.size or 1
      if o.x <= x + far and x < o.x + n and o.y <= y + far and y < o.y + n then return false end
    end
  end
  return true
end

-- Line of sight (D49): center to center. Props and living 2x2 units block it; other units and
-- void don't. A big unit never blocks a line that starts or ends on it, or when it's `ignore`.
function Combat.LOS(fight, x0, y0, x1, y1, ignore)
  local big
  for _, u in ipairs(fight.units) do
    if (u.size or 1) > 1 and not u.dead and u ~= ignore
      and not Combat.Covers(u, x0, y0) and not Combat.Covers(u, x1, y1) then
      big = big or {}
      big[#big + 1] = u
    end
  end
  return ns.FOV.LineOfSightWith(function(x, y)
    if not Combat.InArena(fight, x, y) or fight.blocked[key(x, y)] == true then return true end
    if big then
      for _, u in ipairs(big) do if Combat.Covers(u, x, y) then return true end end
    end
    return false
  end, x0, y0, x1, y1)
end

-- Can a spell from (x, y) reach unit t: is one of t's tiles both in range and in sight?
-- Returns true, or false and "range" or "los".
function Combat.CanReach(fight, x, y, t, range)
  if Combat.DistTo(t, x, y) > range then return false, "range" end
  local far = (t.size or 1) - 1
  for ty = t.y, t.y + far do
    for tx = t.x, t.x + far do
      if Combat.Dist(x, y, tx, ty) <= range and Combat.LOS(fight, x, y, tx, ty) then return true end
    end
  end
  return false, "los"
end

-- Chill needed to freeze this unit (D27, D53).
function Combat.FreezeAt(u)
  local r = B().resolve[u.tier]
  if r then return math.max(1, r + (u.resolveAdd or 0) - (u.easyFreeze or 0)) end
  return u.side == "friend" and B().heroFreezeAt or B().freezeAt
end

-- Will a Frozen unit thaw before the coming enemy phase acts (frozen in an earlier round)?
function Combat.WillThaw(fight, u)
  return u.frozen and (u.frozenRound or 0) < fight.round
end

-- The kinds of control on unit u right now (Data/Monsters.lua, D125). A Stagger (D214) is a root
-- plus an interrupt. Being displaced is a moment, kept only to spoil a shot being aimed (D178).
function Combat.ControlOn(u)
  return { slow = (u.chill or 0) > 0, root = u.frozen == true or u.stunned ~= nil,
           stun = u.stunned == "stun", interrupt = u.stunned == "stagger", displace = u.displaced == true }
end

-- Does the control on u stop this ability of its (an intent kind)?
function Combat.Stopped(u, ability)
  local on = Combat.ControlOn(u)
  for kind in pairs(ns.EnemyAbilities[ability].stoppedBy) do
    if on[kind] then return true end
  end
  return false
end

-- A unit's Move this turn: the base, less 1 per Chill stack; 0 for a Frozen or stunned enemy (D27, D214). A rooted
-- hero keeps its Move for casting (D86) and only can't walk (D173: Combat.WalkLeft).
function Combat.MoveOf(u)
  if (u.frozen or u.stunned) and u.side ~= "friend" then return 0 end
  local base = u.side == "friend" and B().move + (u.mods and u.mods.move or 0) or Combat.Stats(u).move
  return math.max(0, base - (u.chill or 0) - (u.slowed or 0)) -- slowed: Hamstring, for one turn (D202)
end

-- How far u can walk right now: its Move left, or none while rooted (Frozen or Hobbled, D173).
function Combat.WalkLeft(u)
  if u.frozen then return 0 end
  return u.moveLeft or 0
end

-- A path for unit u to (x, y) over free tiles (D49, corners D109), or nil.
function Combat.PathFor(fight, u, x, y)
  local function passable(px, py)
    if px == u.x and py == u.y then return true end
    return Combat.Free(fight, px, py)
  end
  local a = fight.arena
  return ns.Pathfinding.Find(passable, a.x + a.w + 2, u.x, u.y, x, y, 2000,
    function(px, py) return Combat.Open(fight, px, py) end)
end

---------------------------------------------------------------------------
-- Effects
---------------------------------------------------------------------------

-- Actions left this turn: the one every turn has, and any extra (Lucid Instant, D206).
function Combat.ActionsLeft(u) return (u.action and 0 or 1) + (u.extraActions or 0) end

local function checkEnd(fight, events)
  if fight.phase == "won" or fight.phase == "lost" then return end
  if #Combat.Living(fight, "friend") == 0 then
    fight.phase = "lost"
    events[#events + 1] = { type = "lost" }
  elseif #Combat.Living(fight, "enemy") == 0 then
    fight.phase = "won"
    events[#events + 1] = { type = "won" }
  end
end
Combat.CheckEnd = checkEnd

-- Summoned enemies fall with the real ones (D115): a Necromancer's skeletons when it dies, and
-- every summoned enemy once no real one is left. So a fight is over when its real enemies are,
-- and the Unraveling's echoes can't keep a won fight going.
local function crumble(fight, dead, events)
  local real = false
  for _, e in ipairs(Combat.Living(fight, "enemy")) do real = real or not e.summoned end
  for _, e in ipairs(Combat.Living(fight, "enemy")) do
    if e.summoned and (not real or e.raisedBy == dead.id) then
      e.hp, e.dead, e.frozen, e.intent = 0, true, false, nil
      events[#events + 1] = { type = "death", unit = e.id, crumble = true }
    end
  end
end

-- Falling Dominoes' next one (D206): the nearest living enemy within range of fallen unit u
-- (ties: the least HP, then the lower id).
function Combat.DominoTarget(fight, u, range)
  local best, bestGap
  for _, o in ipairs(Combat.Living(fight, u.side)) do
    local gap = Combat.UnitGap(o, u)
    if gap <= range and (not best or gap < bestGap or gap == bestGap and o.hp < best.hp) then best, bestGap = o, gap end
  end
  return best
end

-- What a hit from your side adds (session 23), in order: { { id, amount, temp } }. temp: it
-- won't last (a buff, or spent on the hit). u: the enemy hit; nil for a tooltip, which then
-- leaves out what depends on the target (lowHit, near). Combat.Damage and the tooltips both use
-- it, so they can't disagree.
--   weapon, signet  gear and the Violet Signet (mods.damage)   shout     Battle Shout (D210)
--   opening   Opening Strike's first hit                          near      the Dagger
--   axe       the Axe on an enemy below half HP                   evade     the Sword after you evade
function Combat.HitBonuses(src, u)
  local out = {}
  local function add(id, n, temp) if (n or 0) ~= 0 then out[#out + 1] = { id = id, amount = n, temp = temp or nil } end end
  local m = src.mods or {}
  add("weapon", (m.damage or 0) - (m.signet or 0))
  add("signet", m.signet)
  add("shout", src.shout, true)
  if m.firstHit and not src.firstHitUsed then add("opening", m.firstHit, true) end
  if u and m.near and Combat.DistTo(u, src.x, src.y) <= m.near.range then add("near", m.near.damage) end
  if u and m.lowHit and u.hp < u.maxHp * m.lowHit.below then add("axe", m.lowHit.damage) end
  add("evade", src.evadeHit, true)
  return out
end

-- Deals damage after flat armor (combat.md). opts.shatter marks a Shatter for the log;
-- opts.domino a kill's leftover damage, which gets no gear bonus and passes nothing on; opts.flat
-- Charge's impact (D245), which no bonus, gear effect or melee armor changes but which is still a hit of yours.
function Combat.Damage(fight, u, amount, events, opts)
  if u.dead or fight.graced == u.id then return 0 end -- graced: the Shroud ended this enemy phase
  -- Your gear, relics, Reveries and buffs add to each damaging hit (Combat.HitBonuses); a kill's
  -- leftover (domino) and a bleed's tick (D203) take none.
  local src = opts and opts.source and fight.units[opts.source]
  local plain = opts and (opts.domino or opts.tick or opts.flat)
  if src and src.side == "friend" and u.side == "enemy" and amount > 0 and not plain then
    for _, b in ipairs(Combat.HitBonuses(src, u)) do
      amount = amount + b.amount
      if b.id == "opening" then src.firstHitUsed, opts.opening = true, true end
      if b.id == "evade" then src.evadeHit = nil end
    end
  end
  -- Recklessness (T4): half as much again, on top of those and before melee armor.
  if src and src.side == "friend" and u.side == "enemy" and not plain then
    amount = amount + Combat.RecklessBonus(src, amount)
  end
  -- Melee armor (session 23): an elite or boss takes less from each melee hit (u.meleeSwing: the
  -- hit comes from a melee ability, Combat deliveries.melee). A bleed's tick and a kill's leftover aren't hits.
  local guard = src and src.meleeSwing and u.side == "enemy" and B().meleeArmor and B().meleeArmor[u.tier]
  if guard and amount > 0 and not plain then amount = math.max(0, amount - guard) end
  -- A rank III Brute's Sunder (B1): every enemy hit on you lands harder until it wears off.
  if src and src.side == "enemy" and u.side == "friend" and amount > 0 then
    amount = amount + Combat.HitBonus(fight, u, amount)
  end
  local dealt = math.max(0, amount - (u.armor or 0))
  -- Weaponmaster with a mace (D202): your hits go through an enemy's shields.
  local pierce = src and src.side == "friend" and u.side == "enemy" and Combat.HasTalent(src, "weaponmaster")
    and Combat.WeaponKind(src) == "mace"
  local absorbed = pierce and 0 or Combat.DrainShields(u, dealt)
  dealt = dealt - absorbed
  local leftover = math.max(0, dealt - u.hp)
  dealt = dealt - leftover
  -- The Shroud of the Last Guardian (D207): the blow leaves you standing, and the enemy phase ends
  -- there (Turn.EndTurn).
  local stand = u.mods and u.mods.lastStand
  if not stand or u.lastStandUsed or dealt < u.hp then stand = nil end
  if stand then
    dealt = math.max(0, u.hp - stand.hp)
    u.lastStandUsed = true
    if fight.phase == "enemy" then fight.graced = u.id end
  end
  u.hp = u.hp - dealt
  if u.hp > 0 then Combat.TrySplit(fight, u, events) end -- a rank III Echo (B1)
  events[#events + 1] = { type = "damage", unit = u.id, amount = dealt, shatter = opts and opts.shatter or nil,
                          source = opts and opts.source or nil, chime = opts and opts.chime or nil, absorbed = absorbed > 0 and absorbed or nil,
                          opening = opts and opts.opening or nil, domino = opts and opts.domino or nil,
                          bleed = opts and opts.tick or nil }
  if stand then events[#events + 1] = { type = "lastStand", unit = u.id } end
  -- Bloodthrill (T3): every so many times you damage an enemy, a bleed's tick included, Overpower readies.
  if src and src.side == "friend" and u.side == "enemy" and dealt + absorbed > 0 and Combat.HasTalent(src, "bloodthrill") then
    src.thrill = (src.thrill or 0) + 1
    if src.thrill >= B().talents.bloodthrill.every then
      src.thrill = 0
      Combat.ReadyOverpower(fight, src, events, "bloodthrill")
    end
  end
  -- Rage from being hit (D200): a consolation, 1 for each enemy hit that lands, shield or not.
  if u.rage and src and src.side == "enemy" and dealt + absorbed > 0 then
    local cost = u.mods and u.mods.hitRage -- Boiling Blood (D212): it costs you Rage instead
    if cost then
      local lost = math.min(u.rage, cost)
      u.rage = u.rage - lost
      if lost > 0 then events[#events + 1] = { type = "rageLost", unit = u.id, amount = lost } end
    else
      Combat.GainRage(u, B().heroes[u.kind].rageHit or 0, events)
    end
  end
  -- The Mace (D212): your first hit on each enemy slows it on its next turn.
  local slow = src and src.side == "friend" and u.side == "enemy" and src.mods and src.mods.firstSlow
  if slow and u.hp > 0 and not u.maced and not plain then
    u.maced = true
    u.slowed = math.max(u.slowed or 0, slow.move)
    events[#events + 1] = { type = "slowed", unit = u.id, amount = slow.move, mace = true }
  end
  -- The Garb's shield (D203): once a fight, on the first hit that leaves you low.
  local low = u.mods and u.mods.lowShield
  if low and dealt > 0 and u.hp > 0 and not u.lowShieldUsed and u.hp < u.maxHp * low.below then
    u.lowShieldUsed = true
    events[#events + 1] = { type = "shield", unit = u.id, source = u.id,
                            amount = Combat.AddShield(fight, u, low.shield, "fight") }
  end
  if u.hp <= 0 then
    u.dead = true
    u.frozen, u.intent = false, nil
    events[#events + 1] = { type = "death", unit = u.id }
    -- The Wand (D203): your kill gives Mana back.
    if src and src.side == "friend" and u.side == "enemy" and src.mana and src.mods and src.mods.killMana then
      local gain = math.min(src.maxMana - src.mana, src.mods.killMana.mana)
      src.mana = src.mana + gain
      if gain > 0 then events[#events + 1] = { type = "manaBack", unit = src.id, amount = gain } end
    end
    -- Victory Rush (D226): your kill readies a heal on your next melee hit, through your next turn.
    -- A summoned enemy's kill doesn't (session 23: the Heart's adds fed it; rushSummoned = 1 undoes it).
    local hb = src and B().heroes[src.kind]
    local rush = src and src.side == "friend" and u.side == "enemy" and hb and hb.killHeal
    if u.summoned and hb and (hb.rushSummoned or 0) == 0 then rush = nil end
    if rush and rush > 0 and not src.dead then src.rushUntil = fight.round + 1 end
    -- Overpower (D224): your kill readies it, through your next turn; one at a time.
    if src and src.side == "friend" and u.side == "enemy" and not src.dead and Combat.HasAbility(src, "overpower") then
      Combat.ReadyOverpower(fight, src, events)
      local ready = src.mods and src.mods.killReady -- Momentum (D212): Charge is ready again
      if ready and (src.cd[ready] or 0) > 0 then
        src.cd[ready] = nil
        events[#events + 1] = { type = "ready", unit = src.id, ability = ready, from = "momentum" }
      end
    end
    -- Red Harvest (D212): Rage for your kill.
    if src and src.side == "friend" and u.side == "enemy" and not src.dead and src.mods and src.mods.killRage then
      Combat.GainRage(src, src.mods.killRage, events)
    end
    -- A fallen enemy leaves a corpse where a Necromancer fights (session 10).
    if fight.corpses and u.side == "enemy" and not u.summoned then
      fight.corpses[key(u.x, u.y)] = true
      events[#events + 1] = { type = "corpse", x = u.x, y = u.y }
    end
    -- Emerald Bloom (session 13, D142): a flower grows where an enemy falls.
    if u.side == "enemy" and not u.summoned and Combat.BloomHero(fight) then
      fight.flowers = fight.flowers or {}
      fight.flowers[key(u.x, u.y)] = true
      events[#events + 1] = { type = "flower", x = u.x, y = u.y }
    end
    -- Mana Motes (D206): the same, with Mana.
    if u.side == "enemy" and not u.summoned and Combat.MoteHero(fight) then
      fight.motes = fight.motes or {}
      fight.motes[key(u.x, u.y)] = true
      events[#events + 1] = { type = "mote", x = u.x, y = u.y }
    end
    -- Rally (rank III Swarmer, B1): the rest of its kind hit harder for the rest of the fight.
    local rally = u.side == "enemy" and Combat.Stats(u).rally
    if rally then
      local n = 0
      for _, o in ipairs(fight.units) do
        if not o.dead and o.side == "enemy" and o.kind == u.kind then o.rallied = (o.rallied or 0) + rally; n = n + 1 end -- damage
      end
      if n > 0 then events[#events + 1] = { type = "rally", source = u.id, amount = rally } end
    end
    -- Shields this unit was holding up on others go with it (lifetime "source").
    for _, o in ipairs(fight.units) do
      if not o.dead and Combat.DropShields(o, function(l) return l.source == u.id end) > 0 then
        events[#events + 1] = { type = "shieldLost", unit = o.id }
      end
    end
    if u.side == "enemy" and not u.summoned then crumble(fight, u, events) end
    checkEnd(fight, events)
    local mods = src and src.side == "friend" and u.side == "enemy" and fight.phase == "player" and src.mods
    if mods and mods.killAction and not src.killActionUsed then -- Lucid Instant
      src.killActionUsed = true
      src.extraActions = (src.extraActions or 0) + mods.killAction
      events[#events + 1] = { type = "extraAction", unit = src.id }
    end
    if mods and mods.overkill and leftover > 0 and not opts.domino then -- Falling Dominoes
      local nextOne = Combat.DominoTarget(fight, u, mods.overkill)
      if nextOne then
        events[#events + 1] = { type = "domino", unit = nextOne.id, from = u.id }
        Combat.Damage(fight, nextOne, leftover, events, { source = src.id, domino = true })
      end
    end
  end
  return dealt
end

---------------------------------------------------------------------------
-- Shields (session 09): separate layers on a unit, each { amount, lifetime, source, round }.
--   lifetime "fight"   until spent or the fight ends (Warm Glow, D59)
--            "source"  while its giver lives; a giver tops its own layer up, never stacks
--                      (the Warden's shield on its ward)
--            "round"   until that unit's side's next phase begins (single-turn effects)
-- Damage drains the soonest-to-expire layer first: round, then source, then fight.
-- u.shield mirrors the total for display.
---------------------------------------------------------------------------

local DRAIN_ORDER = { round = 1, source = 2, fight = 3 }

local function syncShield(u)
  local total = 0
  for _, l in ipairs(u.shields) do total = total + l.amount end
  u.shield = total
end

-- Adds a layer; a "source" layer from the same giver is topped up to `amount` instead.
-- Returns the shield actually gained.
function Combat.AddShield(fight, u, amount, lifetime, source)
  u.shields = u.shields or {}
  if lifetime == "source" then
    for _, l in ipairs(u.shields) do
      if l.lifetime == "source" and l.source == source then
        local gain = math.max(0, amount - l.amount)
        l.amount = l.amount + gain
        syncShield(u)
        return gain
      end
    end
  end
  table.insert(u.shields, { amount = amount, lifetime = lifetime, source = source,
                            round = fight and fight.round or nil })
  table.sort(u.shields, function(a, b) return DRAIN_ORDER[a.lifetime] < DRAIN_ORDER[b.lifetime] end)
  syncShield(u)
  return amount
end

-- Soaks up to `amount` from the layers in drain order; spent layers go. Returns the soak.
function Combat.DrainShields(u, amount)
  local soaked = 0
  local kept = {}
  for _, l in ipairs(u.shields or {}) do
    local take = math.min(l.amount, amount - soaked)
    l.amount, soaked = l.amount - take, soaked + take
    if l.amount > 0 then kept[#kept + 1] = l end
  end
  u.shields = kept
  syncShield(u)
  return soaked
end

-- Removes the layers `pred` matches. Returns the shield removed.
function Combat.DropShields(u, pred)
  local lost, kept = 0, {}
  for _, l in ipairs(u.shields or {}) do
    if pred(l) then lost = lost + l.amount else kept[#kept + 1] = l end
  end
  u.shields = kept
  syncShield(u)
  return lost
end

-- A side's phase begins: its units' "round" layers from earlier rounds expire.
function Combat.ExpireShields(fight, side, events)
  for _, u in ipairs(Combat.Living(fight, side)) do
    if Combat.DropShields(u, function(l) return l.lifetime == "round" and (l.round or 0) < fight.round end) > 0 then
      events[#events + 1] = { type = "shieldLost", unit = u.id }
    end
  end
end

-- Emerald Bloom's hero, if one fights here (their mods carry the heal).
function Combat.BloomHero(fight)
  for _, o in ipairs(fight.units) do
    if o.side == "friend" and not o.dead and o.mods and o.mods.bloom then return o end
  end
end

-- A living hero who finds motes (Mana Motes), or nil.
function Combat.MoteHero(fight)
  for _, o in ipairs(fight.units) do
    if o.side == "friend" and not o.dead and o.mana and o.mods and o.mods.mote then return o end
  end
end

-- What lies on (x, y) for hero u to step on: a flower, a mote.
function Combat.PickUp(fight, u, x, y, events)
  Combat.PickFlower(fight, u, x, y, events)
  Combat.PickMote(fight, u, x, y, events)
end

-- A mote gives Mana, up to the pool; with the pool full it stays for later. No undo past one.
function Combat.PickMote(fight, u, x, y, events)
  local k = key(x, y)
  if not (fight.motes and fight.motes[k] and u.mana and u.mods and u.mods.mote) or u.mana >= u.maxMana then return end
  fight.motes[k] = nil
  local gain = math.min(u.maxMana - u.mana, u.mods.mote)
  u.mana = u.mana + gain
  events[#events + 1] = { type = "motePicked", x = x, y = y, unit = u.id }
  events[#events + 1] = { type = "manaGain", unit = u.id, amount = gain }
  u.undo = nil
end

-- A hero with Emerald Bloom stepping on a flower picks it: a heal under the fight's ceiling
-- (D54). Picking one locks in the Move before it (no undo), so it can't be taken twice.
function Combat.PickFlower(fight, u, x, y, events)
  local k = key(x, y)
  if not (fight.flowers and fight.flowers[k] and u.mods and u.mods.bloom) then return end
  fight.flowers[k] = nil
  events[#events + 1] = { type = "flowerPicked", x = x, y = y, unit = u.id }
  Combat.Heal(fight, u, u.mods.bloom, events)
  u.undo = nil
end

-- Ability heals stop at the fight's ceiling (D54).
function Combat.Heal(fight, u, amount, events)
  if u.dead then return 0 end
  local room = math.max(0, math.min(u.ceiling, u.maxHp) - u.hp)
  local healed = math.min(amount, room)
  u.hp = u.hp + healed
  events[#events + 1] = { type = "heal", unit = u.id, amount = healed }
  return healed
end

-- `how` names a root that isn't frost ("hobble": a rank III Skirmisher's), shown as Rooted, not Frozen.
function Combat.Freeze(fight, u, events, how)
  if u.dead then return end
  u.frozen, u.chill, u.rootedBy = true, 0, how
  u.frozenRound = fight.round -- thaws as the next round's enemy phase begins (Turn.Thaw)
  if B().resolve[u.tier] then u.resolveAdd = (u.resolveAdd or 0) + 1 end -- D53
  events[#events + 1] = { type = "frozen", unit = u.id, root = how }
end

-- Stuns unit u for its next turn: a normal enemy loses it. An elite or boss Staggers instead
-- (D53, D214): it can't move and its cast fails, but it still hits whoever is beside it. Resolve
-- grows by 1, as from a freeze. AI.Act clears it once that turn is over.
function Combat.Stun(fight, u, events)
  if u.dead then return end
  local stagger = B().resolve[u.tier] ~= nil
  u.stunned = stagger and "stagger" or "stun"
  if stagger then u.resolveAdd = (u.resolveAdd or 0) + 1 end
  events[#events + 1] = { type = "stunned", unit = u.id, stagger = stagger or nil }
end

-- The nearest free tile to (x, y), ring by ring, or nil.
function Combat.NearestFree(fight, x, y)
  local a = fight.arena
  for r = 1, a.w + a.h do
    for dy = -r, r do
      for dx = -r, r do
        if math.max(math.abs(dx), math.abs(dy)) == r and Combat.Free(fight, x + dx, y + dy) then return x + dx, y + dy end
      end
    end
  end
end

-- Split (rank III Echo, B1): the first time a hit leaves it below half HP, a Shard with half
-- its max HP tears off it onto the nearest free tile: a rank II Echo, so it copies your Action and
-- Instant as its parent does (D180). Once per Echo; a split never splits.
function Combat.TrySplit(fight, u, events)
  if u.side ~= "enemy" or u.didSplit or u.hp * 2 >= u.maxHp or not Combat.Stats(u).split then return end
  u.didSplit = true
  local x, y = Combat.NearestFree(fight, u.x, u.y)
  if not x then return end
  local s = Combat.AddEnemy(fight, { kind = u.kind, rank = 2, x = x, y = y, summoned = true,
                                     hp = math.max(1, math.floor(u.maxHp / 2)) })
  s.splitFrom = u.id -- it looks like, and is named after, the Echo it tore off (session 18)
  if ns.AI and fight.phase == "player" then ns.AI.LockShard(fight, s, u) end
  events[#events + 1] = { type = "summon", unit = s.id, source = u.id, split = true }
end

-- Sunder (rank III Brute, B1): +amount on every enemy hit on u from now until the end of the
-- next enemy phase, so it's still on you through your turn. A new Sunder replaces the old.
function Combat.Sunder(fight, u, amount, events)
  if u.dead then return end
  u.sundered = { amount = amount, untilRound = fight.round + 1 }
  events[#events + 1] = { type = "sunder", unit = u.id, amount = amount }
end

function Combat.SunderBonus(fight, u)
  local s = u.sundered
  return (s and fight.round <= s.untilRound) and s.amount or 0
end

-- What an enemy's hit of `amount` on u adds to it: Sunder, the Violet Signet's price, then
-- Recklessness' share of it all. Damage and the intents' numbers both use it.
function Combat.HitBonus(fight, u, amount)
  local flat = Combat.SunderBonus(fight, u) + (u.mods and u.mods.taken or 0)
  local share = u.recklessUntil and B().abilities.recklessness.taken or 0
  return flat + math.floor(((amount or 0) + flat) * share + 0.5)
end

-- What Recklessness adds to a hit of yours of `amount` (its flat bonuses included).
function Combat.RecklessBonus(u, amount)
  return u.recklessUntil and math.floor(amount * B().abilities.recklessness.deal + 0.5) or 0
end

-- The turns left on a timed buff (the field that holds its last round), this one counted; 0: off.
function Combat.BuffLeft(fight, u, field)
  return u[field] and math.max(0, u[field] - fight.round + 1) or 0
end

-- Mana back each turn from round 2.
function Combat.Regen(u)
  return (B().heroes[u.kind].regen or 0) + (u.mods and u.mods.regen or 0)
end

-- Adds n Rage to u, up to its pool (D200). Returns what it gained; logs a "rage" event when any.
function Combat.GainRage(u, n, events)
  if not u.rage or (n or 0) <= 0 then return 0 end
  local gain = math.min(u.maxRage - u.rage, n)
  u.rage = u.rage + gain
  if gain > 0 and events then events[#events + 1] = { type = "rage", unit = u.id, amount = gain } end
  return gain
end

-- Anger Management (T5): the Rage you start a fight with, from the Reveries you hold (mods.reveries).
function Combat.AngerRage(u)
  if not u.rage or not Combat.HasTalent(u, "angermanagement") then return 0 end
  local t = B().talents.angermanagement
  return math.min(t.max, t.rage * (u.mods and u.mods.reveries or 0))
end

-- Readies Overpower through u's next turn (D224): after a kill, or from Bloodthrill. One at a time.
function Combat.ReadyOverpower(fight, u, events, from)
  if u.dead or not Combat.HasAbility(u, "overpower") then return end
  local fresh = not u.litUntil
  u.litUntil = fight.round + 1
  if fresh then events[#events + 1] = { type = "lit", unit = u.id, ability = "overpower", from = from } end
end

-- Spends u's resource for a cost: Mana or Rage, whichever its spec has.
local function spend(u, cost)
  if u.mana then u.mana = u.mana - cost
  elseif u.rage then u.rage = u.rage - cost end
end

-- Moroes' Lucky Pocket Watch: can't u use Instants yet? Returns the last turn it can't, or nil.
function Combat.InstantsHeld(fight, u)
  local held = u.mods and u.mods.holdInstants
  return held and fight.round <= held and held or nil
end

-- Each stack is -1 Move; at the threshold the unit freezes and the stacks clear (D27).
-- The hero can be Chilled too (an Echo's copied Frostbolt, session 09): their stacks last
-- through their next turn and clear with the thaw (Turn.Thaw).
-- src: who adds it, for Fingers of Frost (T3): every 3rd Chill you add gives your next Ice Lance a
-- Shatter. It holds one charge, and counts nothing while one waits.
function Combat.AddChill(fight, u, n, events, src)
  if u.dead then return end
  if u.frozen then return end -- Frozen already; stacks would only be cleared again
  u.chill = (u.chill or 0) + n
  u.chillRound = fight.round
  events[#events + 1] = { type = "chill", unit = u.id, stacks = u.chill }
  if src and u.side == "enemy" and not src.fingersReady and Combat.HasTalent(src, "fingersoffrost") then
    local every = B().talents.fingersoffrost.every
    src.fingers = (src.fingers or 0) + n
    if src.fingers >= every then
      src.fingers, src.fingersReady = src.fingers - every, true
      events[#events + 1] = { type = "fingers", unit = src.id }
    end
  end
  if u.chill >= Combat.FreezeAt(u) then Combat.Freeze(fight, u, events) end
end

---------------------------------------------------------------------------
-- Commands
---------------------------------------------------------------------------

local function actor(fight, uid)
  local u = uid and fight.units[uid] or Combat.Hero(fight)
  if not u or u.dead or u.side ~= "friend" then return nil, "actor" end
  if fight.phase ~= "player" then return nil, "phase" end
  return u
end

-- Walks toward (x, y) along a path of free tiles, spending Move (D80: any number of pieces).
function Combat.MoveTo(fight, uid, x, y)
  local u, why = actor(fight, uid)
  if not u then return false, why end
  if x == u.x and y == u.y then return false, "here" end
  local path = Combat.PathFor(fight, u, x, y)
  if not path then return false, "blocked" end
  if u.frozen then return false, "rooted" end
  if #path > u.moveLeft then return false, "far" end
  u.undo = u.undo or { x = u.x, y = u.y, moveLeft = u.moveLeft }
  u.x, u.y = x, y
  u.moveLeft = u.moveLeft - #path
  local events = { { type = "move", unit = u.id, path = path } }
  for _, t in ipairs(path) do Combat.PickUp(fight, u, t.x, t.y, events) end
  if ns.AI and not fight.quiet then ns.AI.Refresh(fight, events) end
  return true, events
end

-- One step by (dx, dy): the keyboard's move.
function Combat.Step(fight, uid, dx, dy)
  local u, why = actor(fight, uid)
  if not u then return false, why end
  if not ns.Pathfinding.CanStep(function(px, py) return Combat.Free(fight, px, py) end, u.x, u.y, dx, dy,
    function(px, py) return Combat.Open(fight, px, py) end) then
    return false, "blocked"
  end
  return Combat.MoveTo(fight, u.id, u.x + dx, u.y + dy)
end

-- Undoes the steps since the last Action or Instant (D72, D80).
function Combat.UndoMove(fight, uid)
  local u, why = actor(fight, uid)
  if not u then return false, why end
  if not u.undo then return false, "nothing" end
  if not Combat.Free(fight, u.undo.x, u.undo.y) then return false, "blocked" end
  u.x, u.y, u.moveLeft = u.undo.x, u.undo.y, u.undo.moveLeft
  u.undo = nil
  local events = { { type = "undo", unit = u.id } }
  if ns.AI and not fight.quiet then ns.AI.Refresh(fight, events) end
  return true, events
end

-- Could unit uid use ability id now, before picking a target? (slot, cooldown, Mana)
---------------------------------------------------------------------------
-- Talents (session 12, frost-mage.md)
---------------------------------------------------------------------------

-- The kind of weapon u carries (axe, mace, sword...): its base, or what a Legendary counts as.
function Combat.WeaponKind(u)
  local w = u.mods and u.mods.weapon
  local base = w and ns.Items and ns.Items.bases[w]
  return base and base.kind or w
end

function Combat.HasTalent(u, id)
  for _, t in ipairs(u.talents or {}) do if t == id then return true end end
  return false
end

-- Is ability id on unit u's bar? A unit without a list (an old save) has the whole kit.
function Combat.HasAbility(u, id)
  if not u.abilities or #u.abilities == 0 then return true end
  for _, a in ipairs(u.abilities) do if a == id then return true end end
  return false
end

-- Will u's next spell with a Mana cost be free (the Staff, D203)?
function Combat.NextSpellFree(u)
  local free = u.mana and u.mods and u.mods.freeSpell
  return free and (u.manaSpells or 0) % free.every == free.every - 1 or false
end

-- A trinket's numbers, plain (q = 1) or + (q = 2). Read it, never write it.
function Combat.TrinketStat(id, q)
  local bal = B().abilities[id]
  if (q or 1) < 2 then return bal end
  bal = Combat.Clone(bal)
  for k, v in pairs(bal.plus) do bal[k] = v end
  return bal
end

-- The numbers of u's talents that work through its trinket (T3: Cold Calculation, Tactical Mastery).
function Combat.TrinketTalents(u)
  local list = {}
  for _, tid in ipairs(u.talents or {}) do
    if ns.Talents and ns.Talents[tid] and ns.Talents[tid].trinket then list[#list + 1] = B().talents[tid] end
  end
  return list
end

-- Does u have an ability on cooldown? Its trinket doesn't count: the Hourglass Shard never
-- shortens itself.
function Combat.CoolingDown(u)
  for id, n in pairs(u.cd or {}) do
    if n > 0 and not ns.Abilities[id].trinket then return true end
  end
  return false
end

-- The slot ability id takes for u now: its own, but a Frostbolt that Brain Freeze (T5) has readied
-- takes the Instant while that's free. Otherwise it's a plain one, and the charge waits.
function Combat.SlotOf(u, id)
  if id == "frostbolt" and u.brainReady and not u.instant and not u.heldNow then return "instant" end
  return ns.Abilities[id].slot
end

-- What the later talents change in an ability's numbers (T4-T6): [talent][ability] = fn(bal, tb, u),
-- on a copy. tb: the talent's own numbers.
local STAT_TALENTS = {
  lastingveins        = { icyveins = function(bal, tb) bal.turns = tb.turns end },
  lastingrecklessness = { recklessness = function(bal, tb) bal.turns = tb.turns end },
  movingstorm = { blizzard = function(bal, tb) bal.strikes, bal.drift = tb.strikes, tb.drift end },
  deepfreeze  = { blizzard = function(bal) bal.deepFreeze = true end },
  suddendeath = { execute = function(bal, tb) bal.below = tb.below end },
  headsman    = { execute = function(bal, tb) bal.refund = tb.refund end },
  -- On the ability's own number, before your gear's bonuses.
  arcticmastery = { icelance = function(bal, tb) bal.damage = bal.damage + tb.damage end },
  armsmastery = { mortalstrike = function(bal) bal.damage = bal.damage + Combat.ArmsMasteryBonus() end },
  recklessabandon = { mortalstrike = function(bal, tb, u)
    if u.recklessUntil then bal.cost = math.min(bal.cost, tb.cost) end
  end },
}

function Combat.ArmsMasteryBonus()
  return math.floor(B().abilities.mortalstrike.damage * B().talents.armsmastery.share + 0.5)
end

-- Unit u's numbers for ability id: Data/Balance.lua with its talents and gear applied. A copy
-- only when one changes something, so read it, never write it.
function Combat.Stat(u, id)
  local bal = B().abilities[id]
  if not bal or not u then return bal end
  local trinket = u.mods and u.mods.trinket
  if trinket and trinket.id == id then
    local tb = Combat.TrinketStat(id, trinket.q)
    for _, tal in ipairs(tb.cooldown and Combat.TrinketTalents(u) or {}) do
      tb = Combat.Clone(tb)
      tb.cooldown = math.max(1, tb.cooldown - tal.cooldown)
    end
    return tb
  end
  -- A movement ability (Blink) takes the Unmelting Crystal's longer cooldown, and sets up Atiesh.
  if ns.Abilities[id].delivery == "move" then
    if u.mods and u.mods.slowBlink and bal.cooldown then
      bal = Combat.Clone(bal)
      bal.cooldown = bal.cooldown + u.mods.slowBlink
    end
  elseif u.empowered then -- free, so nothing else that makes a spell free is used up on it
    bal = Combat.Clone(bal)
    bal.cost, bal.moveCost, bal.casts = 0, 0, u.mods.empower.casts
  end
  -- Icy Veins (T4): Frostbolt costs no Move and chills harder. Before Quickened Dream, which it doesn't use up.
  if id == "frostbolt" and u.veinsUntil then
    bal = Combat.Clone(bal)
    bal.moveCost, bal.chill = 0, B().abilities.icyveins.chill
  end
  if Combat.SlotOf(u, id) ~= ns.Abilities[id].slot then -- Brain Freeze's Frostbolt (T5) costs no Move either
    bal = Combat.Clone(bal)
    bal.moveCost = 0
  end
  -- Execute (T4) spends all your Rage: its cost and its damage follow the Rage you have.
  if bal.perRage then
    bal = Combat.Clone(bal)
    bal.cost = u.rage or 0
    bal.damage = bal.damage + bal.cost * bal.perRage
  end
  -- Quickened Dream (session 13): the first cast each fight with a Move cost costs none.
  if u.mods and u.mods.freeCast and not u.freeCastUsed and (bal.moveCost or 0) > 0 then
    bal = Combat.Clone(bal)
    bal.moveCost, bal.freeCast = 0, true
  end
  if id == "mortalstrike" and u.mods and u.mods.creed then -- Executioner's Creed (D212)
    bal = Combat.Clone(bal)
    bal.damage, bal.cost = (bal.damage or 0) + u.mods.creed.damage, u.mods.creed.cost
  end
  if (bal.cost or 0) > 0 and Combat.NextSpellFree(u) then
    bal = Combat.Clone(bal)
    bal.cost = 0
  end
  if not u.talents or #u.talents == 0 then return bal end
  local out
  for _, tid in ipairs(u.talents) do
    local t = ns.Talents and ns.Talents[tid]
    local change = STAT_TALENTS[tid] and STAT_TALENTS[tid][id]
    if change then
      out = out or Combat.Clone(bal)
      change(out, B().talents[tid], u)
    end
    if tid == "weaponmaster" and id == "mortalstrike" and Combat.WeaponKind(u) == "axe" then
      out = out or Combat.Clone(bal)
      out.damage = (out.damage or 0) + B().talents.weaponmaster.axe
    end
    if t and t.modifies and t.modifies[id] and tid == "arcticreach" then
      local reach = B().talents.arcticreach
      out = out or Combat.Clone(bal)
      out.range = (out.range or 0) + (u.mods and u.mods.longReach and reach.rangeWeapon or reach.range)
    end
  end
  return out or bal
end

-- Units' Chebyshev gap, counting every tile each covers (1 = adjacent).
function Combat.UnitGap(a, b)
  local an, bn = a.size or 1, b.size or 1
  local gx = math.max(a.x - (b.x + bn - 1), b.x - (a.x + an - 1), 0)
  local gy = math.max(a.y - (b.y + bn - 1), b.y - (a.y + an - 1), 0)
  return math.max(gx, gy)
end

-- A splash rider's target (Ice Shards): the living unit on t's side beside t with the least
-- HP (ties: lower id).
function Combat.SplashTarget(fight, t)
  local best
  for _, o in ipairs(Combat.Living(fight, t.side)) do
    if o ~= t and Combat.UnitGap(o, t) == 1 and (not best or o.hp < best.hp) then best = o end
  end
  return best
end

---------------------------------------------------------------------------
-- Shapes (session 12): the tiles an "area" ability strikes. Each shape gives offsets from
-- the caster's tile, given the aim (dx, dy) when the shape is aimed. A tile carries `centre`
-- when it's on an aimed shape's middle line.
---------------------------------------------------------------------------

Combat.AIMS = { { 1, 0 }, { -1, 0 }, { 0, 1 }, { 0, -1 } } -- cardinal aims, in search order

Combat.SHAPES = {
  -- The 8 tiles around the caster (Frost Nova).
  around = { aimed = false, offsets = function()
    local list = {}
    for _, d in ipairs(ns.Pathfinding.DIRS) do list[#list + 1] = { d[1], d[2] } end
    return list
  end },
  -- 1 tile, then 3, then 3 along the aim (Cone of Cold; the user's shape).
  cone = { aimed = true, offsets = function(dx, dy)
    local px, py = dy, dx -- perpendicular
    local list = { { dx, dy, centre = true } }
    for depth = 2, 3 do
      local cx, cy = dx * depth, dy * depth
      list[#list + 1] = { cx - px, cy - py }
      list[#list + 1] = { cx, cy, centre = true }
      list[#list + 1] = { cx + px, cy + py }
    end
    return list
  end },
}

-- A storm's tiles with its middle on (x, y) (Blizzard, T4): 3x3, less the walls and props in it.
function Combat.StormTiles(fight, x, y)
  local tiles = {}
  for ty = y - 1, y + 1 do
    for tx = x - 1, x + 1 do
      if Combat.InArena(fight, tx, ty) and not fight.blocked[key(tx, ty)] then tiles[#tiles + 1] = { x = tx, y = ty } end
    end
  end
  return tiles
end

-- An aim is a tile orthogonally beside `from`. Returns dx, dy or nil.
local function aimOf(from, target)
  if type(target) ~= "table" or not target.x or not target.y then return nil end
  local dx, dy = target.x - from.x, target.y - from.y
  if math.abs(dx) + math.abs(dy) ~= 1 then return nil end
  return dx, dy
end

-- The tiles area ability id strikes, cast by u at `aim` (aimed shapes only). Each is in the
-- arena, not a prop, and in sight of the caster (a tile beside it always is). `from` ({x, y},
-- optional) casts it from another tile: an Echo plans its copy from where it will stand.
function Combat.AreaTiles(fight, u, id, aim, from)
  from = from or u
  local shape = Combat.SHAPES[ns.Abilities[id].shape]
  local dx, dy
  if shape.aimed then
    dx, dy = aimOf(from, aim)
    if not dx then return {} end
  end
  local tiles = {}
  for _, o in ipairs(shape.offsets(dx, dy)) do
    local x, y = from.x + o[1], from.y + o[2]
    if Combat.InArena(fight, x, y) and not fight.blocked[key(x, y)]
      and (Combat.Dist(from.x, from.y, x, y) <= 1 or Combat.LOS(fight, from.x, from.y, x, y, u)) then
      tiles[#tiles + 1] = { x = x, y = y, centre = o.centre or nil }
    end
  end
  return tiles
end

-- The living units of `side` on these tiles, by id (a 2x2 unit once).
function Combat.UnitsOn(fight, tiles, side)
  local hit, list = {}, {}
  for _, t in ipairs(tiles) do
    local o = Combat.UnitAt(fight, t.x, t.y)
    if o and not o.dead and o.side == side and not hit[o.id] then hit[o.id] = true; list[#list + 1] = o end
  end
  table.sort(list, function(a, b) return a.id < b.id end)
  return list
end

-- The enemies of u that its area ability id would hit.
function Combat.AreaVictims(fight, u, id, aim)
  return Combat.UnitsOn(fight, Combat.AreaTiles(fight, u, id, aim), u.side == "friend" and "enemy" or "friend")
end

---------------------------------------------------------------------------
-- Effects (session 12): what an ability does to each unit it hits, in its `effects` order.
-- EFFECTS[id](fight, src, t, bal, events, opts); opts.share scales damage (an Echo's copy).
---------------------------------------------------------------------------

-- Veins of Ice (T6): while Icy Veins is on, your Shatter needs only a Chilled enemy.
local function veinsShatter(src, t)
  return src.veinsUntil ~= nil and (t.chill or 0) > 0 and Combat.HasTalent(src, "veinsofice")
end

-- Would a hit with these numbers (Combat.Stat's) from src Shatter t?
function Combat.WouldShatter(src, t, bal)
  return bal.shatter ~= nil and t.side == "enemy" and (t.frozen == true or src.fingersReady == true or veinsShatter(src, t))
end

-- Dream-Rime (T5): what each Shatter of u's gains from the Reveries it holds.
function Combat.RimeBonus(u)
  if not Combat.HasTalent(u, "dreamrime") then return 0 end
  local t = B().talents.dreamrime
  return math.min(t.max, t.damage * (u.mods and u.mods.reveries or 0))
end

-- A Shatter's own number, before your gear's bonuses: the hit times its multiplier, then
-- Dream-Rime.
function Combat.ShatterDamage(src, hit, bal)
  return hit * bal.shatter + Combat.RimeBonus(src)
end

Combat.EFFECTS = {
  -- A Frozen enemy Shatters when the ability has a multiplier: xN, consuming Frozen (D27).
  -- Never on a hero: an Echo's copied Ice Lance is just damage. Fingers of Frost's charge Shatters
  -- an enemy that isn't Frozen; one that is keeps the charge for later, and so does one that Veins
  -- of Ice Shatters, for its Chill.
  damage = function(fight, src, t, bal, events, opts)
    local amount = math.floor((bal.damage or 0) * (opts.share or 1) + 0.5)
    if Combat.WouldShatter(src, t, bal) then
      local veins = not t.frozen and veinsShatter(src, t) or nil
      local fingers = not t.frozen and not veins or nil
      if fingers then src.fingersReady = nil end
      if veins then t.chill = 0 end
      t.frozen = false
      events[#events + 1] = { type = "shatter", unit = t.id, fingers = fingers, veins = veins }
      Combat.Damage(fight, t, Combat.ShatterDamage(src, amount, bal), events, { shatter = true, source = src.id })
      if not src.brainReady and Combat.HasTalent(src, "brainfreeze") then -- T5
        src.brainReady = true
        events[#events + 1] = { type = "brainFreeze", unit = src.id }
      end
      local ready = src.mods and src.mods.shatterReady -- Frozen Moment (D206)
      if ready and (src.cd[ready] or 0) > 0 then
        src.cd[ready] = nil
        events[#events + 1] = { type = "ready", unit = src.id, ability = ready, from = "moment" }
      end
    else
      Combat.Damage(fight, t, amount, events, { source = src.id })
    end
  end,
  chill = function(fight, src, t, bal, events)
    Combat.AddChill(fight, t, bal.chill or 1, events, src)
  end,
  -- Roots outright; elites and bosses take Chill instead (D53). On a hero it's a root.
  freeze = function(fight, src, t, bal, events)
    if t.dead then return end
    if B().resolve[t.tier] then Combat.AddChill(fight, t, B().novaResolveChill, events, src)
    else Combat.Freeze(fight, t, events) end
  end,
  shield = function(fight, src, t, bal, events, opts)
    -- An Echo's copy shields at its share (D167).
    local amount = math.floor(bal.shield * (opts and opts.share or 1) + 0.5)
    local gain = Combat.AddShield(fight, t, amount, bal.lifetime or "fight")
    events[#events + 1] = { type = "shield", unit = t.id, source = src.id, amount = gain }
  end,
  -- The trinkets' (D204). stun: Combat.Stun. hasten: t's abilities are ready `turns` sooner.
  stun = function(fight, src, t, bal, events) Combat.Stun(fight, t, events) end,
  hasten = function(fight, src, t, bal, events)
    for id, n in pairs(t.cd) do
      if not ns.Abilities[id].trinket then t.cd[id] = n > bal.turns and n - bal.turns or nil end
    end
    events[#events + 1] = { type = "hastened", unit = t.id, turns = bal.turns }
  end,
  -- Battle Shout (D210): your hits deal bal.damage more for the rest of the fight.
  shout = function(fight, src, t, bal, events)
    t.shout = (t.shout or 0) + (bal.damage or 0)
    events[#events + 1] = { type = "shout", unit = t.id, amount = bal.damage }
  end,
  -- Hamstring (D202): the enemy has bal.slow less Move on its next turn.
  hamstring = function(fight, src, t, bal, events)
    if t.dead then return end
    t.slowed = bal.slow
    events[#events + 1] = { type = "slowed", unit = t.id, amount = bal.slow }
  end,
  -- Sweeping Strikes (D202): this turn and the next, your melee hits also strike a second enemy.
  sweep = function(fight, src, t, bal, events)
    t.sweepUntil = fight.round + (bal.turns or 2) - 1
    events[#events + 1] = { type = "sweep", unit = t.id }
  end,
  -- Icy Veins and Recklessness (T4): on for bal.turns turns, this one counted.
  veins = function(fight, src, t, bal, events)
    t.veinsUntil = fight.round + bal.turns - 1
    events[#events + 1] = { type = "veins", unit = t.id, turns = bal.turns }
  end,
  reckless = function(fight, src, t, bal, events)
    t.recklessUntil = fight.round + bal.turns - 1
    events[#events + 1] = { type = "reckless", unit = t.id, turns = bal.turns }
  end,
  mana = function(fight, src, t, bal, events)
    local gain = math.min(t.maxMana - t.mana, bal.mana)
    t.mana = t.mana + gain
    events[#events + 1] = { type = "manaGain", unit = t.id, amount = gain }
  end,
}

-- Runs ability id's effects on unit t. bal: the numbers (Combat.Stat for the caster's own,
-- Balance for a copy). opts: { share }.
function Combat.ApplyEffects(fight, src, t, id, bal, events, opts)
  opts = opts or {}
  for _, eff in ipairs(ns.Abilities[id].effects or {}) do
    Combat.EFFECTS[eff](fight, src, t, bal, events, opts)
  end
end

function Combat.Ready(fight, uid, id)
  local u, why = actor(fight, uid)
  if not u then return false, why end
  local ab, bal = ns.Abilities[id], Combat.Stat(u, id)
  if not ab or not bal then return false, "ability" end
  local spec = ns.Specs and ns.Specs[u.kind]
  local opener = spec and spec.opening == id -- Battle Shout: its own button, not on the bar (D221)
  if u.side == "friend" and not opener and not Combat.HasAbility(u, id) then return false, "ability" end
  local slot = Combat.SlotOf(u, id)
  if slot == "action" and Combat.ActionsLeft(u) <= 0 or slot ~= "action" and u[slot] then return false, "slot" end
  if slot == "instant" and Combat.InstantsHeld(fight, u) then return false, "noInstants" end
  if (u.cd[id] or 0) > 0 then return false, "cooldown" end
  if u.spent and u.spent[id] then return false, "spent" end
  if ab.needs == "cooldown" and not Combat.CoolingDown(u) then return false, "noCooldown" end
  if ab.needs == "mana" and (u.mana or 0) >= (u.maxMana or 0) then return false, "fullMana" end
  if ab.needs == "rage" and (u.rage or 0) >= (u.maxRage or 0) then return false, "fullRage" end
  if u.mana and u.mana < (bal.cost or 0) then return false, "mana" end
  if u.rage and u.rage < (bal.cost or 0) then return false, "rage" end
  if (u.moveLeft or 0) < (bal.moveCost or 0) then return false, "move" end -- D86
  -- Overpower (D224): only once a kill of yours has readied it.
  if ab.lit and not u.litUntil then return false, "notLit" end
  -- Battle Shout (D221): turn 1, before your first Action, once per act.
  if ab.opening and not (u.shoutReady and fight.round == 1 and not u.action) then return false, "opening" end
  if ab.delivery == "charge" and u.frozen then return false, "rooted" end
  -- Execute (T4): only while an enemy is low enough for it.
  if bal.below then
    local any = false
    for _, e in ipairs(Combat.Living(fight, "enemy")) do any = any or Combat.IsBelow(e, bal.below) end
    if not any then return false, "healthy" end
  end
  return true
end


-- Charge's straight route from u to (x, y): one step at a time along the line between them, every
-- tile free and no corner clipped (D109). Returns the steps, or nil if anything is in the way.
local function chargeLine(fight, u, x, y)
  local dx, dy = x - u.x, y - u.y
  local n = math.max(math.abs(dx), math.abs(dy))
  local function round(v) return v < 0 and -math.floor(-v + 0.5) or math.floor(v + 0.5) end
  local path, px, py = {}, u.x, u.y
  local function free(fx, fy) return Combat.Free(fight, fx, fy) end
  local function open(ox, oy) return Combat.Open(fight, ox, oy) end
  for i = 1, n do
    local nx, ny = u.x + round(dx * i / n), u.y + round(dy * i / n)
    if not ns.Pathfinding.CanStep(free, px, py, nx - px, ny - py, open) then return nil end
    path[#path + 1] = { x = nx, y = ny }
    px, py = nx, ny
  end
  return path
end

-- How a tile (x, y) beside enemy t sits from u: past t's middle (1) or on u's side (0), how far
-- off the straight line from u to t's middle, and how far from u. Smaller is more direct.
local function directness(u, t, x, y)
  local n = t.size or 1
  local lx, ly = t.x + (n - 1) / 2 - u.x, t.y + (n - 1) / 2 - u.y
  local len2 = math.max(1e-9, lx * lx + ly * ly)
  local ox, oy = x - u.x, y - u.y
  return (ox * lx + oy * ly) > len2 and 1 or 0, math.abs(ox * ly - oy * lx) / math.sqrt(len2), ox * ox + oy * oy
end

-- Is key a (a list of numbers) smaller than b, the first differing entry deciding? nil b: yes.
local function keyLess(a, b)
  if not b then return true end
  for k = 1, #a do
    if math.abs(a[k] - b[k]) > 1e-9 then return a[k] < b[k] end
  end
  return false
end

-- Charge's landing tile (D201): of the free tiles beside enemy t that u can reach within the
-- ability's range, the one on u's side nearest the straight line from u to t's middle (then the
-- nearest to u). The route is that straight line when it's clear, else the shortest path.
-- Returns tile, path or nil.
function Combat.ChargeTile(fight, u, t, range)
  local n = t.size or 1
  local best, bestPath, bestKey
  for y = t.y - 1, t.y + n do
    for x = t.x - 1, t.x + n do
      if not Combat.Covers(t, x, y) and Combat.Free(fight, x, y) then
        local path = chargeLine(fight, u, x, y) or Combat.PathFor(fight, u, x, y)
        if path and #path <= range then
          local past, off, far = directness(u, t, x, y)
          local key = { past, off, far, #path }
          if keyLess(key, bestKey) then best, bestPath, bestKey = { x = x, y = y }, path, key end
        end
      end
    end
  end
  return best, bestPath
end

-- Is unit t below this share of its max HP?
function Combat.IsBelow(t, share) return t.hp < t.maxHp * share end

-- Can unit uid use ability id on target now? target: a unit id ("enemy"), {x, y} ("tile").
function Combat.CanUse(fight, uid, id, target)
  local okReady, why = Combat.Ready(fight, uid, id)
  if not okReady then return false, why end
  local u = uid and fight.units[uid] or Combat.Hero(fight)
  local ab, bal = ns.Abilities[id], Combat.Stat(u, id)
  if ab.target == "dir" then
    if not aimOf(u, target) then return false, "target" end
    -- An aim into a wall or out of the room strikes nothing: not an aim (session 12).
    if #Combat.AreaTiles(fight, u, id, target) == 0 then return false, "target" end
  elseif ab.target == "enemy" then
    local t = fight.units[target]
    if not t or t.dead or t.side ~= "enemy" then return false, "target" end
    if ab.notBoss and t.tier == "boss" then return false, "boss" end
    if bal.below and not Combat.IsBelow(t, bal.below) then return false, "healthy" end
    if ab.delivery == "melee" then
      if Combat.UnitGap(u, t) > (bal.range or 1) then return false, "range" end
    elseif ab.delivery == "charge" then
      local gap = Combat.UnitGap(u, t)
      if gap < (bal.minRange or 2) or gap > bal.range then return false, "range" end
      if not Combat.ChargeTile(fight, u, t, bal.range) then return false, "blocked" end
    else
      local reach, whyNot = Combat.CanReach(fight, u.x, u.y, t, bal.range)
      if not reach then return false, whyNot end
    end
  elseif ab.target == "tile" or ab.target == "ground" then -- ground (Blizzard): someone may stand there
    if type(target) ~= "table" then return false, "target" end
    local fits = ab.target == "ground" and Combat.Open or Combat.Free
    if not fits(fight, target.x, target.y) then return false, "target" end
    if Combat.Dist(u.x, u.y, target.x, target.y) > bal.range then return false, "range" end
    if not Combat.LOS(fight, u.x, u.y, target.x, target.y) then return false, "los" end
  end
  return true
end

-- One handler per delivery (session 12): an ability is data (Data/Specs). handlers[id]
-- overrides its delivery for a future ability that fits none of them.
local handlers = {}

local deliveries = {}

-- The splash talent unit u has on ability id (Ice Shards on Frostbolt), or nil.
function Combat.SplashTalent(u, id)
  for _, tid in ipairs(u and u.talents or {}) do
    local tal = ns.Talents and ns.Talents[tid]
    if tal and tal.splash and tal.modifies and tal.modifies[id] then return tid end
  end
end

-- One enemy, then any splash riders from talents (Ice Shards). A splash target is chosen
-- before the bolt lands, so a kill doesn't change who it splashes.
deliveries.bolt = function(fight, u, id, bal, target, events)
  local t = fight.units[target]
  local splashes = {}
  for _, tid in ipairs(u.talents or {}) do
    local tal = ns.Talents and ns.Talents[tid]
    if tal and tal.splash and tal.modifies and tal.modifies[id] then
      local s = Combat.SplashTarget(fight, t)
      if s then splashes[#splashes + 1] = { unit = s, talent = tid } end
    end
  end
  Combat.ApplyEffects(fight, u, t, id, bal, events)
  for _, s in ipairs(splashes) do
    if not s.unit.dead then
      local ts = B().talents[s.talent]
      events[#events + 1] = { type = "splash", unit = s.unit.id, from = t.id, talent = s.talent }
      local at = #events
      Combat.Damage(fight, s.unit, math.floor((bal.damage or 0) * ts.share + 0.5), events, { source = u.id })
      for i = at + 1, #events do -- tag its hit, so the log can name the talent
        if events[i].type == "damage" and events[i].unit == s.unit.id then events[i].splash = s.talent break end
      end
      if ts.chill then Combat.AddChill(fight, s.unit, ts.chill, events, u) end
    end
  end
end

-- Every enemy in the shape.
deliveries.area = function(fight, u, id, bal, target, events)
  for _, t in ipairs(Combat.AreaVictims(fight, u, id, target)) do
    Combat.ApplyEffects(fight, u, t, id, bal, events)
  end
end

-- A storm on the ground (Blizzard, T4): it strikes now, and again as each of your next phases begins.
deliveries.storm = function(fight, u, id, bal, target, events)
  local storm = { x = target.x, y = target.y, left = bal.strikes - 1, source = u.id }
  fight.storms = fight.storms or {}
  table.insert(fight.storms, storm)
  Combat.StormStrike(fight, storm, events)
end

-- Where a storm drifts to before its next strike (Moving Storm, T6): the middle tile within `drift` of
-- it whose 3x3 covers the most enemies; with none in reach, the one nearest to an enemy. Ties: the
-- shortest way. Returns x, y.
function Combat.DriftTile(fight, storm, drift)
  local bx, by, bestKey
  for y = storm.y - drift, storm.y + drift do
    for x = storm.x - drift, storm.x + drift do
      if Combat.Open(fight, x, y) then
        local hit, near = 0, 99
        for _, e in ipairs(Combat.Living(fight, "enemy")) do
          local gap = Combat.DistTo(e, x, y)
          if gap <= 1 then hit = hit + 1 end
          near = math.min(near, gap)
        end
        local rank = { -hit, hit > 0 and 0 or near, Combat.Dist(x, y, storm.x, storm.y), math.abs(x - storm.x) + math.abs(y - storm.y) }
        if keyLess(rank, bestKey) then bx, by, bestKey = x, y, rank end
      end
    end
  end
  return bx or storm.x, by or storm.y
end

-- One strike of a storm: every enemy on its tiles. later: not the one as it's cast.
function Combat.StormStrike(fight, storm, events, later)
  local u = fight.units[storm.source]
  local bal, tiles = Combat.Stat(u, "blizzard"), Combat.StormTiles(fight, storm.x, storm.y)
  events[#events + 1] = { type = "storm", unit = u.id, x = storm.x, y = storm.y, tiles = tiles, left = storm.left, later = later }
  for _, t in ipairs(Combat.UnitsOn(fight, tiles, "enemy")) do
    if t.dead then -- fell to this strike already (a kill's leftover damage)
    elseif later and bal.deepFreeze then -- Deep Freeze (T6): as Frost Nova's, an elite or boss takes Chill instead
      Combat.EFFECTS.damage(fight, u, t, bal, events, {})
      Combat.EFFECTS.freeze(fight, u, t, bal, events)
    else Combat.ApplyEffects(fight, u, t, "blizzard", bal, events) end
  end
end

-- Your phase begins: each storm strikes again, and goes after its last. Stops if that wins the fight.
function Combat.TickStorms(fight, events)
  local kept = {}
  for _, storm in ipairs(fight.storms or {}) do
    if fight.phase == "player" and not fight.units[storm.source].dead then
      storm.left = storm.left - 1
      local drift = Combat.Stat(fight.units[storm.source], "blizzard").drift
      if drift then
        local x, y = Combat.DriftTile(fight, storm, drift)
        if x ~= storm.x or y ~= storm.y then
          events[#events + 1] = { type = "drift", unit = storm.source, from = { x = storm.x, y = storm.y }, to = { x = x, y = y } }
          storm.x, storm.y = x, y
        end
      end
      Combat.StormStrike(fight, storm, events, true)
      if storm.left > 0 then kept[#kept + 1] = storm end
    end
  end
  fight.storms = #kept > 0 and kept or nil
end

deliveries.self = function(fight, u, id, bal, target, events)
  Combat.ApplyEffects(fight, u, u, id, bal, events)
end

deliveries.move = function(fight, u, id, bal, target, events)
  events[#events + 1] = { type = "blink", unit = u.id, from = { x = u.x, y = u.y }, to = { x = target.x, y = target.y } }
  u.x, u.y = target.x, target.y
  Combat.PickUp(fight, u, u.x, u.y, events)
end

-- One adjacent enemy, struck where it stands (Arms, D201). An Overpower spends that enemy's light.
deliveries.melee = function(fight, u, id, bal, target, events)
  u.meleeSwing = true -- every hit this swing makes is a melee hit (melee armor); cleared at the end
  local t = fight.units[target]
  if ns.Abilities[id].lit then u.litUntil = nil end
  local rush = u.rushUntil -- spent by this hit; a kill made by it readies the next (D226)
  u.rushUntil = nil
  Combat.ApplyEffects(fight, u, t, id, bal, events)
  -- Weaponmaster with a sword (D202): every 4th Strike hits twice.
  if id == "strike" and Combat.HasTalent(u, "weaponmaster") and Combat.WeaponKind(u) == "sword" then
    u.strikes = (u.strikes or 0) + 1
    if u.strikes % B().talents.weaponmaster.every == 0 and not t.dead then
      events[#events + 1] = { type = "twice", unit = u.id, target = t.id }
      Combat.EFFECTS.damage(fight, u, t, bal, events, {})
    end
  end
  -- Rend (D202): Strike leaves a bleed; striking again starts it over.
  if id == "strike" and Combat.HasTalent(u, "rend") and not t.dead then
    local r = B().talents.rend
    t.bleed = { damage = r.damage, turns = r.turns, source = u.id }
    events[#events + 1] = { type = "bleed", unit = t.id, amount = r.damage, turns = r.turns }
  end
  -- Deep Wounds (T5): Mortal Strike leaves part of its own number as a second bleed, beside Rend's.
  if id == "mortalstrike" and Combat.HasTalent(u, "deepwounds") and not t.dead then
    local d = B().talents.deepwounds
    t.wounds = { left = math.floor(bal.damage * d.share + 0.5), turns = d.turns, source = u.id }
    events[#events + 1] = { type = "bleed", unit = t.id, amount = t.wounds.left, turns = d.turns, wounds = true }
  end
  -- Headsman (T6): a kill by Execute gives back part of the Rage it spent.
  if bal.refund and t.dead then Combat.GainRage(u, math.floor((bal.cost or 0) * bal.refund), events) end
  -- Gorehowl (D212): Mortal Strike hits every other enemy beside you too, with Rage back for each one hit.
  local cleave = id == "mortalstrike" and u.mods and u.mods.cleave
  if cleave then
    local hit = 1
    for _, o in ipairs(Combat.Living(fight, "enemy")) do
      if o ~= t and Combat.UnitGap(u, o) <= 1 then
        events[#events + 1] = { type = "cleaved", unit = u.id, target = o.id }
        Combat.EFFECTS.damage(fight, u, o, bal, events, {})
        hit = hit + 1
      end
    end
    Combat.GainRage(u, hit * cleave.rage, events)
  end
  -- Sweeping Strikes (D202): a second enemy beside you takes the hit's damage too.
  if u.sweepUntil and fight.round <= u.sweepUntil then
    local o = Combat.SweepTarget(fight, u, t)
    if o then
      events[#events + 1] = { type = "swept", unit = u.id, target = o.id }
      Combat.EFFECTS.damage(fight, u, o, bal, events, {})
    end
  end
  if rush and not u.dead then
    local healed = Combat.Heal(fight, u, B().heroes[u.kind].killHeal, events)
    events[#events].victoryRush = true
    if healed == 0 then events[#events] = nil end
  end
  u.meleeSwing = nil
end

-- Sweeping Strikes' second enemy: a living one beside u other than t, the weakest (ties: lower id).
function Combat.SweepTarget(fight, u, t)
  local best
  for _, o in ipairs(Combat.Living(fight, "enemy")) do
    if o ~= t and Combat.UnitGap(u, o) <= 1 and (not best or o.hp < best.hp) then best = o end
  end
  return best
end

-- The damage Deep Wounds does on its next tick: an even share of what's left, the odd point first.
function Combat.WoundTick(w) return math.ceil(w.left / w.turns) end

-- Bleeds tick as the enemy phase begins (Rend, D202; Deep Wounds): no gear or shout bonus; a kill is yours.
function Combat.TickBleeds(fight, events)
  local ticked = false
  for _, e in ipairs(Combat.Living(fight, "enemy")) do
    local b = e.bleed
    if b then
      ticked = true
      b.turns = b.turns - 1
      if b.turns <= 0 then e.bleed = nil end
      Combat.Damage(fight, e, b.damage, events, { source = b.source, tick = true })
    end
    local w = e.wounds
    if w and not e.dead then
      ticked = true
      local n = Combat.WoundTick(w)
      w.left, w.turns = w.left - n, w.turns - 1
      if w.turns <= 0 then e.wounds = nil end
      Combat.Damage(fight, e, n, events, { source = w.source, tick = true })
    end
  end
  if ticked then checkEnd(fight, events) end
end

-- Rushes to the tile beside the enemy (D201); the path rides on the event for playback.
deliveries.charge = function(fight, u, id, bal, target, events)
  local t = fight.units[target]
  local tile, path = Combat.ChargeTile(fight, u, t, bal.range)
  events[#events + 1] = { type = "heroCharge", unit = u.id, target = t.id, from = { x = u.x, y = u.y }, to = tile, path = path }
  u.x, u.y = tile.x, tile.y
  for _, p in ipairs(path) do Combat.PickUp(fight, u, p.x, p.y, events) end
  Combat.Damage(fight, t, bal.damage or 0, events, { source = u.id, flat = true }) -- the impact (D245)
end

-- Trades places with one enemy (Trickster's Mirror). What it had locked in, it does from its new
-- tile, without the walk it had planned; a shot being aimed is lost (D178).
deliveries.swap = function(fight, u, id, bal, target, events)
  local t = fight.units[target]
  local from, to = { x = u.x, y = u.y }, { x = t.x, y = t.y }
  u.x, u.y, t.x, t.y = to.x, to.y, from.x, from.y
  events[#events + 1] = { type = "swap", unit = u.id, target = t.id, from = from, to = to }
  if t.lock and t.lock.path then t.lock.path, t.lock.blink, t.lock.blinkAt = {}, nil, nil end
  if t.aiming then t.displaced = true end
  Combat.PickUp(fight, u, u.x, u.y, events)
end

-- Casts an ability again on what it was aimed at (Atiesh). A bolt whose target fell goes to the nearest
-- enemy it can reach from where you stand; with none, or nobody left in an area, it's lost.
local function castAgain(fight, u, id, bal, target, events)
  local ab = ns.Abilities[id]
  if fight.phase ~= "player" then return end
  if ab.delivery == "bolt" and fight.units[target].dead then
    local fallen, best, bestGap = fight.units[target], nil, nil
    for _, o in ipairs(Combat.Living(fight, "enemy")) do
      local gap = Combat.UnitGap(o, fallen)
      if (not best or gap < bestGap) and Combat.CanReach(fight, u.x, u.y, o, bal.range) then best, bestGap = o, gap end
    end
    if not best then return end
    target = best.id
  elseif ab.delivery == "area" and #Combat.AreaVictims(fight, u, id, target) == 0 then return end
  events[#events + 1] = { type = "use", unit = u.id, ability = id, target = target, again = true }
  deliveries[ab.delivery](fight, u, id, bal, target, events)
end

function Combat.Use(fight, uid, id, target)
  local okUse, why = Combat.CanUse(fight, uid, id, target)
  if not okUse then return false, why end
  local u = uid and fight.units[uid] or Combat.Hero(fight)
  local ab, bal = ns.Abilities[id], Combat.Stat(u, id)
  spend(u, bal.cost or 0)
  u.moveLeft = u.moveLeft - (bal.moveCost or 0) -- D86: standing for the cast
  if bal.freeCast then u.freeCastUsed = true end
  if u.mana and (B().abilities[id].cost or 0) > 0 then u.manaSpells = (u.manaSpells or 0) + 1 end -- the Staff
  local slot = Combat.SlotOf(u, id)
  if slot ~= ab.slot then u.brainReady = nil end -- Brain Freeze's Frostbolt: neither kind for an Echo to copy
  if slot == "action" and u.action then u.extraActions = u.extraActions - 1 else u[slot] = true end
  if slot == "action" and u.side == "friend" then fight.lastAction = id end -- an Echo copies it
  if ab.slot == "instant" and u.side == "friend" and not (ab.trinket or ab.noCopy) then fight.lastInstant = id end -- a rank II Echo copies it too (D165), never a trinket
  if bal.cooldown then u.cd[id] = bal.cooldown end
  if bal.once then u.spent = u.spent or {}; u.spent[id] = true end
  if ab.opening then u.shoutReady, u.shouted = nil, true end -- State spends the act's use (D221)
  u.undo = nil -- D72: an Action or Instant locks in the Move before it
  local events = { { type = "use", unit = u.id, ability = id, target = target } }
  Combat.GainRage(u, bal.rage, events) -- Strike and Charge (D200): Rage for landing it
  local run = handlers[id] or deliveries[ab.delivery]
  if bal.casts then u.empowered = nil end
  run(fight, u, id, bal, target, events)
  for _ = 2, bal.casts or 1 do castAgain(fight, u, id, bal, target, events) end
  -- The trinket talents (T3), from where the trinket left you.
  for _, tal in ipairs(ab.trinket and fight.phase == "player" and Combat.TrinketTalents(u) or {}) do
    Combat.GainRage(u, tal.rage, events)
    for _, o in ipairs(tal.chill and Combat.Living(fight, "enemy") or {}) do
      if Combat.UnitGap(u, o) <= tal.range then Combat.AddChill(fight, o, tal.chill, events, u) end
    end
  end
  if ab.delivery == "move" and u.mods and u.mods.empower and fight.phase == "player" then
    u.empowered = true
    events[#events + 1] = { type = "empowered", unit = u.id }
  end
  if ns.AI and fight.phase == "player" and not fight.quiet then ns.AI.Refresh(fight, events) end
  return true, events
end

---------------------------------------------------------------------------
-- Commands as data, previews and seeds
---------------------------------------------------------------------------

-- One entry point for every command, so a fight replays from its seed plus a command log.
--   { op = "move", x, y } | { op = "step", dx, dy } | { op = "undo" }
--   { op = "use", ability, target } | { op = "end" }       (unit = id, optional: the hero)
function Combat.Do(fight, cmd)
  local op = cmd.op
  if op == "move" then return Combat.MoveTo(fight, cmd.unit, cmd.x, cmd.y) end
  if op == "step" then return Combat.Step(fight, cmd.unit, cmd.dx, cmd.dy) end
  if op == "undo" then return Combat.UndoMove(fight, cmd.unit) end
  if op == "use" then return Combat.Use(fight, cmd.unit, cmd.ability, cmd.target) end
  if op == "walkUse" then return Combat.WalkUse(fight, cmd) end
  if op == "end" then return ns.Turn.EndTurn(fight) end
  return false, "op"
end

-- A walk then an ability, as one command (D222: Arms' default click walks up and Strikes). If
-- the ability can't follow the walk, nothing happens.
function Combat.WalkUse(fight, cmd)
  local u, why = actor(fight, cmd.unit)
  if not u then return false, why end
  local trial = Combat.Clone(fight)
  trial.quiet = true
  local okMove, whyMove = Combat.MoveTo(trial, cmd.unit, cmd.x, cmd.y)
  if not okMove then return false, whyMove end
  local okUse, whyUse = Combat.CanUse(trial, cmd.unit, cmd.ability, cmd.target)
  if not okUse then return false, whyUse end
  local _, events = Combat.MoveTo(fight, cmd.unit, cmd.x, cmd.y)
  local _, more = Combat.Use(fight, cmd.unit, cmd.ability, cmd.target)
  for _, e in ipairs(more) do events[#events + 1] = e end
  return true, events
end

-- What a plain click on enemy tid does (open questions §8): the spec's `click` = { ability,
-- frozen (used instead when it would Shatter the enemy), walk (walk up first if it's out of reach) }.
-- Returns a command, or nil when nothing would do (the caller then shows why).
function Combat.DefaultCommand(fight, tid)
  local h = Combat.Hero(fight)
  local spec = h and ns.Specs[h.kind]
  local click = spec and spec.click
  local t = fight.units[tid]
  if not click or not t or t.dead then return nil end
  local id = click.ability
  if click.frozen and Combat.WouldShatter(h, t, Combat.Stat(h, click.frozen)) and Combat.CanUse(fight, nil, click.frozen, tid) then id = click.frozen end
  if Combat.CanUse(fight, nil, id, tid) then return { op = "use", ability = id, target = tid } end
  if not click.walk then return nil end
  return Combat.WalkUseCommand(fight, id, tid)
end

-- A melee ability on enemy tid (D222): used as is when it can be, else a walk to the free tile beside
-- it that's the shortest walk away, within the Move you have left, then the hit. nil: neither works.
function Combat.WalkUseCommand(fight, id, tid)
  local h, t = Combat.Hero(fight), fight.units[tid]
  if not h or not t or t.dead then return nil end
  if Combat.CanUse(fight, nil, id, tid) then return { op = "use", ability = id, target = tid } end
  if ns.Abilities[id].delivery ~= "melee" or not Combat.Ready(fight, nil, id) then return nil end
  -- The fewest steps first; among those, the tile on your side nearest the straight line to it.
  local best, bestKey
  local n, left = t.size or 1, Combat.WalkLeft(h)
  for y = t.y - 1, t.y + n do
    for x = t.x - 1, t.x + n do
      if not Combat.Covers(t, x, y) and Combat.Free(fight, x, y) then
        local path = Combat.PathFor(fight, h, x, y)
        if path and #path <= left then
          local past, off, far = directness(h, t, x, y)
          local key = { #path, past, off, far }
          if keyLess(key, bestKey) then best, bestKey = { x = x, y = y }, key end
        end
      end
    end
  end
  if not best then return nil end
  return { op = "walkUse", x = best.x, y = best.y, ability = id, target = tid }
end

-- The outcome of a command, without changing the fight (D70): it runs on a clone.
-- Returns false, reason, or true, preview:
--   preview = { fight = the clone afterwards, events,
--               damage = { [unitId] = total }, kills = { [unitId] = true },
--               frozen = { [unitId] = true }, stunned = { [unitId] = true }, intents = { [unitId] = true } (changed) }
-- The UI's hover, the enemy intents (AI.Refresh) and the sim's bots all use this one judgement.
function Combat.Preview(fight, cmd)
  local clone = Combat.Clone(fight)
  local okDo, events = Combat.Do(clone, cmd)
  if not okDo then return false, events end
  local p = { fight = clone, events = events, damage = {}, kills = {}, frozen = {}, stunned = {}, intents = {} }
  for _, e in ipairs(events) do
    if e.type == "damage" then p.damage[e.unit] = (p.damage[e.unit] or 0) + e.amount
    elseif e.type == "death" then p.kills[e.unit] = true
    elseif e.type == "frozen" then p.frozen[e.unit] = true
    elseif e.type == "stunned" then p.stunned[e.unit] = true
    elseif e.type == "intent" then p.intents[e.unit] = true
    end
  end
  return true, p
end

-- Fewest Actions to kill one enemy of this type at full HP (session 10): Frostbolts, with a
-- Shatter whenever it's Frozen. Frost is the only spec so far, so it's the yardstick.
function Combat.KillCost(kind)
  local ab = B().abilities
  local u = { side = "enemy", tier = ns.Monsters[kind].tier, chill = 0, resolveAdd = 0 }
  local hp, actions, frozen = B().monsters[kind].hp, 0, false
  local shatter = ab.icelance.damage * ab.icelance.shatter
  while hp > 0 do
    actions = actions + 1
    if frozen and shatter > ab.frostbolt.damage then
      hp, frozen = hp - shatter, false
    else
      hp, u.chill = hp - ab.frostbolt.damage, u.chill + ab.frostbolt.chill
      if u.chill >= Combat.FreezeAt(u) then
        frozen, u.chill, u.resolveAdd = true, 0, u.resolveAdd + 1
      end
    end
  end
  return actions
end

-- A group's cost in Actions: its enemies' kill costs, plus the Actions a Warden's shield eats
-- when it has no Caster to guard. Enemies raised or summoned mid-fight aren't counted.
function Combat.GroupCost(group)
  local cost, casters, others, guards = 0, 0, 0, 0
  for _, kind in ipairs(group) do
    local m = ns.Monsters[kind]
    cost = cost + Combat.KillCost(kind)
    if m.guard then guards = guards + 1
    elseif m.archetype == "caster" or m.archetype == "ranged" then casters = casters + 1
    else others = others + 1 end
  end
  if casters == 0 and others > 0 then cost = cost + guards * B().encounters.guardMelee end
  return cost
end

-- Each fight has its own seed, from the run seed, floor and room (§11.3).
function Combat.FightSeed(runSeed, floorIndex, roomId)
  return tostring(runSeed) .. "/" .. tostring(floorIndex) .. "/fight" .. tostring(roomId)
end
