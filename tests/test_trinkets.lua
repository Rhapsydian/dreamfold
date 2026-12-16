-- Trinkets (D204), stun and Stagger (D214): session 22's second checkpoint.

local wow = require("wow_stub")
wow.install()
local ns = wow.loadAddon()
local C, State, B, E, AI = ns.Combat, ns.State, ns.Balance, ns.Economy, ns.AI
local AB = B.abilities

local function has(events, typ, unit)
  for _, e in ipairs(events or {}) do if e.type == typ and (not unit or e.unit == unit) then return e end end
end

-- A fight in a 12x9 arena, the hero at (4, 6) wearing this trinket.
local function fight(enemies, trinket, q)
  local run = State.NewRun("trinkets")
  run.gear.trinket = trinket and E.NewItem(trinket, q or 1)
  local list = {}
  for _, e in ipairs(enemies) do list[#list + 1] = { kind = e[1], x = e[2], y = e[3] } end
  local f = C.New({ arena = { x = 2, y = 2, w = 12, h = 9 }, seed = 11, enemies = list,
    heroes = { { spec = "frost", x = 4, y = 6, hp = 500, maxHp = 500, mods = E.HeroMods(run) } } })
  for _, u in ipairs(f.units) do if u.side == "enemy" then u.hp, u.maxHp = 500, 500 end end
  AI.Refresh(f, {})
  return f, f.units[1], f.units[2]
end
local function use(f, id, target)
  local okU, ev = C.Do(f, { op = "use", ability = id, target = target })
  ok(okU, tostring(ev))
  return ev
end
local function refused(f, id, target) return select(2, C.CanUse(f, nil, id, target)) end
local function endTurn(f)
  local okU, ev = C.Do(f, { op = "end" })
  ok(okU, tostring(ev))
  return ev
end

test("every trinket is an ability with numbers, a better + and its words", function()
  for _, id in ipairs(ns.Items.trinkets) do
    local ab, bal = ns.Abilities[id], AB[id]
    eq(ab.slot, "instant"); ok(ab.trinket and bal.plus and ns.L.abilityNames[id], id)
    for q = 1, 2 do
      local item = E.NewItem(id, q)
      for _, text in ipairs({ ns.Gear.ItemEffect(item), ns.Gear.ItemEffectShort(item), ns.Gear.EpicLine(item) }) do
        ok(not text:find("%%%a"), id)
      end
    end
    for k, v in pairs(bal.plus) do ok(v > bal[k], id); eq(C.TrinketStat(id, 2)[k], v); eq(C.TrinketStat(id, 1)[k], bal[k]) end
  end
end)

test("a worn trinket joins the hero's abilities; none, and nothing changes", function()
  local _, h = fight({ { "brute", 10, 6 } }, "mirror", 2)
  eq(h.abilities[#h.abilities], "mirror"); eq(C.Stat(h, "mirror").range, 6)
  _, h = fight({ { "brute", 10, 6 } })
  for _, id in ipairs(h.abilities) do ok(not ns.Abilities[id].trinket) end
end)

test("Warding Charm: a shield until your next turn, on the Instant, then a cooldown", function()
  local f, h = fight({ { "brute", 12, 9 } }, "wardingcharm", 2)
  use(f, "wardingcharm")
  eq(h.shield, 12); eq(h.instant, true); eq(h.action, false)
  eq(h.cd.wardingcharm, AB.wardingcharm.cooldown)
  eq(f.lastInstant, nil, "an Echo has nothing to copy")
  eq(refused(f, "wardingcharm"), "slot")
end)

test("Hourglass Shard: refused with nothing cooling, else every other cooldown drops", function()
  local f, h = fight({ { "brute", 12, 9 } }, "hourglass")
  eq(refused(f, "hourglass"), "noCooldown")
  h.cd = { blink = 2, frostnova = 3 }
  use(f, "hourglass")
  eq(h.cd.blink, nil); eq(h.cd.frostnova, 1); eq(h.cd.hourglass, AB.hourglass.cooldown)
  h.instant, h.cd.frostnova = false, nil
  eq(refused(f, "hourglass"), "cooldown")
end)

test("Mana Ruby: refused at full Mana, never goes over, and only a spec with Mana finds one", function()
  local f, h = fight({ { "brute", 12, 9 } }, "manaruby")
  eq(refused(f, "manaruby"), "fullMana")
  h.mana = h.maxMana - 2
  local ev = use(f, "manaruby")
  eq(h.mana, h.maxMana); eq(has(ev, "manaGain").amount, 2)
  local run = State.NewRun("trinkets")
  eq(#E.Bases(run, "trinket"), 5)
  eq(E.Fits({ spec = "frost" }, { resource = "rage" }), false)
end)

test("Trickster's Mirror: both move, not out of range, not a boss", function()
  local f, h, e = fight({ { "brute", 7, 6 } }, "mirror")
  e.x = 9; eq(refused(f, "mirror", 2), "range")
  e.x = 8
  ok(has(use(f, "mirror", 2), "swap"))
  eq(h.x, 8); eq(h.y, 6); eq(e.x, 4); eq(e.y, 6); eq(h.moveLeft > 0, true, "Move is untouched")
  f, h, e = fight({ { "brute", 7, 6 } }, "mirror")
  e.tier = "boss"
  eq(refused(f, "mirror", 2), "boss")
end)

test("Trickster's Mirror: a Caster's marked bolt stays on its tile and is cast from where it now is", function()
  local f, h, e = fight({ { "caster", 8, 6 } }, "mirror")
  endTurn(f)
  ok(e.lock, "a bolt is marked")
  h.x, h.y, e.x, e.y, h.instant = 4, 6, 7, 6, false
  local lx, ly = e.lock.x, e.lock.y
  use(f, "mirror", 2)
  eq(e.lock.x, lx); eq(e.lock.y, ly)
  eq(e.x, 4); eq(#(e.lock.path or {}), 0)
  endTurn(f)
end)

test("a stunned enemy loses its next turn, once", function()
  local f, h, e = fight({ { "brute", 5, 6 } }, "tidalcharm")
  ok(has(use(f, "tidalcharm", 2), "stunned"))
  eq(e.stunned, "stun"); eq(e.intent.kind, "idle"); eq(C.MoveOf(e), 0)
  eq(ns.FightPanels.IntentText(f, e):find(ns.L.intentStunned, 1, true) ~= nil, true)
  endTurn(f)
  eq(h.hp, 500, "it did nothing"); eq(e.stunned, nil)
  eq(refused(f, "tidalcharm", 2), "spent", "once per fight")
  endTurn(f)
  ok(h.hp < 500, "and it's back")
end)

test("a stun spoils a marked bolt", function()
  local f, h, e = fight({ { "caster", 7, 6 } }, "tidalcharm")
  endTurn(f); ok(e.lock)
  h.x, h.y, e.x, e.y, h.instant = 4, 6, 6, 6, false
  use(f, "tidalcharm", 2)
  local ev = endTurn(f)
  eq(has(ev, "damage", 1), nil)
end)

test("an elite Staggers: no Move, Resolve +1, but it still hits you beside it", function()
  local f, h, e = fight({ { "brute", 5, 6 } }, "tidalcharm")
  e.tier = "elite"
  local at = C.FreezeAt(e)
  ok(has(use(f, "tidalcharm", 2), "stunned").stagger)
  eq(e.stunned, "stagger"); eq(C.MoveOf(e), 0); eq(C.FreezeAt(e), at + 1)
  local ctl = C.ControlOn(e)
  eq(ctl.stun, false); ok(ctl.root and ctl.interrupt)
  endTurn(f)
  ok(h.hp < 500); eq(e.stunned, nil)
  f, h, e = fight({ { "brute", 7, 6 } }, "tidalcharm")
  e.tier = "elite"
  use(f, "tidalcharm", 2); endTurn(f)
  eq(h.hp, 500); eq(e.x, 7, "it can't come closer")
end)

test("a Stagger interrupts an elite's bolt", function()
  local f, h, e = fight({ { "caster", 7, 6 } }, "tidalcharm")
  e.tier = "elite"
  endTurn(f); ok(e.lock)
  h.x, h.y, e.x, e.y, h.instant = 4, 6, 6, 6, false
  use(f, "tidalcharm", 2)
  eq(has(endTurn(f), "damage", 1), nil)
end)

test("a Stagger cancels Moroes' Vanish and holds him, and he still has his cane", function()
  local f = C.New({ kind = "boss", arena = { x = 1, y = 1, w = 13, h = 9 }, seed = 7,
    heroes = { { spec = "frost", x = 4, y = 5, hp = 500, maxHp = 500 } }, enemies = { { kind = "moroes", x = 9, y = 4 } } })
  endTurn(f)
  local m = f.units[2]
  eq(m.intent.kind, "vanish")
  local x, y = m.x, m.y
  C.Stun(f, m, {}); AI.Refresh(f, {})
  endTurn(f)
  eq(m.x, x); eq(m.y, y); eq(m.stunned, nil)
  C.Hero(f).x, C.Hero(f).y = m.x - 1, m.y
  C.Stun(f, m, {}); AI.Refresh(f, {})
  local hp = C.Hero(f).hp
  endTurn(f)
  ok(C.Hero(f).hp < hp)
end)

test("an aiming Archer that is stunned or moved loses the shot (D178)", function()
  for _, id in ipairs({ "tidalcharm", "mirror" }) do
    local f, h, e = fight({ { "archer", 7, 6 } }, id)
    e.aiming = true; AI.Refresh(f, {})
    h.instant = false; e.x, e.y = 6, 6
    use(f, id, 2)
    local ev = endTurn(f)
    local hit = has(ev, "damage", 1)
    ok(not hit or hit.ability ~= "aimedshot", id)
    eq(e.displaced, nil)
  end
end)

test("the preview shows a stun", function()
  local f = fight({ { "brute", 6, 6 } }, "tidalcharm")
  local okP, p = C.Preview(f, { op = "use", ability = "tidalcharm", target = 2 })
  ok(okP and p.stunned[2])
  eq(f.units[2].stunned, nil, "a preview changes nothing")
end)

-- Finding, merging, Temper ---------------------------------------------------------

local function newGame()
  local run = State.NewRun("trinkets"); State.SkipTalents(run)
  return State.Load(run)
end

test("two plain trinkets merge into a +, and it stops there", function()
  local game = newGame()
  local run = game.run
  run.bag = { E.NewItem("mirror", 1) }
  ok(game:Equip(1)); eq(run.gear.trinket.base, "mirror"); eq(#run.bag, 0, "an empty slot gives nothing back")
  run.bag = { E.NewItem("mirror", 1) }
  ok(game:Merge(1)); eq(run.gear.trinket.q, 2); eq(#run.bag, 0)
  run.bag = { E.NewItem("mirror", 2) }
  eq(E.Match(run, run.bag[1], 1), nil)
  eq(game:CanTemper("trinket"), false)
  eq(E.Price(E.NewItem("mirror", 1)), 45); eq(E.Price(run.gear.trinket), 80)
end)

test("Temper makes a worn trinket a +; the rest site shows it only when worn", function()
  local game = newGame()
  local run = game.run
  eq(ns.Act.RestCards(run)[5], nil); eq(game:CanTemper("trinket"), false)
  run.gear.trinket = E.NewItem("hourglass", 1)
  local card = ns.Act.RestCards(run)[5]
  ok(card.enabled); ok(card.text:find("3 instead of 2", 1, true), card.text)
  ok(game:CanTemper("trinket"))
  run.gear.trinket.q = 2
  eq(ns.Act.RestCards(run)[5].enabled, false)
end)

test("a save from before trinkets loads, and the summary copes with one", function()
  local game = newGame()
  eq(game.run.gear.trinket, nil); ok(E.HeroMods(game.run)); eq(E.HeroMods(game.run).trinket, nil)
end)

-- The window ---------------------------------------------------------------------

test("key T: after your Instants, selects the trinket; the Gear pane names it", function()
  local f = fight({ { "brute", 6, 6 } }, "tidalcharm", 2)
  eq(ns.FightPanels.TrinketId(f), "tidalcharm")
  for _, id in ipairs(ns.FightPanels.BarIds(f)) do ok(id ~= "tidalcharm") end
  eq(ns.FightPanels.TrinketId((fight({ { "brute", 6, 6 } }))), nil)
end)
