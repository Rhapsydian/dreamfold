-- Session 22's six Reveries (D206), the missed-attack rule (D200) and extra Actions.

local wow = require("wow_stub")
wow.install()
local ns = wow.loadAddon()
local C, State, B, E, AI = ns.Combat, ns.State, ns.Balance, ns.Economy, ns.AI
local RV = B.reveries

local function has(events, typ, unit)
  for _, e in ipairs(events or {}) do if e.type == typ and (not unit or e.unit == unit) then return e end end
end

-- A fight in a 12x9 arena, the hero at (4, 6) holding these Reveries. enemies: { kind, x, y, hp }.
local function fight(enemies, ...)
  local run = State.NewRun("reveries")
  run.reveries = { ... }
  local list = {}
  for _, e in ipairs(enemies) do list[#list + 1] = { kind = e[1], x = e[2], y = e[3] } end
  local f = C.New({ arena = { x = 2, y = 2, w = 12, h = 9 }, seed = 11, enemies = list,
    heroes = { { spec = "frost", x = 4, y = 6, hp = 500, maxHp = 500, mods = E.HeroMods(run) } } })
  for i, e in ipairs(enemies) do if e[4] then f.units[i + 1].hp = e[4] end end
  return f, f.units[1], f.units[2], f.units[3]
end
local function use(f, id, target)
  local okU, ev = C.Do(f, { op = "use", ability = id, target = target })
  ok(okU, tostring(ev))
  return ev
end
local function endTurn(f)
  local okU, ev = C.Do(f, { op = "end" })
  ok(okU, tostring(ev))
  return ev
end

test("every Reverie has a name, an icon and text with its numbers filled in", function()
  for _, id in ipairs(ns.Reveries.order) do
    ok(ns.L.reverieNames[id], id)
    local d = ns.Gear.ReverieDesc(id)
    ok(#d > 0 and not d:find("%%%a"), id .. ": " .. d)
  end
  ok(E.Fits({ spec = "frost" }, ns.Reveries.moment)); ok(E.Fits({ spec = "frost" }, ns.Reveries.motes))
end)

-- Missed attacks --------------------------------------------------------------------

test("an attack you walk away from has missed; one that lands hasn't", function()
  local f, h, e = fight({ { "brute", 5, 6 } })
  eq(e.threatens, 1)
  local ev = endTurn(f)
  eq(has(ev, "missed"), nil); ok(has(ev, "damage", 1))
  ok(C.Do(f, { op = "move", x = h.x - 1, y = h.y + 3 }))
  h.x, h.y, e.x, e.y = 2, 10, 13, 2 -- out of its reach
  ev = endTurn(f)
  eq(has(ev, "missed").unit, e.id)
end)

test("no miss from an enemy that never threatened you, one you killed, or a hit your shield took", function()
  local f, h, e = fight({ { "brute", 13, 2 } })
  eq(e.threatens, nil); eq(has(endTurn(f), "missed"), nil)
  f, h, e = fight({ { "brute", 5, 6, 1 }, { "brute", 13, 2 } })
  use(f, "icelance", 2)
  eq(has(endTurn(f), "missed"), nil)
  f, h, e = fight({ { "brute", 5, 6 } })
  C.AddShield(f, h, 99, "fight")
  eq(has(endTurn(f), "missed"), nil)
end)

test("a bolt you step out of, or stun away, has missed", function()
  local f, h, e = fight({ { "caster", 8, 6 } })
  eq(e.threatens, 1)
  h.x, h.y = 2, 2
  eq(has(endTurn(f), "missed").unit, e.id)
  f, h, e = fight({ { "caster", 8, 6 } })
  C.Stun(f, e, {})
  eq(has(endTurn(f), "missed").unit, e.id)
end)

test("Narrow Escape: +1 Move next turn only, however many missed", function()
  local f, h, a, b = fight({ { "brute", 5, 6 }, { "brute", 4, 7 } }, "sleeper")
  local move = h.moveLeft
  C.Stun(f, a, {}); C.Stun(f, b, {})
  local ev = endTurn(f)
  ok(has(ev, "lightSleeper")); eq(h.moveLeft, move + RV.sleeper.move)
  a.x, a.y, b.x, b.y = 13, 2, 13, 4
  h.x, h.y = 2, 10
  a.threatens, b.threatens = nil, nil
  endTurn(f)
  eq(h.moveLeft, move)
end)

test("without Narrow Escape a miss changes nothing", function()
  local f, h, e = fight({ { "brute", 5, 6 } })
  local move = h.moveLeft
  C.Stun(f, e, {})
  eq(has(endTurn(f), "lightSleeper"), nil); eq(h.moveLeft, move)
end)

-- Falling Dominoes -------------------------------------------------------------------

test("Falling Dominoes: the leftover hits the nearest within 2, with no gear bonus, and doesn't chain", function()
  local f, h, a, b = fight({ { "brute", 7, 6, 3 }, { "brute", 9, 6, 2 }, { "brute", 10, 6 }, { "brute", 7, 10 } }, "dominoes")
  h.mods.damage = 2
  local full = f.units[4].hp
  local ev = use(f, "frostbolt", 2) -- 8 + 2 on 3 HP: 7 left over
  eq(has(ev, "domino").unit, 3)
  eq(b.dead, true); eq(has(ev, "damage", 3).amount, 2); eq(has(ev, "damage", 3).domino, true)
  eq(f.units[4].hp, full, "nothing passed on from the second")
end)

test("Falling Dominoes: nobody near, or nothing left over, and nothing happens", function()
  local f = fight({ { "brute", 7, 6, 3 }, { "brute", 11, 6 } }, "dominoes")
  eq(has(use(f, "frostbolt", 2), "domino"), nil)
  f = fight({ { "brute", 7, 6, 8 }, { "brute", 8, 6 } }, "dominoes")
  eq(has(use(f, "frostbolt", 2), "domino"), nil)
end)

test("Falling Dominoes can win the fight, once", function()
  local f = fight({ { "brute", 7, 6, 1 }, { "brute", 8, 6, 1 } }, "dominoes")
  local ev = use(f, "frostbolt", 2)
  eq(f.phase, "won")
  local n = 0
  for _, e in ipairs(ev) do if e.type == "won" then n = n + 1 end end
  eq(n, 1)
end)

-- Lucid Instant ------------------------------------------------------------------------

test("Lucid Instant: the first kill gives one more Action, this turn only", function()
  local f, h = fight({ { "brute", 7, 6, 1 }, { "brute", 9, 6, 1 }, { "brute", 13, 2 }, { "brute", 13, 10 } }, "lucid")
  ok(has(use(f, "icelance", 2), "extraAction"))
  eq(C.ActionsLeft(h), 1); ok(C.Ready(f, nil, "icelance"))
  eq(has(use(f, "icelance", 3), "extraAction"), nil, "only the first kill")
  eq(C.ActionsLeft(h), 0); eq(select(2, C.Ready(f, nil, "icelance")), "slot")
  f, h = fight({ { "brute", 7, 6, 1 }, { "brute", 13, 2 } }, "lucid")
  use(f, "icelance", 2)
  endTurn(f)
  eq(C.ActionsLeft(h), 1, "unused, it's gone")
end)

-- Mana ----------------------------------------------------------------------------------

test("Clearwater: a bigger pool, full at the start", function()
  local _, h = fight({ { "brute", 9, 6 } }, "clearwater")
  eq(h.maxMana, B.heroes.frost.mana + RV.clearwater.mana); eq(h.mana, h.maxMana)
end)

test("Mana Motes: left where an enemy falls, picked up below full Mana, no undo past one", function()
  local f, h = fight({ { "brute", 6, 6, 1 }, { "brute", 13, 2 } }, "motes")
  ok(has(use(f, "icelance", 2), "mote")); ok(f.motes[C.Key(6, 6)])
  h.mana = h.maxMana
  ok(C.Do(f, { op = "move", x = 6, y = 6 })); ok(f.motes[C.Key(6, 6)], "full: it stays")
  ok(C.Do(f, { op = "undo" }))
  h.mana = 1
  local okM, ev = C.Do(f, { op = "move", x = 6, y = 6 })
  ok(okM); eq(has(ev, "manaGain").amount, 4); eq(h.mana, 5); eq(f.motes[C.Key(6, 6)], nil); eq(h.undo, nil)
end)

-- Frozen Moment --------------------------------------------------------------------------

test("Frozen Moment: a Shatter readies Blink; without it, or without a Shatter, it doesn't", function()
  for _, with in ipairs({ true, false }) do
    local f, h, e = fight({ { "brute", 7, 6 } }, with and "moment" or nil)
    h.cd.blink = 3
    use(f, "icelance", 2); eq(h.cd.blink, 3)
    h.action, h.mana, e.frozen, e.hp = false, 10, true, 500
    local ev = use(f, "icelance", 2)
    eq(h.cd.blink, (not with) and 3 or nil); eq(has(ev, "ready") ~= nil, with)
  end
end)
