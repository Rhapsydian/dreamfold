-- Echo of Moroes (Game/Boss.lua, session 11): phases, Vanish, guests, chimes.

local wow = require("wow_stub")
local ns = wow.loadFiles({}, "Core/RNG.lua", "Data/Balance.lua", "Data/Specs/FrostMage.lua", "Data/Monsters.lua",
  "Game/MapGen.lua", "Game/Pathfinding.lua", "Game/FOV.lua", "Game/Combat.lua", "Game/AI.lua", "Game/Turn.lua",
  "Game/Unraveling.lua", "Game/Boss.lua")
local C, Boss = ns.Combat, ns.Boss

-- Fixed numbers, so tuning Data/Balance.lua never breaks these.
ns.Balance.monsters = {
  moroes = { hp = 90, phaseAt = { [2] = 2 / 3, [3] = 1 / 3 }, damage = 10, move = 3, reach = 1, vanish = { damage = 15 },
             chime = { damage = 10, lanes = 2, width = 1 }, guests = { "guest", "guestCaster" } },
  guest = { hp = 8, damage = 4, move = 4, reach = 1 },
  guestCaster = { hp = 8, damage = 9, move = 3, range = 6 },
}

-- The 13x9 hall at (1, 1); Moroes at (10, 4), the hero at (4, 5) unless opts say otherwise.
local function fight(opts)
  opts = opts or {}
  return C.New({ kind = "boss", arena = { x = 1, y = 1, w = 13, h = 9 }, seed = opts.seed or 7,
    heroes = { { spec = "frost", x = opts.hx or 4, y = opts.hy or 5, hp = opts.hp, maxHp = opts.hp } },
    enemies = { { kind = "moroes", x = opts.x or 10, y = opts.y or 4 } } })
end
local function endTurn(f)
  local done, events = C.Do(f, { op = "end" })
  ok(done)
  return events
end
local function find(events, typ)
  for _, e in ipairs(events) do if e.type == typ then return e end end
end
-- Puts the hero somewhere directly and lets the intents catch up.
local function place(f, x, y)
  C.Hero(f).x, C.Hero(f).y = x, y
  ns.AI.Refresh(f, {})
end
-- A fight on the player's turn with a Vanish marked.
local function vanishing(opts)
  local f = fight(opts)
  endTurn(f)
  eq(f.units[2].intent.kind, "vanish")
  return f
end
-- A fight in phase 2 or 3, at the start of the first player turn after the change.
local function inPhase(n, opts)
  opts = opts or {}
  opts.hp = opts.hp or 1000
  local f = fight(opts)
  f.units[2].hp = n == 2 and 60 or 30
  for _ = 1, n == 2 and 2 or 3 do endTurn(f) end
  eq(f.units[2].phase, n)
  return f
end

test("he's a 2x2 boss with no Unraveling, and freezes at the boss threshold", function()
  local f = fight()
  local m = f.units[2]
  eq(m.size, 2); eq(m.tier, "boss"); eq(m.phase, 1)
  eq(ns.Unraveling.Calm(f), nil); eq(C.FreezeAt(m), ns.Balance.resolve.boss)
  eq(Boss.Find(f), m)
end)

test("his turns alternate the cane and Vanish", function()
  local f = fight({ hp = 1000 })
  for i = 1, 6 do
    local kind = f.units[2].intent.kind
    if i % 2 == 1 then ok(kind == "attack" or kind == "move", "cane turn, got " .. kind) else eq(kind, "vanish") end
    endTurn(f)
  end
end)

test("Vanish marks a 2x2 spot over you, on the side nearest him", function()
  local f = vanishing({ hx = 4, hy = 5 })
  local t, m = f.units[2].intent.tile, f.units[2]
  ok(C.DistAt(m, t.x, t.y, 4, 5) == 0, "it covers the hero")
  eq(t.x, 4, "he's on the right, so it reaches right")
end)

