-- Act 3's Unformed Heart, the brute (Game/Heart.lua, D233 on): its hit, Charge, shockwave and adds.

local wow = require("wow_stub")
local ns = wow.loadFiles({}, "Core/RNG.lua", "Data/Balance.lua", "Data/Specs/FrostMage.lua", "Data/Monsters.lua",
  "Game/MapGen.lua", "Game/Pathfinding.lua", "Game/FOV.lua", "Game/State.lua", "Game/Combat.lua", "Game/AI.lua",
  "Game/Turn.lua", "Game/Unraveling.lua", "Game/Boss.lua", "Game/Heart.lua")
local C, Heart, AI = ns.Combat, ns.Heart, ns.AI

-- Fixed numbers, so tuning Data/Balance.lua never breaks these.
ns.Balance.monsters = {
  heartBrute = { hp = 100, phaseAt = { [2] = 0.75, [3] = 0.5 }, damage = 10, move = 3, reach = 1, warded = true,
    charge = { length = 5, damage = 15, cooldown = 0 }, wave = { damage = 20, sides = 3 },
    adds = { kinds = { "caster", "swarmer" }, hp = 6, cap = 4 },
    order = { { "attack", "charge" }, { "summon", "charge", "attack" }, { "wave", "summon", "charge" } } },
  moroes = ns.Balance.monsters.moroes, heartCaster = ns.Balance.monsters.heartCaster,
  swarmer = { hp = 8, damage = 3, move = 4, reach = 1 },
  caster = { hp = 16, damage = 9, move = 4, range = 6, ward = { shield = 8 } },
}
ns.Balance.ranks = {}

-- The 13x9 hall at (1, 1); the Heart at (10, 4), you at (4, 5) unless opts say otherwise.
local function fight(opts)
  opts = opts or {}
  return C.New({ kind = "boss", rank = 3, arena = { x = 1, y = 1, w = 13, h = 9 }, seed = opts.seed or 7,
    heroes = { { spec = "frost", x = opts.hx or 4, y = opts.hy or 5, hp = 2000, maxHp = 2000 } },
    enemies = { { kind = opts.kind or "heartBrute", x = opts.x or 10, y = opts.y or 4 } } })
end
local function endTurn(f)
  local done, events = C.Do(f, { op = "end" })
  ok(done)
  return events
end
local function find(events, typ)
  for _, e in ipairs(events) do if e.type == typ then return e end end
end
-- Puts the Heart on move `turn` of phase n's order, with you at (x, y) if given.
local function at(f, n, turn, x, y)
  local e, h = f.units[2], C.Hero(f)
  e.phase, e.turn, e.hp = n, turn, n == 1 and 100 or n == 2 and 70 or 40
  if x then h.x, h.y = x, y end
  AI.Announce(f, {})
  return e, h
end
local function set(tiles)
  local s = {}
  for _, t in ipairs(tiles) do s[C.Key(t.x, t.y)] = true end
  return s
end
-- Calls fn(f, e, h, label) for the Heart on every tile it fits, with you on every other tile.
local function everywhere(fn)
  for ey = 1, 8 do
    for ex = 1, 12 do
      local f = fight({ x = ex, y = ey, hx = ex == 1 and 6 or 1, hy = 1 })
      local e, h = f.units[2], C.Hero(f)
      for y = 1, 9 do
        for x = 1, 13 do
          if not C.Covers(e, x, y) then
            h.x, h.y = x, y
            fn(f, e, h, ("at %d,%d with the Heart at %d,%d"):format(x, y, ex, ey))
          end
        end
      end
    end
  end
end

test("act 3 ends with the brute, and each phase plays its order", function()
  eq(ns.State.BossGroups(3)[1][1], "heartBrute")
  local f = fight()
  ok(Heart.Is(f.units[2])); eq(f.units[2].size, 2)
  for n, want in ipairs({ "attack charge attack", "summon charge attack summon", "wave summon charge wave" }) do
    local e, got = nil, {}
    local count = select(2, want:gsub("%S+", ""))
    for i = 1, count do
      e = at(f, n, i)
      got[i] = e.lock.move or e.lock.summon and "summon" or e.lock.wave and "wave"
    end
    eq(table.concat(got, " "), want)
  end
end)

