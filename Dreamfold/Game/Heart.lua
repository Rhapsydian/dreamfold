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
--              With a "melee" archetype (act 3's brute, D233 on) "attack" is a Brute's hit, and:
--              "charge"  a Brute's Charge (AI.PlanCharge), following you until its turn; beside you
--                        already, rooted, or with no clear line, it's a plain attack
--              "wave"    a shockwave from its body to the wall. The first goes toward you; each one
--                        after covers one more side, up to `wave.sides`, and always leaves a side
--                        open. 4 tiles wide growing to 8, corners between its sides too; hits its adds; never moves
--   phaseAt  the share of HP where phases 2 and 3 begin. A new phase is announced a turn ahead,
--            clears Chill, Frozen and Resolve, takes its turn, and starts its order from the top
--   adds     { kinds = { one, the other }, hp, cap }, a kind per side: they fight at the act's rank, and crumble when it dies
-- Every move is locked at the start of your phase. An interrupt or stun stops any of them (the
-- turn is spent); a root only holds it where it stands.
--
-- unit.turn  which move of the phase's order comes next (1 = the first)
-- unit.bursts how many bursts it has cast this fight
-- unit.waves  the same for shockwaves
-- unit.lock  { phase = n } | { summon = { {kind, x, y}... } } | { burst = { {x, y}... }, target }
--            | { wave = { {x, y}... }, centres, sides, target } | { move = "attack"|"charge" } (melee)
--            | { x, y, x2, y2, x3, y3, target, path } (bolts, as a Caster's)
-- An add carries calledBy = the Heart's id.

local ADDON, ns = ...

local Heart = {}
ns.Heart = Heart

local Combat, AI = ns.Combat, ns.AI
local key = Combat.Key

Heart.EXIT = 3 -- its bolts and first burst can be left with this much Move: yours when Hamstrung
Heart.WIDEST = 8 -- a shockwave starts 4 tiles wide and grows to this (D243)
Heart.WAVE_EXIT = 4 -- the first one can be left with this much Move: yours in full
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

-- One shockwave's tiles, in the direction w.dx, w.dy from its body to the wall: 4 tiles wide, then 6,
-- then 8, two rows of each, the same on both sides of its middle line (D243). w.wide: the widest it gets.
-- Also returns the tile halfway down its middle (or its list, if the wall cuts that off), for the icon.
function Heart.WaveTiles(fight, e, w)
  local a, list, middle = fight.arena, {}, {}
  local cx, cy = e.x + 0.5, e.y + 0.5
  for out = 1, math.max(a.w, a.h) do
    local across = w.dx ~= 0 and cy or cx
    local half = math.min((w.wide or Heart.WIDEST) / 2, 2 + math.floor((out - 1) / 2)) - 0.5
    for at = across - half, across + half do
      local x = w.dx ~= 0 and cx + w.dx * (out + 0.5) or at
      local y = w.dx ~= 0 and at or cy + w.dy * (out + 0.5)
      if Combat.Open(fight, x, y) then
        list[#list + 1] = { x = x, y = y }
        if at == across - 0.5 then middle[#middle + 1] = { x = x, y = y } end
      end
    end
  end
  return list, middle[math.ceil(#middle / 2)] or list[math.ceil(#list / 2)]
end

-- The corner between two sides it covers: every tile past its body both ways.
local function cornerTiles(fight, e, v, w)
  local a, list = fight.arena, {}
  local dx, dy = v.dx + w.dx, v.dy + w.dy
  for y = a.y, a.y + a.h - 1 do
    for x = a.x, a.x + a.w - 1 do
      local pastX = dx > 0 and x > e.x + 1 or dx < 0 and x < e.x
      local pastY = dy > 0 and y > e.y + 1 or dy < 0 and y < e.y
      if pastX and pastY and Combat.Open(fight, x, y) then list[#list + 1] = { x = x, y = y } end
    end
  end
  return list
end

-- The first shockwave: toward the side the target is on. It stays narrower if that's what it takes
-- for WAVE_EXIT Move to get clear of it. Also returns whether it's on the target: a corner is safe.
local function waveAt(fight, e, target)
  local dx, dy = target.x - e.x - 0.5, target.y - e.y - 0.5
  local flat = math.abs(dx) >= math.abs(dy)
  local near, w = AI.Reachable(fight, target, Heart.WAVE_EXIT), nil
  for wide = Heart.WIDEST, 4, -2 do
    w = { dx = flat and (dx > 0 and 1 or -1) or 0, dy = flat and 0 or (dy > 0 and 1 or -1), wide = wide }
    local hit = {}
    for _, t in ipairs(Heart.WaveTiles(fight, e, w)) do hit[key(t.x, t.y)] = true end
    if not hit[key(target.x, target.y)] then return w, false end
    for _, t in ipairs(near) do if not hit[key(t.x, t.y)] then return w, true end end
  end
  return w, true
end

-- Its next shockwave: { tiles, centres, sides }. The second adds the side that takes the most floor
-- the target could walk to; later ones leave open the side with the most of it. A side left
-- open always has a tile to stand on, and one with no floor at all is never counted.
function Heart.Wave(fight, e, target)
  local first, hits = waveAt(fight, e, target)
  local walk = {}
  for _, t in ipairs(AI.Reachable(fight, target, math.max(Combat.WalkLeft(target), Heart.EXIT))) do walk[key(t.x, t.y)] = true end
  local sides = {}
  for _, d in ipairs({ { 1, 0 }, { -1, 0 }, { 0, 1 }, { 0, -1 } }) do
    if d[1] ~= first.dx or d[2] ~= first.dy then
      local s = { dx = d[1], dy = d[2] }
      s.tiles = Heart.WaveTiles(fight, e, s)
      -- You're in a corner the first one misses: the second takes the other side of it, and the corner.
      s.must = not hits and (first.dx ~= 0 and d[2] ~= 0 and (target.y > e.y + 0.5) == (d[2] > 0)
                          or first.dy ~= 0 and d[1] ~= 0 and (target.x > e.x + 0.5) == (d[1] > 0))
      if #s.tiles > 0 then sides[#sides + 1] = s end
    end
  end
  local function marks(waves)
    local tiles, seen, centres = {}, {}, {}
    local function cover(list)
      for _, t in ipairs(list) do
        if not seen[key(t.x, t.y)] then seen[key(t.x, t.y)] = true; tiles[#tiles + 1] = t end
      end
    end
    for i, w in ipairs(waves) do
      local list, middle = Heart.WaveTiles(fight, e, w)
      centres[#centres + 1] = middle
      cover(list)
      for j = 1, i - 1 do
        if (waves[j].dx ~= 0) ~= (w.dx ~= 0) then cover(cornerTiles(fight, e, waves[j], w)) end
      end
    end
    return tiles, seen, centres
  end
  local total = math.min((e.waves or 0) + 1, stats(e).wave.sides, 3)
  local extra = math.min(total - 1, #sides - 1)
  local best, bestScore
  -- Every way to add `extra` sides (0, 1 or 2 of at most 3), scored by the floor left on the open ones.
  for mask = 0, 2 ^ #sides - 1 do
    local waves, open, misses = { first }, {}, false
    for i, s in ipairs(sides) do
      if math.floor(mask / 2 ^ (i - 1)) % 2 == 1 then waves[#waves + 1] = s else open[#open + 1] = s; misses = misses or s.must end
    end
    if #waves - 1 == math.max(0, extra) then
      local tiles, seen, centres = marks(waves)
      local stand, near = 0, 0
      for _, s in ipairs(open) do
        for _, t in ipairs(s.tiles) do
          if not seen[key(t.x, t.y)] and (Combat.Free(fight, t.x, t.y) or t.x == target.x and t.y == target.y) then
            stand = stand + 1
            if walk[key(t.x, t.y)] then near = near + 1 end
          end
        end
      end
      local score = (stand > 0 and 1e7 or 0) - (misses and 1e6 or 0) + (#waves == 2 and -near or near) * 1e3 + stand
      if not bestScore or score > bestScore then
        best, bestScore = { tiles = tiles, centres = centres, sides = #waves }, score
      end
    end
  end
  return best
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
  elseif move == "wave" then
    local w = Heart.Wave(fight, e, target)
    e.lock = { wave = w.tiles, centres = w.centres, sides = w.sides, target = target.id }
    return
  end
  if ns.Monsters[e.kind].archetype == "melee" then -- planned live, so it follows you (D177)
    e.lock = { move = move == "charge" and "charge" or "attack" }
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
  elseif lock.wave then
    if Combat.Stopped(e, "wave") then return { kind = "idle", dest = here, path = {} } end
    return { kind = "wave", tiles = lock.wave, centres = lock.centres, sides = lock.sides, target = lock.target,
             damage = stats(e).wave.damage, dest = here, path = {} }
  elseif ns.Monsters[e.kind].archetype == "melee" then
    return lock.move == "charge" and AI.PlanCharge(fight, e) or AI.PlanMelee(fight, e)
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
  elseif plan.kind == "burst" or plan.kind == "wave" then
    local count = plan.kind .. "s" -- e.bursts, e.waves
    e[count] = (e[count] or 0) + 1
    local t = fight.units[plan.target]
    if t then plan.bonus = Combat.HitBonus(fight, t, plan.damage) end
    events[#events + 1] = { type = plan.kind, unit = e.id, tiles = plan.tiles, tile = plan.tile }
    for _, side in ipairs({ "friend", "enemy" }) do -- its own adds too
      for _, u in ipairs(Combat.UnitsOn(fight, plan.tiles, side)) do
        if u ~= e and not u.dead then Combat.Damage(fight, u, plan.damage, events, { source = e.id }) end
      end
    end
  end
end
