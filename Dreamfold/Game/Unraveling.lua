-- The Unraveling (D47, D56, D81): the fold comes apart if a fight drags on. Pure Lua.
--
-- After the calm rounds (6 normal, 8 elite; bosses have none), one dream effect fires each
-- round, announced at the start of that round's player phase and fired at its end, so you
-- always get your whole phase to answer it (full intent). The effects alternate and grow:
--   step 1 collapse 1 tile, 2 echo, 3 collapse 2, 4 echo, 5 collapse 3, 6 echo, 7 collapse 4...
--   collapse  marked tiles near the hero turn to void (impassable, see-through). A unit
--             still on one takes 25% of its max HP and is shunted to the nearest free tile.
--   echo      a marked free tile, away from the hero; a Swarmer-strength echo appears there.
-- The biome mechanic speeding up (the third effect) arrives with the biomes (M4).
--
-- fight.unravel = { step, fired, pending = { kind = "collapse", tiles } | { kind = "echo", tile } }
-- Random picks use the fight's own RNG, so fights still replay from seed + commands.

local ADDON, ns = ...

local Unraveling = {}
ns.Unraveling = Unraveling

local Combat = ns.Combat
local key = Combat.Key

Unraveling.COLLAPSE_SHARE = 0.25
Unraveling.ECHO_KIND = "swarmer"

-- The calm rounds this fight gets, or nil (bosses: no timer; and none at all while the
-- Unraveling is set aside, D156: Balance.unraveling).
function Unraveling.Calm(fight)
  if not ns.Balance.unraveling then return nil end
  return ns.Balance.calm[fight.kind]
end

-- Calm rounds left, counting the current one: the top-strip bar (D55). nil for bosses.
function Unraveling.CalmLeft(fight)
  local calm = Unraveling.Calm(fight)
  if not calm then return nil end
  return math.max(0, calm - fight.round + 1)
end

local function rng(fight) return ns.RNG.fromState(fight.rng) end
local function save(fight, r) fight.rng = r:state() end

-- The nearest free tile to (x, y), by rings, in a fixed scan order.
function Unraveling.NearestFree(fight, x, y, avoid)
  local a = fight.arena
  for radius = 1, a.w + a.h do
    for dy = -radius, radius do
      for dx = -radius, radius do
        if math.max(math.abs(dx), math.abs(dy)) == radius then
          local nx, ny = x + dx, y + dy
          if Combat.Free(fight, nx, ny) and not (avoid and avoid[key(nx, ny)]) then return nx, ny end
        end
      end
    end
  end
end

-- Candidate tiles near the hero for a collapse: open tiles within 2, widening if needed.
local function pickCollapse(fight, r, n)
  local h = Combat.Hero(fight)
  local list = {}
  for radius = 2, 6 do
    list = {}
    for y = h.y - radius, h.y + radius do
      for x = h.x - radius, h.x + radius do
        if Combat.Open(fight, x, y) then list[#list + 1] = { x = x, y = y } end
      end
    end
    if #list >= n + 4 then break end -- leave somewhere to stand
  end
  r:shuffle(list)
  local tiles = {}
  for i = 1, math.min(n, #list) do tiles[i] = list[i] end
  return tiles
end

local function pickEcho(fight, r)
  local h = Combat.Hero(fight)
  local far, any = {}, {}
  local a = fight.arena
  for y = a.y, a.y + a.h - 1 do
    for x = a.x, a.x + a.w - 1 do
      if Combat.Free(fight, x, y) then
        any[#any + 1] = { x = x, y = y }
        if Combat.Dist(x, y, h.x, h.y) >= 3 then far[#far + 1] = { x = x, y = y } end
      end
    end
  end
  local pool = #far > 0 and far or any
  if #pool == 0 then return nil end
  return pool[r:int(1, #pool)]
end

-- Start of a player phase: announce this round's effect, if the calm has run out.
function Unraveling.OnPlayerPhase(fight, events)
  local calm = Unraveling.Calm(fight)
  if not calm or fight.round <= calm or not Combat.Hero(fight) then return end
  local u = fight.unravel or { step = 0, fired = 0 }
  fight.unravel = u
  u.step = u.step + 1
  local r = rng(fight)
  if u.step % 2 == 1 then
    u.pending = { kind = "collapse", tiles = pickCollapse(fight, r, (u.step + 1) / 2) }
  else
    local tile = pickEcho(fight, r)
    u.pending = tile and { kind = "echo", tile = tile } or nil
  end
  save(fight, r)
  if u.pending then events[#events + 1] = { type = "unravelMark", effect = u.pending } end
end

-- End of the round: the announced effect fires.
function Unraveling.OnRoundEnd(fight, events)
  local u = fight.unravel
  local p = u and u.pending
  if not p then return end
  u.pending = nil
  u.fired = u.fired + 1
  if p.kind == "collapse" then
    local doomed = {}
    for _, t in ipairs(p.tiles) do doomed[key(t.x, t.y)] = true end
    for _, t in ipairs(p.tiles) do fight.void[key(t.x, t.y)] = true end
    events[#events + 1] = { type = "collapse", tiles = p.tiles }
    for _, t in ipairs(p.tiles) do
      local victim = Combat.UnitAt(fight, t.x, t.y)
      if victim then
        local nx, ny = Unraveling.NearestFree(fight, t.x, t.y)
        if nx then
          victim.x, victim.y = nx, ny
          events[#events + 1] = { type = "shunt", unit = victim.id, to = { x = nx, y = ny } }
        end
        local dmg = math.ceil(victim.maxHp * Unraveling.COLLAPSE_SHARE)
        Combat.Damage(fight, victim, dmg, events, { unravel = true })
      end
    end
  else
    local x, y = p.tile.x, p.tile.y
    if not Combat.Free(fight, x, y) then x, y = Unraveling.NearestFree(fight, x, y) end
    if x then
      local e = Combat.AddEnemy(fight, { kind = Unraveling.ECHO_KIND, x = x, y = y, summoned = true })
      events[#events + 1] = { type = "summon", unit = e.id }
    end
  end
end