test("its turns move on by themselves: hit, Charge, hit", function()
  local f = fight({ hx = 9, hy = 4 })
  local e = f.units[2]
  for i = 1, 3 do eq(e.lock.move, i == 2 and "charge" or "attack"); eq(e.intent.kind, "attack"); endTurn(f) end
  eq(e.turn, 4); eq(C.Hero(f).hp, 1970, "beside you, a Charge turn is a plain hit")
end)

test("it Charges along all 8 directions, ends beside you, and all of it fits", function()
  for _, d in ipairs({ { 1, 0 }, { -1, 0 }, { 0, 1 }, { 0, -1 }, { 1, 1 }, { 1, -1 }, { -1, 1 }, { -1, -1 } }) do
    local f = fight({ x = 6, y = 4 })
    local x = d[1] == 0 and 6 or d[1] > 0 and 10 or 3
    local y = d[2] == 0 and 4 or d[2] > 0 and 8 or 1
    local e, h = at(f, 1, 2, x, y)
    eq(e.intent.kind, "charge", d[1] .. "," .. d[2]); eq(e.intent.damage, 15)
    ok(set(e.intent.tiles)[C.Key(x, y)], "the line shown reaches you")
    local ev = endTurn(f)
    ok(find(ev, "charge")); eq(h.hp, 1985); eq(C.DistTo(e, x, y), 1); ok(C.OpenFor(f, e, e.x, e.y))
  end
end)

