-- The Unformed Heart: the stand-in boss of any act whose own Heart isn't built yet (D159, D186 on).
-- Pure Lua. Game/Boss.lua hands it every boss whose Data/Monsters.lua entry has `heart`, and
-- shares its phase rules (Boss.PhaseHp, Boss.PhaseDue).
--
-- A 2x2 body, all of it data (Balance.monsters.<kind>), so each act's version can be tuned alone:
--   order    one list of moves per phase, played in turn, one a round, then again from the top:
--              "attack"  a Caster's bolt (with `twin`, two), keeping `prefer` tiles away
--              "summon"  one add arrives on a marked tile; with `adds.cap` alive it attacks instead
--              "burst"   everything within `burst.radius` of the marked tile (over you as it was
--                        marked) is hit, its own adds too. The mark never moves
--   phaseAt  the share of HP where phases 2 and 3 begin. A new phase is announced a turn ahead,
--            clears Chill, Frozen and Resolve, takes its turn, and starts its order from the top
--   adds     { kind, hp, cap }: they fight at the act's rank, and crumble when it dies
-- Every move is locked at the start of your phase. An interrupt or stun stops any of them (the
-- turn is spent); a root only holds it where it stands.
--
-- unit.turn  which move of the phase's order comes next (1 = the first)
-- unit.lock  { phase = n } | { summon = { kind, x, y } } | { burst = { x, y }, target }
--            | { x, y, x2, y2, target, path } (a bolt, as a Caster's)
-- An add carries calledBy = the Heart's id.

local ADDON, ns = ...

local Heart = {}
ns.Heart = Heart

local Combat, AI = ns.Combat, ns.AI

local function stats(e) return Combat.Stats(e) end

function Heart.Is(u)
  local m = u.side == "enemy" and ns.Monsters[u.kind]
  return m and m.heart == true or false
end

-- Its adds still alive.
function Heart.Adds(fight, e)
  local n = 0
  for _, u in ipairs(fight.units) do if not u.dead and u.calledBy == e.id then n = n + 1 end end
  return n
end

-- The move it makes this round, before any announced phase change.
function Heart.Move(fight, e)
  local order = stats(e).order[e.phase or 1]
  local move = order[((e.turn or 1) - 1) % #order + 1]
  if move == "summon" and Heart.Adds(fight, e) >= stats(e).adds.cap then return "attack" end
  return move
end

-- The open tiles a burst marked at `at` strikes.
function Heart.BurstTiles(fight, e, at)
  local r, list = stats(e).burst.radius, {}
  for y = at.y - r, at.y + r do
    for x = at.x - r, at.x + r do
      if Combat.Open(fight, x, y) then list[#list + 1] = { x = x, y = y } end
    end
  end
  return list
end

-- Where it stands to bolt: as a Caster (AI.BoltSpot), but closer to you than `prefer` it first
-- backs off with the Move the cast leaves it, to the farthest spot that can still mark the tile.
function Heart.BoltSpot(fight, e, target)
  local cost, prefer = AI.SpellStat(e, "bolt", "moveCost") or 0, stats(e).prefer or 0
  local spot = AI.BoltSpot(fight, e, target, cost)
  if not spot or #spot.path > 0 or Combat.DistTo(e, target.x, target.y) >= prefer then return spot end
  local best, bestScore
  for _, t in ipairs(AI.Reachable(fight, e, math.max(0, Combat.MoveOf(e) - cost))) do
    if AI.CanMark(fight, e, t.x, t.y, spot.tile) then
      local score = -math.min(prefer, Combat.DistAt(e, t.x, t.y, target.x, target.y)) * 1000 + t.steps
      if not bestScore or score < bestScore then best, bestScore = t, score end
    end
  end
  if best then spot.dest, spot.path = { x = best.x, y = best.y }, best.path end
  return spot
end

-- Sets its lock for the coming enemy phase (Boss.Announce has handled a phase change). `taken`:
-- the tiles bolts already mark this phase; its own are added.
function Heart.Announce(fight, e, taken)
  taken = taken or {}
  local target, move = AI.NearestFriend(fight, e), Heart.Move(fight, e)
  if not target then return end
  if move == "summon" then
    e.lock = { summon = ns.Boss.ArrivalSpots(fight, { stats(e).adds.kind })[1] }
    if e.lock.summon then return end -- no room for one: it attacks
  elseif move == "burst" then
    e.lock = { burst = { x = target.x, y = target.y }, target = target.id }
    return
  end
  local spot = Heart.BoltSpot(fight, e, target)
  e.lock = spot and { x = spot.tile.x, y = spot.tile.y, target = target.id, path = spot.path } or nil
  if not spot then return end
  taken[#taken + 1] = spot.tile
  local second = AI.TwinTile(fight, e, target, spot.dest, taken)
  if second then e.lock.x2, e.lock.y2 = second.x, second.y; taken[#taken + 1] = second end
end

function Heart.Plan(fight, e)
  local lock, here = e.lock or {}, { x = e.x, y = e.y }
  if lock.summon then
    if Combat.Stopped(e, "summon") then return { kind = "idle", dest = here, path = {} } end
    return { kind = "summon", guests = { lock.summon }, dest = here, path = {} }
  elseif lock.burst then
    if Combat.Stopped(e, "burst") then return { kind = "idle", dest = here, path = {} } end
    return { kind = "burst", tile = lock.burst, tiles = Heart.BurstTiles(fight, e, lock.burst), target = lock.target,
             damage = stats(e).burst.damage, dest = here, path = {} }
  end
  return AI.PlanCaster(fight, e) -- the locked bolt, or a walk toward a clear shot
end

-- Carries out the plans only it has, and moves its order on; AI.Act does the bolt.
function Heart.Act(fight, e, plan, events)
  e.lock = nil
  e.turn = (e.turn or 1) + 1
  if plan.kind == "summon" then
    local g, add = plan.guests[1], stats(e).adds
    local x, y = g.x, g.y
    if not Combat.Free(fight, x, y) then x, y = Combat.NearestFree(fight, x, y) end
    if not x then return end
    local u = Combat.AddEnemy(fight, { kind = g.kind, x = x, y = y, hp = add.hp, summoned = true })
    u.calledBy = e.id
    events[#events + 1] = { type = "summon", unit = u.id, source = e.id, called = true }
  elseif plan.kind == "burst" then
    local t = fight.units[plan.target]
    if t then plan.bonus = Combat.SunderBonus(fight, t) end
    events[#events + 1] = { type = "burst", unit = e.id, tiles = plan.tiles, tile = plan.tile }
    for _, side in ipairs({ "friend", "enemy" }) do -- its own adds too
      for _, u in ipairs(Combat.UnitsOn(fight, plan.tiles, side)) do
        if u ~= e and not u.dead then Combat.Damage(fight, u, plan.damage, events, { source = e.id }) end
      end
    end
  end
end
