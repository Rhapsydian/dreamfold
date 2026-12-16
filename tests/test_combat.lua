-- The fight engine's rules core (Game/Combat.lua, Game/Turn.lua): M3 CP1.
-- Enemies here are targets only; their AI arrives in CP2.

local wow = require("wow_stub")
local ns = wow.loadFiles({}, "Core/RNG.lua", "Data/Balance.lua", "Data/Specs/FrostMage.lua", "Data/Monsters.lua",
  "Game/MapGen.lua", "Game/Pathfinding.lua", "Game/FOV.lua", "Game/Combat.lua", "Game/Turn.lua")
local C, Turn = ns.Combat, ns.Turn

-- Rules tests use fixed numbers, so tuning Data/Balance.lua never breaks them.
ns.Balance.monsters = {
  brute   = { hp = 24, damage = 9, move = 3, reach = 1 },
  caster  = { hp = 16, damage = 7, move = 3, range = 6 },
  swarmer = { hp = 8,  damage = 3, move = 4, reach = 1 },
}

-- A 10x8 arena at (2, 2) with the hero at (3, 5); enemies as { kind, x, y, tier }.
local function fight(enemies, opts)
  opts = opts or {}
  local list = {}
  for _, e in ipairs(enemies or {}) do list[#list + 1] = { kind = e[1], x = e[2], y = e[3], tier = e[4] } end
  return C.New({
    arena = { x = 2, y = 2, w = 10, h = 8 }, blocked = opts.blocked, seed = 7, surprised = opts.surprised,
    heroes = { { spec = "frost", x = opts.hx or 3, y = opts.hy or 5, hp = opts.hp } },
    enemies = list,
  })
end

local function hero(f) return C.Hero(f) end
local function has(events, typ)
  for _, e in ipairs(events) do if e.type == typ then return e end end
end

-- Starting state -------------------------------------------------------------

test("a new fight: round 1, your phase, full Mana, fresh slots, a ceiling at your HP", function()
  local f = fight({ { "brute", 9, 5 } }, { hp = 48 })
  local h = hero(f)
  eq(f.round, 1); eq(f.phase, "player")
  eq(h.mana, 10); eq(h.maxMana, 10); eq(h.moveLeft, 4); eq(h.action, false); eq(h.instant, false)
  eq(h.hp, 48); eq(h.maxHp, 60); eq(h.ceiling, 48)
end)

-- Move (D80, D72) -----------------------------------------------------------

test("D80: Move is a 4-tile budget split around the Action", function()
  local f = fight({ { "brute", 11, 5 } })
  ok(C.MoveTo(f, nil, 5, 5), "first piece")
  eq(hero(f).moveLeft, 2)
  ok(C.Use(f, nil, "frostnova"), "the Action in between (free of Move, D86)")
  ok(C.MoveTo(f, nil, 6, 6), "second piece")
  eq(hero(f).moveLeft, 1)
  local okFar, why = C.MoveTo(f, nil, 8, 6)
  ok(not okFar); eq(why, "far")
end)

test("D72: undo covers only the steps since the last Action or Instant", function()
  local f = fight({ { "brute", 11, 5 } })
  C.MoveTo(f, nil, 4, 5); C.MoveTo(f, nil, 5, 5)
  ok(C.UndoMove(f), "undo both pieces")
  eq(hero(f).x, 3); eq(hero(f).moveLeft, 4)
  C.MoveTo(f, nil, 5, 5)
  C.Use(f, nil, "frostnova")
  local okUndo, why = C.UndoMove(f)
  ok(not okUndo); eq(why, "nothing")
  C.MoveTo(f, nil, 6, 5)
  ok(C.UndoMove(f)); eq(hero(f).x, 5); eq(hero(f).moveLeft, 2)
end)

test("movement can't pass through units, props or the arena edge", function()
  local f = fight({ { "brute", 4, 5 } }, { blocked = { { 4, 4 }, { 4, 6 } } })
  -- Boxed in on the right: the brute at (4,5) and props at (4,4), (4,6).
  eq(#C.PathFor(f, hero(f), 5, 5), 6, "the way round the props, corners and all (D109)")
  local okMove, why = C.MoveTo(f, nil, 5, 5)
  ok(not okMove); eq(why, "far")
  f = fight({}, { hx = 2, hy = 2 })
  okMove, why = C.MoveTo(f, nil, 1, 1)
  ok(not okMove); eq(why, "blocked")
  okMove, why = C.Step(f, nil, -1, 0)
  ok(not okMove); eq(why, "blocked")
end)

test("no corner clipping past a prop or the void, for you or an enemy (D109)", function()
  local f = fight({}, { blocked = { { 4, 5 } } })
  ok(not C.Step(f, nil, 1, -1), "one prop beside the diagonal is enough")
  eq(#C.PathFor(f, hero(f), 4, 4), 2, "the path goes around")
  local g = fight({ { "brute", 8, 5 } })
  g.void[C.Key(7, 5)] = true
  ok(not C.Step(g, 2, -1, -1), "enemies aren't yours to move")
  eq(#C.PathFor(g, g.units[2], 7, 4), 2, "an enemy walks around the void too")
end)

test("units never clip a corner: you can slip diagonally between two enemies (D109)", function()
  local f = fight({ { "brute", 4, 5 }, { "brute", 3, 4 } })
  ok(C.Step(f, nil, 1, -1))
  eq(hero(f).x, 4); eq(hero(f).y, 4)
end)

-- Slots, Mana, range and sight ----------------------------------------------

test("Frostbolt: 8 damage, +1 Chill, and the Action slot is spent", function()
  local f = fight({ { "brute", 8, 5 } })
  local okUse, ev = C.Use(f, nil, "frostbolt", 2)
  ok(okUse)
  local b = f.units[2]
  eq(b.hp, 16); eq(b.chill, 1)
  ok(has(ev, "damage") and has(ev, "chill"))
  local again, why = C.Use(f, nil, "icelance", 2)
  ok(not again); eq(why, "slot")
  ok(C.Use(f, nil, "blink", { x = 3, y = 8 }), "the Instant is still free")
end)

test("range and line of sight gate targeted abilities", function()
  local f = fight({ { "brute", 10, 5 } })
  local okUse, why = C.Use(f, nil, "frostbolt", 2)
  ok(not okUse); eq(why, "range")
  f = fight({ { "brute", 7, 5 } }, { blocked = { { 5, 5 } } })
  okUse, why = C.Use(f, nil, "frostbolt", 2)
  ok(not okUse); eq(why, "los")
end)

-- The rules with round numbers of their own, whatever Frost's are (D198; test_mana.lua).
local function withMana(fn)
  local hs, ab = ns.Balance.heroes.frost, ns.Balance.abilities
  local mana, regen, bolt, nova = hs.mana, hs.regen, ab.frostbolt.cost, ab.frostnova.cost
  hs.mana, hs.regen, ab.frostbolt.cost, ab.frostnova.cost = 100, 5, 10, 20
  local okRun, err = pcall(fn)
  hs.mana, hs.regen, ab.frostbolt.cost, ab.frostnova.cost = mana, regen, bolt, nova
  if not okRun then error(err, 0) end
end

test("a spec with Mana: not enough refuses the ability", function() withMana(function()
  local f = fight({ { "brute", 8, 5 } })
  hero(f).mana = 9
  local okUse, why = C.Use(f, nil, "frostbolt", 2)
  ok(not okUse); eq(why, "mana")
end) end)

-- Cast-time Move cost (D86) ----------------------------------------------------

test("Frostbolt costs 2 Move to cast; Ice Lance, Nova and Blink cost none", function()
  local f = fight({ { "brute", 8, 5 } })
  ok(C.Use(f, nil, "frostbolt", 2))
  eq(hero(f).moveLeft, 2)
  ok(C.Use(f, nil, "blink", { x = 3, y = 8 }))
  eq(hero(f).moveLeft, 2, "Blink is free")
  f = fight({ { "brute", 8, 5 } })
  f.units[2].frozen = true
  ok(C.Use(f, nil, "icelance", 2))
  eq(hero(f).moveLeft, 4, "Ice Lance is free")
end)

test("with less Move left than the cost, Frostbolt is refused with \"move\"", function()
  local f = fight({ { "brute", 9, 5 } })
  ok(C.MoveTo(f, nil, 6, 5)) -- 3 steps: 1 Move left
  local okUse, why = C.Use(f, nil, "frostbolt", 2)
  ok(not okUse); eq(why, "move")
  eq(hero(f).moveLeft, 1, "nothing spent")
  local okR, whyR = C.Ready(f, nil, "frostbolt")
  ok(not okR); eq(whyR, "move")
end)

test("a cast locks in the steps before it, and its Move cost can't be undone", function()
  local f = fight({ { "brute", 9, 5 } })
  ok(C.MoveTo(f, nil, 4, 5))
  ok(C.Use(f, nil, "frostbolt", 2))
  eq(hero(f).moveLeft, 1)
  local okU, why = C.UndoMove(f)
  ok(not okU); eq(why, "nothing")
  ok(C.MoveTo(f, nil, 4, 6), "the Move left still walks")
  eq(hero(f).moveLeft, 0)
end)

test("a spec with Mana regenerates it each round, capped at the maximum", function() withMana(function()
  local f = fight({ { "brute", 11, 9 } })
  C.Use(f, nil, "frostnova") -- nothing adjacent; still costs 20
  eq(hero(f).mana, 80)
  Turn.EndTurn(f); eq(hero(f).mana, 85)
  hero(f).mana = 98
  Turn.EndTurn(f); eq(hero(f).mana, 100)
end) end)

-- Chill, Frozen, Shatter (D27) ------------------------------------------------

test("each Chill stack is -1 Move; 2 stacks freeze and clear", function()
  local f = fight({ { "brute", 8, 5 } })
  local b = f.units[2]
  eq(C.MoveOf(b), 3)
  C.AddChill(f, b, 1, {}); eq(C.MoveOf(b), 2)
  local ev = {}
  C.AddChill(f, b, 1, ev)
  ok(b.frozen); eq(b.chill, 0); eq(C.MoveOf(b), 0)
  ok(has(ev, "frozen"))
end)

test("Ice Lance Shatters a Frozen target for x4 and consumes Frozen", function()
  local f = fight({ { "brute", 8, 5 }, { "brute", 8, 7 } })
  C.Freeze(f, f.units[2], {})
  local _, ev = C.Use(f, nil, "icelance", 2)
  eq(f.units[2].hp, 24 - 16); ok(not f.units[2].frozen)
  ok(has(ev, "shatter"))
  Turn.EndTurn(f)
  C.Use(f, nil, "icelance", 3)
  eq(f.units[3].hp, 20, "no Shatter without Frozen")
end)

test("Frozen lasts through your next turn, then thaws as the enemy phase begins", function()
  local f = fight({ { "brute", 8, 5 } })
  C.Freeze(f, f.units[2], {})
  local _, ev = Turn.EndTurn(f)
  ok(f.units[2].frozen, "still Frozen on your next turn"); ok(not has(ev, "thaw"))
  local _, ev2 = Turn.EndTurn(f)
  ok(not f.units[2].frozen); ok(has(ev2, "thaw"))
end)

test("Frost Nova then Ice Lance next turn Shatters", function()
  local f = fight({ { "swarmer", 4, 5 } })
  f.units[2].hp = 30
  ok(C.Use(f, nil, "frostnova"))
  Turn.EndTurn(f)
  local _, ev = C.Use(f, nil, "icelance", 2)
  ok(has(ev, "shatter")); eq(f.units[2].hp, 30 - 3 - 16)
end)

test("Frost Nova freezes adjacent enemies, 3 damage, cooldown 4 turns", function()
  local f = fight({ { "swarmer", 4, 5 }, { "swarmer", 4, 6 }, { "swarmer", 6, 5 } })
  ok(C.Use(f, nil, "frostnova"))
  ok(f.units[2].frozen and f.units[3].frozen, "adjacent frozen")
  eq(f.units[2].hp, 5)
  ok(not f.units[4].frozen, "2 tiles away untouched"); eq(f.units[4].hp, 8)
  for round = 2, 4 do
    Turn.EndTurn(f)
    local okUse, why = C.Use(f, nil, "frostnova")
    ok(not okUse, "round " .. round); eq(why, "cooldown")
  end
  Turn.EndTurn(f)
  ok(C.Use(f, nil, "frostnova"), "usable again in round 5")
end)

test("Blink: a free tile within 4 and in sight; Instant slot, cooldown 3", function()
  local f = fight({ { "brute", 7, 5 } })
  local okUse, why = C.Use(f, nil, "blink", { x = 7, y = 5 })
  ok(not okUse); eq(why, "target")
  okUse, why = C.Use(f, nil, "blink", { x = 8, y = 5 })
  ok(not okUse); eq(why, "range")
  ok(C.Use(f, nil, "blink", { x = 6, y = 8 }))
  local h = hero(f)
  eq(h.x, 6); eq(h.y, 8); eq(h.instant, true); eq(h.action, false)
  Turn.EndTurn(f); Turn.EndTurn(f)
  okUse, why = C.Use(f, nil, "blink", { x = 6, y = 6 })
  ok(not okUse); eq(why, "cooldown")
  Turn.EndTurn(f)
  ok(C.Use(f, nil, "blink", { x = 6, y = 6 }))
end)

test("the hero's own Chill threshold stays at 3", function()
  local f = fight({ { "brute", 8, 5 } })
  local h = hero(f)
  C.AddChill(f, h, 2, {}); ok(not h.frozen); eq(h.chill, 2)
  C.AddChill(f, h, 1, {}); ok(h.frozen)
end)

-- Resolve (D53) ------------------------------------------------------------

test("Resolve: an elite freezes at 3 Chill, then 4; Nova gives it +2 Chill", function()
  local f = fight({ { "brute", 4, 5, "elite" } })
  local e = f.units[2]
  eq(C.FreezeAt(e), 3)
  C.Use(f, nil, "frostnova")
  ok(not e.frozen); eq(e.chill, 2)
  C.AddChill(f, e, 1, {})
  ok(e.frozen); eq(C.FreezeAt(e), 4, "each freeze adds a pip")
end)

-- Summoned enemies fall with the real ones (D115) -----------------------------

test("a Necromancer's skeletons crumble when it dies; other enemies stay", function()
  local f = fight({ { "brute", 8, 5 }, { "brute", 8, 8 } })
  local s = C.AddEnemy(f, { kind = "swarmer", x = 6, y = 6, summoned = true, raisedBy = 2 })
  local echo = C.AddEnemy(f, { kind = "swarmer", x = 6, y = 8, summoned = true })
  local ev = {}
  C.Damage(f, f.units[2], 99, ev)
  ok(s.dead, "its skeleton falls"); ok(not echo.dead, "an echo stays while a real enemy lives")
  eq(f.phase, "player")
  local crumbled
  for _, e in ipairs(ev) do if e.type == "death" and e.crumble then crumbled = e.unit end end
  eq(crumbled, s.id)
end)

test("the fight is won once only summoned enemies are left", function()
  local f = fight({ { "brute", 8, 5 } })
  local echo = C.AddEnemy(f, { kind = "swarmer", x = 6, y = 8, summoned = true })
  C.Damage(f, echo, 99, {}); eq(f.phase, "player", "killing an echo decides nothing")
  echo = C.AddEnemy(f, { kind = "swarmer", x = 6, y = 8, summoned = true })
  C.Damage(f, f.units[2], 99, {})
  ok(echo.dead); eq(f.phase, "won")
end)

-- Damage, death, the end of a fight -------------------------------------------

test("armor is a flat reduction", function()
  local f = fight({ { "brute", 8, 5 } })
  f.units[2].armor = 3
  C.Use(f, nil, "frostbolt", 2)
  eq(f.units[2].hp, 19)
end)

test("killing the last enemy wins the fight and stops commands", function()
  local f = fight({ { "swarmer", 8, 5 } })
  local _, ev = C.Use(f, nil, "frostbolt", 2)
  ok(f.units[2].dead); ok(has(ev, "death")); ok(has(ev, "won"))
  eq(f.phase, "won")
  local okMove, why = C.MoveTo(f, nil, 4, 5)
  ok(not okMove); eq(why, "phase")
  ok(not Turn.EndTurn(f))
end)

test("the hero dying loses the fight", function()
  local f = fight({ { "brute", 8, 5 } })
  local ev = {}
  C.Damage(f, hero(f), 100, ev)
  eq(f.phase, "lost"); ok(has(ev, "lost")); eq(hero(f).hp, 0)
end)

test("D54: ability heals stop at the fight's ceiling", function()
  local f = fight({ { "brute", 8, 5 } }, { hp = 40 })
  local h = hero(f)
  C.Damage(f, h, 15, {})
  eq(C.Heal(f, h, 30, {}), 15); eq(h.hp, 40)
end)

test("Surprised enemies skip their first phase (D51)", function()
  local f = fight({ { "brute", 8, 5 } }, { surprised = true })
  local _, ev = Turn.EndTurn(f)
  ok(has(ev, "surprised")); ok(not f.surprised); eq(f.round, 2)
end)

test("a fight is plain data: a clone is deep and independent", function()
  local f = fight({ { "brute", 8, 5 } })
  local c = C.Clone(f)
  C.Use(c, nil, "frostbolt", 2)
  eq(f.units[2].hp, 24); eq(c.units[2].hp, 16)
  local function plain(t)
    for k, v in pairs(t) do
      ok(type(v) ~= "function" and type(k) ~= "function", "no functions")
      if type(v) == "table" then ok(getmetatable(v) == nil, "no metatables"); plain(v) end
    end
  end
  plain(f)
end)
