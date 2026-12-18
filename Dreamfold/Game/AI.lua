-- Enemy behavior and intent (combat.md, D50, D51). Pure Lua, no WoW API.
--
-- One judgement (D63): an enemy's intent is not guessed separately from what it does.
-- AI.Refresh runs the real enemy phase (AI.Act, in order) on a clone of the fight and
-- records what each enemy did there. So the intent shown is exactly what will happen if
-- nothing changes, and it updates live after every command you give (combat.md).
--
-- What intents lock onto (D50):
--   melee ("attack" / "move")  locks onto a unit: it moves toward you on its turn and hits
--                              if you're within its Move plus reach
--   caster ("bolt")            locks its TARGET and that target's tile when announced. It
--                              hits the target if it's within `track` of the tile when it
--                              fires (D85, a 3x3 zone at track 1); otherwise it fizzles.
--                              It never hits anyone else.
--
-- unit.intent = { kind = "attack"|"move"|"bolt"|"idle", order, target (unit id),
--                 damage, dest = {x,y} (where it ends up), tile = {x,y} (bolt),
--                 track (bolt radius), path, strike = {x,y} and retreat (Skirmisher:
--                 hits from strike, then walks retreat to dest) }
-- An Echo's copied area ability is kind "area" with tiles (what it strikes, from dest), aim
-- (aimed shapes) and short = true when it won't cover its target's locked tile from there. Every Echo copy sets
-- mimic (the ability id).
-- Rank II tricks (B1, D33, D158; numbers in Balance.ranks):
--   "charge"  Brute: walks to line up if it must (walkSteps of `path`), then rushes down `tiles`
--             (free of Move) and hits you at its end (hit). Picked live, so it follows you as you
--             move (D177). Every 4 rounds
--   "pounce"  Skirmisher: out of reach, leaps to `tile` beside you and hits (hit), then steps
--             back as at rank I. Picked live like a melee hit, so it follows you as you move
--   "bolt"    a rank II Caster also locks `tile2`: two bolts, each tracked like the first
--   "attack"  a rank II Swarmer's hit Hamstrings (hamstring = Move you lose next turn); a rank II
--             Warden out of melee shoots (ranged = true; shot and range always set, damage
--             and hit only if you're within range of where it stands, else it whiffs)
--   blink     on any intent: a rank II Echo copying your last Instant (a movement ability) jumps
--             with it on the way to its copied Action, on that ability's cooldown
-- Rank III tricks (B1 CP3):
--   sunder    on a hit from a rank III Brute: +sunder on every enemy hit on you until your next turn ends
--   hobble    on a rank III Skirmisher's hit, when off cooldown: roots you for your next turn
--   "ward"    a rank III Caster shields `ward` (an ally below half HP) for `shield` instead of a bolt
--   rallied   on a unit: +damage from rank III Swarmers' Rally, one per fallen packmate, all fight
--   "roar"    a rank III Warden pulls you along `tiles` toward it (pull = how many); tracks you
-- The boss (Game/Boss.lua) adds "vanish" (tile = the marked 2x2's top-left) and "phase"
-- (phase, guests), and sets cancelled on the turn that replaces a Vanish lost to a freeze. The
-- Unformed Heart (Game/Heart.lua) adds "summon" (guests = its adds), "burst" (tile, centres, tiles) and a
-- third bolt (tile3).

local ADDON, ns = ...

local AI = {}
ns.AI = AI

local Combat = ns.Combat
local DIRS = ns.Pathfinding.DIRS
local key = Combat.Key

local function stats(e) return Combat.Stats(e) end
local function archetype(e) return ns.Monsters[e.kind].archetype end
local function isEcho(u) return ns.Monsters[u.kind].mimic == true end
local function isBoss(u) return ns.Boss ~= nil and ns.Boss.Is(u) end
local function sign(n) return n > 0 and 1 or n < 0 and -1 or 0 end

-- Is a trick on a cooldown of `cd` rounds ready? `field` holds the round it was last used.
local function ready(fight, e, field, cd)
  return not e[field] or fight.round - e[field] >= cd
end

-- An enemy's numbers at its rank (B1): Combat.Stats.
AI.Stats = Combat.Stats

-- An enemy spell's number: the monster's own override first, then the spell's default (D85).
function AI.SpellStat(e, spell, stat)
  local own = stats(e)[spell]
  if own and own[stat] ~= nil then return own[stat] end
  return ns.Balance.enemySpells[spell][stat]
end

-- The nearest living friendly unit (the hero; later also the pet). Ties go to the lower id.
local function nearestFriend(fight, e)
  local best, bestD
  for _, u in ipairs(Combat.Living(fight, "friend")) do
    local d = Combat.DistTo(e, u.x, u.y)
    if not bestD or d < bestD then best, bestD = u, d end
  end
  return best
end

AI.NearestFriend = nearestFriend

-- Walking distance from (tx, ty) to every open tile, ignoring units (BFS, D49 steps). For a
-- big walker (optional), tiles are its top-left tile and all of it has to fit: the field
-- starts from every spot where it would cover (tx, ty), or the nearest spots to that.
local function distanceField(fight, tx, ty, walker)
  local field, queue, head = {}, {}, 1
  local open = function(x, y) return Combat.Open(fight, x, y) end
  if walker and (walker.size or 1) > 1 then
    open = function(x, y) return Combat.OpenFor(fight, walker, x, y) end
    local a, nearest = fight.arena, nil
    for y = a.y, a.y + a.h - 1 do
      for x = a.x, a.x + a.w - 1 do
        if open(x, y) then
          local d = Combat.DistAt(walker, x, y, tx, ty)
          if not nearest or d < nearest then nearest, field, queue = d, {}, {} end
          if d == nearest then
            field[key(x, y)] = d
            queue[#queue + 1] = { x, y }
          end
        end
      end
    end
  else
    field[key(tx, ty)], queue[1] = 0, { tx, ty }
  end
  while head <= #queue do
    local x, y = queue[head][1], queue[head][2]
    head = head + 1
    local d = field[key(x, y)]
    for _, dir in ipairs(DIRS) do
      local nx, ny = x + dir[1], y + dir[2]
      if field[key(nx, ny)] == nil and ns.Pathfinding.CanStep(open, x, y, dir[1], dir[2]) then
        field[key(nx, ny)] = d + 1
        queue[#queue + 1] = { nx, ny }
      end
    end
  end
  return field
end
AI.DistanceField = distanceField

-- Every tile unit u can reach this turn over free tiles: list of { x, y, steps, path }.
-- Deterministic order (BFS over DIRS), so ties always break the same way. A big unit's tiles
-- are its top-left tile; all of it has to fit, and no part of it may clip a corner (D109).
function AI.Reachable(fight, u, maxSteps)
  local start = { x = u.x, y = u.y, steps = 0, path = {} }
  local list, seen = { start }, { [key(u.x, u.y)] = true }
  local free = function(x, y) return Combat.Free(fight, x, y) end
  local open = function(x, y) return Combat.Open(fight, x, y) end
  if (u.size or 1) > 1 then
    free = function(x, y) return Combat.FreeFor(fight, u, x, y) end
    open = function(x, y) return Combat.OpenFor(fight, u, x, y) end
  end
  local head = 1
  while head <= #list do
    local t = list[head]
    head = head + 1
    if t.steps < maxSteps then
      for _, dir in ipairs(DIRS) do
        local nx, ny = t.x + dir[1], t.y + dir[2]
        if not seen[key(nx, ny)] and ns.Pathfinding.CanStep(free, t.x, t.y, dir[1], dir[2], open) then
          seen[key(nx, ny)] = true
          local path = {}
          for i, s in ipairs(t.path) do path[i] = s end
          path[#path + 1] = { x = nx, y = ny }
          list[#list + 1] = { x = nx, y = ny, steps = t.steps + 1, path = path }
        end
      end
    end
  end
  return list
end

-- Does rank II Echo e copy a movement ability this turn? The id of the one you used this phase
-- (B1), unless it's rooted.
-- The movement ability a rank II Echo can copy this turn (B1, D165): your last Instant, if it's a
-- movement ability and the Echo isn't rooted. Or nil. Like its copied Actions, it ignores
-- cooldowns (D166): what you use near an Echo, it can use every turn.
-- The Instant it copies is the one you'd last used at the start of your phase (D165), kept on
-- the Echo as copyInstant: an Instant you use during the phase waits for your next one.
-- A copied Instant you cast on yourself (delivery "self": Ice Barrier, any class's self buff)
-- the Echo casts on itself, at its share (D167). Nothing stops it: it needs no reach.
local function copiedSelf(fight, e)
  local id = e.copyInstant
  if not id or not isEcho(e) or not stats(e).copyMove then return nil end
  local ab = ns.Abilities[id]
  return ab and ab.slot == "instant" and ab.delivery == "self" and id or nil
end

local function copiedMove(fight, e)
  local id = e.copyInstant
  if not id or not isEcho(e) or not stats(e).copyMove or Combat.ControlOn(e).root then return nil end
  local ab = ns.Abilities[id]
  return ab and ab.delivery == "move" and id or nil
end

-- Where enemy e can get to this turn: AI.Reachable, plus, for a rank II Echo with a copied
-- movement ability, what it reaches by jumping first, as you can (B1, D165): every free tile in
-- sight within the ability's range, then its Move on foot from there (one BFS from all the
-- landing tiles). Those tiles carry blink = the ability id and at = the landing tile. Any jump
-- costs one more step than its whole Move, so it walks whenever walking does as well.
local function reachOf(fight, e, budget)
  local move = budget or Combat.MoveOf(e)
  local list = AI.Reachable(fight, e, move)
  local id = copiedMove(fight, e)
  if not id then return list end
  local listed, seen, queue = {}, {}, {}
  for _, t in ipairs(list) do listed[key(t.x, t.y)] = true end
  local function add(t)
    local k = key(t.x, t.y)
    if seen[k] then return end
    seen[k] = true
    queue[#queue + 1] = t
    if not listed[k] then listed[k] = true; list[#list + 1] = t end
  end
  local range = (ns.Balance.abilities[id] or {}).range or 0
  for y = e.y - range, e.y + range do
    for x = e.x - range, e.x + range do
      if Combat.Free(fight, x, y) and Combat.LOS(fight, e.x, e.y, x, y, e) then
        add({ x = x, y = y, steps = move + 1, walk = 0, path = { { x = x, y = y } }, blink = id, at = { x = x, y = y } })
      end
    end
  end
  local free = function(x, y) return Combat.Free(fight, x, y) end
  local open = function(x, y) return Combat.Open(fight, x, y) end
  local head = 1
  while head <= #queue do
    local t = queue[head]
    head = head + 1
    if t.walk < move then
      for _, dir in ipairs(DIRS) do
        local nx, ny = t.x + dir[1], t.y + dir[2]
        if not seen[key(nx, ny)] and ns.Pathfinding.CanStep(free, t.x, t.y, dir[1], dir[2], open) then
          local path = {}
          for i, s in ipairs(t.path) do path[i] = s end
          path[#path + 1] = { x = nx, y = ny }
          add({ x = nx, y = ny, steps = t.steps + 1, walk = t.walk + 1, path = path, blink = id, at = t.at })
        end
      end
    end
  end
  return list
end
AI.ReachOf = reachOf

---------------------------------------------------------------------------
-- Plans: what an enemy will do right now. Pure; AI.Act carries one out.
---------------------------------------------------------------------------

-- A melee hit on the target; a rank II Swarmer's also Hamstrings (B1): you lose `hamstring` Move
-- next turn (not stacking: several Swarmers' hits cost no more than one, session 18).
local function meleeHit(fight, e, target, s, plan)
  plan.kind, plan.target, plan.damage, plan.hamstring = "attack", target.id, s.damage + (e.rallied or 0), s.hamstring -- + Rally (CP3)
  return plan
end

-- Rank II Warden: can it shoot the target from (x, y)? Within range and in sight.
local function shotFrom(fight, e, s, x, y, target)
  return s.shot ~= nil and Combat.DistAt(e, x, y, target.x, target.y) <= s.shot.range
    and Combat.LOS(fight, x, y, target.x, target.y, e)
end

-- Rank II Brute: the line it would charge down at the target, or nil. The target must stand in
-- a straight line (8 directions) 2 to `length` tiles away, with nothing between them. The line
-- runs the full length unless a wall or a clipped corner (D109) cuts it short.
-- A 2x2 body (act 3's Heart) rushes in any of the 8 directions that ends beside the target, the
-- shortest first; its line is the top-left tiles it passes, and all of it has to fit on the way.
local function bigChargeLine(fight, e, target, length)
  local free = function(x, y) return Combat.FreeFor(fight, e, x, y) end
  local open = function(x, y) return Combat.OpenFor(fight, e, x, y) end
  local best
  for _, dir in ipairs(DIRS) do
    local tiles, x, y = {}, e.x, e.y
    for _ = 1, length do
      if not ns.Pathfinding.CanStep(free, x, y, dir[1], dir[2], open) then break end
      x, y = x + dir[1], y + dir[2]
      tiles[#tiles + 1] = { x = x, y = y }
      if Combat.DistAt(e, x, y, target.x, target.y) <= 1 then
        if not best or #tiles < #best then best = tiles end
        break
      end
    end
  end
  return best
end

-- Every tile a 2x2 body could end a rush on, starting from any of `spots` (its threat zone).
function AI.ChargeEnds(fight, e, spots)
  local free = function(x, y) return Combat.FreeFor(fight, e, x, y) end
  local open = function(x, y) return Combat.OpenFor(fight, e, x, y) end
  local list, seen = {}, {}
  for _, from in ipairs(spots) do
    for _, dir in ipairs(DIRS) do
      local x, y = from.x, from.y
      for _ = 1, stats(e).charge.length do
        if not ns.Pathfinding.CanStep(free, x, y, dir[1], dir[2], open) then break end
        x, y = x + dir[1], y + dir[2]
        if not seen[key(x, y)] then seen[key(x, y)] = true; list[#list + 1] = { x = x, y = y } end
      end
    end
  end
  return list
end

function AI.ChargeLine(fight, e, target)
  local c = stats(e).charge
  if not c then return nil end
  if (e.size or 1) > 1 then return bigChargeLine(fight, e, target, c.length) end
  local dx, dy = target.x - e.x, target.y - e.y
  local d = Combat.Dist(e.x, e.y, target.x, target.y)
  if d < 2 or d > c.length then return nil end
  if dx ~= 0 and dy ~= 0 and math.abs(dx) ~= math.abs(dy) then return nil end
  local sx, sy = sign(dx), sign(dy)
  local open = function(x, y) return Combat.Open(fight, x, y) end
  local tiles, x, y = {}, e.x, e.y
  for k = 1, c.length do
    if not ns.Pathfinding.CanStep(open, x, y, sx, sy) then break end
    x, y = x + sx, y + sy
    if k < d and not Combat.Free(fight, x, y) then return nil end -- someone in the way
    tiles[#tiles + 1] = { x = x, y = y }
  end
  if #tiles < d then return nil end
  return tiles
end

-- Rank II Brute: where it would charge from, or nil. Off cooldown (`charge.cooldown` rounds,
-- counted from the last Charge that went off) and not already beside the target: from where it
-- stands if the target is in line; else from the tile it can walk to that lines it up (session
-- 18), fewest steps first, then the lower tile key. Returns { tiles, walk } (walk: its steps).
function AI.ChargeSpot(fight, e, target)
  local s = stats(e)
  if not s.charge or not ready(fight, e, "chargeAt", s.charge.cooldown or 0) then return nil end
  if Combat.DistTo(e, target.x, target.y) <= (s.reach or 1) then return nil end -- it just hits
  local line = AI.ChargeLine(fight, e, target)
  if line then return { tiles = line, walk = {} } end
  local ox, oy = e.x, e.y
  local best, bestScore
  for _, t in ipairs(AI.Reachable(fight, e, Combat.MoveOf(e))) do
    if t.steps > 0 then
      e.x, e.y = t.x, t.y
      local l = AI.ChargeLine(fight, e, target)
      e.x, e.y = ox, oy
      local score = t.steps * 10000000 + key(t.x, t.y)
      if l and (not bestScore or score < bestScore) then
        best, bestScore = { tiles = l, walk = t.path }, score
      end
    end
  end
  return best
end

-- A Charge at the target from where both stand now (D177: planned live, so it follows you as you
-- move): it walks to line up if it must, out of its Move, then rushes the line for free and hits
-- you, stopping on the tile before yours. nil when it can't (on cooldown, beside you already, no
-- clear line within its Move, or rooted or stunned), and it fights as at rank I, the Charge kept.
local planMelee
local function planCharge(fight, e)
  if Combat.Stopped(e, "charge") then return nil end
  local target = nearestFriend(fight, e)
  local spot = target and AI.ChargeSpot(fight, e, target)
  if not spot then return nil end
  local path, tiles = {}, {}
  for _, st in ipairs(spot.walk) do path[#path + 1] = { x = st.x, y = st.y } end
  if (e.size or 1) > 1 then -- shown as every tile its body sweeps, then yours
    local seen = {}
    for _, t in ipairs(spot.tiles) do
      path[#path + 1] = { x = t.x, y = t.y }
      for y = t.y, t.y + e.size - 1 do
        for x = t.x, t.x + e.size - 1 do
          if not seen[key(x, y)] then seen[key(x, y)] = true; tiles[#tiles + 1] = { x = x, y = y } end
        end
      end
    end
    tiles[#tiles + 1] = { x = target.x, y = target.y }
  else
    for _, t in ipairs(spot.tiles) do
      tiles[#tiles + 1] = { x = t.x, y = t.y }
      if t.x == target.x and t.y == target.y then break end -- the line shown ends on you
      path[#path + 1] = { x = t.x, y = t.y }
    end
  end
  local at = path[#path]
  return { kind = "charge", tiles = tiles, target = target.id, hit = true, damage = stats(e).charge.damage,
           dest = { x = at.x, y = at.y }, path = path, walkSteps = #spot.walk }
end
AI.PlanCharge = planCharge

-- Rank II Skirmisher: the tile it would pounce to, or nil when the target is already in reach.
-- A free tile in reach of the target, within `range` of it and in sight; the nearest wins,
-- then the lower tile key.
function AI.PounceTile(fight, e, target)
  local s = stats(e)
  if not s.pounce or (e.size or 1) > 1 then return nil end
  if Combat.DistTo(e, target.x, target.y) <= s.reach then return nil end
  local best, bestScore
  for y = target.y - s.reach, target.y + s.reach do
    for x = target.x - s.reach, target.x + s.reach do
      local d = Combat.Dist(e.x, e.y, x, y)
      if d >= 1 and d <= s.pounce.range and Combat.Free(fight, x, y) and Combat.LOS(fight, e.x, e.y, x, y, e) then
        local score = d * 10000000 + key(x, y)
        if not bestScore or score < bestScore then best, bestScore = { x = x, y = y }, score end
      end
    end
  end
  return best
end

-- A pounce on the target from where it stands now: leaps to AI.PounceTile and hits, then steps
-- back. nil when it can't (no tile within its leap, or rooted or stunned).
local function planPounce(fight, e, target, s)
  if Combat.Stopped(e, "pounce") then return nil end
  local tile = AI.PounceTile(fight, e, target)
  if not tile then return nil end
  local leap = { x = tile.x, y = tile.y, steps = 1, path = { { x = tile.x, y = tile.y } } }
  local plan = AI.WithRetreat(fight, e, target, leap, s)
  plan.kind, plan.damage, plan.hit, plan.tile = "pounce", s.pounce.damage, true, { x = tile.x, y = tile.y }
  return plan
end

-- A rank II Warden's shot from tile `best` (B1): always shown when it's out of melee, with its
-- range, so you can see it coming; it hits only if you're within range and in sight of where it
-- stands, else it whiffs.
local function shotPlan(fight, e, s, best, target, plan)
  plan = plan or { dest = { x = best.x, y = best.y }, path = best.path }
  plan.kind, plan.ranged, plan.target = "attack", true, target.id
  plan.shot, plan.range = s.shot.damage, s.shot.range
  if shotFrom(fight, e, s, best.x, best.y, target) then plan.damage, plan.hit = s.shot.damage, true end
  return plan
end

-- Skirmisher (enemies.md, session 09): after its hit it steps back up to `retreat` tiles
-- (less 1 per Chill; none while Frozen) to the tile farthest from its target on foot, so it
-- never waits next to you for a Frost Nova. The plan hits from `strike`, then walks `retreat`
-- to `dest`; no hit, no retreat.
local function withRetreat(fight, e, target, best, s)
  local plan = { kind = "attack", target = target.id, damage = s.damage, path = best.path,
                 strike = { x = best.x, y = best.y }, dest = { x = best.x, y = best.y } }
  local steps = Combat.ControlOn(e).root and 0 or math.max(0, (s.retreat or 0) - (e.chill or 0))
  if steps == 0 then return plan end
  local field = distanceField(fight, target.x, target.y, e)
  local ox, oy = e.x, e.y
  e.x, e.y = best.x, best.y -- look from the strike tile; its old tile is free by then
  local back, backScore
  for _, t in ipairs(AI.Reachable(fight, e, steps)) do
    local score = -(field[key(t.x, t.y)] or 0) * 10000 - Combat.DistAt(e, t.x, t.y, target.x, target.y) * 100 + t.steps
    if not backScore or score < backScore then back, backScore = t, score end
  end
  e.x, e.y = ox, oy
  if back.steps > 0 then
    plan.dest, plan.retreat = { x = back.x, y = back.y }, back.path
  end
  return plan
end
AI.WithRetreat = withRetreat

-- Melee (Brute, Swarmer, Skirmisher): stay if already in reach; otherwise walk to the reachable tile
-- that's closest to the target on foot, and hit if that puts the target in reach.
function planMelee(fight, e)
  local target = nearestFriend(fight, e)
  if not target then return { kind = "idle" } end
  local s = stats(e)
  if Combat.DistTo(e, target.x, target.y) <= s.reach then
    if s.retreat then return withRetreat(fight, e, target, { x = e.x, y = e.y, steps = 0, path = {} }, s) end
    return meleeHit(fight, e, target, s, { dest = { x = e.x, y = e.y }, path = {} })
  end
  local pounce = s.pounce and planPounce(fight, e, target, s)
  if pounce then return pounce end
  local field = distanceField(fight, target.x, target.y, e)
  local best, bestScore
  for _, t in ipairs(AI.Reachable(fight, e, Combat.MoveOf(e))) do
    local walk = field[key(t.x, t.y)] or 999
    local score = walk * 10000 + Combat.DistAt(e, t.x, t.y, target.x, target.y) * 100 + t.steps
    if not bestScore or score < bestScore then best, bestScore = t, score end
  end
  local inReach = Combat.DistAt(e, best.x, best.y, target.x, target.y) <= s.reach
  if not inReach and s.shot then return shotPlan(fight, e, s, best, target) end -- a rank II Warden on its own
  if best.steps == 0 and not inReach then -- rooted or boxed in, nothing in reach
    return { kind = "idle", target = target.id, dest = { x = e.x, y = e.y }, path = {} }
  end
  if inReach and s.retreat then return withRetreat(fight, e, target, best, s) end
  if inReach then return meleeHit(fight, e, target, s, { dest = { x = best.x, y = best.y }, path = best.path }) end
  return { kind = "move", target = target.id, dest = { x = best.x, y = best.y }, path = best.path }
end

AI.PlanMelee = planMelee

-- Can a caster at (x, y) mark the target's tile: within range and in sight, from any tile it
-- would stand on?
local function canMark(fight, e, x, y, target)
  local range, far = stats(e).range, (e.size or 1) - 1
  for cy = y, y + far do
    for cx = x, x + far do
      if Combat.Dist(cx, cy, target.x, target.y) <= range
        and Combat.LOS(fight, cx, cy, target.x, target.y, e) then return true end
    end
  end
  return false
end

AI.CanMark = canMark

-- A bolt-caster's turn (D166): a cast costs `cost` Move. At the start of your phase it plans
-- the whole turn and locks it: in range and in sight of you, it marks your tile and stands;
-- otherwise it walks up to its Move less the cost (a rank II Echo may jump first with a copied
-- Blink) and marks the in-range tile in sight that's closest to you, so no turn is wasted.
-- Of tiles equally close, the nearest in a straight line; then, among the spots that can mark
-- it: farthest from you, then fewest steps.
-- Returns { tile, dest, path, blink, blinkAt }, or nil when no tile in sight can be marked.
function AI.BoltSpot(fight, e, target, cost)
  if canMark(fight, e, e.x, e.y, target) then
    return { tile = { x = target.x, y = target.y }, dest = { x = e.x, y = e.y }, path = {} }
  end
  local spots = reachOf(fight, e, math.max(0, Combat.MoveOf(e) - cost))
  local a = fight.arena
  for d = 1, a.w + a.h do
    local best, bestScore
    for y = target.y - d, target.y + d do
      for x = target.x - d, target.x + d do
        if Combat.Dist(x, y, target.x, target.y) == d and Combat.Open(fight, x, y) then
          local cell = { x = x, y = y }
          for _, t in ipairs(spots) do
            if canMark(fight, e, t.x, t.y, cell) then
              -- Nearest to you in a straight line first (a diagonal corner isn't as close as a
              -- straight tile, session 18), then the standing spot farthest from you, then steps.
              local dx, dy = x - target.x, y - target.y
              local score = (dx * dx + dy * dy) * 10000000 - Combat.DistAt(e, t.x, t.y, target.x, target.y) * 100000
                + t.steps * 1000 + key(x, y) * 0.000001
              if not bestScore or score < bestScore then
                best, bestScore = { tile = cell, dest = { x = t.x, y = t.y }, path = t.path, blink = t.blink, blinkAt = t.at }, score
              end
            end
          end
        end
      end
    end
    if best then return best end
  end
  return nil
end

-- Carries out a locked walk: along its path while the tiles stay free, and no farther than its
-- Move now allows less the cast's cost (a Chill or a Freeze after the lock cuts it short; a
-- copied Blink's jump costs no Move). The cast still goes off from wherever it stops.
local function lockedWalk(fight, e, lock, cost)
  local left = math.max(0, Combat.MoveOf(e) - cost)
  local path, at = {}, { x = e.x, y = e.y }
  for i, st in ipairs(lock.path or {}) do
    local jump = i == 1 and lock.blink ~= nil
    if not jump and left <= 0 then break end
    if jump and Combat.ControlOn(e).root then break end
    if not Combat.FreeFor(fight, e, st.x, st.y) then break end
    if not jump then left = left - 1 end
    path[#path + 1] = { x = st.x, y = st.y }
    at = st
  end
  local jumped = lock.blink and #path > 0
  return { x = at.x, y = at.y }, path, jumped and lock.blink or nil, jumped and lock.blinkAt or nil
end

-- Caster: carries out its locked turn (AI.BoltSpot). Without a lock (nowhere in sight to mark)
-- it moves to get a clear shot, keeping its distance.
local function planCaster(fight, e)
  if e.lock and e.lock.ward then -- rank III: a shield on a hurt ally instead of a bolt (CP3)
    local w = fight.units[e.lock.ward]
    if not w or w.dead or Combat.Stopped(e, "ward") then
      return { kind = "idle", dest = { x = e.x, y = e.y }, path = {} }
    end
    return { kind = "ward", ward = w.id, shield = stats(e).ward.shield, dest = { x = e.x, y = e.y }, path = {} }
  end
  if e.lock then
    if Combat.Stopped(e, "bolt") then return { kind = "idle", dest = { x = e.x, y = e.y }, path = {} } end
    local twin = e.lock.x2 and stats(e).twin
    local dest, path = lockedWalk(fight, e, e.lock, AI.SpellStat(e, "bolt", "moveCost") or 0)
    return { kind = "bolt", tile = { x = e.lock.x, y = e.lock.y }, target = e.lock.target,
             tile2 = twin and { x = e.lock.x2, y = e.lock.y2 } or nil,
             tile3 = twin and e.lock.x3 and { x = e.lock.x3, y = e.lock.y3 } or nil, -- the act 2 Heart's
             track = AI.SpellStat(e, "bolt", "track"), damage = twin and twin.damage or stats(e).damage,
             dest = dest, path = path }
  end
  local target = nearestFriend(fight, e)
  if not target then return { kind = "idle" } end
  local best, bestScore
  local field
  for _, t in ipairs(reachOf(fight, e)) do
    local score
    if canMark(fight, e, t.x, t.y, target) then
      -- In position: farther from the target is better, then fewer steps.
      score = -Combat.DistAt(e, t.x, t.y, target.x, target.y) * 100 + t.steps
    else
      field = field or distanceField(fight, target.x, target.y, e)
      score = 100000 + (field[key(t.x, t.y)] or 999) * 100 + t.steps
    end
    if not bestScore or score < bestScore then best, bestScore = t, score end
  end
  if best.steps == 0 then return { kind = "idle", dest = { x = e.x, y = e.y }, path = {} } end
  return { kind = "move", dest = { x = best.x, y = best.y }, path = best.path, blink = best.blink, blinkAt = best.at }
end

AI.PlanCaster = planCaster

-- Rank III Caster: the ally it would Ward, or nil. Another living enemy below half HP, in its
-- range and sight; the most hurt (by share of max HP) first, then the lower id. Never a boss,
-- unless its Balance entry says `warded` (act 3's Heart).
function AI.WardTarget(fight, e)
  local s = stats(e)
  if not s.ward then return nil end
  local best, bestScore
  for _, u in ipairs(Combat.Living(fight, "enemy")) do
    if u.id ~= e.id and (not isBoss(u) or stats(u).warded) and u.hp * 2 < u.maxHp and Combat.DistTo(e, u.x, u.y) <= s.range
      and Combat.LOS(fight, e.x, e.y, u.x, u.y, e) then
      local score = u.hp / u.maxHp + u.id * 0.0001
      if not bestScore or score < bestScore then best, bestScore = u, score end
    end
  end
  return best
end

-- Where an extra bolt goes (D182): a twin's second one, or one that would overlap another bolt's
-- mark. It's there to cut off your escape, so it lands exactly `r` from the target, its 3x3 right
-- against the one on you: its whole 3x3 on open floor if it can (a wall cuts you off already,
-- D179), then over the most floor you could still walk to this turn, then the most open floor,
-- then farthest from its caster. With no such tile, the closest other one to you. Never over a
-- `taken` tile's 3x3 (session 18), always one e can mark from `from`, and
-- only where `fair(x, y)`, if given, allows. Or nil.
function AI.ExtraTile(fight, e, target, from, r, taken, fair)
  from = from or e
  local walkable = {}
  for _, t in ipairs(AI.Reachable(fight, target, Combat.WalkLeft(target))) do walkable[key(t.x, t.y)] = true end
  local function usable(x, y)
    if not Combat.Open(fight, x, y) then return false end
    for _, t in ipairs(taken or {}) do if Combat.Dist(x, y, t.x, t.y) <= 2 then return false end end
    return canMark(fight, e, from.x, from.y, { x = x, y = y }) and (not fair or fair(x, y))
  end
  local function scoreOf(x, y)
    local open, cut = 0, 0
    for ty = y - 1, y + 1 do
      for tx = x - 1, x + 1 do
        if Combat.Open(fight, tx, ty) then open = open + 1 end
        if walkable[key(tx, ty)] then cut = cut + 1 end
      end
    end
    return (open == 9 and 0 or 1e12) - cut * 1e10 - open * 1e9 - Combat.DistAt(e, from.x, from.y, x, y) * 1e7 + key(x, y)
  end
  local a = fight.arena
  for d = r, math.max(a.w, a.h) do
    local best, bestScore
    for y = target.y - d, target.y + d do
      for x = target.x - d, target.x + d do
        if Combat.Dist(x, y, target.x, target.y) == d and usable(x, y) then
          local score = scoreOf(x, y)
          if not bestScore or score < bestScore then best, bestScore = { x = x, y = y }, score end
        end
      end
    end
    if best then return best end
  end
  return nil
end

-- A rank II Caster's second tile, or nil. `taken` holds every tile marked so far, its first included.
function AI.TwinTile(fight, e, target, from, taken, fair)
  local tw = stats(e).twin
  return tw and AI.ExtraTile(fight, e, target, from, tw.spread, taken, fair) or nil
end

-- A bolt's tile, moved when another bolt this phase already marks that place (session 18).
local function spreadBolt(fight, e, target, tile, from, taken)
  for _, t in ipairs(taken) do
    if Combat.Dist(tile.x, tile.y, t.x, t.y) <= 2 then
      return AI.ExtraTile(fight, e, target, from, 3, taken) or tile
    end
  end
  return tile
end

-- Rank III Warden: where Taunting Roar would pull the target, step by step: each step to the
-- free neighbour that brings it closest to the Warden (straightest first), up to `n` steps,
-- stopping beside it or when nothing gets closer.
function AI.PullPath(fight, e, target, n)
  local path, x, y = {}, target.x, target.y
  local open = function(px, py) return Combat.Open(fight, px, py) end
  for _ = 1, n do
    local d0 = Combat.DistTo(e, x, y)
    if d0 <= 1 then break end
    local best, bestScore
    for _, dir in ipairs(DIRS) do
      local nx, ny = x + dir[1], y + dir[2]
      if Combat.Free(fight, nx, ny) and ns.Pathfinding.CanStep(open, x, y, dir[1], dir[2]) then
        local d = Combat.DistTo(e, nx, ny)
        local dx, dy = nx - e.x, ny - e.y
        local score = d * 100000 + dx * dx + dy * dy
        if d < d0 and (not bestScore or score < bestScore) then best, bestScore = { x = nx, y = ny }, score end
      end
    end
    if not best then break end
    path[#path + 1] = best
    x, y = best.x, best.y
  end
  return path
end

-- Its Taunting Roar this turn, or nil: ready, not stopped, you in range and sight and not
-- already beside it, and somewhere to pull you. It stands while it roars.
function AI.RoarPlan(fight, e, target, s)
  local r = s.roar
  if not r or not ready(fight, e, "roarAt", r.cooldown) or Combat.Stopped(e, "roar") then return nil end
  local d = Combat.DistTo(e, target.x, target.y)
  if d <= 1 or d > r.range or not Combat.LOS(fight, e.x, e.y, target.x, target.y, e) then return nil end
  local path = AI.PullPath(fight, e, target, r.pull)
  if #path == 0 then return nil end
  return { kind = "roar", target = target.id, tiles = path, pull = #path, dest = { x = e.x, y = e.y }, path = {} }
end

-- Warden (session 09, the user's rule), in priority order:
--   1. the fight has an objective: guard it, never leaving GUARD_RADIUS of it;
--   2. otherwise bodyguard a ward (a living Caster first, else the nearest other enemy;
--      kept until it dies): stay within 1 of it, between it and you, hitting you in reach;
--   3. no one left to guard: fight like a Brute.
AI.GUARD_RADIUS = 2

local function isWarden(u) return ns.Monsters[u.kind].guard == true end
local function isArcher(u) return ns.Monsters[u.kind].archer == true end

-- Archer (CP3b). Rank I holds: if it can shoot you from where it stands, it stays; otherwise it
-- walks to a tile it can shoot from, nearest `prefer` (3) tiles from you, fewest steps first. It
-- never runs away at rank I. Its shot tracks you like the Warden's (planned live).
-- Rank II Disengage: when you're beside it, it jumps up to `disengage` tiles to a free tile in
-- sight, as far from you as it can (marked), then shoots. A root stops the jump.
-- Rank III Aimed Shot: when it's ready and can shoot you from where it stands, it spends its turn
-- aiming ("aim"); next turn it fires for `aimed.damage` from the same tile, if you're still in
-- range and sight. Frozen (rooted), interrupted or stunned by then, the shot is lost.
function AI.DisengageTile(fight, e, target, n)
  local best, bestScore
  local s = stats(e)
  for y = e.y - n, e.y + n do
    for x = e.x - n, e.x + n do
      if Combat.Free(fight, x, y) and Combat.LOS(fight, e.x, e.y, x, y, e) then
        local d = Combat.DistAt(e, x, y, target.x, target.y)
        if d > 1 then
          local score = (shotFrom(fight, e, s, x, y, target) and 0 or 1000) - d * 10 + Combat.Dist(e.x, e.y, x, y)
          if not bestScore or score < bestScore then best, bestScore = { x = x, y = y }, score end
        end
      end
    end
  end
  return best
end

local function planArcher(fight, e)
  local target = nearestFriend(fight, e)
  if not target then return { kind = "idle" } end
  local s = stats(e)
  local here = { x = e.x, y = e.y, steps = 0, path = {} }
  if e.aiming and s.aimed then -- the shot it aimed last turn
    if Combat.Stopped(e, "aim") then return { kind = "idle", target = target.id, dest = { x = e.x, y = e.y }, path = {}, aimed = true, cancelled = true } end
    local plan = shotPlan(fight, e, { shot = { range = s.shot.range, damage = s.aimed.damage } }, here, target)
    plan.aimed = true
    return plan
  end
  local adjacent = Combat.DistTo(e, target.x, target.y) <= 1
  if adjacent and s.disengage and not Combat.ControlOn(e).root then
    local t = AI.DisengageTile(fight, e, target, s.disengage)
    if t then
      local plan = shotPlan(fight, e, s, { x = t.x, y = t.y, path = { { x = t.x, y = t.y } } }, target)
      plan.disengage = true
      return plan
    end
  end
  if shotFrom(fight, e, s, e.x, e.y, target) then
    if s.aimed and not adjacent and not Combat.Stopped(e, "aim") and ready(fight, e, "aimedAt", s.aimed.cooldown) then
      return { kind = "aim", target = target.id, dest = { x = e.x, y = e.y }, path = {}, ranged = true,
               range = s.shot.range, shot = s.aimed.damage }
    end
    return shotPlan(fight, e, s, here, target)
  end
  local best, bestScore
  local field = distanceField(fight, target.x, target.y, e)
  for _, t in ipairs(AI.Reachable(fight, e, Combat.MoveOf(e))) do
    local d = Combat.DistAt(e, t.x, t.y, target.x, target.y)
    local score = shotFrom(fight, e, s, t.x, t.y, target) and (math.abs(d - (s.prefer or 3)) * 100 + t.steps)
      or (100000 + (field[key(t.x, t.y)] or 999) * 100 + t.steps)
    if not bestScore or score < bestScore then best, bestScore = t, score end
  end
  return shotPlan(fight, e, s, best, target)
end

-- The ward a Warden keeps, re-picked when it dies. Wardens never guard each other.
local function pickWard(fight, e)
  local cur = e.ward and fight.units[e.ward]
  if cur and not cur.dead then return cur end
  local best, bestScore
  for _, u in ipairs(Combat.Living(fight, "enemy")) do
    if u.id ~= e.id and not isWarden(u) then
      local score = ((archetype(u) == "caster" or archetype(u) == "ranged") and 0 or 1000) + Combat.Dist(e.x, e.y, u.x, u.y) * 10 + u.id * 0.001
      if not bestScore or score < bestScore then best, bestScore = u, score end
    end
  end
  e.ward = best and best.id or nil
  return best
end

-- Best tile among those `allowed`: hit the target if any allowed tile has it in reach
-- (fewest steps), else get as close to it as allowed.
local function planHeld(fight, e, target, allowed)
  local s = stats(e)
  local best, bestScore
  for _, t in ipairs(AI.Reachable(fight, e, Combat.MoveOf(e))) do
    if allowed(t.x, t.y) then
      local d = Combat.Dist(t.x, t.y, target.x, target.y)
      local score = (d <= s.reach and 0 or shotFrom(fight, e, s, t.x, t.y, target) and 50000 or 100000 + d * 100) + t.steps
      if not bestScore or score < bestScore then best, bestScore = t, score end
    end
  end
  return best
end

local function planWarden(fight, e)
  local target = nearestFriend(fight, e)
  if not target then return { kind = "idle" } end
  local s = stats(e)
  local roar = AI.RoarPlan(fight, e, target, s) -- rank III: Taunting Roar first, when it's ready
  if roar then return roar end
  local anchor, radius, ward
  if fight.objective then
    anchor, radius = fight.objective, AI.GUARD_RADIUS
  else
    ward = pickWard(fight, e)
    if not ward then return planMelee(fight, e) end
    anchor, radius = ward, 1
  end
  local function inZone(x, y) return Combat.Dist(x, y, anchor.x, anchor.y) <= radius end
  local best = planHeld(fight, e, target, inZone)
  if not best then -- outside its zone (the ward wandered off): head back toward it
    local d0
    for _, t in ipairs(AI.Reachable(fight, e, Combat.MoveOf(e))) do
      local d = Combat.Dist(t.x, t.y, anchor.x, anchor.y) * 100 + t.steps
      if not d0 or d < d0 then best, d0 = t, d end
    end
  end
  local inReach = Combat.Dist(best.x, best.y, target.x, target.y) <= s.reach
  local plan = { target = target.id, ward = ward and ward.id or nil, guard = fight.objective and true or nil,
                 dest = { x = best.x, y = best.y }, path = best.path }
  if inReach then meleeHit(fight, e, target, s, plan)
  elseif s.shot then shotPlan(fight, e, s, best, target, plan)
  elseif best.steps > 0 then plan.kind = "move"
  else plan.kind = "idle" end
  if ward and s.shield then plan.shield = s.shield end -- shown; given at your phase's start (AI.WardenShields)
  return plan
end

-- At the start of each of your phases, from round 1 (session 23, the user's rule), every Warden
-- with a ward tops that ward's shield up to `shield`, wherever it stands. It never stacks, and
-- it's gone when the Warden dies (lifetime "source"). A Warden guarding an objective has no ward.
function AI.WardenShields(fight, events)
  if fight.objective then return end
  for _, e in ipairs(Combat.Living(fight, "enemy")) do
    local s = isWarden(e) and stats(e)
    local ward = s and s.shield and pickWard(fight, e)
    if ward then
      local gain = Combat.AddShield(fight, ward, s.shield, "source", e.id)
      if gain > 0 then events[#events + 1] = { type = "shield", unit = ward.id, source = e.id, amount = gain } end
    end
  end
end

-- Echo (session 09; data-driven in session 12): repeats the last Action you used this fight
-- at `mimic` (50%) damage, with its effects on you (Combat.EFFECTS: Chill chills you, a
-- freeze roots you, no Shatter on a hero). It's announced at the start of your phase
-- (AI.Announce) and fires on its turn. How it copies depends only on the ability's delivery,
-- so a new ability needs no Echo code:
--   bolt   locked on your tile like a Caster's bolt, dodged beyond `track`
--   area   locks a spot it can reach, an aim if the shape has one, and the tiles the shape
--          covers from that spot, one of them yours (AI.EchoAreaSpot): the telegraph is its
--          route plus the shape at its destination. It walks there and casts. Short of the
--          spot (rooted, slowed or blocked) it still casts, from where it stops, aimed at
--          the tile it locked; control by type (D125): stun or interrupt stop the cast.
--          With no spot that covers you it still casts, as close as it gets, aimed your way.
--   self, move  not copied: it keeps its distance like a Caster
-- An unknown delivery is copied as a bolt. Before you've used an Action it acts like a Caster.
function AI.MimicDamage(e, ability)
  local d = ns.Balance.abilities[ability].damage or 0
  return math.floor(d * (stats(e).mimic or 0.5) + 0.5)
end

-- How an Echo copies ability id: "bolt", "area" or nil (not copied).
function AI.EchoDelivery(id)
  local ab = ns.Abilities[id]
  if not ab then return nil end
  if ab.delivery == "area" and Combat.SHAPES[ab.shape] then return "area" end
  if ab.delivery == "self" or ab.delivery == "move" or ab.delivery == "charge" then return nil end
  if ab.delivery == "melee" then return "melee" end -- D220: walks up and hits, like a Brute
  return "bolt"
end

-- The aims to try for ability id's shape: the 4 cardinal ones, or just "none".
local function aimsFrom(id, x, y)
  if not Combat.SHAPES[ns.Abilities[id].shape].aimed then return { false } end
  local list = {}
  for _, d in ipairs(Combat.AIMS) do list[#list + 1] = { x = x + d[1], y = y + d[2] } end
  return list
end

-- Best cast of area ability id from tile `at` to strike (tx, ty): an aim whose tiles cover it,
-- preferring it on the middle line. Returns aim, tiles, covered (true/false), score.
local function bestAimFrom(fight, e, id, at, tx, ty)
  local bestAim, bestTiles, bestScore
  for _, aim in ipairs(aimsFrom(id, at.x, at.y)) do
    local tiles = Combat.AreaTiles(fight, e, id, aim or nil, at)
    local score = 3
    for _, c in ipairs(tiles) do
      if c.x == tx and c.y == ty then score = c.centre and 0 or 1; break end
    end
    if score == 3 and aim then -- not covered: at least point that way
      score = 2 + (Combat.Dist(aim.x, aim.y, tx, ty) - Combat.Dist(at.x, at.y, tx, ty) + 1) * 0.1
    end
    if not bestScore or score < bestScore then bestAim, bestTiles, bestScore = aim, tiles, score end
  end
  return bestAim or nil, bestTiles, bestScore < 2, bestScore
end

-- The reachable tile nearest (x, y) on foot (fewest steps on a tie).
local function closestTo(fight, e, x, y, budget)
  local field = distanceField(fight, x, y, e)
  local best, bestScore
  for _, t in ipairs(reachOf(fight, e, budget)) do
    local score = (field[key(t.x, t.y)] or (t.blink and 0) or 999) * 100 + Combat.Dist(t.x, t.y, x, y) * 10 + t.steps
    if not bestScore or score < bestScore then best, bestScore = t, score end
  end
  return best
end

-- Where an Echo stands to copy area ability id onto the target, from the tiles it can reach
-- this turn: covering the target, then fewest steps, then the target on the middle line,
-- then search order. When no spot covers the target it still casts (the user's rule): from
-- the reachable tile nearest it, aimed its way, and `short` is set.
-- budget: the Move it may walk (its Move less the ability's own Move cost, D166).
-- Returns { dest = {x, y}, path, aim = {x, y} or nil, tiles, short, blink, blinkAt }.
function AI.EchoAreaSpot(fight, e, id, target, budget)
  local best, bestScore
  for _, t in ipairs(reachOf(fight, e, budget)) do
    local aim, tiles, covered, s = bestAimFrom(fight, e, id, t, target.x, target.y)
    if covered then
      local score = t.steps * 10 + s
      if not bestScore or score < bestScore then
        best, bestScore = { dest = { x = t.x, y = t.y }, path = t.path, aim = aim, tiles = tiles, blink = t.blink, blinkAt = t.at }, score
      end
    end
  end
  if best then return best end
  local t = closestTo(fight, e, target.x, target.y, budget)
  local aim, tiles = bestAimFrom(fight, e, id, t, target.x, target.y)
  return { dest = { x = t.x, y = t.y }, path = t.path, aim = aim, tiles = tiles, short = true, blink = t.blink, blinkAt = t.at }
end

-- The Move an Echo's copy of ability id costs it: the same as it costs you (D86, D166).
local function copyCost(id)
  return (ns.Balance.abilities[id] or {}).moveCost or 0
end

-- A copied area spell follows you (D166), like a pounce: its spot and the tiles it strikes are
-- planned live from where you stand now, so the telegraph tracks you as you move. A root stops
-- its walk (and a copied Blink), and it casts from where it stands.
local function planEchoArea(fight, e, lock)
  local id = lock.ability
  if Combat.Stopped(e, "area") then return { kind = "idle", mimic = id, dest = { x = e.x, y = e.y }, path = {} } end
  local target = nearestFriend(fight, e)
  if not target then return { kind = "idle", mimic = id, dest = { x = e.x, y = e.y }, path = {} } end
  local spot = AI.EchoAreaSpot(fight, e, id, target, math.max(0, Combat.MoveOf(e) - copyCost(id)))
  return { kind = "area", tiles = spot.tiles, aim = spot.aim, short = spot.short or nil,
           dest = spot.dest, path = spot.path or {}, blink = spot.blink, blinkAt = spot.blinkAt,
           mimic = id, ability = id, damage = AI.MimicDamage(e, id), target = target.id }
end

local planEchoCopy
local function planEcho(fight, e)
  local plan = planEchoCopy(fight, e)
  local own = copiedSelf(fight, e)
  if own and not Combat.ControlOn(e).interrupt then
    plan.selfCopy = own
    local bal = ns.Balance.abilities[own] or {}
    if bal.shield then plan.selfShield = math.floor(bal.shield * (stats(e).mimic or 0.5) + 0.5) end
  end
  return plan
end

-- A copied melee hit (D220): planned as a melee enemy's turn, walking up to you and striking at
-- its share; reach 1. Like a Brute's, its route and stop tile are telegraphed and you dodge it by
-- stepping away.
local function planEchoMelee(fight, e, lock)
  local target = nearestFriend(fight, e)
  if not target then return { kind = "idle", mimic = lock.ability, dest = { x = e.x, y = e.y }, path = {} } end
  local s = { reach = 1, damage = AI.MimicDamage(e, lock.ability) }
  local plan
  if Combat.DistTo(e, target.x, target.y) <= s.reach then
    plan = meleeHit(fight, e, target, s, { dest = { x = e.x, y = e.y }, path = {} })
  else
    local field = distanceField(fight, target.x, target.y, e)
    local best, bestScore
    for _, t in ipairs(AI.Reachable(fight, e, Combat.MoveOf(e))) do
      local walk = field[key(t.x, t.y)] or 999
      local score = walk * 10000 + Combat.DistAt(e, t.x, t.y, target.x, target.y) * 100 + t.steps
      if not bestScore or score < bestScore then best, bestScore = t, score end
    end
    if Combat.DistAt(e, best.x, best.y, target.x, target.y) <= s.reach then
      plan = meleeHit(fight, e, target, s, { dest = { x = best.x, y = best.y }, path = best.path })
    elseif best.steps == 0 then
      plan = { kind = "idle", target = target.id, dest = { x = e.x, y = e.y }, path = {} }
    else
      plan = { kind = "move", target = target.id, dest = { x = best.x, y = best.y }, path = best.path }
    end
  end
  plan.mimic, plan.ability = lock.ability, plan.kind == "attack" and lock.ability or nil
  return plan
end

planEchoCopy = function(fight, e)
  local lock = e.lock
  if lock and lock.delivery == "area" then return planEchoArea(fight, e, lock) end
  if lock and lock.delivery == "melee" then return planEchoMelee(fight, e, lock) end
  if lock and Combat.Stopped(e, "bolt") then
    return { kind = "idle", mimic = lock.ability, dest = { x = e.x, y = e.y }, path = {} }
  end
  if lock then -- a copied bolt: the caster's rule (D166), walking (or jumping) first if it must
    local dest, path, blink, blinkAt = lockedWalk(fight, e, lock, copyCost(lock.ability))
    return { kind = "bolt", tile = { x = lock.x, y = lock.y }, target = lock.target, ability = lock.ability,
             track = AI.SpellStat(e, "bolt", "track"), damage = AI.MimicDamage(e, lock.ability),
             dest = dest, path = path, blink = blink, blinkAt = blinkAt, mimic = lock.ability }
  end
  return planCaster(fight, e)
end

-- An Echo's copy landing on unit t: the ability's own effects at the Echo's share.
local function mimicHit(fight, e, ability, t, events)
  Combat.ApplyEffects(fight, e, t, ability, ns.Balance.abilities[ability], events,
    { share = stats(e).mimic or 0.5 })
end

---------------------------------------------------------------------------
-- Bone Choir Necromancer (session 10): its turns alternate raise and bolt. On a raise turn
-- it marks a corpse a round ahead (the free one nearest you) and a skeleton rises there in
-- its turn, unless a unit stands on it. With no free corpse, or its raised skeletons at the
-- cap, it casts instead. Any non-raise turn sets up the next raise.
---------------------------------------------------------------------------

local function isRaiser(u) return ns.Monsters[u.kind].raise == true end
AI.IsRaiser = isRaiser

-- How many of e's raised skeletons are alive.
function AI.Raised(fight, e)
  local n = 0
  for _, u in ipairs(fight.units) do
    if not u.dead and u.raisedBy == e.id then n = n + 1 end
  end
  return n
end

-- The corpse e would mark now: free, nearest the nearest friend, ties by tile key. Or nil.
function AI.RaiseTile(fight, e)
  if not fight.corpses or AI.Raised(fight, e) >= (stats(e).raiseCap or 0) then return nil end
  local target = nearestFriend(fight, e)
  if not target then return nil end
  local best, bestD, bestK
  for k in pairs(fight.corpses) do
    local x, y = k % 1000, math.floor(k / 1000)
    if Combat.Free(fight, x, y) then
      local d = Combat.Dist(x, y, target.x, target.y)
      if not best or d < bestD or (d == bestD and k < bestK) then best, bestD, bestK = { x = x, y = y }, d, k end
    end
  end
  return best
end

local function planNecromancer(fight, e)
  local lock = e.lock
  if lock and lock.raise then
    if Combat.Stopped(e, "raise") then return { kind = "idle", dest = { x = e.x, y = e.y }, path = {} } end
    return { kind = "raise", tile = { x = lock.raise.x, y = lock.raise.y },
             dest = { x = e.x, y = e.y }, path = {} }
  end
  return planCaster(fight, e)
end

-- Carries out a raise: a skeleton on the corpse, or blocked by whoever stands there.
local function raise(fight, e, plan, events)
  local t = plan.tile
  local k = key(t.x, t.y)
  if not (fight.corpses and fight.corpses[k]) then return end
  if not Combat.Free(fight, t.x, t.y) then
    events[#events + 1] = { type = "raiseBlocked", unit = e.id, tile = { x = t.x, y = t.y } }
    return
  end
  fight.corpses[k] = nil
  local s = Combat.AddEnemy(fight, { kind = stats(e).skeleton or "swarmer", x = t.x, y = t.y,
                                     summoned = true, raisedBy = e.id })
  events[#events + 1] = { type = "summon", unit = s.id, source = e.id, raise = true }
end

-- The act boss has its own plans (Game/Boss.lua); isBoss is defined at the top.

-- Rank III riders on a hit that lands on a friend (CP3): Sunder, and Hobble when it's ready.
local function riders(fight, e, plan)
  local s = stats(e)
  if not (s.sunder or s.hobble) or not plan.damage or not plan.target then return plan end
  local hits = (plan.kind == "attack" and not plan.ranged) or plan.hit
  local t = fight.units[plan.target]
  if not hits or not t or t.side ~= "friend" then return plan end
  plan.sunder = s.sunder
  if s.hobble and ready(fight, e, "hobbleAt", s.hobble.cooldown) then plan.hobble = true end
  return plan
end

local planFor
function AI.Plan(fight, e)
  if e.stunned == "stun" then -- it loses the turn (D214), and the shot it was aiming
    return { kind = "idle", dest = { x = e.x, y = e.y }, path = {}, aimed = e.aiming, cancelled = e.aiming }
  end
  return riders(fight, e, planFor(fight, e))
end

planFor = function(fight, e)
  if isBoss(e) then return ns.Boss.Plan(fight, e) end
  if isWarden(e) then return planWarden(fight, e) end
  if isArcher(e) then return planArcher(fight, e) end
  if isEcho(e) then return planEcho(fight, e) end
  if isRaiser(e) then return planNecromancer(fight, e) end
  if archetype(e) == "caster" then return planCaster(fight, e) end
  return stats(e).charge and planCharge(fight, e) or planMelee(fight, e)
end

-- Carries out enemy e's turn. Returns the plan it followed. A stun, a Stagger or being moved off
-- its tile lasts until that turn is over.
local act
function AI.Act(fight, e, events)
  local plan = act(fight, e, events)
  e.stunned, e.displaced = nil, nil
  return plan
end

act = function(fight, e, events)
  -- Sim-only (Tools/sim.lua's Decent bot, D105): on a bot's scoring clone, an enemy it
  -- failed to notice sits the phase out. Never set on a real fight.
  if e.simIgnore then return { kind = "idle", dest = { x = e.x, y = e.y }, path = {} } end
  local plan = AI.Plan(fight, e)
  if plan.selfCopy and not e.dead then -- a copied self Instant, first, as you'd cast it (D167)
    local first = #events + 1
    Combat.ApplyEffects(fight, e, e, plan.selfCopy, ns.Balance.abilities[plan.selfCopy], events,
      { share = stats(e).mimic or 0.5 })
    for k = first, #events do events[k].copy = plan.selfCopy end -- the log says it copied you
  end
  if plan.path and #plan.path > 0 then
    local at = plan.strike or plan.dest
    e.x, e.y = at.x, at.y
    local path, w = plan.path, plan.kind == "charge" and plan.walkSteps or 0
    if w > 0 then -- a Charge's line-up walk plays as a plain move, then the rush
      local walk, rest = {}, {}
      for k, st in ipairs(path) do if k <= w then walk[#walk + 1] = st else rest[#rest + 1] = st end end
      events[#events + 1] = { type = "move", unit = e.id, path = walk }
      path = rest
    end
    if #path > 0 then
      if plan.kind == "charge" then events[#events + 1] = { type = "charge", unit = e.id } end
      events[#events + 1] = { type = "move", unit = e.id, path = path, blink = plan.blink,
                              leap = plan.kind == "pounce" or nil, charge = plan.kind == "charge" or nil,
                              disengage = plan.disengage }
    end
  end
  if plan.kind == "charge" then e.chargeAt = fight.round end -- its cooldown starts (session 18)
  if isRaiser(e) then
    e.lock = nil
    e.boltNext = plan.kind == "raise" or nil -- alternate: a raise turn, then any other
  end
  if isBoss(e) then ns.Boss.Act(fight, e, plan, events) end
  if isArcher(e) then -- Aimed Shot (CP3b): aim this turn, fire (or lose it) the next
    if plan.kind == "aim" then
      e.aiming = true
      events[#events + 1] = { type = "aim", unit = e.id, target = plan.target }
    elseif plan.aimed then
      e.aiming, e.aimedAt = nil, fight.round
      if plan.cancelled then events[#events + 1] = { type = "aimLost", unit = e.id } end
    end
  end
  if plan.kind == "raise" then
    raise(fight, e, plan, events)
  elseif plan.kind == "attack" and plan.ranged and not plan.damage then -- a Warden's shot out of range
    events[#events + 1] = { type = "shotMiss", unit = e.id }
  elseif plan.kind == "attack" or ((plan.kind == "charge" or plan.kind == "pounce") and plan.hit) then
    local t = fight.units[plan.target]
    events[#events + 1] = { type = "attack", unit = e.id, target = t.id, ability = plan.ability,
                            ranged = plan.ranged, trick = plan.kind ~= "attack" and plan.kind or plan.aimed and "aimed" or nil }
    plan.bonus = Combat.HitBonus(fight, t, plan.damage) -- shown in its intent's number
    Combat.Damage(fight, t, plan.damage, events, { source = e.id })
    if plan.sunder and t.side == "friend" and not t.dead then Combat.Sunder(fight, t, plan.sunder, events) end
    if plan.hobble and t.side == "friend" and not t.dead then -- a root for your next turn
      Combat.Freeze(fight, t, events, "hobble")
      e.hobbleAt = fight.round
    end
    -- Shields or not, the bite lands. It doesn't stack (session 18): a second Swarmer's hit
    -- adds nothing, and only a bite that sets it is logged.
    if plan.hamstring and t.side == "friend" and not t.dead and plan.hamstring > (t.hamstrung or 0) then
      t.hamstrung = plan.hamstring
      events[#events + 1] = { type = "hamstring", unit = t.id, source = e.id, amount = plan.hamstring }
    end
  elseif plan.kind == "area" then -- an Echo's copied area ability: the tiles it marked
    e.lock = nil
    local victims = Combat.UnitsOn(fight, plan.tiles, "friend")
    if victims[1] then plan.bonus = Combat.HitBonus(fight, victims[1], plan.damage) end
    events[#events + 1] = { type = "area", unit = e.id, tiles = plan.tiles, ability = plan.ability }
    for _, u in ipairs(victims) do mimicHit(fight, e, plan.ability, u, events) end
  elseif plan.kind == "bolt" then
    e.lock = nil
    local t = fight.units[plan.target]
    if t then plan.bonus = Combat.HitBonus(fight, t, plan.damage) end
    -- One bolt, two from a rank II Caster, three from the act 2 Heart: each tracked on its own tile.
    for _, tile in ipairs({ plan.tile, plan.tile2, plan.tile3 }) do
      local hit = t ~= nil and not t.dead and Combat.Dist(t.x, t.y, tile.x, tile.y) <= plan.track
      events[#events + 1] = { type = "bolt", unit = e.id, tile = tile, target = plan.target, hit = hit,
                              ability = plan.ability, twin = plan.tile2 and true or nil }
      if hit and plan.ability then
        mimicHit(fight, e, plan.ability, t, events) -- an Echo's copy
      elseif hit then
        Combat.Damage(fight, t, plan.damage, events, { source = e.id })
      end
    end
  end
  if plan.kind == "ward" then -- a rank III Caster's Ward (CP3)
    e.lock = nil
    local w = fight.units[plan.ward]
    if w and not w.dead then
      local gain = Combat.AddShield(fight, w, plan.shield, "source", e.id)
      if gain > 0 then events[#events + 1] = { type = "shield", unit = w.id, source = e.id, amount = gain } end
    end
  elseif plan.kind == "roar" then -- a rank III Warden's Taunting Roar (CP3)
    local t = fight.units[plan.target]
    e.roarAt = fight.round
    if t and not t.dead then
      local last = plan.tiles[#plan.tiles]
      t.x, t.y = last.x, last.y
      events[#events + 1] = { type = "roar", unit = e.id, target = t.id, amount = #plan.tiles }
      events[#events + 1] = { type = "move", unit = t.id, path = plan.tiles, pulled = true }
    end
  end
  if plan.retreat and not e.dead then
    e.x, e.y = plan.dest.x, plan.dest.y
    events[#events + 1] = { type = "move", unit = e.id, path = plan.retreat, retreat = true }
  end
  return plan
end

---------------------------------------------------------------------------
-- Announcing and refreshing intents
---------------------------------------------------------------------------

-- What an Echo copies before you've used an Action (D181): your spec's basic attack, the first
-- ability of its kit.
function AI.BasicAttack(u)
  local spec = ns.Specs and ns.Specs[u.kind]
  return spec and spec.abilities[1] or nil
end

-- An Echo locks the copy it has chosen (copyAction): a bolt's tile now, an area spell live later.
local function lockEcho(fight, e, taken)
  local ability, target = e.copyAction, nearestFriend(fight, e)
  local how = ability and AI.EchoDelivery(ability)
  if how == "area" and target then -- planned live on its turn (planEchoArea)
    e.lock = { ability = ability, delivery = "area" }
  elseif how == "melee" and target then -- also live, like any melee enemy (planEchoMelee)
    e.lock = { ability = ability, delivery = "melee" }
  elseif how == "bolt" and target then
    local spot = AI.BoltSpot(fight, e, target, copyCost(ability))
    if spot then
      spot.tile = spreadBolt(fight, e, target, spot.tile, spot.dest, taken)
      taken[#taken + 1] = spot.tile
      e.lock = { x = spot.tile.x, y = spot.tile.y, target = target.id, ability = ability,
                 path = spot.path, blink = spot.blink, blinkAt = spot.blinkAt }
    end
  end
end

-- A Shard torn off `parent` in the middle of your turn (D180): it copies what its parent is
-- copying, from this round on, so it's locked and telegraphed as it appears.
function AI.LockShard(fight, shard, parent)
  local taken = {}
  for _, e in ipairs(Combat.Living(fight, "enemy")) do
    local l = e.lock
    if l and l.x then taken[#taken + 1] = { x = l.x, y = l.y } end
    if l and l.x2 then taken[#taken + 1] = { x = l.x2, y = l.y2 } end
    if l and l.x3 then taken[#taken + 1] = { x = l.x3, y = l.y3 } end
  end
  shard.copyAction, shard.copyInstant = parent.copyAction, parent.copyInstant
  lockEcho(fight, shard, taken)
end

-- Start of your phase: casters lock their target and its tile (D50, D85), then every intent
-- is computed.
function AI.Announce(fight, events)
  local taken = {} -- the tiles bolts already mark this phase
  for _, e in ipairs(Combat.Living(fight, "enemy")) do
    e.lock = nil
    -- Plans are made as it will be on its turn: a Freeze that thaws first doesn't hold it.
    local thaws = not isBoss(e) and Combat.WillThaw(fight, e)
    if thaws then e.frozen = false end
    if isBoss(e) then
      ns.Boss.Announce(fight, e, events, taken)
    elseif isEcho(e) then
      local target = nearestFriend(fight, e)
      e.copyInstant = fight.lastInstant -- fixed now, like the Action (D165)
      e.copyAction = fight.lastAction or target and AI.BasicAttack(target)
      lockEcho(fight, e, taken)
    elseif isRaiser(e) and not e.boltNext and AI.RaiseTile(fight, e) then
      e.lock = { raise = AI.RaiseTile(fight, e) }
    elseif archetype(e) == "caster" and AI.WardTarget(fight, e) then -- rank III: Ward a hurt ally (CP3)
      e.lock = { ward = AI.WardTarget(fight, e).id }
    elseif archetype(e) == "caster" then
      local target = nearestFriend(fight, e)
      local spot = target and AI.BoltSpot(fight, e, target, AI.SpellStat(e, "bolt", "moveCost") or 0)
      if spot then
        spot.tile = spreadBolt(fight, e, target, spot.tile, spot.dest, taken)
        taken[#taken + 1] = spot.tile
        e.lock = { x = spot.tile.x, y = spot.tile.y, target = target.id, path = spot.path }
        local t2 = AI.TwinTile(fight, e, target, spot.dest, taken) -- rank II: a second tile
        if t2 then e.lock.x2, e.lock.y2 = t2.x, t2.y; taken[#taken + 1] = t2 end
      end
    end
    if thaws then e.frozen = true end
  end
  AI.Refresh(fight, events)
  for _, e in ipairs(Combat.Living(fight, "enemy")) do e.threatens = e.intent and e.intent.lands or nil end -- Turn's missed-attack rule
end

local function sameIntent(a, b)
  if a == nil or b == nil then return a == b end
  if a.kind ~= b.kind or a.target ~= b.target or a.damage ~= b.damage or a.order ~= b.order
    or a.track ~= b.track or a.ward ~= b.ward or a.phase ~= b.phase or a.cancelled ~= b.cancelled
    or a.shield ~= b.shield or a.ability ~= b.ability or a.mimic ~= b.mimic or a.short ~= b.short
    or a.hit ~= b.hit or a.hamstring ~= b.hamstring or a.ranged ~= b.ranged or a.blink ~= b.blink or a.selfCopy ~= b.selfCopy or a.selfShield ~= b.selfShield
    or a.aimed ~= b.aimed or a.disengage ~= b.disengage or a.sunder ~= b.sunder or a.hobble ~= b.hobble or a.pull ~= b.pull or a.shot ~= b.shot then return false end
  local a2, b2 = a.tile2 or {}, b.tile2 or {}
  if a2.x ~= b2.x or a2.y ~= b2.y then return false end
  local a3, b3 = a.tile3 or {}, b.tile3 or {}
  if a3.x ~= b3.x or a3.y ~= b3.y then return false end
  local aa, ba = a.aim or {}, b.aim or {}
  if aa.x ~= ba.x or aa.y ~= ba.y then return false end
  local ad, bd = a.dest or {}, b.dest or {}
  local at, bt = a.tile or {}, b.tile or {}
  return ad.x == bd.x and ad.y == bd.y and at.x == bt.x and at.y == bt.y
end

-- Recomputes every intent by playing the enemy phase on a clone (friends can't die there,
-- so every enemy's turn is shown). Adds an "intent" event for each one that changed.
function AI.Refresh(fight, events)
  local sim = Combat.Clone(fight)
  for _, u in ipairs(sim.units) do
    if u.side == "friend" and not u.dead then u.hp = 1e9 end
  end
  sim.phase = "enemy"
  if not sim.surprised then ns.Turn.Thaw(sim, {}) end
  local order = 0
  for _, se in ipairs(ns.Turn.EnemyOrder(sim)) do
    if not se.dead then
      order = order + 1
      local acts, lands = {}, nil
      local plan = AI.Act(sim, se, acts)
      for _, ev in ipairs(acts) do -- whom it would hit as things stand (a unit id), or nil
        if ev.type == "damage" and ev.source == se.id and sim.units[ev.unit].side == "friend" then lands = ev.unit end
      end
      local intent = { kind = plan.kind, order = order, target = plan.target, lands = lands,
                       damage = plan.damage and plan.damage + (plan.bonus or 0), -- with Sunder's and the Signet's
                       sunder = plan.sunder, hobble = plan.hobble, pull = plan.pull,
                       aimed = plan.aimed, disengage = plan.disengage,
                       dest = plan.dest, tile = plan.tile, track = plan.track, path = plan.path,
                       strike = plan.strike, retreat = plan.retreat,
                       ward = plan.ward, guard = plan.guard, shield = plan.shield,
                       ability = plan.ability, mimic = plan.mimic, tiles = plan.tiles, aim = plan.aim,
                       short = plan.short, phase = plan.phase, guests = plan.guests, cancelled = plan.cancelled,
                       tile2 = plan.tile2, tile3 = plan.tile3, centres = plan.centres, sides = plan.sides, hit = plan.hit, hamstring = plan.hamstring, ranged = plan.ranged, blink = plan.blink, selfCopy = plan.selfCopy, selfShield = plan.selfShield,
                       shot = plan.shot, range = plan.range, blinkAt = plan.blinkAt }
      if fight.surprised then intent = { kind = "idle", order = order, surprised = true } end
      local e = fight.units[se.id]
      if not sameIntent(e.intent, intent) then
        events[#events + 1] = { type = "intent", unit = e.id }
      end
      e.intent = intent
    end
  end
end
