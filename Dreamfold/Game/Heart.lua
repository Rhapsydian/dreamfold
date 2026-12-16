-- The Unformed Heart: the stand-in boss of any act whose own Heart isn't built yet (D159, D186 on).
-- Pure Lua. Game/Boss.lua hands it every boss whose Data/Monsters.lua entry has `heart`, and
-- shares its phase rules (Boss.PhaseHp, Boss.PhaseDue).
--
-- A 2x2 body, all of it data (Balance.monsters.<kind>), so each act's version can be tuned alone:
--   order    one list of moves per phase, played in turn, one a round, then again from the top:
--              "attack"  a Caster's bolts: one at you, and with `twin` a second (`twin.third`: and a
--                        third) closing in around you; it keeps `prefer` tiles away
--              "summon"  adds arrive on marked tiles, one from each side of the hall (D190); with
--                        `adds.cap` alive it attacks instead
--              "burst"   everything within `burst.radius` of a marked tile is hit, its own adds
--                        too. The first burst of a fight marks you; each one after marks one tile
--                        more (D190, D192). You can walk out of the first, and Blink out of the
--                        second; after that, perhaps neither. The marks never move
--   phaseAt  the share of HP where phases 2 and 3 begin. A new phase is announced a turn ahead,
--            clears Chill, Frozen and Resolve, takes its turn, and starts its order from the top
--   adds     { kinds = { one, the other }, hp, cap }, a kind per side: they fight at the act's rank, and crumble when it dies
-- Every move is locked at the start of your phase. An interrupt or stun stops any of them (the
-- turn is spent); a root only holds it where it stands.
--
-- unit.turn  which move of the phase's order comes next (1 = the first)
-- unit.bursts how many bursts it has cast this fight
-- unit.lock  { phase = n } | { summon = { {kind, x, y}... } } | { burst = { {x, y}... }, target }
--            | { x, y, x2, y2, x3, y3, target, path } (bolts, as a Caster's)
-- An add carries calledBy = the Heart's id.

local ADDON, ns = ...

local Heart = {}
ns.Heart = Heart

local Combat, AI = ns.Combat, ns.AI
local key = Combat.Key

Heart.EXIT = 3 -- its bolts and first burst can be left with this much Move: yours when Hamstrung
Heart.LEAP = 4 -- its second burst can be left with a jump this long: Blink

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

-- The open tiles bursts marked at `centres` strike, each once.
function Heart.BurstTiles(fight, e, centres)
  local r, list, seen = stats(e).burst.radius, {}, {}
  for _, at in ipairs(centres) do
    for y = at.y - r, at.y + r do
      for x = at.x - r, at.x + r do
        if not seen[key(x, y)] and Combat.Open(fight, x, y) then
          seen[key(x, y)] = true
          list[#list + 1] = { x = x, y = y }
        end
      end
    end
  end
  return list
end

-- The tiles its next burst marks: the target's, then one more for each burst already cast (D192).
-- Extra ones take fresh floor: the least overlap with the marks so far, then the most floor the
-- target could still walk to, then the most new floor, then the lower tile key. A centre may lie
-- in the wall, to reach a strip along it. The second leaves a tile a LEAP reaches; from the third
-- on nothing is promised.
function Heart.BurstCentres(fight, e, target)
  local a, r = fight.arena, stats(e).burst.radius
  local centres, covered = { { x = target.x, y = target.y } }, {}
  local function cover(c)
    for _, t in ipairs(Heart.BurstTiles(fight, e, { c })) do covered[key(t.x, t.y)] = true end
  end
  cover(centres[1])
  local walk, leaps = {}, {}
  for _, t in ipairs(AI.Reachable(fight, target, math.max(Combat.WalkLeft(target), Heart.EXIT))) do
    walk[key(t.x, t.y)] = true
  end
  for y = target.y - Heart.LEAP, target.y + Heart.LEAP do
    for x = target.x - Heart.LEAP, target.x + Heart.LEAP do
      if Combat.Free(fight, x, y) and Combat.LOS(fight, target.x, target.y, x, y) then leaps[#leaps + 1] = { x = x, y = y } end
    end
  end
  for n = 1, e.bursts or 0 do
    local best, bestScore
    for y = a.y - r, a.y + a.h - 1 + r do
      for x = a.x - r, a.x + a.w - 1 + r do
        local over, cut, new = 0, 0, 0
        for ty = y - r, y + r do
          for tx = x - r, x + r do
            if Combat.Open(fight, tx, ty) then
              local k = key(tx, ty)
              if covered[k] then over = over + 1
              else
                new = new + 1
                if walk[k] then cut = cut + 1 end
              end
            end
          end
        end
        local score = over * 1e12 - cut * 1e10 - new * 1e8 + key(x, y)
        if new > 0 and (not bestScore or score < bestScore) then
          local out = n > 1
          for _, t in ipairs(out and {} or leaps) do
            if not covered[key(t.x, t.y)] and Combat.Dist(t.x, t.y, x, y) > r then out = true break end
          end
          if out then best, bestScore = { x = x, y = y }, score end
        end
      end
    end
    if not best then break end
    centres[#centres + 1] = best
    cover(best)
  end
  return centres
end

-- Where its adds arrive: one within 2 columns of the hall's left edge, one of its right, up to
-- the cap; 3 or more from the hero if there's room. Drawn from the fight's own RNG.
function Heart.SideSpots(fight, e)
  local a, h, adds = fight.arena, Combat.Hero(fight), stats(e).adds
  local r = ns.RNG.fromState(fight.rng)
  local sides = { a.x, a.x + a.w - 2 }
  if r:chance(0.5) then sides[1], sides[2] = sides[2], sides[1] end -- with room for one, either side
  local list = {}
  for i = 1, math.min(2, adds.cap - Heart.Adds(fight, e)) do
    local far, any = {}, {}
    for y = a.y, a.y + a.h - 1 do
      for x = sides[i], sides[i] + 1 do
        if Combat.Free(fight, x, y) then
          any[#any + 1] = { x = x, y = y }
          if Combat.Dist(x, y, h.x, h.y) >= 3 then far[#far + 1] = any[#any] end
        end
      end
    end
    local pool = #far > 0 and far or any
    if #pool > 0 then
      local t = r:pick(pool)
      list[#list + 1] = { kind = adds.kinds[i], x = t.x, y = t.y }
    end
  end
  fight.rng = r:state()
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
    e.lock = { summon = Heart.SideSpots(fight, e) }
    if #e.lock.summon > 0 then return end -- no room for one: it attacks
  elseif move == "burst" then
    e.lock = { burst = Heart.BurstCentres(fight, e, target), target = target.id }
    return
  end
  local spot = Heart.BoltSpot(fight, e, target)
  e.lock = spot and { x = spot.tile.x, y = spot.tile.y, target = target.id, path = spot.path } or nil
  if not spot then return end
  taken[#taken + 1] = spot.tile
  -- A bolt more only where EXIT Move still gets you clear of them all.
  local track, near = AI.SpellStat(e, "bolt", "track") or 0, AI.Reachable(fight, target, Heart.EXIT)
  local function fair(x, y)
    for _, t in ipairs(near) do
      local clear = Combat.Dist(t.x, t.y, x, y) > track
      for _, o in ipairs(taken) do clear = clear and Combat.Dist(t.x, t.y, o.x, o.y) > track end
      if clear then return true end
    end
    return false
  end
  local second = AI.TwinTile(fight, e, target, spot.dest, taken, fair)
  if not second then return end
  e.lock.x2, e.lock.y2 = second.x, second.y
  taken[#taken + 1] = second
  local third = stats(e).twin.third and AI.TwinTile(fight, e, target, spot.dest, taken, fair)
  if third then e.lock.x3, e.lock.y3 = third.x, third.y; taken[#taken + 1] = third end
end

function Heart.Plan(fight, e)
  local lock, here = e.lock or {}, { x = e.x, y = e.y }
  if lock.summon then
    if Combat.Stopped(e, "summon") then return { kind = "idle", dest = here, path = {} } end
    return { kind = "summon", guests = lock.summon, dest = here, path = {} }
  elseif lock.burst then
    if Combat.Stopped(e, "burst") then return { kind = "idle", dest = here, path = {} } end
    return { kind = "burst", tile = lock.burst[1], centres = lock.burst, tiles = Heart.BurstTiles(fight, e, lock.burst), target = lock.target,
             damage = stats(e).burst.damage, dest = here, path = {} }
  end
  return AI.PlanCaster(fight, e) -- the locked bolt, or a walk toward a clear shot
end

-- Carries out the plans only it has, and moves its order on; AI.Act does the bolt.
function Heart.Act(fight, e, plan, events)
  e.lock = nil
  e.turn = (e.turn or 1) + 1
  if plan.kind == "summon" then
    for _, g in ipairs(plan.guests) do
      local x, y = g.x, g.y
      if not Combat.Free(fight, x, y) then x, y = Combat.NearestFree(fight, x, y) end
      if x then
        local u = Combat.AddEnemy(fight, { kind = g.kind, x = x, y = y, hp = stats(e).adds.hp, summoned = true })
        u.calledBy = e.id
        events[#events + 1] = { type = "summon", unit = u.id, source = e.id, called = true }
      end
    end
  elseif plan.kind == "burst" then
    e.bursts = (e.bursts or 0) + 1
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
