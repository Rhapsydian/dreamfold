-- Restless Furnishings, the Vault of Echoes' mechanic (enemies.md, session 09). Pure Lua.
--
-- A fight room's props (MapGen) block movement and sight. At the start of your phase one
-- prop is marked with a slide line: up to `length` open tiles beyond it in one of the four
-- straight directions, chosen as the line that passes closest to your tile (ties broken by
-- the fight's seeded RNG). At the end of the round, after the enemies have moved, it slides
-- along that line: it stops before a wall, void or another prop, and when it reaches a
-- unit, friend or foe, it deals `damage` to it and stops there. It stays where it stops.
--
-- fight.props = { { id, x, y, kind }, ... }   (also in fight.blocked)
-- fight.slide = { prop = id, dx, dy, line = { {x,y}, ... } } while one is marked
-- Events: { type = "slideMark", prop }, { type = "slide", prop, from, path, hit }

local ADDON, ns = ...

local Furnishings = {}
ns.Furnishings = Furnishings

local Combat = ns.Combat
local key = Combat.Key
local STRAIGHT = { { 0, -1 }, { 1, 0 }, { 0, 1 }, { -1, 0 } }

local function B() return ns.Balance.furnishings or { damage = 6, length = 2 } end

-- The open tiles a prop at (x, y) would slide over in direction (dx, dy), up to `length`.
-- Units don't shorten the line: the prop stops when it reaches one.
local function lineFrom(fight, x, y, dx, dy)
  local line = {}
  for i = 1, B().length do
    local tx, ty = x + dx * i, y + dy * i
    if not Combat.Open(fight, tx, ty) then break end
    line[#line + 1] = { x = tx, y = ty }
  end
  return line
end
Furnishings.LineFrom = lineFrom

-- Start of your phase: marks the slide whose line passes closest to the hero.
function Furnishings.Mark(fight, events)
  fight.slide = nil
  local hero = Combat.Hero(fight)
  if not fight.props or #fight.props == 0 or not hero then return end
  local options, best = {}, nil
  for _, p in ipairs(fight.props) do
    for _, d in ipairs(STRAIGHT) do
      local line = lineFrom(fight, p.x, p.y, d[1], d[2])
      if #line > 0 then
        local near
        for _, t in ipairs(line) do
          local dist = Combat.Dist(t.x, t.y, hero.x, hero.y)
          if not near or dist < near then near = dist end
        end
        if not best or near < best then best, options = near, {} end
        if near == best then
          options[#options + 1] = { prop = p.id, dx = d[1], dy = d[2], line = line }
        end
      end
    end
  end
  if #options == 0 then return end
  local rng = ns.RNG.fromState(fight.rng)
  fight.slide = rng:pick(options)
  fight.rng = rng:state()
  events[#events + 1] = { type = "slideMark", prop = fight.slide.prop }
end

local function propById(fight, id)
  for _, p in ipairs(fight.props or {}) do if p.id == id then return p end end
end
Furnishings.PropById = propById

-- End of the round: the marked prop slides.
function Furnishings.Resolve(fight, events)
  local s = fight.slide
  fight.slide = nil
  if not s then return end
  local p = propById(fight, s.prop)
  if not p then return end
  local from = { x = p.x, y = p.y }
  local path, hit = {}, nil
  for i = 1, B().length do
    local tx, ty = p.x + s.dx, p.y + s.dy
    local u = Combat.UnitAt(fight, tx, ty)
    if u then hit = u; break end
    if not Combat.Open(fight, tx, ty) then break end
    fight.blocked[key(p.x, p.y)] = nil
    p.x, p.y = tx, ty
    fight.blocked[key(p.x, p.y)] = true
    path[#path + 1] = { x = tx, y = ty }
  end
  events[#events + 1] = { type = "slide", prop = p.id, from = from, path = path, hit = hit and hit.id or nil }
  if hit then Combat.Damage(fight, hit, B().damage, events, { prop = p.id }) end
end

return Furnishings
