-- Frost's talents T1-T2 in the fight engine (session 12, frost-mage.md): Combat.Stat, Ice
-- Shards, Arctic Reach, Cone of Cold and Ice Barrier.

local wow = require("wow_stub")
wow.install()
local ns = wow.loadAddon()
local C, Turn = ns.Combat, ns.Turn

-- Rules tests use fixed numbers, so tuning Data/Balance.lua never breaks them.
local real = ns.Balance.monsters
local function fixedMonsters()
  ns.Balance.monsters = setmetatable({
    brute   = { hp = 24, damage = 9, move = 3, reach = 1 },
    caster  = { hp = 16, damage = 7, move = 3, range = 6 },
    swarmer = { hp = 8,  damage = 3, move = 4, reach = 1 },
  }, { __index = real })
end
fixedMonsters()
local AB = ns.Balance.abilities

-- A 12x9 arena at (2, 2), the hero at (4, 6) unless opts say otherwise.
local function fight(enemies, talents, opts)
  opts = opts or {}
  local list = {}
  for _, e in ipairs(enemies or {}) do list[#list + 1] = { kind = e[1], x = e[2], y = e[3], tier = e[4] } end
  return C.New({
    arena = { x = 2, y = 2, w = 12, h = 9 }, blocked = opts.blocked, seed = 11,
    heroes = { { spec = "frost", x = opts.hx or 4, y = opts.hy or 6, talents = talents } },
    enemies = list,
  })
end
local function has(events, typ)
  for _, e in ipairs(events) do if e.type == typ then return e end end
end

-- The bar and Stat ----------------------------------------------------------

test("without talents the bar is the starting kit and Stat is Balance itself", function()
  local h = C.Hero(fight({ { "brute", 10, 6 } }))
  eq(#h.abilities, 4); eq(h.abilities[4], "blink")
  eq(C.Stat(h, "frostbolt"), AB.frostbolt)
  local okUse, why = C.Ready(fight({ { "brute", 10, 6 } }), nil, "coneofcold")
  eq(okUse, false); eq(why, "ability", "not learned")
end)

test("a learn talent adds its ability to the end of the bar", function()
  local h = C.Hero(fight({ { "brute", 10, 6 } }, { "iceshards", "coneofcold" }))
  eq(#h.abilities, 5); eq(h.abilities[5], "coneofcold")
  ok(C.Ready(fight({}, { "icebarrier" }), nil, "icebarrier"))
end)

test("Arctic Reach adds 1 range to Frostbolt and Ice Lance only, without touching Balance", function()
  local h = C.Hero(fight({}, { "arcticreach" }))
  eq(C.Stat(h, "frostbolt").range, AB.frostbolt.range + 1)
  eq(C.Stat(h, "icelance").range, AB.icelance.range + 1)
  eq(C.Stat(h, "blink"), AB.blink)
  eq(AB.frostbolt.range, 6, "Balance unchanged")
end)

test("Arctic Reach lets Frostbolt hit a target one tile beyond the base range", function()
  local far = 4 + AB.frostbolt.range + 1
  local plain = fight({ { "caster", far, 6 } })
  eq(select(2, C.CanUse(plain, nil, "frostbolt", 2)), "range")
  ok(C.CanUse(fight({ { "caster", far, 6 } }, { "arcticreach" }), nil, "frostbolt", 2))
end)

-- Ice Shards ------------------------------------------------------------------

test("Ice Shards splashes the weakest enemy beside the target for half damage and +1 Chill", function()
  local f = fight({ { "brute", 8, 6 }, { "brute", 9, 6 }, { "swarmer", 8, 7 } }, { "iceshards" })
  local okUse, ev = C.Use(f, nil, "frostbolt", 2)
  ok(okUse)
  local s = has(ev, "splash")
  eq(s.unit, 4, "the swarmer: least HP"); eq(s.from, 2)
  eq(f.units[4].hp, 8 - math.floor(AB.frostbolt.damage * 0.5 + 0.5))
  eq(f.units[4].chill, 1)
  eq(f.units[3].hp, 24, "the other neighbour untouched")
end)

test("Ice Shards: ties go to the lower id; no neighbour, no splash", function()
  local f = fight({ { "brute", 8, 6 }, { "swarmer", 9, 6 }, { "swarmer", 9, 7 } }, { "iceshards" })
  eq(C.SplashTarget(f, f.units[2]).id, 3)
  local _, ev = C.Use(fight({ { "brute", 8, 6 } }, { "iceshards" }), nil, "frostbolt", 2)
  eq(has(ev, "splash"), nil)
end)

test("Ice Shards still splashes when the bolt kills its target", function()
  local f = fight({ { "swarmer", 8, 6 }, { "brute", 9, 6 } }, { "iceshards" })
  local _, ev = C.Use(f, nil, "frostbolt", 2)
  ok(f.units[2].dead); ok(has(ev, "splash"))
  eq(f.units[3].hp, 24 - math.floor(AB.frostbolt.damage * 0.5 + 0.5))
end)

-- Cone of Cold ----------------------------------------------------------------

test("Cone of Cold aimed east covers 1, then 3, then 3 tiles", function()
  local f = fight({}, { "coneofcold" })
  local tiles = C.AreaTiles(f, C.Hero(f), "coneofcold", { x = 5, y = 6 })
  eq(#tiles, 7)
  local set = {}
  for _, t in ipairs(tiles) do set[t.x .. "," .. t.y] = true end
  for _, k in ipairs({ "5,6", "6,5", "6,6", "6,7", "7,5", "7,6", "7,7" }) do ok(set[k], k) end
end)

test("Cone of Cold aims only at the 4 orthogonal neighbours", function()
  local f = fight({ { "brute", 6, 6 } }, { "coneofcold" })
  eq(select(2, C.CanUse(f, nil, "coneofcold", { x = 5, y = 7 })), "target", "diagonal")
  eq(select(2, C.CanUse(f, nil, "coneofcold", { x = 6, y = 6 })), "target", "too far")
  ok(C.CanUse(f, nil, "coneofcold", { x = 4, y = 5 }), "north, even with nobody there")
end)

test("the cone stops at the arena edge and at props, and needs line of sight", function()
  local edge = fight({}, { "coneofcold" }, { hx = 3, hy = 2 }) -- on the arena's top row
  local n = #C.AreaTiles(edge, C.Hero(edge), "coneofcold", { x = 3, y = 1 }) -- aimed north, out of the arena
  eq(n, 0)
  local f = fight({}, { "coneofcold" }, { blocked = { { 6, 6 } } })
  local set = {}
  for _, t in ipairs(C.AreaTiles(f, C.Hero(f), "coneofcold", { x = 5, y = 6 })) do set[t.x .. "," .. t.y] = true end
  ok(not set["6,6"], "a prop"); ok(not set["7,6"], "behind the prop: out of sight")
end)

test("Cone of Cold damages and Chills every enemy in it (2 Chill freezes a normal one), and goes on cooldown", function()
  local f = fight({ { "brute", 5, 6 }, { "swarmer", 6, 7 }, { "caster", 7, 5 }, { "caster", 9, 6 } },
    { "coneofcold" })
  local okUse, ev = C.Use(f, nil, "coneofcold", { x = 5, y = 6 })
  ok(okUse)
  eq(f.units[2].hp, 24 - AB.coneofcold.damage)
  eq(AB.coneofcold.chill >= ns.Balance.freezeAt, true); ok(f.units[2].frozen, "frozen by the cone's Chill")
  eq(f.units[3].hp, 8 - AB.coneofcold.damage)
  eq(f.units[4].hp, 16 - AB.coneofcold.damage)
  eq(f.units[5].hp, 16, "depth 5: outside"); ok(has(ev, "damage"))
  eq(C.Hero(f).cd.coneofcold, AB.coneofcold.cooldown); eq(C.Hero(f).action, true)
end)

test("the cone hits a 2x2 unit once", function()
  local f = C.New({ arena = { x = 2, y = 2, w = 12, h = 9 }, seed = 3,
    heroes = { { spec = "frost", x = 4, y = 6, talents = { "coneofcold" } } },
    enemies = { { kind = "brute", x = 6, y = 6 } } })
  -- Make the brute 2x2 in place: covers (6..7, 6..7), four cone tiles.
  f.units[2].size = 2
  local list = C.AreaVictims(f, C.Hero(f), "coneofcold", { x = 5, y = 6 })
  eq(#list, 1)
end)

-- Ice Barrier -----------------------------------------------------------------

test("Ice Barrier is an Instant shield that lasts until your next turn (D156)", function()
  local f = fight({ { "brute", 5, 6 } }, { "icebarrier" })
  local h = C.Hero(f)
  local okUse, ev = C.Use(f, nil, "icebarrier")
  ok(okUse); eq(h.shield, AB.icebarrier.shield); eq(h.instant, true); eq(h.action, false)
  eq(has(ev, "shield").amount, AB.icebarrier.shield)
  eq(select(2, C.CanUse(f, nil, "blink", { x = 4, y = 8 })), "slot", "shares the Instant with Blink")
  local _, ev2 = Turn.EndTurn(f) -- the brute hits for 9: all absorbed; the rest fades as your turn begins
  eq(h.hp, 60); eq(h.shield, 0); ok(has(ev2, "shieldLost"), "what's left is lost")
  eq(h.cd.icebarrier, AB.icebarrier.cooldown - 1)
end)

-- The Echo copies Cone of Cold ------------------------------------------------

-- An Echo at (10, 6) east of the hero, with a brute far off so the fight goes on.
local function echoFight()
  ns.Balance.monsters = real
  local f = fight({ { "echo", 10, 6 }, { "brute", 13, 10 } }, { "coneofcold" })
  ok(C.Use(f, nil, "coneofcold", { x = 5, y = 6 })) -- nobody in it; the Echo copies it next round
  Turn.EndTurn(f)
  fixedMonsters()
  return f, C.Hero(f), f.units[2]
end
local function covers(tiles, x, y)
  for _, t in ipairs(tiles) do if t.x == x and t.y == y then return true end end
end

test("an Echo's copied Cone picks a reachable spot and 7 tiles covering you, fewest steps first", function()
  local f, h, e = echoFight()
  eq(e.lock.ability, "coneofcold")
  eq(e.intent.kind, "area"); eq(e.intent.mimic, "coneofcold")
  ok(covers(e.intent.tiles, h.x, h.y), "the cone covers you")
  local d = math.max(math.abs(e.intent.dest.x - h.x), math.abs(e.intent.dest.y - h.y))
  ok(d <= 3, "it stands within the cone's depth of you")
  eq(#e.intent.path, C.Dist(e.x, e.y, e.intent.dest.x, e.intent.dest.y), "it walks the fewest steps")
end)

test("the copied Cone strikes the marked tiles for half damage and its Chill", function()
  local f, h, e = echoFight()
  local hp, dest = h.hp, e.intent.dest
  ok(dest.x ~= e.x or dest.y ~= e.y, "it has to walk (a fair test of the fizzle rule too)")
  ns.Balance.monsters = real
  Turn.EndTurn(f) -- stand still
  fixedMonsters()
  eq(hp - h.hp, ns.AI.MimicDamage(e, "coneofcold")); eq(h.chill, AB.coneofcold.chill)
  eq(e.x, dest.x); eq(e.y, dest.y)
end)

test("stepping off the marked tiles doesn't dodge the copied Cone: it follows you", function()
  local f, h, e = echoFight()
  local tiles = e.intent.tiles
  local hp = h.hp
  -- Find a reachable tile outside the cone.
  local dest
  for _, t in ipairs(ns.AI.Reachable(f, h, h.moveLeft)) do
    if t.steps > 0 and not covers(tiles, t.x, t.y) then dest = t; break end
  end
  ok(dest, "somewhere to step")
  ok(C.MoveTo(f, nil, dest.x, dest.y))
  local short = e.intent.short
  ok(covers(e.intent.tiles, h.x, h.y) or short, "the cone follows you (D166)")
  ns.Balance.monsters = real
  Turn.EndTurn(f)
  fixedMonsters()
  if not short then ok(h.hp < hp, "and lands") end
end)

test("a rooted Echo still casts the copied Cone from where it stands, aimed at you", function()
  local f, h, e = echoFight()
  ns.Balance.monsters = real
  C.Freeze(f, e, {})
  ns.AI.Refresh(f, {})
  eq(e.intent.kind, "area", "a root stops the walk, not the cast")
  eq(e.intent.dest.x, e.x); eq(e.intent.dest.y, e.y)
  eq(e.intent.aim.x, e.x - 1, "aimed west, at you"); eq(e.intent.short, true)
  local hp = h.hp
  Turn.EndTurn(f)
  fixedMonsters()
  eq(h.hp, hp, "out of its reach from there")
end)

test("an Echo with no spot covering you still casts, as close as it gets, aimed your way", function()
  ns.Balance.monsters = real
  local f = fight({ { "echo", 13, 6 }, { "brute", 13, 10 } }, { "coneofcold" }, { hx = 3, hy = 6 })
  ok(C.Use(f, nil, "coneofcold", { x = 4, y = 6 }))
  Turn.EndTurn(f)
  local e = f.units[2]
  e.x, e.y = 13, 6; ns.AI.Announce(f, {})
  eq(e.intent.kind, "area"); eq(e.intent.short, true)
  ok(e.intent.dest.x < 13, "it closes in"); eq(e.intent.aim.x, e.intent.dest.x - 1, "aimed at you")
  fixedMonsters()
end)

-- Data-driven: a new ability needs no engine or Echo code ------------------------

test("a made-up area ability defined only in data works for the hero and the Echo", function()
  ns.Balance.monsters = real
  ns.Abilities.frostring = { id = "frostring", slot = "action", target = "self", frost = true,
                             delivery = "area", shape = "around", effects = { "damage", "chill" } }
  ns.Balance.abilities.frostring = { damage = 6, chill = 1, cooldown = 2 }
  local f = C.New({ arena = { x = 2, y = 2, w = 12, h = 9 }, seed = 3,
    heroes = { { spec = "frost", x = 4, y = 6 } },
    enemies = { { kind = "brute", x = 5, y = 6 }, { kind = "echo", x = 8, y = 6 } } })
  local h = C.Hero(f)
  h.abilities[#h.abilities + 1] = "frostring"
  local okUse = C.Use(f, nil, "frostring")
  ok(okUse); eq(f.units[2].chill, 1); eq(f.units[2].hp, ns.Balance.monsters.brute.hp - 6)
  Turn.EndTurn(f)
  local e = f.units[3]
  e.x, e.y = 8, 6; ns.AI.Announce(f, {})
  local kind, mimic, dmg, covered = e.intent.kind, e.intent.mimic, e.intent.damage, covers(e.intent.tiles, h.x, h.y)
  ns.Abilities.frostring, ns.Balance.abilities.frostring = nil, nil
  fixedMonsters()
  eq(kind, "area"); eq(mimic, "frostring"); eq(dmg, 3); ok(covered, "it reaches a spot whose ring covers you")
end)

test("an ability with an unknown delivery is copied as a bolt; self and move are not copied", function()
  eq(ns.AI.EchoDelivery("frostbolt"), "bolt")
  eq(ns.AI.EchoDelivery("frostnova"), "area")
  eq(ns.AI.EchoDelivery("icebarrier"), nil)
  eq(ns.AI.EchoDelivery("blink"), nil)
  ns.Abilities.oddity = { id = "oddity", slot = "action", target = "enemy", delivery = "beam", effects = { "damage" } }
  eq(ns.AI.EchoDelivery("oddity"), "bolt")
  ns.Abilities.oddity = nil
end)

-- Effects ---------------------------------------------------------------------

test("damage Shatters a Frozen enemy, never a hero; freeze gives Resolve tiers Chill instead", function()
  local f = fight({ { "brute", 6, 6 }, { "brute", 8, 8, "elite" } })
  local h, b, el = C.Hero(f), f.units[2], f.units[3]
  C.Freeze(f, b, {})
  local ev = {}
  C.ApplyEffects(f, h, b, "icelance", AB.icelance, ev)
  eq(b.hp, 24 - AB.icelance.damage * AB.icelance.shatter); ok(not b.frozen)
  C.Freeze(f, h, {})
  local hp = h.hp
  C.ApplyEffects(f, b, h, "icelance", AB.icelance, {}, { share = 0.5 })
  eq(hp - h.hp, math.floor(AB.icelance.damage * 0.5 + 0.5)); ok(h.frozen, "no Shatter on a hero")
  C.ApplyEffects(f, h, el, "frostnova", AB.frostnova, {})
  ok(not el.frozen); eq(el.chill, ns.Balance.novaResolveChill)
end)

-- Replays with talents --------------------------------------------------------

test("a fight with talents replays from its seed and command log", function()
  local function new()
    return C.New({ arena = { x = 2, y = 2, w = 12, h = 9 }, seed = 5,
      heroes = { { spec = "frost", x = 4, y = 6, talents = { "iceshards", "coneofcold" } } },
      enemies = { { kind = "brute", x = 8, y = 6 }, { kind = "swarmer", x = 9, y = 6 }, { kind = "caster", x = 12, y = 4 } } })
  end
  local log = {
    { op = "use", ability = "frostbolt", target = 2 }, { op = "end" },
    { op = "use", ability = "coneofcold", target = { x = 5, y = 6 } }, { op = "step", dx = -1, dy = 0 }, { op = "end" },
    { op = "use", ability = "frostbolt", target = 4 }, { op = "end" },
  }
  local a, b = new(), new()
  for _, cmd in ipairs(log) do C.Do(a, cmd) end
  for _, cmd in ipairs(log) do C.Do(b, cmd) end
  for i, u in ipairs(a.units) do eq(u.hp, b.units[i].hp, "unit " .. i) end
  eq(a.round, b.round)
end)

-- Picks in the run (CP2) ----------------------------------------------------------

local State = ns.State

local function takeExit(game)
  game.run.cleared[2], game.run.cleared[3] = true, true
  local e = game.floor.exit
  game.run.player = { x = e.x - 1, y = e.y }
  local _, ev = game:Step(1, 0)
  return ev
end

test("T1 is due after floor 1: the exit says so, and you can't walk until you pick", function()
  local game = State.Load(State.NewRun("picks"))
  eq(game:DueTier(), nil, "nothing due on floor 1")
  local ev = takeExit(game)
  eq(game.run.floorIndex, 2); eq(has(ev, "talentDue").tier, 1); eq(game:DueTier(), 1)
  local p = game.run.player
  local moved = false
  for _, d in ipairs({ { 1, 0 }, { -1, 0 }, { 0, 1 }, { 0, -1 } }) do moved = moved or game:Step(d[1], d[2]) end
  ok(not moved, "walking waits for the pick")
  eq(game.run.player.x, p.x)
  game.run.hp = 1
  ok(game:CanEat() and game:CanConjure(), "rations and Conjure still work while you choose")
end)

test("a tier offers its star talents; locked, wrong-tier and unknown picks are refused", function()
  local game = State.Load(State.NewRun("picks"))
  takeExit(game)
  local opts = State.TalentOptions(game.run, 1)
  eq(#opts, 3); eq(opts[1].id, "iceshards"); eq(opts[1].available, true)
  eq(opts[2].available, true); eq(opts[3].id, "winterschill"); eq(opts[3].available, false)
  eq(select(2, game:PickTalent("winterschill")), "option")
  eq(select(2, game:PickTalent("coneofcold")), "option", "T2's, not due")
  eq(select(2, game:PickTalent("nonsense")), "option")
  local okPick, ev = game:PickTalent("iceshards")
  ok(okPick); eq(ev[1].type, "talentPicked"); eq(ev[1].tier, 1)
  eq(game.run.talents[1], "iceshards"); eq(game:DueTier(), nil)
  eq(select(2, game:PickTalent("arcticreach")), "none", "nothing due now")
end)

test("T2 is due on act 1's third floor (D244); the rest site and act 2's start have no pick", function()
  local game = State.Load(State.NewRun("picks"))
  game.run.talents[1] = "arcticreach"
  game.run.floorIndex = 2
  game:enterFloor(true)
  eq(game:DueTier(), nil)
  local ev = takeExit(game)
  eq(game.run.floorIndex, 3); eq(has(ev, "talentDue").tier, 2); eq(game:DueTier(), 2)
  eq(game:Step(1, 0), false, "the pick comes first")
  ok(game:PickTalent("icebarrier")); eq(game:DueTier(), nil)
  ev = takeExit(game)
  eq(game.run.stage, "rest"); eq(has(ev, "talentDue"), nil); eq(game:DueTier(), nil)
  ok(game:RestChoice("rest")); eq(game.run.stage, "bossDoor")
  ok(game:EnterBoss())
  game.run.stage = "actDone" -- the Heart fell (test_bossrun.lua plays it)
  eq(game:DueTier(), nil, "not while the act is ending")
  local okNext, next = game:NextAct()
  ok(okNext); eq(has(next, "talentDue"), nil); eq(game:DueTier(), nil)
end)

test("fights get the run's talents in tier order, without passed-over tiers", function()
  local run = State.NewRun("picks")
  run.talents = { [1] = "iceshards", [2] = "coneofcold" }
  local list = State.TalentList(run)
  eq(#list, 2); eq(list[1], "iceshards"); eq(list[2], "coneofcold")
  run.talents = { [1] = State.NO_TALENT, [2] = "icebarrier" }
  list = State.TalentList(run)
  eq(#list, 1); eq(list[1], "icebarrier")
  local game = State.Load(State.NewRun("picks"))
  game.realFights = true
  game.run.talents = { [1] = "arcticreach" }
  game:StartFight(2)
  local h = C.Hero(game:Fight())
  eq(h.talents[1], "arcticreach"); eq(C.Stat(h, "frostbolt").range, AB.frostbolt.range + 2, "the starting Staff")
  game.run.gear.weapon.base = "dagger"
  h = C.Hero(game:StartFight(2))
  eq(C.Stat(h, "frostbolt").range, AB.frostbolt.range + 1)
end)

test("no picks mid-fight, and none for the dead", function()
  local game = State.Load(State.NewRun("picks"))
  takeExit(game)
  game.realFights = true
  game:StartFight(2)
  eq(select(2, game:PickTalent("iceshards")), "busy")
  game.run.fight = nil; game.run.dead = true
  eq(game:DueTier(), nil)
end)

test("a save from before talents gets its due picks; picks survive a reload", function()
  local run = { seed = "old", floorIndex = 3, explored = {}, cleared = {}, spec = "frost", hp = 40,
                rations = {}, conjured = false, camped = false, shield = 0, stage = "floor" }
  local game = State.Load(run)
  eq(game:DueTier(), 1)
  ok(game:PickTalent("arcticreach"))
  eq(game:DueTier(), 2, "then the next one it's owed"); ok(game:PickTalent("icebarrier"))
  local saved = C.Clone(game.run) -- what SavedVariables keeps: plain data
  local again = State.Load(saved)
  eq(again.run.talents[1], "arcticreach"); eq(again:DueTier(), nil)
end)

test("Cone of Cold can't be aimed where it would strike nothing", function()

  local f = C.New({ kind = "normal", seed = "aimwall", arena = { x = 1, y = 1, w = 6, h = 6 },
    heroes = { { spec = "frost", x = 1, y = 3, hp = 60, maxHp = 60, talents = { "coneofcold" } } },
    enemies = { { kind = "brute", x = 4, y = 3 } } })
  eq(#C.AreaTiles(f, C.Hero(f), "coneofcold", { x = 0, y = 3 }), 0, "out of the room")
  eq(select(2, C.CanUse(f, nil, "coneofcold", { x = 0, y = 3 })), "target")
  ok(C.CanUse(f, nil, "coneofcold", { x = 2, y = 3 }), "into the room is fine")
end)