test("Vanish strikes the spot and 1 tile around it, then he's there", function()
  local f = vanishing()
  local t = f.units[2].intent.tile
  place(f, t.x - 1, t.y - 1) -- the edge of the strike
  local before = C.Hero(f).hp
  local e = find(endTurn(f), "vanish")
  ok(e); eq(C.Hero(f).hp, before - 15)
  eq(f.units[2].x, t.x); eq(f.units[2].y, t.y)
end)

test("the mark stays where it was: 2 steps clear of it is safe, even after a Frostbolt", function()
  local f = vanishing({ x = 7, y = 4, hx = 3, hy = 5 })
  local h, t = C.Hero(f), f.units[2].intent.tile
  local before = h.hp
  ok(C.Do(f, { op = "use", ability = "frostbolt", target = 2 }))
  local safe
  for _, r in ipairs(ns.AI.Reachable(f, h, h.moveLeft)) do
    if not Boss.VanishHits(f.units[2], t, r.x, r.y) then safe = safe or r end
  end
  ok(safe, "a safe tile within the Move that's left")
  ok(C.Do(f, { op = "move", x = safe.x, y = safe.y }))
  endTurn(f)
  eq(h.hp, before); eq(f.units[2].x, t.x)
end)

test("if you stay under the mark he lands beside you, never on you", function()
  for hx = 1, 13, 3 do
    for hy = 1, 9, 2 do
      if not (hx == 10 and hy >= 4 and hy <= 5) then
        local f = fight({ hx = hx, hy = hy, hp = 1000 })
        endTurn(f); endTurn(f)
        local h, m = C.Hero(f), f.units[2]
        ok(C.DistTo(m, h.x, h.y) >= 1); ok(C.OpenFor(f, m, m.x, m.y))
      end
    end
  end
end)

test("freezing him on that turn cancels the Vanish; the next one comes 2 turns later", function()
  local f = vanishing()
  local m, x = f.units[2], f.units[2].x
  C.Freeze(f, m, {}); ns.AI.Refresh(f, {})
  eq(m.intent.kind, "idle"); ok(m.intent.cancelled)
  local before = C.Hero(f).hp
  local events = endTurn(f)
  ok(find(events, "vanishCancelled")); ok(not find(events, "vanish"))
  eq(m.x, x); eq(C.Hero(f).hp, before)
  ok(m.intent.kind ~= "vanish"); endTurn(f); eq(m.intent.kind, "vanish")
end)

test("Frozen with you in reach, he still uses the cane", function()
  local f = vanishing()
  local m = f.units[2]
  place(f, m.x - 1, m.y)
  C.Freeze(f, m, {}); ns.AI.Refresh(f, {})
  eq(m.intent.kind, "attack")
  local before = C.Hero(f).hp
  endTurn(f)
  eq(C.Hero(f).hp, before - 10)
end)

test("a freeze from the turn before has thawed by his turn, so it doesn't cancel", function()
  local f = fight()
  C.Freeze(f, f.units[2], {})
  endTurn(f)
  ok(f.units[2].frozen, "your Shatter window")
  eq(f.units[2].intent.kind, "vanish")
  ok(find(endTurn(f), "vanish"))
end)

