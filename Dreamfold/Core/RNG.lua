-- Seeded random numbers for everything that must replay: floors, fights, loot (§11.3).
-- Never use math.random in game logic.
--
-- L'Ecuyer's combined generator (1988): two multiplicative LCGs combined. It needs only
-- arithmetic on doubles (every product stays below 2^53), so the same code runs in the
-- client and in plain Lua 5.1 offline, where there's no bit library for xorshift.
-- Period about 2.3e18; the state is two integers, saved with the run.

local ADDON, ns = ...

local M1, A1, Q1, R1 = 2147483563, 40014, 53668, 12211
local M2, A2, Q2, R2 = 2147483399, 40692, 52774, 3791

local RNG = {}
RNG.__index = RNG
ns.RNG = RNG

-- Seeds may be any number or string; strings are hashed so "DF1-8F3A" style seeds work.
local function seedNumber(seed)
  if type(seed) == "string" then
    local h = 5381
    for i = 1, #seed do h = (h * 33 + seed:byte(i)) % 2147483647 end
    return h
  end
  return math.floor(tonumber(seed) or 0) % 2147483647
end

function RNG.new(seed)
  local n = seedNumber(seed)
  local self = setmetatable({}, RNG)
  self.s1 = n % (M1 - 1) + 1
  self.s2 = (n * 7 + 12345) % (M2 - 1) + 1
  for _ = 1, 8 do self:next() end -- stir away from small seeds
  return self
end

-- Restores a generator from a saved state.
function RNG.fromState(state)
  return setmetatable({ s1 = state[1], s2 = state[2] }, RNG)
end

function RNG:state()
  return { self.s1, self.s2 }
end

-- Next raw integer in [1, M1 - 1] (Schrage's method keeps products small).
function RNG:next()
  local k = math.floor(self.s1 / Q1)
  self.s1 = A1 * (self.s1 - k * Q1) - k * R1
  if self.s1 < 0 then self.s1 = self.s1 + M1 end
  k = math.floor(self.s2 / Q2)
  self.s2 = A2 * (self.s2 - k * Q2) - k * R2
  if self.s2 < 0 then self.s2 = self.s2 + M2 end
  local z = self.s1 - self.s2
  if z < 1 then z = z + M1 - 1 end
  return z
end

-- A float in [0, 1).
function RNG:float()
  return (self:next() - 1) / (M1 - 1)
end

-- An integer in [lo, hi], inclusive.
function RNG:int(lo, hi)
  return lo + math.floor(self:float() * (hi - lo + 1))
end

-- A random element of an array.
function RNG:pick(list)
  return list[self:int(1, #list)]
end

-- Shuffles an array in place (Fisher–Yates) and returns it.
function RNG:shuffle(list)
  for i = #list, 2, -1 do
    local j = self:int(1, i)
    list[i], list[j] = list[j], list[i]
  end
  return list
end

-- True with probability p.
function RNG:chance(p)
  return self:float() < p
end
