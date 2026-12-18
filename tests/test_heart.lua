-- The Unformed Heart (Game/Heart.lua, B1 CP4): act 2's version. Order, bolts, summons, burst.

local wow = require("wow_stub")
local ns = wow.loadFiles({}, "Core/RNG.lua", "Data/Balance.lua", "Data/Specs/FrostMage.lua", "Data/Monsters.lua",
  "Game/MapGen.lua", "Game/Pathfinding.lua", "Game/FOV.lua", "Game/State.lua", "Game/Combat.lua", "Game/AI.lua",
  "Game/Turn.lua", "Game/Unraveling.lua", "Game/Boss.lua", "Game/Heart.lua")
local C, Boss, Heart, AI = ns.Combat, ns.Boss, ns.Heart, ns.AI

-- Fixed numbers, so tuning Data/Balance.lua never breaks these.
local HEART = { hp = 100, phaseAt = { [2] = 0.75, [3] = 0.5 }, damage = 10, move = 4, range = 6, prefer = 5,
  twin = { spread = 3, damage = 8, third = true }, burst = { radius = 2, damage = 20 }, adds = { kinds = { "swarmer", "archer" }, hp = 6, cap = 4 },
  order = { { "attack" }, { "summon", "attack", "attack" }, { "burst", "attack", "summon", "attack" } } }
ns.Balance.monsters = { heartCaster = HEART, swarmer = { hp = 8, damage = 3, move = 4, reach = 1 },
  archer = { hp = 11, damage = 4, move = 3, reach = 1, shot = { range = 4, damage = 4 } } }
ns.Balance.ranks = { swarmer = { [2] = { hp = 10, damage = 5, hamstring = 1 } } }

-- The 13x9 hall at (1, 1); the Heart at (10, 4), you at (4, 5) unless opts say otherwise.
local function fight(opts)
  opts = opts or {}
  return C.New({ kind = "boss", rank = 2, arena = { x = 1, y = 1, w = 13, h = 9 }, seed = opts.seed or 7,
    heroes = { { spec = "frost", x = opts.hx or 4, y = opts.hy or 5, hp = opts.hp or 2000, maxHp = opts.hp or 2000 } },
    enemies = { { kind = "heartCaster", x = opts.x or 10, y = opts.y or 4 } } })
end
local function endTurn(f)
  local done, events = C.Do(f, { op = "end" })
  ok(done)
  return events
end
local function find(events, typ)
  for _, e in ipairs(events) do if e.type == typ then return e end end
end
-- In phase n, on your turn, with the first move of its order marked.
local function inPhase(n, opts)
  local f = fight(opts)
  f.units[2].hp = n == 2 and 70 or 40
  for _ = 1, n == 2 and 2 or 3 do endTurn(f) end
  eq(f.units[2].phase, n)
  return f, f.units[2]
end
-- The kinds it announces over n rounds, adds kept off the board when `clear`.
local function kinds(f, n, clear)
  local list = {}
  for i = 1, n do
    list[i] = f.units[2].intent.kind
    if clear then for id = 3, #f.units do f.units[id].dead = true end end
    endTurn(f)
  end
  return table.concat(list, " ")
end

test("acts 2 and 3 end with their Unformed Hearts; act 1 keeps Moroes", function()
  eq(ns.State.BossGroups(1)[1][1], "moroes"); eq(ns.State.BossGroups(nil)[1][1], "moroes")
  eq(ns.State.BossGroups(2)[1][1], "heartCaster"); eq(ns.State.BossGroups(3)[1][1], "heartBrute")
  local f = fight()
  local e = f.units[2]
  eq(e.size, 2); eq(e.tier, "boss"); ok(Boss.Is(e)); ok(Heart.Is(e)); eq(Boss.Find(f), e)
end)

test("each phase plays its moves in a fixed order, then again from the top", function()
  eq(kinds(fight(), 3), "bolt bolt bolt")
  eq(kinds(inPhase(2), 7, true), "summon bolt bolt summon bolt bolt summon")
  eq(kinds(inPhase(3), 9, true), "burst bolt summon bolt burst bolt summon bolt burst")
end)

