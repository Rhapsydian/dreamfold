-- The act bosses. What they share (being one, finding one, phases), and Echo of Moroes; a boss whose
-- Data/Monsters.lua entry has `heart` takes its turns from Game/Heart.lua instead (D159).
--
-- Echo of Moroes, Heart of the Vault: the act 1 boss (enemies.md, D34, D53, D118-D120). Pure Lua.
--
-- A 2x2 boss with three phases (Balance phaseAt sets where 2 and 3 begin). Each phase keeps the last one's moves
-- and adds one. His turns alternate the cane and Vanish:
--   cane     walks up and hits, like a Brute (AI.PlanMelee)
--   Vanish   at the start of your phase he marks a 2x2 landing spot over you. On his turn he
--            appears there and strikes everything on it or within 1 tile of it. The mark never
--            moves, and he can be targeted the whole time. If he's rooted (Frozen) on his turn it's
--            cancelled: he's rooted, so he only canes you if you're in reach.
--   guests   phase 2, once: 2 frail guests arrive on marked tiles
--   chimes   phase 3, every round: marked rows and columns are struck at the round's end. They
--            hit you and the guests, never him
-- Crossing a threshold announces the next phase at the start of your next phase (clearing his
-- Chill, Frozen and Resolve, D53) and spends his turn on it. One phase at a time, so a big hit
-- can't skip one, and freezing him doesn't stop it.
--
-- unit.phase       1, 2 or 3
-- unit.vanishNext  his next ordinary turn is a Vanish
-- unit.lock        { vanish = {x, y} } | { phase = 2, guests = { {kind, x, y}... } } | { phase = 3 }
-- fight.chimes     this round's marked lanes: { { axis = "row"|"col", at = y or x, half = n }... }; a lane
--                  also covers n rows or columns either side of `at` (nil = 0)
-- Random picks use the fight's own RNG, so fights still replay from seed + commands.

local ADDON, ns = ...

local Boss = {}
ns.Boss = Boss

local Combat, AI = ns.Combat, ns.AI
local key = Combat.Key

Boss.PHASES = 3

local function stats(e) return ns.Combat.Stats(e) end

function Boss.Is(u)
  local m = u.side == "enemy" and ns.Monsters[u.kind]
  return m and m.boss == true or false
end

-- The living boss, or nil.
function Boss.Find(fight)
  for _, u in ipairs(fight.units) do
    if not u.dead and Boss.Is(u) then return u end
  end
end

-- The HP at which phase n (2 or 3) begins.
function Boss.PhaseHp(e, n)
  return math.floor(e.maxHp * stats(e).phaseAt[n] + 1e-6)
end

-- Has e lost enough HP for its next phase?
function Boss.PhaseDue(e)
  local phase = e.phase or 1
  return phase < Boss.PHASES and e.hp <= Boss.PhaseHp(e, phase + 1)
end

---------------------------------------------------------------------------
-- Announcing (the start of your phase)
---------------------------------------------------------------------------

-- Where a Vanish will land: the spot covering the target that's nearest to him, so the way out
-- is away from him. Ties go to the lower tile key. Only the ground has to fit.
function Boss.VanishSpot(fight, e, target)
  local best, bestScore
  local far = (e.size or 1) - 1
  for y = target.y - far, target.y do
    for x = target.x - far, target.x do
      if Combat.OpenFor(fight, e, x, y) then
        local score = (math.abs(x - e.x) + math.abs(y - e.y)) * 1e6 + key(x, y)
        if not bestScore or score < bestScore then best, bestScore = { x = x, y = y }, score end
      end
    end
  end
  return best
end

