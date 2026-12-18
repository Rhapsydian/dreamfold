-- The later talents, T3 on (session 25; frost-mage.md, arms-warrior.md), in the fight engine and on
-- their cards.

local wow = require("wow_stub")
wow.install()
local ns = wow.loadAddon()
local C, Turn, State, B, E = ns.Combat, ns.Turn, ns.State, ns.Balance, ns.Economy
local AB, TB = B.abilities, B.talents

-- spec's hero at (4, 6) in a 12x9 arena; enemies as { kind, x, y, tier }, with 500 HP unless hp says.
local function fight(spec, talents, enemies, opts)
  opts = opts or {}
  local list = {}
  for _, e in ipairs(enemies or {}) do list[#list + 1] = { kind = e[1], x = e[2], y = e[3], tier = e[4] } end
  local f = C.New({ arena = { x = 2, y = 2, w = 12, h = 9 }, seed = 11, enemies = list,
    heroes = { { spec = spec, x = 4, y = 6, hp = 500, maxHp = 500, talents = talents, mods = opts.mods } } })
  for _, u in ipairs(f.units) do if u.side == "enemy" then u.hp, u.maxHp = opts.hp or 500, opts.hp or 500 end end
  return f, f.units[1], f.units[2], f.units[3]
end
local function has(events, typ, unit)
  for _, e in ipairs(events or {}) do if e.type == typ and (not unit or e.unit == unit) then return e end end
end
local function use(f, id, target)
  local okU, ev = C.Use(f, nil, id, target)
  ok(okU, id .. ": " .. tostring(ev))
  return ev
end

-- The tiers ---------------------------------------------------------------------

test("every talent on a tier exists, sits on that tier, and has a name, text and icon", function()
  for _, spec in pairs(ns.Specs) do
    for tier, t in ipairs(spec.talents) do
      for _, id in ipairs(t.options) do
        local tal = ns.Talents[id]
        ok(tal, id); eq(tal.tier, tier, id); ok(ns.L.talentNames[id], id)
        local text = ns.TalentsUI.Desc(id)
        ok(#text > 0 and not text:find("%%[%a%d]"), id .. ": " .. text)
        ok(ns.Assets.Get("talent." .. id), id)
      end
      ok(ns.L.talentTier[tier], "tier " .. tier)
    end
  end
end)

test("every pick point names a tier both specs have", function()
  for _, p in ipairs(B.run.talentPicks) do
    for id, spec in pairs(ns.Specs) do ok(spec.talents[p.tier], id .. " tier " .. p.tier) end
  end
end)

test("T3 is due on act 2's second floor, after T2", function()
  local game = State.Load(State.NewRun("t3"))
  game.run.talents = { "iceshards", "coneofcold" }
  game.run.act, game.run.floorIndex = 2, 1
  eq(game:DueTier(), nil)
  game.run.floorIndex = 2
  eq(game:DueTier(), 3)
  game.run.talents[2] = nil
  eq(game:DueTier(), 2, "a missed pick comes first")
  ok(game:PickTalent("icebarrier")); ok(game:PickTalent("fingersoffrost"))
  eq(game:DueTier(), nil)
end)

test("a capstone's upgrade is offered only with its capstone", function()
  local run = State.NewRun("needs")
  local spec = ns.Specs.frost
  local tier = #spec.talents + 1
  spec.talents[tier] = { kind = "modify", options = { "up", "shared" } }
  ns.Talents.up = { id = "up", tier = tier, star = true, needs = "icebarrier" }
  ns.Talents.shared = { id = "shared", tier = tier, star = true }
  run.talents = { "iceshards", "coneofcold" }
  local without = State.TalentOptions(run, tier)
  run.talents[2] = "icebarrier"
  local with = State.TalentOptions(run, tier)
  spec.talents[tier], ns.Talents.up, ns.Talents.shared = nil, nil, nil
  eq(#without, 1); eq(without[1].id, "shared")
  eq(#with, 2); eq(with[1].id, "up")
end)

-- Fingers of Frost --------------------------------------------------------------

test("Fingers of Frost: the 3rd Chill gives the next Ice Lance a Shatter on a target that isn't Frozen", function()
  local f, h, a, b = fight("frost", { "fingersoffrost" }, { { "brute", 7, 6, "boss" }, { "brute", 7, 8 } })
  local ev = {}
  C.AddChill(f, a, 2, ev, h)
  eq(h.fingers, 2); eq(h.fingersReady, nil)
  C.AddChill(f, a, 1, ev, h)
  ok(has(ev, "fingers")); eq(h.fingersReady, true); eq(h.fingers, 0); eq(a.frozen, false)
  local lance = use(f, "icelance", 3)
  ok(has(lance, "shatter").fingers)
  eq(b.hp, 500 - AB.icelance.damage * AB.icelance.shatter); eq(h.fingersReady, nil, "spent")
  h.action = false
  local before = b.hp
  use(f, "icelance", 3)
  eq(b.hp, before - AB.icelance.damage, "the next one is plain")
end)

test("Fingers of Frost: a Frozen target keeps the charge; a waiting charge counts nothing more", function()
  local f, h, a = fight("frost", { "fingersoffrost" }, { { "brute", 7, 6, "boss" } })
  h.fingersReady = true
  C.AddChill(f, a, 2, {}, h)
  eq(h.fingers, nil, "one charge at a time")
  C.Freeze(f, a, {})
  local ev = use(f, "icelance", 2)
  eq(has(ev, "shatter").fingers, nil); eq(a.frozen, false)
  eq(h.fingersReady, true)
end)

test("Fingers of Frost counts your Chill only: none on a Frozen enemy, none of an Echo's, none untalented", function()
  local f, h, a = fight("frost", { "fingersoffrost" }, { { "brute", 7, 6 } })
  C.Freeze(f, a, {})
  C.AddChill(f, a, 1, {}, h); eq(h.fingers, nil)
  C.AddChill(f, h, 1, {}, a); eq(h.fingers, nil); eq(a.fingers, nil)
  local g, gh, ga = fight("frost", {}, { { "brute", 7, 6, "boss" } })
  C.AddChill(g, ga, 3, {}, gh); eq(gh.fingers, nil)
end)

test("Fingers of Frost: Cone of Cold and Frost Nova on a boss feed it; a plain click then casts Ice Lance", function()
  local f, h, a = fight("frost", { "coneofcold", "fingersoffrost" }, { { "brute", 5, 6, "boss" }, { "brute", 6, 6 } })
  eq(C.DefaultCommand(f, 2).ability, "frostbolt")
  use(f, "coneofcold", { x = 5, y = 6 })
  eq(h.fingersReady, true, "2 and 2"); eq(h.fingers, 1, "the one over carries on")
  h.action = false
  eq(a.frozen, false); eq(C.DefaultCommand(f, 2).ability, "icelance")
  local g, gh = fight("frost", { "fingersoffrost" }, { { "brute", 5, 6, "boss" } })
  use(g, "frostnova")
  eq(gh.fingers, B.novaResolveChill)
end)

-- Bloodthrill -------------------------------------------------------------------

test("Bloodthrill: the 3rd time you damage any enemy readies Overpower, without a kill", function()
  local f, h = fight("arms", { "bloodthrill" }, { { "brute", 5, 6 }, { "brute", 5, 7 } })
  use(f, "strike", 2); h.action = false
  use(f, "strike", 3); h.action = false
  eq(h.thrill, 2); eq(h.litUntil, nil)
  local ev = use(f, "strike", 2)
  eq(has(ev, "lit").from, "bloodthrill"); eq(h.thrill, 0)
  use(f, "overpower", 3)
  eq(h.litUntil, nil); eq(h.thrill, 1, "Overpower's own hit counts")
end)

test("Bloodthrill: a bleed's tick counts, and what it readies lasts through your next turn", function()
  local f, h, a = fight("arms", { "rend", "bloodthrill" }, { { "brute", 5, 6 } })
  h.thrill = 1
  use(f, "strike", 2)
  eq(h.thrill, 2)
  local _, ev = Turn.EndTurn(f)
  ok(has(ev, "lit")); ok(C.CanUse(f, nil, "overpower", 2))
end)

test("Bloodthrill: damage you take, and untalented hits, count nothing; a shielded hit counts", function()
  local f, h, a = fight("arms", { "bloodthrill" }, { { "brute", 5, 6 } })
  C.Damage(f, h, 5, {}, { source = a.id }); eq(h.thrill, nil); eq(a.thrill, nil)
  C.AddShield(f, a, 100, "fight")
  use(f, "strike", 2); eq(h.thrill, 1)
  local g, gh = fight("arms", {}, { { "brute", 5, 6 } })
  use(g, "strike", 2); eq(gh.thrill, nil)
end)

-- The trinket talents -----------------------------------------------------------

local function trinket(id, q) return { trinket = { id = id, q = q or 1 } } end

test("Cold Calculation: the trinket's cooldown is 1 shorter, and it chills enemies within 2 tiles", function()
  local f, h, near, far = fight("frost", { "coldcalculation" }, { { "brute", 6, 6 }, { "brute", 7, 6 } }, { mods = trinket("wardingcharm") })
  eq(C.Stat(h, "wardingcharm").cooldown, AB.wardingcharm.cooldown - TB.coldcalculation.cooldown)
  eq(AB.wardingcharm.cooldown, 6, "Balance unchanged")
  use(f, "wardingcharm")
  eq(h.cd.wardingcharm, 5); eq(near.chill, 1); eq(far.chill, 0)
  eq(C.Stat(h, "frostnova").cooldown, AB.frostnova.cooldown, "only the trinket")
end)

test("Cold Calculation: measured from where the Mirror leaves you; a once-a-fight trinket still chills", function()
  local f, h, a, b = fight("frost", { "coldcalculation" }, { { "brute", 8, 6 }, { "brute", 9, 6 } }, { mods = trinket("mirror") })
  use(f, "mirror", 2)
  eq(h.x, 8); eq(b.chill, 1); eq(a.chill, 0, "it's back at (4, 6) now")
  local g, gh, ga = fight("frost", { "coldcalculation" }, { { "brute", 6, 6 } }, { mods = trinket("tidalcharm") })
  eq(C.Stat(gh, "tidalcharm").cooldown, nil)
  use(g, "tidalcharm", 2); eq(ga.chill, 1)
end)

test("Tactical Mastery: 1 turn shorter and 3 Rage, up to the pool", function()
  local f, h = fight("arms", { "tacticalmastery" }, { { "brute", 9, 6 } }, { mods = trinket("wardingcharm", 2) })
  use(f, "wardingcharm")
  eq(h.rage, 3); eq(h.cd.wardingcharm, 5)
  local g, gh = fight("arms", { "tacticalmastery" }, { { "brute", 9, 6 } }, { mods = trinket("diamondflask") })
  gh.rage = 5
  use(g, "diamondflask"); eq(gh.rage, 10)
end)

test("an ability that isn't a trinket sets off neither trinket talent", function()
  local f, h = fight("arms", { "tacticalmastery" }, { { "brute", 8, 6 } })
  use(f, "charge", 2); eq(h.rage, AB.charge.rage)
end)

-- Cards and the YOU row -----------------------------------------------------------

test("a trinket talent's card warns while no trinket is worn, a bagged one included", function()
  local run = State.NewRun("card")
  run.bag = { E.NewItem("mirror", 1) }
  local warn = ns.L.talentNoTrinket
  for _, id in ipairs({ "coldcalculation", "tacticalmastery" }) do
    run.gear.trinket = nil
    ok(ns.TalentsUI.CardText(id, run):find(warn, 1, true), id)
    run.gear.trinket = E.NewItem("wardingcharm", 1)
    ok(not ns.TalentsUI.CardText(id, run):find(warn, 1, true), id)
  end
  run.gear.trinket = nil
  ok(not ns.TalentsUI.CardText("fingersoffrost", run):find(warn, 1, true))
end)

test("YOU: a counting talent shows its number, then lights up", function()
  local f, h, a = fight("frost", { "fingersoffrost" }, { { "brute", 7, 6, "boss" } })
  local function mine()
    for _, st in ipairs(ns.FightPanels.Statuses(f, h)) do if st.id == "fingersoffrost" then return st end end
  end
  eq(mine().dim, true); eq(mine().count, 0)
  C.AddChill(f, a, 2, {}, h)
  eq(mine().count, 2); eq(mine().dim, true)
  C.AddChill(f, a, 1, {}, h)
  eq(mine().dim, false)
end)