test("the Charge follows you, walks to line up, and reaches no further than its Move and rush", function()
  local f = fight()
  local e, h = at(f, 1, 2, 4, 5)
  eq(e.intent.kind, "charge")
  h.x, h.y = 4, 1; AI.Refresh(f, {})
  eq(e.intent.kind, "charge"); eq(e.intent.tiles[#e.intent.tiles].y, 1)
  h.x, h.y = 1, 5; AI.Refresh(f, {}) -- 9 tiles off: 8 to be beside you, its Move 3 and rush 5
  eq(e.intent.kind, "charge")
  e.slowed = 1; AI.Refresh(f, {})
  eq(e.intent.kind, "move", "slowed, it falls short and walks")
end)

test("a root stops the Charge, and so does a wall of props", function()
  local f = fight()
  local e = at(f, 1, 2)
  C.Freeze(f, e, {}); AI.Refresh(f, {})
  eq(e.intent.kind, "idle")
  local g = fight()
  for y = 1, 9 do if y ~= 9 then g.blocked[C.Key(7, y)] = true end end -- a gap too narrow for it
  local d = at(g, 1, 2)
  ok(d.intent.kind ~= "charge")
end)

test("the first shockwave goes toward you, misses only a corner, and 4 Move always clears it", function()
  everywhere(function(f, e, h, where)
    e.waves = 0
    local w = Heart.Wave(f, e, h)
    local hit, out = set(w.tiles), false
    eq(w.sides, 1)
    local corner = (h.x < e.x or h.x > e.x + 1) and (h.y < e.y or h.y > e.y + 1)
    ok(hit[C.Key(h.x, h.y)] or corner, "misses you " .. where)
    out = not hit[C.Key(h.x, h.y)]
    for _, t in ipairs(AI.Reachable(f, h, 4)) do out = out or not hit[C.Key(t.x, t.y)] end
    ok(out, "stuck " .. where)
  end)
end)

test("a shockwave is even: 4, 4, 6, 6, 8, 8 tiles wide, centred on the Heart (D243)", function()
  local f = fight({ x = 2, y = 4 })
  for _, d in ipairs({ { 1, 0 } }) do
    local rows = {}
    for _, t in ipairs(Heart.WaveTiles(f, f.units[2], { dx = d[1], dy = d[2] })) do
      local r = rows[t.x] or { n = 0, sum = 0 }
      rows[t.x] = r; r.n, r.sum = r.n + 1, r.sum + t.y
    end
    local widths = {}
    for x = 4, 13 do widths[#widths + 1] = rows[x].n; eq(rows[x].sum / rows[x].n, 4.5, "column " .. x) end
    eq(table.concat(widths, ","), "4,4,6,6,8,8,8,8,8,8")
  end
end)

test("later shockwaves add a side, never all four, and always leave a tile to stand on", function()
  everywhere(function(f, e, h, where)
    local floor = 0 -- the sides of the Heart with any floor
    if e.x > 1 then floor = floor + 1 end
    if e.x < 12 then floor = floor + 1 end
    if e.y > 1 then floor = floor + 1 end
    if e.y < 8 then floor = floor + 1 end
    for n = 1, 5 do
      e.waves = n
      local w = Heart.Wave(f, e, h)
      eq(w.sides, math.min(n + 1, 3, floor - 1), "sides " .. where); eq(#w.centres, w.sides)
      local hit, safe = set(w.tiles), false
      local corner = (h.x < e.x or h.x > e.x + 1) and (h.y < e.y or h.y > e.y + 1)
      ok(hit[C.Key(h.x, h.y)] or corner and w.sides == 1, "misses you " .. where) -- one side: the Heart in a corner
      for y = 1, 9 do for x = 1, 13 do safe = safe or C.Free(f, x, y) and not hit[C.Key(x, y)] end end
      ok(safe, "nowhere safe " .. where)
      for _, t in ipairs(w.tiles) do ok(C.Open(f, t.x, t.y) and not C.Covers(e, t.x, t.y)) end
    end
  end)
end)

test("the shockwave stays where it was marked, hits its adds once, and never the Heart", function()
  local f = fight({ x = 6, y = 4 })
  local e, h = at(f, 3, 1, 9, 4)
  eq(e.intent.kind, "wave"); eq(e.intent.damage, 20); eq(e.intent.sides, 1)
  local tiles = #e.intent.tiles
  local add = C.AddEnemy(f, { kind = "swarmer", x = 10, y = 4, summoned = true })
  add.frozen, add.frozenRound = true, f.round
  h.x, h.y = 5, 3; AI.Refresh(f, {})
  eq(#e.intent.tiles, tiles, "it doesn't follow you")
  local ev = endTurn(f)
  ok(find(ev, "wave")); eq(h.hp, 2000); ok(add.dead); eq(e.hp, 40); eq(e.waves, 1)
  h.x, h.y = 9, 4
  e.waves = 2; e.turn = 1; AI.Announce(f, {})
  eq(e.intent.sides, 3)
  endTurn(f)
  eq(h.hp, 1980, "hit once")
end)

test("an interrupt or stun stops the shockwave and spends the turn; a root doesn't stop it", function()
  local f = fight()
  local e = at(f, 3, 1)
  C.Freeze(f, e, {}); AI.Refresh(f, {})
  eq(e.intent.kind, "wave")
  local on = C.ControlOn
  C.ControlOn = function() return { interrupt = true } end
  AI.Refresh(f, {})
  local kind, ev = e.intent.kind, endTurn(f)
  C.ControlOn = on
  eq(kind, "idle"); eq(find(ev, "wave"), nil); eq(e.waves, nil, "it doesn't count"); eq(e.turn, 2)
end)

test("it summons a Caster and a Swarmer; with four alive it hits instead", function()
  local f = fight()
  local e = at(f, 2, 1)
  eq(e.intent.kind, "summon")
  endTurn(f)
  eq(f.units[3].kind, "caster"); eq(f.units[4].kind, "swarmer"); eq(f.units[3].maxHp, 6); eq(Heart.Adds(f, e), 2)
  at(f, 2, 1); endTurn(f)
  eq(Heart.Adds(f, e), 4)
  at(f, 2, 1)
  eq(e.lock.move, "attack")
  -- An add dying before its turn doesn't change the move it announced.
  C.Damage(f, f.units[4], 99, {}); AI.Refresh(f, {})
  ok(e.intent.kind == "attack" or e.intent.kind == "move")
end)

test("a Caster Wards this Heart below half HP, and no other boss", function()
  for _, kind in ipairs({ "heartBrute", "heartCaster", "moroes" }) do
    local f = fight({ kind = kind })
    local e = f.units[2]
    local add = C.AddEnemy(f, { kind = "caster", x = 8, y = 4, summoned = true })
    eq(AI.WardTarget(f, add), nil, "not while it's healthy")
    e.hp = math.floor(e.maxHp / 2) - 1
    local w = AI.WardTarget(f, add)
    eq(w and w.kind, kind == "heartBrute" and kind or nil)
  end
end)

test("the same seed and commands replay the same fight", function()
  local function play()
    local f = fight({ seed = 5 })
    f.units[2].hp = 45
    local log = {}
    for i = 1, 14 do
      for _, ev in ipairs(endTurn(f)) do log[#log + 1] = ev.type .. tostring(ev.unit) .. tostring(ev.amount) end
    end
    return table.concat(log, " "), f
  end
  local a, f = play()
  eq(a, (play())); ok(f.units[2].waves >= 3, "it got to its third shockwave")
end)