test("a new phase is announced a turn ahead, clears Chill and Frozen, and takes its turn", function()
  local f = fight()
  local e = f.units[2]
  e.hp = 70
  C.AddChill(f, e, 1, {})
  ok(find(endTurn(f), "phaseMark")); eq(e.phase, 1); eq(e.chill, 0); eq(e.intent.kind, "phase"); eq(e.intent.phase, 2)
  local ev = endTurn(f)
  eq(find(ev, "phase").phase, 2); eq(find(ev, "bolt"), nil); eq(find(ev, "summon"), nil, "no free summon")
  eq(e.intent.kind, "summon", "its new order starts from the top")
end)

test("it fires three bolts: at you, and two 3 tiles off, each tracked on its own tile", function()
  local f = fight()
  local i = f.units[2].intent
  eq(i.tile.x, 4); eq(i.tile.y, 5); eq(i.damage, 8)
  eq(C.Dist(i.tile2.x, i.tile2.y, 4, 5), 3); eq(C.Dist(i.tile3.x, i.tile3.y, 4, 5), 3)
  ok(C.Dist(i.tile2.x, i.tile2.y, i.tile3.x, i.tile3.y) >= 2, "not on top of each other")
  local ev, n = endTurn(f), 0
  for _, e in ipairs(ev) do if e.type == "bolt" then n = n + 1 end end
  eq(n, 3); eq(C.Hero(f).hp, 1992)
end)

