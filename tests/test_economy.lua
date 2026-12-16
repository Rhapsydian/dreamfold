-- The economy (session 13, D136-D143; Game/Economy.lua): gold, gear, the bag, Reveries,
-- chests, vendors, Temper, the elite's Reverie pick and the side-room pool.

local wow = require("wow_stub")
wow.install()
local ns = wow.loadAddon()
local C, State, B, E = ns.Combat, ns.State, ns.Balance, ns.Economy

local function has(events, typ)
  for _, e in ipairs(events or {}) do if e.type == typ then return e end end
end

local function newGame(seed)
  local run = State.NewRun(seed or "econ")
  State.SkipTalents(run)
  local game = State.Load(run)
  game.realFights = true
  return game
end

-- Puts the hero on a doorway of room id and steps in (Tools/runsim.lua's EnterRoom).
local function enterRoom(game, roomId)
  local f = game.floor
  local doors = {}
  for i, d in pairs(f.doors) do if d.room == roomId then doors[#doors + 1] = i end end
  table.sort(doors)
  local r = f.rooms[roomId]
  for _, i in ipairs(doors) do
    local x, y = (i - 1) % f.w + 1, math.floor((i - 1) / f.w) + 1
    for _, dir in ipairs({ { 1, 0 }, { -1, 0 }, { 0, 1 }, { 0, -1 } }) do
      local nx, ny = x + dir[1], y + dir[2]
      if nx >= r.x and ny >= r.y and nx < r.x + r.w and ny < r.y + r.h then
        game.run.player = { x = x, y = y }
        local _, ev = game:Step(dir[1], dir[2])
        return ev
      end
    end
  end
  error("no doorway into room " .. roomId)
end

-- The first seed whose floor 1 has a side room with this icon: game, roomId.
local function gameWith(icon, pred)
  for i = 1, 400 do
    local game = newGame("econ" .. i)
    for id, r in ipairs(game.floor.rooms) do
      if r.kind == "side" and r.icon == icon and (not pred or pred(game, id)) then return game, id end
    end
  end
  error("no seed with a " .. icon .. " room")
end

-- A bare fight: a 12x9 arena at (2, 2), the hero at (4, 6) with these mods.
local function fight(enemies, mods, rules)
  local list = {}
  for _, e in ipairs(enemies) do list[#list + 1] = { kind = e[1], x = e[2], y = e[3] } end
  return C.New({ arena = { x = 2, y = 2, w = 12, h = 9 }, seed = 11, rules = rules,
    heroes = { { spec = "frost", x = 4, y = 6, mods = mods } }, enemies = list })
end

-- Starting state and gear numbers ----------------------------------------------

test("a new run has no gold, an empty bag, and a white staff and robe (+0)", function()
  local run = State.NewRun("econ")
  eq(run.gold, 0); eq(#run.bag, 0); eq(#run.reveries, 0)
  eq(run.gear.weapon.base, "staff"); eq(run.gear.weapon.q, 1)
  eq(run.gear.armor.base, "robe"); eq(run.gear.armor.q, 1)
  eq(State.MaxHp(run), B.heroes.frost.hp); eq(E.GearDamage(run), 0)
end)

test("better armor raises max HP and current HP alike; swapping back mints nothing", function()
  local game = newGame()
  local run = game.run
  run.hp = 30
  run.bag[1] = E.NewItem("vestments", 3)
  ok(game:Equip(1))
  eq(State.MaxHp(run), 60 + B.economy.quality[3].hp); eq(run.hp, 30 + B.economy.quality[3].hp)
  eq(run.bag[1].base, "robe", "the old robe went to the bag")
  ok(game:Equip(1)) -- the robe back on
  eq(State.MaxHp(run), 60); eq(run.hp, 30)
end)

-- Fight hooks (generic, D141) ------------------------------------------------

test("a weapon adds its damage to every damaging hit you deal", function()
  local f = fight({ { "brute", 8, 6 } }, { damage = 2 })
  local okU, ev = C.Use(f, 1, "frostbolt", 2)
  ok(okU)
  eq(has(ev, "damage").amount, B.abilities.frostbolt.damage + 2)
end)

test("Opening Strike adds its damage to the first hit of the fight only", function()
  local f = fight({ { "brute", 8, 6 } }, { damage = 0, firstHit = 5 })
  local _, ev = C.Use(f, 1, "frostbolt", 2)
  local d = has(ev, "damage")
  eq(d.amount, B.abilities.frostbolt.damage + 5); ok(d.opening)
  f.units[1].action = false
  _, ev = C.Use(f, 1, "icelance", 2)
  eq(has(ev, "damage").amount, B.abilities.icelance.damage)
end)

test("Quickened Dream: the first cast with a Move cost costs none, the next costs it", function()
  local f = fight({ { "brute", 8, 6 } }, { damage = 0, freeCast = true })
  local h = f.units[1]
  eq(C.Stat(h, "frostbolt").moveCost, 0)
  ok(C.Use(f, 1, "frostbolt", 2))
  eq(h.moveLeft, B.move); ok(h.freeCastUsed)
  eq(C.Stat(h, "frostbolt").moveCost, B.abilities.frostbolt.moveCost)
end)

test("Frayed Echoes: enemies start the fight with less HP, never below 1", function()
  local f = fight({ { "brute", 8, 6 }, { "swarmer", 9, 6 } }, nil, { enemyHpLoss = 3 })
  eq(f.units[2].hp, B.monsters.brute.hp - 3)
  f = fight({ { "swarmer", 9, 6 } }, nil, { enemyHpLoss = 99 })
  eq(f.units[2].hp, 1)
end)

test("Emerald Bloom: a flower grows where an enemy falls; walking on it heals once, under the ceiling", function()
  local f = fight({ { "swarmer", 6, 6 } }, { damage = 0, bloom = 4 })
  local h = f.units[1]
  h.hp, h.ceiling = 40, 50
  local _, ev = C.Use(f, 1, "frostbolt", 2)
  ok(has(ev, "flower")); ok(f.flowers[C.Key(6, 6)])
  -- The fight is won, but the rule is what's tested: walk onto the flower.
  f.phase = "player"
  local okM, mev = C.MoveTo(f, 1, 6, 6)
  ok(okM); ok(has(mev, "flowerPicked")); eq(h.hp, 44); eq(h.undo, nil, "no undo past a flower")
  eq(f.flowers[C.Key(6, 6)], nil)
end)

test("without Emerald Bloom no flowers grow", function()
  local f = fight({ { "swarmer", 6, 6 } }, { damage = 0 })
  local _, ev = C.Use(f, 1, "frostbolt", 2)
  eq(has(ev, "flower"), nil); eq(f.flowers, nil)
end)

-- Gold ---------------------------------------------------------------------------

test("a won path fight pays seeded gold; Glinting Purse adds half", function()
  local game = newGame("gold")
  enterRoom(game, 2)
  local f = game:Fight()
  local gold = game:FightGold(f)
  ok(gold >= B.economy.gold.fight[1] and gold <= B.economy.gold.fight[2])
  eq(game:FightGold(f), gold, "the same roll every time")
  game.run.reveries = { "purse" }
  eq(game:FightGold(f), math.floor(gold * 1.5 + 0.5))
  game.run.reveries = {}
  for _, u in ipairs(f.units) do if u.side == "enemy" then u.dead, u.hp = true, 0 end end
  f.phase = "won"
  local ev = {}
  game:EndFight(ev)
  eq(has(ev, "gold").amount, gold); eq(game.run.gold, gold)
end)

test("a plain fight side room is a real fight and pays double", function()
  local game, id = gameWith("fight")
  ok(#game.floor.rooms[id].spots >= 1, "it has spots")
  ok(game:IsFightRoom(id))
  local ev = enterRoom(game, id)
  ok(has(ev, "fightStart"))
  local f = game:Fight()
  local seed = C.FightSeed(game.run.seed, 1, id) .. "/gold"
  eq(game:FightGold(f), ns.RNG.new(seed):int(B.economy.gold.fight[1], B.economy.gold.fight[2]) * 2)
end)

-- Reveries --------------------------------------------------------------------

test("only a spec's own Reverie names an ability (D141, D209)", function()
  local banned = {}
  for id in pairs(ns.Abilities) do banned[id] = true end
  for id in pairs(ns.Talents) do banned[id] = true end
  local function scan(t, path)
    for k, v in pairs(t) do
      ok(not banned[k], path .. " has key " .. tostring(k))
      if type(v) == "string" then ok(not banned[v], path .. "." .. tostring(k) .. " names " .. v) end
      if type(v) == "table" then scan(v, path .. "." .. tostring(k)) end
    end
  end
  for _, id in ipairs(ns.Reveries.order) do
    if not ns.Reveries[id].spec then scan(ns.Reveries[id], "Reveries." .. id) end
  end
  scan(B.reveries, "Balance.reveries")
  for _, id in ipairs(ns.Reveries.order) do ok(B.reveries[id], id .. " has numbers") end
end)

test("an elite's win offers a pick of Reveries that blocks walking until made", function()
  local game = newGame("elite")
  game.run.fight = { kind = "elite", room = 2, phase = "won", round = 3,
    units = { { id = 1, side = "friend", hp = 40, x = 5, y = 5 } } }
  local ev = {}
  game:EndFight(ev)
  local offer = has(ev, "reverieOffer")
  ok(offer); eq(#offer.ids, B.economy.reverieOffer)
  eq(has(ev, "relicPlaceholder"), nil)
  local moved = game:Step(1, 0)
  eq(moved, false, "the pick blocks walking")
  local no, why = game:PickReverie("nope")
  eq(no, false); eq(why, "option")
  ok(game:PickReverie(offer.ids[1]))
  ok(State.HasReverie(game.run, offer.ids[1])); eq(game.run.offer, nil)
end)

test("Dreamer's Mantle raises max HP and HP; Dreamer's Appetite makes rations heal more", function()
  local game = newGame()
  game.run.hp = 50
  local ev = {}
  ok(game:GainReverie("mantle", ev))
  eq(State.MaxHp(game.run), 60 + B.reveries.mantle.hp); eq(game.run.hp, 50 + B.reveries.mantle.hp)
  eq(game:GainReverie("mantle", ev), false, "held at most once")
  local plain = State.RationHeal(game.run, "normal")
  game:GainReverie("appetite", ev)
  eq(State.RationHeal(game.run, "normal"), math.floor(plain * 1.5 + 0.5))
end)

-- Chests ------------------------------------------------------------------------

-- Steps onto a chest room's find from an inside neighbour.
local function stepOnto(game, at)
  for _, dir in ipairs({ { 1, 0 }, { -1, 0 }, { 0, 1 }, { 0, -1 } }) do
    local x, y = at.x - dir[1], at.y - dir[2]
    if game:tile(x, y) == ns.MapGen.T.FLOOR then
      game.run.player = { x = x, y = y }
      local _, ev = game:Step(dir[1], dir[2])
      return ev
    end
  end
  error("no way onto the tile")
end

test("a chest room's find lies on its floor; walking in takes nothing, stepping on it does", function()
  local game, id = gameWith("chest", function(g, rid) return g:Loot(rid).kind ~= "gold" end)
  local r = game.floor.rooms[id]
  ok(r.lootAt, "the find has a tile")
  eq(game.floor.roomAt[game:index(r.lootAt.x, r.lootAt.y)], id)
  eq(game:tile(r.lootAt.x, r.lootAt.y), ns.MapGen.T.FLOOR)
  local ev = enterRoom(game, id)
  eq(has(ev, "chest"), nil, "the threshold opens nothing")
  local loot = game:Loot(id)
  ok(loot); eq(game:Loot(id), loot, "rolled once")
  ev = stepOnto(game, r.lootAt)
  local c = has(ev, "chest")
  ok(c); ok(game.run.cleared[id]); eq(game:Loot(id), nil)
  if c.contents == "item" then eq(game.run.pending.item, loot.item)
  else ok(has(ev, "reverie")) end
  -- Off and back on: nothing more.
  if game.run.pending then game:TakePending("leave") end
  ev = stepOnto(game, r.lootAt)
  eq(has(ev, "chest"), nil)
end)

test("a chest's gold lies in 3-4 piles on their own tiles, the total unchanged; each is picked up", function()
  local game, id = gameWith("chest", function(g, rid) return g:Loot(rid).kind == "gold" end)
  local r, loot = game.floor.rooms[id], game:Loot(id)
  local n = #loot.piles
  ok(n >= B.economy.chest.piles[1] and n <= B.economy.chest.piles[2])
  local total, seen = 0, {}
  for _, p in ipairs(loot.piles) do
    total = total + p.gold
    ok(p.gold > 0)
    eq(game.floor.roomAt[game:index(p.x, p.y)], id); eq(game:tile(p.x, p.y), ns.MapGen.T.FLOOR)
    ok(not seen[p.y * 1000 + p.x], "one pile a tile"); seen[p.y * 1000 + p.x] = true
  end
  eq(total, loot.gold)
  eq(loot.piles[1].x, r.lootAt.x); eq(loot.piles[1].y, r.lootAt.y)
  enterRoom(game, id)
  local tiles = game:LootTiles(id)
  eq(#tiles, n)
  for i, t in ipairs(tiles) do
    local ev = stepOnto(game, t)
    ok(has(ev, "gold"))
    eq(game.run.cleared[id] == true, i == n, "cleared with the last pile")
  end
  eq(game.run.gold, total); eq(game:Loot(id), nil)
end)

test("a chest's Reverie you already hold by the time you reach it turns to gold", function()
  local game, id = gameWith("chest", function(g, rid) return g:Loot(rid).kind == "reverie" end)
  local loot = game:Loot(id)
  game.run.reveries[loot.id] = true
  local ev = stepOnto(game, game.floor.rooms[id].lootAt)
  eq(has(ev, "chest").contents, "gold"); eq(game.run.gold, loot.gold)
end)

test("a found item: Equip puts the old piece in the bag; To bag refuses when full", function()
  local game, id = gameWith("chest", function(g, rid) return g:Loot(rid).kind == "item" end)
  stepOnto(game, game.floor.rooms[id].lootAt)
  local p = game.run.pending
  ok(p)
  eq(game:Step(1, 0), false, "a pending find blocks walking")
  local slot = E.Slot(p.item)
  local old = game.run.gear[slot]
  ok(game:TakePending("equip"))
  eq(game.run.gear[slot], p.item); eq(game.run.bag[1], old)
  for i = 1, B.economy.bag do game.run.bag[i] = E.NewItem("dagger", 1) end
  game.run.pending = { item = E.NewItem("wand", 2), source = "chest" }
  local no, why = game:TakePending("bag")
  eq(no, false); eq(why, "bagFull")
  ok(game:TakePending("leave")); eq(game.run.pending, nil)
end)

-- Vendors --------------------------------------------------------------------------

-- Steps up to the vendor's counter from one tile back.
local function toCounter(game, id)
  local x, y, dy = game:CounterFront(id)
  game.run.player = { x = x, y = y - dy }
  local _, ev = game:Step(0, dy)
  return ev
end

test("a vendor room: the goblin inside a U of counter on the far wall, shelves of stock behind", function()
  local game, id = gameWith("vendor")
  local r, T = game.floor.rooms[id], ns.MapGen.T
  eq(r.w, 7); eq(r.h, 5)
  eq(game:tile(r.keeper.x, r.keeper.y), T.KEEPER)
  local far = r.facing == 1 and r.y or r.y + r.h - 1
  eq(r.keeper.y, far + r.facing, "one row out from the far wall")
  eq(#r.counter, 9); eq(#r.shelf, 5)
  for _, s in ipairs(r.shelf) do eq(game:tile(s.x, s.y), T.KEEPER) end
  -- The shelves show the stock, and a sold item leaves its shelf.
  local stock = game:Shop(id)
  eq(game:ShelfEntry(id, r.shelf[1].x, r.shelf[1].y), stock[1])
  stock[1].sold = true
  eq(game:ShelfEntry(id, r.shelf[1].x, r.shelf[1].y), nil)
  stock[1].sold = nil
  for _, c in ipairs(r.counter) do eq(game:tile(c.x, c.y), T.COUNTER) end
  eq(game:IsWalkable(r.keeper.x, r.keeper.y), false)
  local x, y = game:CounterFront(id)
  eq(game:tile(x, y), T.FLOOR)
  -- The counter doesn't block sight: the goblin is seen from the doorway.
  enterRoom(game, id)
  ok(game:IsVisible(r.keeper.x, r.keeper.y))
end)

test("walking into a vendor room opens nothing; stepping up to the counter opens the trade once", function()
  local game, id = gameWith("vendor")
  local ev = enterRoom(game, id)
  eq(has(ev, "vendor"), nil); eq(game:VendorRoom(), nil)
  ev = toCounter(game, id)
  ok(has(ev, "vendor")); eq(game:VendorRoom(), id)
  -- Along the counter: still trading, no new event.
  local _, ev2 = game:Step(1, 0)
  eq(has(ev2, "vendor"), nil); eq(game:VendorRoom(), id)
end)

test("a vendor rolls its stock once: a weapon, an armor, a trinket, a Reverie and rations", function()
  local game, id = gameWith("vendor")
  local ev = toCounter(game, id)
  ok(has(ev, "vendor")); eq(game:VendorRoom(), id)
  local stock = game:Shop(id)
  eq(#stock, 5)
  eq(E.Slot(stock[1].item), "weapon"); eq(E.Slot(stock[2].item), "armor")
  eq(E.Slot(stock[3].item), "trinket"); eq(stock[3].item.q, 1); eq(stock[3].price, B.economy.trinketPrice[1])
  eq(stock[4].kind, "reverie"); eq(stock[5].kind, "ration")
  eq(stock[1].price, B.economy.quality[stock[1].item.q].price)
  ok(game:Shop(id) == stock, "the same stock on the next visit")
end)

test("vendors never stock white gear (D156); chests still can", function()
  local game = gameWith("vendor")
  for floor = 1, 3 do
    game.run.floorIndex, game.run.shops = floor, {}
    for i = 1, 40 do
      local stock = game:Shop("probe" .. i)
      for _, e in ipairs(stock) do
        if e.kind == "item" and not E.IsTrinket(e.item) then ok(e.item.q >= 2, "floor " .. floor .. " shop " .. i) end
      end
    end
  end
  ok(B.economy.findQuality[1][1] > 0, "whites stay in chests, to sell")
end)

test("buying needs the gold; an item waits as a find, a ration goes in the pack", function()
  local game, id = gameWith("vendor")
  toCounter(game, id)
  local no, why = game:Buy(1)
  eq(no, false); eq(why, "gold")
  game.run.gold = 200
  local price = game:Shop(id)[1].price
  ok(game:Buy(1))
  eq(game.run.gold, 200 - price); ok(game.run.pending)
  no, why = game:Buy(1)
  eq(no, false); eq(why, "pending")
  game:TakePending("leave")
  no, why = game:Buy(1)
  eq(no, false); eq(why, "sold")
  local rations = #game.run.rations
  ok(game:Buy(5)); eq(#game.run.rations, rations + 1)
  ok(game:Buy(4)); ok(State.HasReverie(game.run, game:Shop(id)[4].id))
end)

test("selling at a vendor returns a third of the price; only at a vendor", function()
  local game, id = gameWith("vendor")
  game.run.bag[1] = E.NewItem("wand", 2)
  local no, why = game:Sell(1)
  eq(no, false); eq(why, "noVendor")
  enterRoom(game, id)
  eq(select(2, game:Sell(1)), "noVendor", "in the room but not at the counter")
  toCounter(game, id)
  ok(game:Sell(1))
  eq(game.run.gold, math.floor(B.economy.quality[2].price / 3)); eq(#game.run.bag, 0)
end)

-- Temper (D143) ------------------------------------------------------------------

test("Temper at the rest site raises a worn piece a step, up to Epic", function()
  local game = newGame()
  game.run.stage = "rest"
  ok(game:RestChoice("temper", "weapon"))
  eq(game.run.gear.weapon.q, 2); eq(game.run.stage, "bossDoor")
  game.run.stage = "rest"
  game.run.gear.armor.q = 4
  local no, why = game:RestChoice("temper", "armor")
  eq(no, false); eq(why, "maxed")
  game.run.hp = 40
  ok(game:RestChoice("temper", "weapon")); eq(game.run.gear.weapon.q, 3)
end)

-- The side-room pool (D140) ----------------------------------------------------

test("side rooms are fights, elites, chests or vendors; never shrines or events", function()
  for i = 1, 60 do
    local f = ns.MapGen.Generate("pool" .. i)
    for _, r in ipairs(f.rooms) do
      if r.kind == "side" then ok(ns.MapGen.SIDE_IN_USE[r.icon], "icon " .. tostring(r.icon)) end
    end
  end
end)

test("a version-3 save gains gold, starting gear, a bag and Reveries", function()
  local run = { seed = "old", floorIndex = 2, explored = {}, cleared = {}, spec = "frost", hp = 40,
                rations = { "normal" }, stage = "floor" }
  local db = { schemaVersion = 3, run = run }
  ns.Save.migrations.DreamfoldRunDB[4](db)
  eq(run.gold, 0); eq(run.gear.weapon.base, "staff"); eq(#run.bag, 0); eq(#run.reveries, 0); eq(run.hp, 40)
end)
