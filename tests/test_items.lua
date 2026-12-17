-- The item pool (session 22, D203-D214): Epic effects, who finds what, drops and merging.

local wow = require("wow_stub")
wow.install()
local ns = wow.loadAddon()
local C, State, B, E = ns.Combat, ns.State, ns.Balance, ns.Economy
local AB = B.abilities

local function has(events, typ)
  for _, e in ipairs(events or {}) do if e.type == typ then return e end end
end

local function newGame(act)
  local run = State.NewRun("items")
  run.act = act or 1
  State.SkipTalents(run)
  return State.Load(run)
end

-- A fight in a 12x9 arena, the hero at (4, 6) wearing these bases at quality q.
local function fight(enemies, gear, q, hp)
  local run = State.NewRun("items")
  for slot, base in pairs(gear or {}) do run.gear[slot] = E.NewItem(base, q or 4) end
  local list = {}
  for _, e in ipairs(enemies) do list[#list + 1] = { kind = e[1], x = e[2], y = e[3] } end
  local f = C.New({ arena = { x = 2, y = 2, w = 12, h = 9 }, seed = 11, enemies = list,
    heroes = { { spec = "frost", x = 4, y = 6, hp = hp, maxHp = State.MaxHp(run), mods = E.HeroMods(run) } } })
  return f, f.units[1]
end

local function cast(f, id, target)
  local h = f.units[1]
  h.action, h.instant, h.moveLeft, h.cd = false, false, 4, {}
  local okU, ev = C.Use(f, 1, id, target)
  ok(okU, tostring(ev))
  return ev
end

-- Effects ------------------------------------------------------------------------

test("every base a spec finds has an effect, its numbers and its text", function()
  for id, spec in pairs(ns.Specs) do
    for _, slot in ipairs(ns.Items.slots) do
      ok(#spec.gear[slot] >= 3, id)
      for _, base in ipairs(spec.gear[slot]) do
        local b = ns.Items.bases[base]
        eq(b.slot, slot); ok(b.effect and B.items[base], base)
        ok(not ns.Gear.ItemEpic({ base = base, q = 1 }):find("%%%a"), base)
      end
      ok(ns.Items.bases[spec.startGear[slot]], id)
    end
  end
end)

test("an effect sleeps until Epic", function()
  local run = State.NewRun("items")
  for q = 1, 4 do
    run.gear.weapon, run.gear.armor = E.NewItem("wand", q), E.NewItem("robe", q)
    local mods = E.HeroMods(run)
    eq(mods.killMana ~= nil, q == 4); eq(mods.startShield ~= nil, q == 4)
    eq(mods.damage, B.economy.quality[q].damage)
  end
end)

test("Staff: every 3rd spell with a Mana cost is free, at any Mana", function()
  local f, h = fight({ { "brute", 8, 6 } }, { weapon = "staff" })
  f.units[2].hp, f.units[2].maxHp = 999, 999
  cast(f, "frostbolt", 2); cast(f, "blink", { x = 4, y = 5 }); eq(C.NextSpellFree(h), false, "Blink has no cost: not counted")
  cast(f, "icelance", 2); eq(h.mana, 10 - 4 - 1)
  eq(C.NextSpellFree(h), true); eq(C.Stat(h, "frostbolt").cost, 0)
  h.mana = 0
  cast(f, "frostbolt", 2); eq(h.mana, 0)
  eq(C.NextSpellFree(h), false); eq(C.Stat(h, "frostbolt").cost, AB.frostbolt.cost)
  eq(AB.frostbolt.cost, 4, "the shared numbers are untouched")
  f, h = fight({ { "brute", 8, 6 } }, { weapon = "staff" }, 3)
  h.manaSpells = 2; eq(C.NextSpellFree(h), false, "not at Rare")
end)

test("Wand: a kill gives 3 Mana back, up to the pool", function()
  local f, h = fight({ { "swarmer", 6, 6 }, { "swarmer", 7, 6 }, { "brute", 9, 6 } }, { weapon = "wand" })
  h.mana = 6
  local ev = cast(f, "frostbolt", 2)
  eq(h.mana, 6 - 4 + 3); eq(has(ev, "manaBack").amount, 3)
  h.mana = 10
  cast(f, "icelance", 4); eq(h.mana, 9, "no kill, nothing back")
  f.units[3].hp = 1; h.mana = 10
  ev = cast(f, "icelance", 3); eq(h.mana, 10); eq(has(ev, "manaBack").amount, 1)
end)

test("Dagger: hits within 2 tiles deal 3 more", function()
  for _, o in ipairs({ { 6, 3 }, { 7, 0 } }) do
    local f = fight({ { "brute", o[1], 6 } }, { weapon = "dagger" })
    eq(has(cast(f, "frostbolt", 2), "damage").amount, AB.frostbolt.damage + 3 + o[2])
  end
end)

test("Robe: a 6-point shield from the start, beside Warm Glow", function()
  local _, h = fight({ { "brute", 8, 6 } }, { armor = "robe" })
  eq(h.shield, 6)
  local f = C.New({ arena = { x = 2, y = 2, w = 12, h = 9 }, seed = 1, enemies = { { kind = "brute", x = 8, y = 6 } },
    heroes = { { spec = "frost", x = 4, y = 6, shield = 5, mods = { startShield = B.items.robe } } } })
  eq(f.units[1].shield, 11)
end)

test("Vestments: 2 more Move on the first turn only", function()
  local f, h = fight({ { "warden", 12, 2 } }, { armor = "vestments" })
  eq(h.moveLeft, B.move + 2)
  ns.Turn.EndTurn(f); eq(f.round, 2); eq(h.moveLeft, B.move)
end)

test("Garb: the first hit that leaves you below 30% gives a shield, once, and it soaks the next", function()
  local f, h = fight({ { "brute", 5, 6 } }, { armor = "garb" }, 4, 30)
  eq(h.maxHp, 78)
  local ev = {}
  C.Damage(f, h, 5, ev, { source = 2 }); eq(h.shield, 0, "25 of 78 is above 30%")
  C.Damage(f, h, 5, ev, { source = 2 }); eq(h.hp, 20); eq(h.shield, 12); ok(has(ev, "shield"))
  C.Damage(f, h, 15, ev, { source = 2 }); eq(h.hp, 17); eq(h.shield, 0)
  C.Damage(f, h, 5, ev, { source = 2 }); eq(h.shield, 0, "once a fight")
  C.Damage(f, h, 99, ev, { source = 2 }); ok(h.dead)
  f, h = fight({ { "brute", 5, 6 } }, { armor = "garb" })
  C.Damage(f, h, 99, ev, { source = 2 }); ok(h.dead, "no shield past a killing blow"); eq(h.shield, 0)
end)

-- Who finds what (D209) ------------------------------------------------------------

test("the filter: a spec's and a resource's entries go only to those who have them", function()
  local run = State.NewRun("items")
  ok(E.Fits(run, {})); ok(E.Fits(run, { spec = "frost" })); ok(E.Fits(run, { resource = "mana" }))
  eq(E.Fits(run, { spec = "arms" }), false); eq(E.Fits(run, { resource = "rage" }), false)
end)

test("a Reverie for someone else is never offered, however many are drawn", function()
  ns.Reveries.order[#ns.Reveries.order + 1] = "ragey"
  ns.Reveries.ragey = { rarity = "common", hook = "fight", resource = "rage" }
  local run = State.NewRun("items")
  for i = 1, 50 do
    for _, id in ipairs(E.RollReveries(run, ns.RNG.new("r" .. i), 99)) do ok(id ~= "ragey") end
  end
  ns.Reveries.order[#ns.Reveries.order], ns.Reveries.ragey = nil, nil
end)

test("Arms' items go to Arms (and Rage), never to Frost; the Heart Ember makes Gorehowl for Arms", function()
  local frost, arms = State.NewRun("items"), State.NewRun("items", { spec = "arms" })
  for _, id in ipairs({ "lingering", "harvest", "momentum" }) do
    eq(E.Fits(frost, ns.Reveries[id]), false, id); ok(E.Fits(arms, ns.Reveries[id]), id)
  end
  for _, id in ipairs({ "boilingblood", "creed" }) do
    eq(E.Fits(frost, ns.Relics[id]), false, id); ok(E.Fits(arms, ns.Relics[id]), id)
  end
  eq(table.concat(E.Bases(arms, "trinket"), ","):find("manaruby", 1, true), nil)
  ok(table.concat(E.Bases(arms, "trinket"), ","):find("diamondflask", 1, true))
  eq(table.concat(E.Bases(frost, "trinket"), ","):find("diamondflask", 1, true), nil)
  eq(E.Legendary(arms, "weapon"), "gorehowl"); eq(E.Legendary(frost, "weapon"), "atiesh")
  eq(E.Legendary(arms, "armor"), "shroud")
end)

test("Arms' items reach the fight: an Epic weapon's effect, relics and Reveries as mods", function()
  local run = State.NewRun("items", { spec = "arms" })
  run.gear.weapon = E.NewItem("mace", B.economy.maxQuality)
  run.relics = { "boilingblood", "creed" }
  run.reveries = { "lingering", "harvest", "momentum" }
  local m = E.HeroMods(run)
  eq(m.firstSlow.move, 2); eq(m.startRage, 5); eq(m.hitRage, 1); eq(m.creed.cost, 7)
  eq(m.carryRage, 3); eq(m.killRage, 2); eq(m.killReady, "charge")
  run.gear.weapon = E.NewLegendary("gorehowl")
  eq(E.HeroMods(run).cleave.rage, 1)
end)

test("Lingering Rage: up to 3 unspent Rage carries into the next fight", function()
  local run = State.NewRun("items", { spec = "arms" })
  State.SkipTalents(run)
  run.reveries = { "lingering" }
  local game = State.Load(run)
  local r = game.floor.rooms[2]
  run.player.x, run.player.y = r.x, r.y
  game:StartFight(2)
  local f = game:Fight()
  local h = C.Hero(f)
  eq(h.rage, 0)
  h.rage = 7
  for _, e in ipairs(C.Living(f, "enemy")) do e.dead = true end
  f.phase = "won"
  game:EndFight({})
  eq(run.carryRage, 3)
end)

-- Drops (D213) ---------------------------------------------------------------------

test("Epics are found in act 3 only, rarely, in chests and shops", function()
  for act = 1, 3 do
    local epic, n = 0, 0
    for i = 1, 400 do
      local run = State.NewRun("drop" .. i)
      run.act, run.floorIndex = act, (i - 1) % 3 + 1
      State.SkipTalents(run)
      local game = State.Load(run)
      for id, r in ipairs(game.floor.rooms) do
        local items = {}
        if r.kind == "side" and r.icon == "chest" then items[1] = game:Loot(id).item
        elseif r.kind == "side" and r.icon == "vendor" then
          for _, e in ipairs(game:Shop(id)) do items[#items + 1] = e.item end
        end
        for _, item in ipairs(items) do
          n = n + 1
          ok(item.q <= 4)
          if item.q == 4 then epic = epic + 1 end
        end
      end
    end
    ok(n > 100, "a fair sample: " .. n)
    if act < 3 then eq(epic, 0, "act " .. act) else ok(epic > n * 0.03 and epic < n * 0.2, epic .. " of " .. n) end
  end
end)

-- Merging (D208) -------------------------------------------------------------------

test("merging: two in the bag become one of the next quality", function()
  local run = newGame().run
  local game = State.Load(run)
  run.bag = { E.NewItem("garb", 2), E.NewItem("wand", 2), E.NewItem("wand", 2) }
  eq(E.Match(run, run.bag[1], 1), nil); eq(E.Match(run, run.bag[2], 2), 3)
  local okM, ev = game:Merge(2)
  ok(okM); eq(ev[1].type, "merged"); eq(#run.bag, 2)
  deepEq(run.bag, { { base = "garb", q = 2 }, { base = "wand", q = 3 } })
  local no, why = game:Merge(1); eq(no, false); eq(why, "noMatch")
end)

test("merging: the worn one comes first, stays worn, and HP follows", function()
  local game = newGame()
  local run = game.run
  run.gear.armor, run.hp = E.NewItem("garb", 2), 30
  run.bag = { E.NewItem("garb", 2), E.NewItem("garb", 2) }
  ok(game:Merge(1))
  eq(run.gear.armor.q, 3); eq(#run.bag, 1); eq(run.hp, 36, "max HP and HP move together")
end)

test("merging: different bases, qualities and Epics don't; a fight blocks it", function()
  local game = newGame()
  local run = game.run
  run.bag = { E.NewItem("wand", 2), E.NewItem("dagger", 2), E.NewItem("wand", 3), E.NewItem("garb", 4), E.NewItem("garb", 4) }
  for i = 1, 5 do eq(game:Merge(i), false, "item " .. i) end
  eq(#run.bag, 5)
  run.bag = { E.NewItem("wand", 1), E.NewItem("wand", 1) }
  game.realFights = true
  game:StartFight(2)
  local no, why = game:Merge(1); eq(no, false); eq(why, "busy")
end)

test("merging a find works with a full bag, and takes nothing but the find", function()
  local game = newGame()
  local run = game.run
  run.bag = {}
  for i = 1, B.economy.bag do run.bag[i] = E.NewItem("dagger", i == 3 and 2 or 1) end
  run.pending = { item = E.NewItem("dagger", 2), source = "chest" }
  ok(game:TakePending("merge"))
  eq(run.pending, nil); eq(#run.bag, B.economy.bag); eq(run.bag[3].q, 3)
  run.pending = { item = E.NewItem("robe", 3), source = "chest" }
  local no, why = game:TakePending("merge"); eq(no, false); eq(why, "noMatch"); ok(run.pending, "it still waits")
end)

-- The UI ---------------------------------------------------------------------------

local function boot()
  wow.install()
  DreamfoldRunDB = nil
  local u = wow.loadAddon()
  wow.fire("ADDON_LOADED", "Dreamfold")
  wow.slash("")
  u.Explore.StartRun("itemsui")
  local run = u.Explore.GetGame().run
  u.State.SkipTalents(run)
  return u, run
end

test("the pane: the Epic line is grey until Epic; a match shows a plus and Shift-click merges", function()
  local u, run = boot()
  run.bag = { E.NewItem("wand", 1), E.NewItem("staff", 1) }
  u.Gear.Toggle()
  ok(DreamfoldGearWorn1.epic:GetText():find("|cff808080Epic: every 3rd spell", 1, true))
  eq(DreamfoldGearBag1.plus:IsShown(), false); eq(DreamfoldGearBag2.plus:IsShown(), true)
  eq(DreamfoldGearBag3.plus:IsShown(), false)
  DreamfoldGearBag2:GetScript("OnEnter")(DreamfoldGearBag2)
  ok(table.concat(GameTooltip._lines, "\n"):find("Uncommon", 1, true), "the tooltip names the result")
  wow.shift = true
  DreamfoldGearBag2:Click()
  wow.shift = false
  eq(run.gear.weapon.q, 2); eq(#run.bag, 1)
  run.gear.weapon.q = 4
  u.Gear.Update()
  ok(DreamfoldGearWorn1.epic:GetText():find("|cffa335eeEpic:", 1, true))
end)

test("the find card: Merge shows only with a match, and merges", function()
  local u, run = boot()
  run.pending = { item = E.NewItem("wand", 1), source = "chest" }
  u.Gear.Update()
  eq(DreamfoldFindPanel:IsShown(), true); eq(DreamfoldFindMerge:IsShown(), false)
  run.pending = { item = E.NewItem("staff", 1), source = "chest" }
  u.Gear.Update()
  eq(DreamfoldFindMerge:IsShown(), true)
  DreamfoldFindMerge:GetScript("OnEnter")(DreamfoldFindMerge)
  DreamfoldFindMerge:Click()
  eq(run.gear.weapon.q, 2); eq(run.pending, nil); eq(DreamfoldFindPanel:IsShown(), false)
end)

test("the Staff's free spell shows on YOU; Temper to Epic says what wakes", function()
  local u, run = boot()
  run.gear.weapon.q = 3
  ok(u.Act.RestCards(run)[3].text:find("Wakes: every 3rd", 1, true))
  local f, h = fight({ { "brute", 8, 6 } }, { weapon = "staff" })
  eq(#u.FightPanels.Statuses(f, h), 0)
  h.manaSpells = 2
  eq(u.FightPanels.Statuses(f, h)[1].id, "freespell")
end)