test("closer than it likes, it backs off before it bolts, all four tiles on the floor", function()
  local f = fight({ hx = 5, hy = 5, x = 7, y = 4 })
  local e = f.units[2]
  eq(e.intent.kind, "bolt"); eq(#e.intent.path, 2, "Move 4, less 2 for the cast")
  endTurn(f)
  eq(C.DistTo(e, 5, 5), 4); ok(C.OpenFor(f, e, e.x, e.y))
  -- Rooted, it casts from where it stands.
  local g = fight({ hx = 5, hy = 5, x = 7, y = 4 })
  C.Freeze(g, g.units[2], {}); AI.Refresh(g, {})
  eq(#g.units[2].intent.path, 0); eq(g.units[2].intent.kind, "bolt")
  -- Far enough already, it stands.
  eq(#fight({ hx = 4, hy = 5, x = 10, y = 4 }).units[2].intent.path, 0)
end)

test("a summon brings an add from each side of the hall, at the act's rank with the Heart's HP for it", function()
  for seed = 1, 12 do
    local f, e = inPhase(2, { seed = seed })
    local g = e.intent.guests
    eq(#g, 2)
    ok(math.min(g[1].x, g[2].x) <= 2 and math.max(g[1].x, g[2].x) >= 12, "one at each side")
    for _, t in ipairs(g) do ok(C.Dist(t.x, t.y, 4, 5) >= 3, "not on top of you") end
    endTurn(f)
    eq(Heart.Adds(f, e), 2)
    for id = 3, 4 do
      local u = f.units[id]
      eq(u.kind, id == 3 and "swarmer" or "archer"); eq(u.rank, 2); eq(u.maxHp, 6); eq(u.calledBy, e.id)
    end
    eq(C.Stats(f.units[3]).hamstring, 1)
  end
  -- Someone on a marked tile: that add arrives beside it.
  local f, e = inPhase(2)
  local t = e.intent.guests[1]
  C.Hero(f).x, C.Hero(f).y = t.x, t.y
  endTurn(f)
  eq(Heart.Adds(f, e), 2)
end)

test("never more than four adds: it brings what there's room for, and attacks when full", function()
  local f, e = inPhase(2)
  local most, seen = 0, {}
  for i = 1, 9 do
    seen[i] = e.intent.kind
    endTurn(f)
    most = math.max(most, Heart.Adds(f, e))
  end
  eq(most, 4); eq(table.concat(seen, " "), "summon bolt bolt summon bolt bolt bolt bolt bolt")
  for _, u in ipairs(f.units) do if u.calledBy then C.Damage(f, u, 99, {}) break end end
  e.turn = 1; AI.Announce(f, {}); AI.Refresh(f, {})
  eq(#e.intent.guests, 1, "room for one")
end)

test("the adds crumble when it dies, and the fight is won", function()
  local f, e = inPhase(2)
  endTurn(f)
  eq(Heart.Adds(f, e), 2)
  C.Damage(f, e, 999, {})
  eq(#C.Living(f, "enemy"), 0); eq(f.phase, "won")
end)

test("the burst stays where it was marked: 5x5 over you, and it hits its own adds", function()
  local f, e = inPhase(3)
  local i = e.intent
  eq(i.kind, "burst"); eq(i.tile.x, 4); eq(i.tile.y, 5); eq(#i.tiles, 25); eq(i.damage, 20)
  local add = C.AddEnemy(f, { kind = "swarmer", x = 2, y = 3, summoned = true })
  local h = C.Hero(f)
  h.x, h.y = 7, 5; AI.Refresh(f, {})
  eq(e.intent.tile.x, 4, "it doesn't follow you")
  add.frozen, add.frozenRound = true, f.round
  local hp = h.hp
  local ev = endTurn(f)
  ok(find(ev, "burst")); eq(h.hp, hp, "3 steps clear"); ok(add.dead, "its add wasn't")
  -- Inside, it lands. The Heart never hits itself.
  local g, d = inPhase(3, { hx = 8, hy = 5 })
  local before, own = C.Hero(g).hp, d.hp
  endTurn(g)
  eq(C.Hero(g).hp, before - 20); eq(d.hp, own)
end)

test("from every tile of the hall, 3 Move is enough to leave the burst (Hamstrung)", function()
  for _, at in ipairs({ { 10, 4 }, { 1, 1 }, { 6, 4 }, { 12, 8 } }) do
    local f = fight({ x = at[1], y = at[2], hx = at[1] == 1 and 6 or 1, hy = 1 })
    local e, h = f.units[2], C.Hero(f)
    for y = 1, 9 do
      for x = 1, 13 do
        if not C.Covers(e, x, y) then
          h.x, h.y = x, y
          local inside, out = {}, false
          for _, t in ipairs(Heart.BurstTiles(f, e, { { x = x, y = y } })) do inside[t.y * 100 + t.x] = true end
          for _, t in ipairs(AI.Reachable(f, h, 3)) do out = out or not inside[t.y * 100 + t.x] end
          ok(out, ("stuck at %d,%d with the Heart at %d,%d"):format(x, y, at[1], at[2]))
        end
      end
    end
  end
end)

test("each burst marks one more tile than the last, the first always on you", function()
  local f, e = inPhase(3)
  for n = 1, 4 do
    e.turn, e.bursts = 1, n - 1
    AI.Announce(f, {}); AI.Refresh(f, {})
    eq(e.intent.kind, "burst"); eq(#e.intent.centres, n)
    eq(e.intent.centres[1].x, C.Hero(f).x); eq(e.intent.centres[1].y, C.Hero(f).y)
  end
  eq(e.bursts, 3); endTurn(f); eq(e.bursts, 4)
  -- Caught by two at once, you're still hit once.
  local g, d = inPhase(3)
  d.bursts = 2; d.turn = 1; AI.Announce(g, {}); AI.Refresh(g, {})
  local before, h = C.Hero(g).hp, C.Hero(g)
  local c2 = d.intent.centres[2]
  for _, t in ipairs(Heart.BurstTiles(g, d, { d.intent.centres[1] })) do
    if C.Dist(t.x, t.y, c2.x, c2.y) <= 2 and C.Free(g, t.x, t.y) then h.x, h.y = t.x, t.y break end
  end
  AI.Refresh(g, {})
  endTurn(g)
  eq(h.hp, before - 20)
end)

-- Calls fn(f, e, h, label) with you on every tile of the hall, the Heart in four places and two adds about.
local function everywhere(fn)
  for _, at in ipairs({ { 10, 4 }, { 1, 1 }, { 6, 4 }, { 12, 8 } }) do
    local f = fight({ x = at[1], y = at[2], hx = at[1] == 1 and 6 or 1, hy = 1 })
    local e, h = f.units[2], C.Hero(f)
    for y = 1, 9 do
      for x = 1, 13 do
        if not C.Covers(e, x, y) then
          h.x, h.y = x, y
          fn(f, e, h, ("at %d,%d with the Heart at %d,%d"):format(x, y, at[1], at[2]))
        end
      end
    end
  end
end

test("you can walk out of the first burst with 3 Move, and Blink out of the second, from every tile", function()
  eq(Heart.LEAP, ns.Balance.abilities.blink.range)
  everywhere(function(f, e, h, where)
    for n = 0, 1 do
      e.bursts = n
      local inside, out = {}, false
      for _, t in ipairs(Heart.BurstTiles(f, e, Heart.BurstCentres(f, e, h))) do inside[C.Key(t.x, t.y)] = true end
      if n == 0 then
        for _, t in ipairs(AI.Reachable(f, h, 3)) do out = out or not inside[C.Key(t.x, t.y)] end
      else
        for y = 1, 9 do
          for x = 1, 13 do
            out = out or not inside[C.Key(x, y)] and C.Dist(x, y, h.x, h.y) <= 4 and C.Free(f, x, y) and C.LOS(f, h.x, h.y, x, y)
          end
        end
      end
      ok(out, "stuck " .. where .. " after " .. n)
    end
  end)
end)

test("extra bursts take fresh floor: the second and third never overlap what's marked", function()
  local sealed = 0
  everywhere(function(f, e, h, where)
    local before = 0
    for n = 0, 4 do
      e.bursts = n
      local centres = Heart.BurstCentres(f, e, h)
      local all, sum = #Heart.BurstTiles(f, e, centres), 0
      for _, at in ipairs(centres) do sum = sum + #Heart.BurstTiles(f, e, { at }) end
      ok(all > before or all == 117, "each covers more, " .. where)
      before = all
      if n <= 2 then eq(sum, all, "overlap after " .. n .. " " .. where) end
      if n == 3 then
        local inside, out = {}, false
        for _, t in ipairs(Heart.BurstTiles(f, e, centres)) do inside[C.Key(t.x, t.y)] = true end
        for _, t in ipairs(AI.Reachable(f, h, 4)) do out = out or not inside[C.Key(t.x, t.y)] end
        if not out then sealed = sealed + 1 end
      end
    end
  end)
  ok(sealed > 0, "a fourth can shut you in")
end)

test("3 Move always leaves all three bolts too", function()
  everywhere(function(f, e, h, where)
    e.lock = nil
    Heart.Announce(f, e, {})
    local l, out = e.lock, false
    if l and l.x then
      for _, t in ipairs(AI.Reachable(f, h, 3)) do
        out = out or not (C.Dist(t.x, t.y, l.x, l.y) <= 1 or l.x2 and C.Dist(t.x, t.y, l.x2, l.y2) <= 1
          or l.x3 and C.Dist(t.x, t.y, l.x3, l.y3) <= 1)
      end
      ok(out, "stuck " .. where)
    end
  end)
end)

test("an interrupt or stun stops its summon and burst; a root doesn't", function()
  for _, p in ipairs({ { 2, "summon" }, { 3, "burst" } }) do
    local f, e = inPhase(p[1])
    C.Freeze(f, e, {}); AI.Refresh(f, {})
    eq(e.intent.kind, p[2], "rooted")
    local on = C.ControlOn
    C.ControlOn = function() return { interrupt = true } end
    AI.Refresh(f, {})
    eq(e.intent.kind, "idle")
    local ev = endTurn(f)
    C.ControlOn = on
    eq(find(ev, p[2]), nil); eq(e.turn, 2, "the turn is spent")
  end
end)

test("the same seed and commands replay the same fight", function()
  local function play()
    local f = fight({ seed = 3 })
    f.units[2].hp = 70
    local log = {}
    for i = 1, 14 do
      if i == 7 then f.units[2].hp = 40 end
      for _, e in ipairs(endTurn(f)) do log[#log + 1] = e.type .. (e.unit or "") end
    end
    return table.concat(log, " ")
  end
  eq(play(), play())
end)