test("2/3 HP: the next phase is announced, clears his crowd control, and takes his turn", function()
  local f = fight({ hp = 1000 })
  local m = f.units[2]
  m.hp, m.chill, m.resolveAdd = 61, 2, 1
  endTurn(f)
  ok(m.intent.kind ~= "phase", "61 of 90 isn't there yet")
  m.hp = 60
  ok(find(endTurn(f), "phaseMark"))
  eq(m.intent.kind, "phase"); eq(m.intent.phase, 2); eq(m.phase, 1, "not until his turn")
  eq(m.chill, 0); eq(m.resolveAdd, 0); eq(m.frozen, false)
  eq(#f.units, 2)
  ok(find(endTurn(f), "phase"))
  eq(m.phase, 2); eq(#f.units, 4)
end)

test("freezing him doesn't stop a phase change", function()
  local f = fight({ hp = 1000 })
  f.units[2].hp = 60
  endTurn(f)
  C.Freeze(f, f.units[2], {}); ns.AI.Refresh(f, {})
  eq(f.units[2].intent.kind, "phase")
  endTurn(f); eq(f.units[2].phase, 2)
end)

test("a huge hit can't skip a phase: 2 then 3, one turn each, and guests come only once", function()
  local f = fight({ hp = 1000 })
  f.units[2].hp = 5
  local phases, guests = {}, 0
  for _ = 1, 8 do
    for _, e in ipairs(endTurn(f)) do
      if e.type == "phase" then phases[#phases + 1] = e.phase end
      if e.type == "summon" then guests = guests + 1 end
    end
  end
  deepEq(phases, { 2, 3 }); eq(guests, 2)
end)

test("guests arrive on their marked tiles, away from you, and wait a turn to act", function()
  for seed = 1, 20 do
    local f = fight({ hp = 1000, seed = seed })
    f.units[2].hp = 60
    endTurn(f)
    local marks = f.units[2].intent.guests
    eq(#marks, 2)
    for _, g in ipairs(marks) do ok(C.Dist(g.x, g.y, C.Hero(f).x, C.Hero(f).y) >= 3) end
    local before = C.Hero(f).hp
    endTurn(f)
    eq(C.Hero(f).hp, before)
    for i, g in ipairs(marks) do
      local u = f.units[2 + i]
      eq(u.x, g.x); eq(u.y, g.y); eq(u.kind, g.kind); ok(u.summoned); eq(u.hp, 8)
    end
  end
end)

test("standing on a guest's mark doesn't block it: it arrives beside you", function()
  local f = fight({ hp = 1000 })
  f.units[2].hp = 60
  endTurn(f)
  local g = f.units[2].intent.guests[1]
  place(f, g.x, g.y)
  endTurn(f)
  eq(#f.units, 4); eq(C.Dist(f.units[3].x, f.units[3].y, g.x, g.y), 1)
end)

test("the guests fall with him, and the fight is won", function()
  local f = inPhase(2)
  C.Damage(f, f.units[2], 999, {})
  ok(f.units[3].dead and f.units[4].dead); eq(f.phase, "won")
end)

test("no chimes before phase 3; then each round marks 2 lanes, one through you", function()
  eq(fight().chimes, nil); eq(inPhase(2).chimes, nil)
  local f = inPhase(3)
  for _ = 1, 8 do
    local h = C.Hero(f)
    eq(#f.chimes, 2); ok(Boss.ChimeHits(f, h.x, h.y))
    ok(f.chimes[1].axis ~= f.chimes[2].axis or f.chimes[1].at ~= f.chimes[2].at, "two different lanes")
    endTurn(f)
  end
end)

test("chimes hit you and the guests once each, never him", function()
  local f = inPhase(3)
  local h, m = C.Hero(f), f.units[2]
  for i = 3, 4 do if f.units[i].dead then f.units[i].dead, f.units[i].hp = false, 8 end end
  h.x, h.y, m.x, m.y = 1, 1, 8, 1
  f.units[3].x, f.units[3].y, f.units[4].x, f.units[4].y = 5, 1, 12, 8
  f.chimes = { { axis = "row", at = 1 }, { axis = "col", at = 1 } } -- the hero stands on both
  local hp, boss, events = h.hp, m.hp, {}
  Boss.OnRoundEnd(f, events)
  eq(h.hp, hp - 10); eq(m.hp, boss)
  ok(f.units[3].dead, "the guest on the row"); ok(not f.units[4].dead, "the one off it")
  ok(find(events, "chime")); eq(f.chimes, nil)
end)

for _, width in ipairs({ 1, 3 }) do
test(("from anywhere, some tile within 4 steps is safe from that round's marks (lanes %d wide)"):format(width), function()
  ns.Balance.monsters.moroes.chime.width = width
  local marked = 0
  for seed = 1, 60 do
    local f = inPhase(3, { seed = seed, hp = 100000 })
    for _ = 1, 10 do
      local h, m = C.Hero(f), f.units[2]
      local vanish = m.intent.kind == "vanish" and m.intent.tile
      if vanish then marked = marked + 1 end
      local tiles, safe = ns.AI.Reachable(f, h, 4), {}
      for _, t in ipairs(tiles) do
        if not Boss.ChimeHits(f, t.x, t.y) and not (vanish and Boss.VanishHits(m, vanish, t.x, t.y)) then safe[#safe + 1] = t end
      end
      ok(#safe > 0, ("seed %d: nowhere safe from %d,%d"):format(seed, h.x, h.y))
      local t = safe[(seed * 7) % #safe + 1]
      h.moveLeft = 4
      if t.steps > 0 then ok(C.Do(f, { op = "move", x = t.x, y = t.y })) end
      endTurn(f)
    end
  end
  ok(marked > 100, "Vanish and chimes were marked together")
  ns.Balance.monsters.moroes.chime.width = 1
end)
end

test("what his intent shows is what he does, in every phase", function()
  for seed = 1, 15 do
    local f = fight({ seed = seed, hp = 100000 })
    for round = 1, 14 do
      local m = f.units[2]
      if round == 4 then m.hp = 60 elseif round == 9 then m.hp = 30 end
      ns.AI.Refresh(f, {})
      local i = C.Clone(m.intent)
      local events = endTurn(f)
      eq(m.x, i.dest.x); eq(m.y, i.dest.y)
      eq(find(events, "vanish") ~= nil, i.kind == "vanish")
      eq(find(events, "phase") ~= nil, i.kind == "phase")
    end
  end
end)

test("a boss fight replays exactly from its seed and commands", function()
  local function play()
    local f = fight({ seed = "moroes", hp = 1000 })
    for i = 1, 25 do
      if f.phase ~= "player" then break end
      C.Do(f, { op = "use", ability = f.units[2].frozen and "icelance" or "frostbolt", target = 2 })
      C.Do(f, { op = "step", dx = i % 2 == 0 and 1 or -1, dy = 0 })
      C.Do(f, { op = "end" })
    end
    return f
  end
  local a, b = play(), play()
  eq(a.phase, "won"); deepEq(b, a)
end)

test("control types decide what stops an ability; every announced ability says what does", function()
  local f = vanishing()
  local m = f.units[2]
  m.chill = 3
  eq(C.Stopped(m, "vanish"), false, "a slow stops nothing")
  C.Freeze(f, m, {})
  eq(C.Stopped(m, "vanish"), true); eq(C.Stopped(m, "bolt"), false); eq(C.Stopped(m, "phase"), false)
  ns.AI.Refresh(f, {})
  eq(m.intent.cancelled, true)
  ns.EnemyAbilities.vanish.stoppedBy.root = nil -- the rule reads the list, not the freeze
  ns.AI.Refresh(f, {})
  eq(m.intent.kind, "vanish")
  ns.EnemyAbilities.vanish.stoppedBy.root = true
  for _, kind in ipairs({ "attack", "bolt", "raise", "vanish", "phase" }) do ok(ns.EnemyAbilities[kind], kind) end
end)

test("phaseAt sets the HP where each phase begins", function()
  local m = fight().units[2]
  eq(Boss.PhaseHp(m, 2), 60); eq(Boss.PhaseHp(m, 3), 30)
  m.hp = 61; eq(Boss.PhaseDue(m), false)
  m.hp = 60; eq(Boss.PhaseDue(m), true)
end)

test("3-wide lanes cover a band, and a parallel lane leaves a clear line between", function()
  ns.Balance.monsters.moroes.chime.width = 3
  local f = inPhase(3, { seed = 5 })
  for _ = 1, 12 do
    local h, a, b = C.Hero(f), f.chimes[1], f.chimes[2]
    eq(a.half, 1)
    local hx, hy = h.x, h.y
    ok(Boss.ChimeHits(f, hx, hy))
    if a.axis == "row" then ok(Boss.ChimeHits(f, 13 - hx + 1, hy + (hy > 1 and -1 or 1)) or b.axis == "col", "a row band")
    else ok(Boss.ChimeHits(f, hx + (hx > 1 and -1 or 1), 9 - hy + 1) or b.axis == "row", "a column band") end
    if a.axis == b.axis then ok(math.abs(a.at - b.at) > 3, "a clear line between") end
    endTurn(f)
  end
  ns.Balance.monsters.moroes.chime.width = 1
end)
