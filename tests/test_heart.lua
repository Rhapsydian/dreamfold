-- The Unformed Heart (Game/Heart.lua, B1 CP4): act 2's version. Order, bolts, summons, burst.

local wow = require("wow_stub")
local ns = wow.loadFiles({}, "Core/RNG.lua", "Data/Balance.lua", "Data/Specs/FrostMage.lua", "Data/Monsters.lua",
  "Game/MapGen.lua", "Game/Pathfinding.lua", "Game/FOV.lua", "Game/State.lua", "Game/Combat.lua", "Game/AI.lua",
  "Game/Turn.lua", "Game/Unraveling.lua", "Game/Boss.lua", "Game/Heart.lua")
local C, Boss, Heart, AI = ns.Combat, ns.Boss, ns.Heart, ns.AI

-- Fixed numbers, so tuning Data/Balance.lua never breaks these.
local HEART = { hp = 100, phaseAt = { [2] = 0.75, [3] = 0.5 }, damage = 10, move = 4, range = 6, prefer = 5,
  twin = { spread = 3, damage = 8 }, burst = { radius = 2, damage = 20 }, adds = { kind = "swarmer", hp = 6, cap = 2 },
  order = { { "attack" }, { "summon", "attack", "attack" }, { "burst", "attack", "summon", "attack" } } }
ns.Balance.monsters = { heartCaster = HEART, swarmer = { hp = 8, damage = 3, move = 4, reach = 1 } }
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

test("act 2 ends with the Unformed Heart; acts 1 and 3 keep Moroes", function()
  eq(ns.State.BossGroups(1)[1][1], "moroes"); eq(ns.State.BossGroups(nil)[1][1], "moroes")
  eq(ns.State.BossGroups(2)[1][1], "heartCaster"); eq(ns.State.BossGroups(3)[1][1], "moroes")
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

test("its bolt marks you and a second tile 3 away, and both can hit", function()
  local f = fight()
  local i = f.units[2].intent
  eq(i.tile.x, 4); eq(i.tile.y, 5); eq(C.Dist(i.tile2.x, i.tile2.y, 4, 5), 3); eq(i.damage, 8)
  endTurn(f)
  eq(C.Hero(f).hp, 1992)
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

test("a summon brings one add on its marked tile, at the act's rank with the Heart's HP for it", function()
  local f, e = inPhase(2)
  local g = e.intent.guests[1]
  ok(C.Dist(g.x, g.y, 4, 5) >= 3, "not on top of you")
  local ev = endTurn(f)
  local s = find(ev, "summon")
  local u = f.units[s.unit]
  eq(u.kind, "swarmer"); eq(u.rank, 2); eq(u.maxHp, 6); eq(u.calledBy, e.id); eq(C.Stats(u).hamstring, 1)
  -- Someone on the tile: it arrives beside it.
  local f2, e2 = inPhase(2)
  local t = e2.intent.guests[1]
  C.Hero(f2).x, C.Hero(f2).y = t.x, t.y
  local u2 = f2.units[find(endTurn(f2), "summon").unit]
  ok(u2 and not (u2.x == t.x and u2.y == t.y))
end)

test("never more than two adds: with two alive it attacks instead", function()
  local f, e = inPhase(2)
  local most, seen = 0, {}
  for i = 1, 9 do
    seen[i] = e.intent.kind
    endTurn(f)
    most = math.max(most, Heart.Adds(f, e))
  end
  eq(most, 2); eq(table.concat(seen, " "), "summon bolt bolt summon bolt bolt bolt bolt bolt")
end)

test("the adds crumble when it dies, and the fight is won", function()
  local f, e = inPhase(2)
  endTurn(f)
  eq(Heart.Adds(f, e), 1)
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
          for _, t in ipairs(Heart.BurstTiles(f, e, { x = x, y = y })) do inside[t.y * 100 + t.x] = true end
          for _, t in ipairs(AI.Reachable(f, h, 3)) do out = out or not inside[t.y * 100 + t.x] end
          ok(out, ("stuck at %d,%d with the Heart at %d,%d"):format(x, y, at[1], at[2]))
        end
      end
    end
  end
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