-- Tiles for arriving guests or adds, one per kind: { {kind, x, y}... }. Free ones, 3 or more from the
-- hero if there's room, drawn from the fight's own RNG.
function Boss.ArrivalSpots(fight, kinds)
  local h = Combat.Hero(fight)
  local a = fight.arena
  local far, any = {}, {}
  for y = a.y, a.y + a.h - 1 do
    for x = a.x, a.x + a.w - 1 do
      if Combat.Free(fight, x, y) then
        any[#any + 1] = { x = x, y = y }
        if Combat.Dist(x, y, h.x, h.y) >= 3 then far[#far + 1] = { x = x, y = y } end
      end
    end
  end
  local pool = #far >= #kinds and far or any
  local r = ns.RNG.fromState(fight.rng)
  r:shuffle(pool)
  fight.rng = r:state()
  local list = {}
  for i, kind in ipairs(kinds) do
    if pool[i] then list[i] = { kind = kind, x = pool[i].x, y = pool[i].y } end
  end
  return list
end

-- Sets his lock for the coming enemy phase (called from AI.Announce, which cleared the old one).
function Boss.Announce(fight, e, events, taken)
  local heart = ns.Monsters[e.kind].heart
  e.phase = e.phase or 1
  if Boss.PhaseDue(e) then
    e.chill, e.frozen, e.frozenRound, e.resolveAdd = 0, false, nil, 0
    e.lock = { phase = e.phase + 1, guests = not heart and e.phase == 1 and Boss.ArrivalSpots(fight, stats(e).guests) or nil }
    events[#events + 1] = { type = "phaseMark", unit = e.id, phase = e.lock.phase }
  elseif heart then
    ns.Heart.Announce(fight, e, taken)
  elseif e.vanishNext then
    local target = AI.NearestFriend(fight, e)
    local spot = target and Boss.VanishSpot(fight, e, target)
    if spot then e.lock = { vanish = spot, target = target.id } end
  end
end

-- Marks this round's chimes: one lane through the hero, the rest anywhere else except beside
-- it: a parallel lane leaves at least one row or column clear between them, so there's a way out.
function Boss.OnPlayerPhase(fight, events)
  fight.chimes = nil
  local e, h = Boss.Find(fight), Combat.Hero(fight)
  if not e or not stats(e).chime or (e.phase or 1) < 3 or not h or h.dead then return end
  local a = fight.arena
  local r = ns.RNG.fromState(fight.rng)
  local onRow = r:chance(0.5)
  local first = onRow and { axis = "row", at = h.y } or { axis = "col", at = h.x }
  local lanes, others = { first }, {}
  local gap = stats(e).chime.width -- centres at least this far apart, plus one
  local function clear(axis, at) return axis ~= first.axis or math.abs(at - first.at) > gap end
  for y = a.y, a.y + a.h - 1 do if clear("row", y) then others[#others + 1] = { axis = "row", at = y } end end
  for x = a.x, a.x + a.w - 1 do if clear("col", x) then others[#others + 1] = { axis = "col", at = x } end end
  r:shuffle(others)
  for i = 2, stats(e).chime.lanes do lanes[i] = others[i - 1] end
  for _, l in ipairs(lanes) do l.half = (stats(e).chime.width - 1) / 2 end
  fight.rng = r:state()
  fight.chimes = lanes
  events[#events + 1] = { type = "chimeMark", lanes = lanes }
end

-- Will this round's chimes strike (x, y)?
function Boss.ChimeHits(fight, x, y)
  for _, l in ipairs(fight.chimes or {}) do
    if math.abs(l.at - (l.axis == "row" and y or x)) <= (l.half or 0) then return true end
  end
  return false
end

---------------------------------------------------------------------------
-- His turn
---------------------------------------------------------------------------

-- Does a Vanish marked at `spot` strike (x, y)?
function Boss.VanishHits(e, spot, x, y)
  return Combat.DistAt(e, spot.x, spot.y, x, y) <= 1
end

-- The nearest place to `spot` where he fits. He stays put if there's none.
local function landing(fight, e, spot)
  local best, bestScore
  local a = fight.arena
  for y = a.y, a.y + a.h - 1 do
    for x = a.x, a.x + a.w - 1 do
      local score = Combat.Dist(x, y, spot.x, spot.y) * 1e6 + key(x, y)
      if (not bestScore or score < bestScore) and Combat.FreeFor(fight, e, x, y) then
        best, bestScore = { x = x, y = y }, score
      end
    end
  end
  return best or { x = e.x, y = e.y }
end

function Boss.Plan(fight, e)
  local lock = e.lock
  if lock and lock.phase then
    return { kind = "phase", phase = lock.phase, guests = lock.guests, dest = { x = e.x, y = e.y }, path = {} }
  elseif ns.Monsters[e.kind].heart then
    return ns.Heart.Plan(fight, e)
  elseif lock and lock.vanish and not Combat.Stopped(e, "vanish") then
    return { kind = "vanish", tile = { x = lock.vanish.x, y = lock.vanish.y }, target = lock.target,
             damage = stats(e).vanish.damage, dest = landing(fight, e, lock.vanish), path = {} }
  end
  local plan = AI.PlanMelee(fight, e)
  if lock and lock.vanish then plan.cancelled = true end -- stopped: the Vanish is lost
  return plan
end

-- Carries out the plans only he has; AI.Act does the cane.
function Boss.Act(fight, e, plan, events)
  e.lock = nil
  if plan.kind == "phase" then
    e.phase = plan.phase
    if ns.Monsters[e.kind].heart then e.turn = 1 end -- its new order starts from the top
    events[#events + 1] = { type = "phase", unit = e.id, phase = e.phase }
    for _, g in ipairs(plan.guests or {}) do
      local x, y = g.x, g.y
      if not Combat.Free(fight, x, y) then x, y = ns.Unraveling.NearestFree(fight, x, y) end
      if x then
        local u = Combat.AddEnemy(fight, { kind = g.kind, x = x, y = y, summoned = true })
        events[#events + 1] = { type = "summon", unit = u.id, source = e.id, guest = true }
      end
    end
    return
  end
  if ns.Monsters[e.kind].heart then return ns.Heart.Act(fight, e, plan, events) end
  e.vanishNext = not e.vanishNext or nil -- cane and Vanish in turn; a cancelled Vanish is spent
  if plan.cancelled then events[#events + 1] = { type = "vanishCancelled", unit = e.id } end
  if plan.kind ~= "vanish" then return end
  events[#events + 1] = { type = "vanish", unit = e.id, from = { x = e.x, y = e.y }, to = plan.dest, tile = plan.tile }
  e.x, e.y = plan.dest.x, plan.dest.y
  local h = Combat.Hero(fight)
  if h then plan.bonus = Combat.HitBonus(fight, h, plan.damage) end -- shown in its intent's number
  for _, u in ipairs(Combat.Living(fight)) do
    if u ~= e and not u.dead and Boss.VanishHits(e, plan.tile, u.x, u.y) then
      Combat.Damage(fight, u, plan.damage, events, { source = e.id })
    end
  end
end

-- The end of the round: the marked lanes are struck. A unit on two lanes is hit once.
function Boss.OnRoundEnd(fight, events)
  local e = Boss.Find(fight)
  if not fight.chimes or not e then return end
  events[#events + 1] = { type = "chime", lanes = fight.chimes }
  for _, u in ipairs(Combat.Living(fight)) do
    if u ~= e and not u.dead and Boss.ChimeHits(fight, u.x, u.y) then
      Combat.Damage(fight, u, stats(e).chime.damage, events, { chime = true })
    end
  end
  fight.chimes = nil
end
