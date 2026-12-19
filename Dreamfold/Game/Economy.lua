-- The run's economy (session 13, D136-D143): gold, gear, the bag, Reveries, chests, the vendor
-- and Temper. Pure Lua, no WoW API. These are State methods (Game/State.lua), kept here so the
-- run's movement and fights stay readable there.
--
-- Run fields (State.FillRunDefaults):
--   gold      the run's gold (lost when the run ends, D22)
--   gear      { weapon = item, armor = item, trinket = item or nil }; item = { base, q } (Data/Items.lua)
--   bag       list of items, at most Balance.economy.bag
--   reveries  list of Reverie ids held (each at most once)
--   pending   { item, source } a found or bought item waiting on Equip / To bag / Leave
--   offer     { ids = {...}, source } a Reverie pick waiting (an elite's 1 of 3), or with
--             relics = true a Heart's boss relics
--   relics    list of boss relic ids held (D205)
--   ember     a Heart Ember held (D207); emberTaken: one was, so no more are offered
--   graceUsed the Shroud's effect is spent for this act
--   shops     { [roomId] = stock } this floor's vendors, rolled on first entry (seeded)
-- A pending item or offer blocks walking on, as a due talent does.

local ADDON, ns = ...

local State = ns.State
local Economy = {}
ns.Economy = Economy

local function E() return ns.Balance.economy end
local function RV() return ns.Balance.reveries end

-- A weighted pick: weights is a list of numbers; returns the index.
local function weighted(rng, weights)
  local total = 0
  for _, w in ipairs(weights) do total = total + w end
  if total <= 0 then return 1 end
  local roll = rng:float() * total
  for i, w in ipairs(weights) do
    roll = roll - w
    if roll < 0 then return i end
  end
  return #weights
end

---------------------------------------------------------------------------
-- Items and Reveries: numbers
---------------------------------------------------------------------------

-- Can this run's spec use entry (a Reverie, trinket or relic's data)? `spec` names one spec;
-- `resource` any spec that has it, such as "mana" (D199, D209). Neither: everyone can.
function Economy.Fits(run, entry)
  local spec = run.spec or "frost"
  if entry.spec and entry.spec ~= spec then return false end
  if entry.resource and (ns.Balance.heroes[spec][entry.resource] or 0) <= 0 then return false end
  if entry.moveCost then
    local casts = false
    for _, id in ipairs(ns.Specs[spec].abilities) do casts = casts or (ns.Balance.abilities[id].moveCost or 0) > 0 end
    if not casts then return false end
  end
  return true
end

-- The bases this run's spec finds in a slot, in a fixed order (D209).
function Economy.Bases(run, slot)
  if slot ~= "trinket" then return ns.Specs[run.spec or "frost"].gear[slot] end
  local list = {}
  for _, id in ipairs(ns.Items.trinkets) do
    if Economy.Fits(run, ns.Items.bases[id]) then list[#list + 1] = id end
  end
  return list
end

function Economy.NewItem(base, q) return { base = base, q = q or 1 } end

function Economy.Slot(item) return ns.Items.bases[item.base].slot end

function Economy.IsTrinket(item) return Economy.Slot(item) == "trinket" end

-- Where Temper and merging stop: Epic, or a trinket's + (D204).
function Economy.MaxQ(item) return Economy.IsTrinket(item) and 2 or E().maxQuality end

-- Is the item's effect awake (Epic and up, D203)?
function Economy.Awake(item) return item.q >= E().maxQuality end

-- What an item adds: { damage, hp, price }.
function Economy.Quality(item) return E().quality[item.q] end

function Economy.Price(item)
  if Economy.IsTrinket(item) then return E().trinketPrice[item.q] end
  return E().quality[item.q].price
end
function Economy.SellPrice(item) return math.floor(Economy.Price(item) * E().sellShare) end

-- The Legendary this run could make for a slot (D207), or nil.
function Economy.Legendary(run, slot)
  for _, id in ipairs(ns.Items.legendaries) do
    local b = ns.Items.bases[id]
    if b.slot == slot and Economy.Fits(run, b) then return id end
  end
end

function Economy.IsLegendary(item) return ns.Items.bases[item.base].legendary == true end

local LEGENDARY = 5 -- its step in economy.quality

function Economy.NewLegendary(base) return Economy.NewItem(base, LEGENDARY) end

function Economy.HasRelic(run, id)
  for _, r in ipairs(run.relics or {}) do if r == id then return true end end
  return false
end

function State.HasReverie(run, id)
  for _, r in ipairs(run.reveries or {}) do if r == id then return true end end
  return false
end

-- Extra max HP from gear and Reveries (State.MaxHp adds it).
function Economy.BonusHp(run)
  local hp = 0
  if run.gear and run.gear.armor then hp = hp + Economy.Quality(run.gear.armor).hp end
  if State.HasReverie(run, "mantle") then hp = hp + RV().mantle.hp end
  if Economy.HasRelic(run, "slippers") then hp = hp + ns.Balance.relics.slippers.hp end
  return hp
end

-- Extra damage per damaging hit from the weapon.
function Economy.GearDamage(run)
  local w = run.gear and run.gear.weapon
  return w and Economy.Quality(w).damage or 0
end

-- The fight rules the hero carries into a fight (Combat.AddHero's mods; D141: generic only).
-- An awake item's effect goes in under its own name, with its numbers (Balance.items).
function Economy.HeroMods(run)
  local mods = { damage = Economy.GearDamage(run) }
  mods.weapon = run.gear and run.gear.weapon and run.gear.weapon.base -- Weaponmaster reads its kind (D202)
  for _, slot in ipairs(ns.Items.slots) do
    local item = run.gear and run.gear[slot]
    local base = item and ns.Items.bases[item.base]
    if base and base.longReach then mods.longReach = true end
    if base and base.effect and Economy.Awake(item) and not (base.oncePerAct and run.graceUsed) then mods[base.effect] = ns.Balance.items[item.base] end
  end
  mods.reveries = #(run.reveries or {}) -- Dream-Rime, Anger Management (T5)
  local trinket = run.gear and run.gear.trinket
  if trinket then mods.trinket = { id = trinket.base, q = trinket.q } end
  if State.HasReverie(run, "opening") then mods.firstHit = RV().opening.damage end
  if State.HasReverie(run, "quickened") then mods.freeCast = true end
  if State.HasReverie(run, "bloom") then mods.bloom = RV().bloom.heal end
  if State.HasReverie(run, "sleeper") then mods.missMove = RV().sleeper.move end
  if State.HasReverie(run, "dominoes") then mods.overkill = RV().dominoes.range end
  if State.HasReverie(run, "lucid") then mods.killAction = RV().lucid.actions end
  if State.HasReverie(run, "clearwater") then mods.maxMana = RV().clearwater.mana end
  if State.HasReverie(run, "motes") then mods.mote = RV().motes.mana end
  if State.HasReverie(run, "moment") then mods.shatterReady = ns.Reveries.moment.readies end
  if State.HasReverie(run, "lingering") then mods.carryRage = RV().lingering.rage end -- Arms (D212)
  if State.HasReverie(run, "harvest") then mods.killRage = RV().harvest.rage end
  if State.HasReverie(run, "momentum") then mods.killReady = ns.Reveries.momentum.readies end
  local RL = ns.Balance.relics
  for _, id in ipairs(run.relics or {}) do
    local r = RL[id]
    if id == "slippers" then mods.move = r.move
    elseif id == "signet" then mods.damage, mods.taken, mods.signet = mods.damage + r.damage, r.taken, r.damage
    elseif id == "watch" then mods.startActions, mods.holdInstants = r.actions, r.held
    elseif id == "vial" then mods.regen, mods.startMana = r.regen, r.start
    elseif id == "crystal" then mods.easyFreeze, mods.slowBlink = r.resolve, r.cooldown
    elseif id == "boilingblood" then mods.startRage, mods.hitRage = r.start, r.hit
    elseif id == "creed" then mods.creed = r end
  end
  return mods
end

-- Rules on the fight itself: Frayed Echoes' lost enemy HP.
function Economy.FightRules(run)
  return { enemyHpLoss = State.HasReverie(run, "frayed") and RV().frayed.hp or nil }
end

-- Changes max HP without minting HP: current HP moves by the same amount (at least 1, at most
-- max). Swapping armor out and back in is then worth nothing.
local function keepingHp(run, change)
  local before = State.MaxHp(run)
  change()
  local after = State.MaxHp(run)
  run.hp = math.max(1, math.min(after, run.hp + (after - before)))
end
Economy.KeepingHp = keepingHp

---------------------------------------------------------------------------
-- Gold
---------------------------------------------------------------------------

-- What a won fight pays: a path fight 8-12 (seeded), a plain fight side room twice that, an
-- elite a flat sum; Glinting Purse adds its share. The boss pays nothing (the act ends).
function State:FightGold(fight)
  local run = self.run
  local g = E().gold
  local amount
  if fight.kind == "boss" then return 0 end
  if fight.kind == "elite" then
    amount = g.elite
  else
    local seed = ns.Combat.FightSeed(run.seed, State.FloorKey(run), fight.room) .. "/gold"
    amount = ns.RNG.new(seed):int(g.fight[1], g.fight[2])
    local r = self.floor.rooms[fight.room]
    if r and r.kind == "side" then amount = amount * g.sideFight end
  end
  if State.HasReverie(run, "purse") then amount = math.floor(amount * (1 + RV().purse.gold) + 0.5) end
  return amount
end

function State:AddGold(amount, events, source)
  self.run.gold = (self.run.gold or 0) + amount
  events[#events + 1] = { type = "gold", amount = amount, source = source }
end

---------------------------------------------------------------------------
-- Reveries: offers and picks
---------------------------------------------------------------------------

-- Up to n Reveries the run doesn't hold, drawn by rarity without repeats.
function Economy.RollReveries(run, rng, n)
  local left = {}
  for _, id in ipairs(ns.Reveries.order) do
    if not State.HasReverie(run, id) and Economy.Fits(run, ns.Reveries[id]) then left[#left + 1] = id end
  end
  local out = {}
  while #out < n and #left > 0 do
    local weights = {}
    for i, id in ipairs(left) do weights[i] = E().rarity[ns.Reveries[id].rarity] or 1 end
    local i = weighted(rng, weights)
    out[#out + 1] = table.remove(left, i)
  end
  return out
end

-- Gains Reverie id (Dreamer's Mantle's HP comes with it).
function State:GainReverie(id, events)
  local run = self.run
  if State.HasReverie(run, id) then return false end
  keepingHp(run, function() run.reveries[#run.reveries + 1] = id end)
  events[#events + 1] = { type = "reverie", id = id }
  return true
end

function State:Offer() return self.run.offer end

-- Boss relics (D205): up to n this run can use and doesn't hold. One of them may be a Heart Ember
-- instead (D207), until the run has taken one.
function Economy.RollRelics(run, rng, n)
  local left, out = {}, {}
  for _, id in ipairs(ns.Relics.order) do
    if Economy.Fits(run, ns.Relics[id]) and not Economy.HasRelic(run, id) then left[#left + 1] = id end
  end
  while #out < n and #left > 0 do out[#out + 1] = table.remove(left, rng:int(1, #left)) end
  if rng:chance(E().emberChance) and not run.emberTaken then out[rng:int(1, math.max(1, #out))] = "ember" end
  return out
end

-- Takes one of a Heart's relics, or the Ember.
function State:PickRelic(id)
  if not self:idle() then return false, "busy" end
  local run, found = self.run, false
  if not (run.offer and run.offer.relics) then return false, "noOffer" end
  for _, o in ipairs(run.offer.ids) do found = found or o == id end
  if not found then return false, "option" end
  run.offer = nil
  if id == "ember" then run.ember, run.emberTaken = true, true
  else keepingHp(run, function() run.relics[#run.relics + 1] = id end) end
  return true, { { type = "relic", id = id } }
end

-- Leaves them all, for gold.
function State:LeaveRelics()
  if not self:idle() then return false, "busy" end
  local run = self.run
  if not (run.offer and run.offer.relics) then return false, "noOffer" end
  run.offer = nil
  local events = { { type = "relicsLeft" } }
  self:AddGold(E().relicLeave, events, "relics")
  return true, events
end

-- Picks one of the waiting offer's Reveries.
function State:PickReverie(id)
  if not self:idle() then return false, "busy" end
  local offer = self.run.offer
  if not offer or offer.relics then return false, "noOffer" end
  local found
  for _, o in ipairs(offer.ids) do if o == id then found = true end end
  if not found then return false, "option" end
  self.run.offer = nil
  local events = {}
  self:GainReverie(id, events)
  return true, events
end

---------------------------------------------------------------------------
-- Items: finding, equipping, the bag
---------------------------------------------------------------------------

function State:Pending() return self.run.pending end

function State:BagFull() return #self.run.bag >= E().bag end

-- Wears item in its slot. The piece it replaces goes to the bag, or is left behind if the bag
-- is full. Returns the replaced piece and whether it was kept.
local function wear(run, item)
  local slot = Economy.Slot(item)
  local old = run.gear[slot]
  keepingHp(run, function() run.gear[slot] = item end)
  if old and #run.bag < E().bag then
    run.bag[#run.bag + 1] = old
    return old, true
  end
  return old, false
end

-- Merging (D208): two of the same item at the same quality become one of the next, up to Epic
-- (two plain trinkets: a +),
-- anywhere between fights, for free.
local function same(a, b) return a.base == b.base and a.q == b.q end

-- What item would merge with: "worn", or a bag index, or nil. The worn piece comes first, so a
-- merge upgrades what you wear. skip: the item's own bag index.
function Economy.Match(run, item, skip)
  if item.q >= Economy.MaxQ(item) then return nil end
  local worn = run.gear[Economy.Slot(item)]
  if worn and same(worn, item) then return "worn" end
  for i, b in ipairs(run.bag) do
    if i ~= skip and same(b, item) then return i end
  end
end

-- What a merge makes.
function Economy.Merged(item) return Economy.NewItem(item.base, item.q + 1) end

-- Puts the merged item where its partner is. A worn piece stays worn.
local function mergeInto(run, item, at)
  local made = Economy.Merged(item)
  if at == "worn" then keepingHp(run, function() run.gear[Economy.Slot(item)] = made end)
  else run.bag[at] = made end
  return { type = "merged", item = made, worn = at == "worn" }
end

-- Merges bag item i with its match.
function State:Merge(i)
  if not self:idle() then return false, "busy" end
  local run = self.run
  local item = run.bag[i]
  if not item then return false, "none" end
  local at = Economy.Match(run, item, i)
  if not at then return false, "noMatch" end
  local event = mergeInto(run, item, at)
  table.remove(run.bag, i)
  return true, { event }
end

-- Settles the pending item: "equip", "bag", "leave", or "merge" with its match (a full bag is fine).
function State:TakePending(how)
  if not self:idle() then return false, "busy" end
  local run = self.run
  local p = run.pending
  if not p then return false, "none" end
  local events = {}
  if how == "equip" then
    local old, kept = wear(run, p.item)
    events[#events + 1] = { type = "equipped", item = p.item, old = old, kept = kept }
  elseif how == "bag" then
    if self:BagFull() then return false, "bagFull" end
    run.bag[#run.bag + 1] = p.item
    events[#events + 1] = { type = "bagged", item = p.item }
  elseif how == "merge" then
    local at = Economy.Match(run, p.item)
    if not at then return false, "noMatch" end
    events[#events + 1] = mergeInto(run, p.item, at)
  elseif how == "leave" then
    events[#events + 1] = { type = "leftItem", item = p.item }
  else
    return false, "choice"
  end
  run.pending = nil
  return true, events
end

-- Wears bag item i; the worn piece takes its place in the bag.
function State:Equip(i)
  if not self:idle() then return false, "busy" end
  local run = self.run
  local item = run.bag[i]
  if not item then return false, "none" end
  local slot = Economy.Slot(item)
  local old = run.gear[slot]
  keepingHp(run, function() run.gear[slot] = item end)
  if old then run.bag[i] = old else table.remove(run.bag, i) end
  return true, { { type = "equipped", item = item, old = old, kept = old ~= nil } }
end

-- Drops bag item i for good.
function State:Discard(i)
  if not self:idle() then return false, "busy" end
  local item = self.run.bag[i]
  if not item then return false, "none" end
  table.remove(self.run.bag, i)
  return true, { { type = "discarded", item = item } }
end

---------------------------------------------------------------------------
-- Side rooms: chests and vendors (D139, D140)
---------------------------------------------------------------------------

local function sideRoom(self, roomId)
  local r = roomId and self.floor.rooms[roomId]
  return r and r.kind == "side" and r or nil
end

-- The vendor room whose counter the tile x, y (open floor) touches, 8 ways; or nil.
function State:CounterRoom(x, y)
  local T = ns.MapGen.T
  if self:tile(x, y) ~= T.FLOOR then return nil end
  local roomId = self.floor.roomAt[self:index(x, y)]
  local r = sideRoom(self, roomId)
  if not (r and r.icon == "vendor") then return nil end
  for ny = y - 1, y + 1 do
    for nx = x - 1, x + 1 do
      if self:tile(nx, ny) == T.COUNTER then return roomId end
    end
  end
end

-- The open tile facing the goblin across the counter, and the step (dy) that reaches it from
-- the door's side: x, y, dy.
function State:CounterFront(roomId)
  local r = self.floor.rooms[roomId]
  local k, f = r.keeper, r.facing
  return k.x, k.y + 2 * f, -f
end

-- The shelf tile showing stock entry i (cosmetic: the shelves behind the goblin), or nil.
function State:ShelfEntry(roomId, x, y)
  local r = self.floor.rooms[roomId]
  for i, s in ipairs(r and r.shelf or {}) do
    if s.x == x and s.y == y then
      local e = self:Shop(roomId)[i]
      if e and not e.sold then return e end
      return nil
    end
  end
end

-- The vendor room you can trade in: you're standing at its counter (session 13 refinement).
function State:VendorRoom()
  local p = self.run.player
  return self:CounterRoom(p.x, p.y)
end

-- A trinket is always found plain (D204).
local function rollTrinket(run, rng) return Economy.NewItem(rng:pick(Economy.Bases(run, "trinket")), 1) end

local function rollItem(run, rng, weights)
  if rng:chance(E().chest.trinketShare) then return rollTrinket(run, rng) end
  local slot = rng:pick(ns.Items.slots)
  local base = rng:pick(Economy.Bases(run, slot))
  return Economy.NewItem(base, weighted(rng, weights))
end

-- The quality weights where the run is: by floor, then the late act's own row, the only one with
-- Epics (D213). which: "findQuality" or "shopQuality".
local function qualityRow(run, which)
  if (run.act or 1) >= E().lateAct then return E()[which .. "Late"] end
  return E()[which][math.min(State.RunFloor(run), #E()[which])]
end

-- A chest room's find (session 13 refinement: it lies on the floor at room.lootAt), rolled
-- once per room from the floor's seed and kept in run.loot until picked up. Returns
-- { kind = "gold", gold, piles } | { kind = "item", item, gold } | { kind = "reverie", id, gold },
-- or nil once taken. gold is the fallback if a Reverie is held by the time you reach it.
-- Gold lies in piles = { {kind = "gold", gold, x, y}... } on separate tiles, the first at
-- room.lootAt, each picked up on its own; the room is cleared with the last one.
function State:Loot(roomId)
  local run = self.run
  if run.cleared[roomId] then return nil end
  run.loot = run.loot or {}
  if run.loot[roomId] then return run.loot[roomId] end
  local c = E().chest
  local rng = ns.RNG.new(State.FloorSeed(run.seed, State.FloorKey(run)) .. "/chest/" .. roomId)
  local kind = ({ "gold", "item", "reverie" })[weighted(rng, { c.gold, c.gear, c.reverie })]
  local loot = { kind = kind, gold = rng:int(c.goldAmount[1], c.goldAmount[2]) }
  if kind == "reverie" then
    loot.id = Economy.RollReveries(run, rng, 1)[1]
    if not loot.id then loot.kind = "gold" end -- every Reverie held: gold instead
  elseif kind == "item" then
    loot.item = rollItem(run, rng, qualityRow(run, "findQuality"))
  end
  if loot.kind == "gold" then
    local r = self.floor.rooms[roomId]
    local n = rng:int(c.piles[1], c.piles[2])
    local tiles = {}
    for _, t in ipairs(rng:shuffle(ns.MapGen.AwayFromDoors(self.floor, r, 1))) do
      if not (t.x == r.lootAt.x and t.y == r.lootAt.y) then tiles[#tiles + 1] = t end
    end
    table.insert(tiles, 1, r.lootAt)
    n = math.min(n, #tiles)
    loot.piles = {}
    for i = 1, n do -- as even as the total allows, the larger piles first
      local share = math.floor(loot.gold / n) + (i <= loot.gold % n and 1 or 0)
      loot.piles[i] = { kind = "gold", gold = share, x = tiles[i].x, y = tiles[i].y }
    end
  end
  run.loot[roomId] = loot
  return loot
end

-- What lies on tile x, y of a chest room: a gold pile, or the item or Reverie find; or nil.
function State:LootAt(roomId, x, y)
  local r = self.floor.rooms[roomId]
  if not (r and r.kind == "side" and r.icon == "chest" and r.lootAt) then return nil end
  local loot = self:Loot(roomId)
  if not loot then return nil end
  if loot.piles then
    for _, p in ipairs(loot.piles) do if p.x == x and p.y == y then return p end end
    return nil
  end
  if r.lootAt.x == x and r.lootAt.y == y then return loot end
end

-- The tiles of a chest room that still hold something.
function State:LootTiles(roomId)
  local loot, r = self:Loot(roomId), self.floor.rooms[roomId]
  if not loot then return {} end
  if loot.piles then
    local list = {}
    for _, p in ipairs(loot.piles) do list[#list + 1] = { x = p.x, y = p.y } end
    return list
  end
  return { { x = r.lootAt.x, y = r.lootAt.y } }
end

-- Picks up what lies on x, y in a chest room: a gold pile, or the find. Gold and Reveries are
-- taken at once; an item waits as run.pending for Equip / To bag / Leave.
function State:TakeLoot(roomId, events, x, y)
  local run = self.run
  local loot = self:Loot(roomId)
  local here = loot and self:LootAt(roomId, x, y)
  if not here then return false end
  if loot.piles then
    for i, p in ipairs(loot.piles) do if p == here then table.remove(loot.piles, i) break end end
    events[#events + 1] = { type = "chest", contents = "gold" }
    self:AddGold(here.gold, events, "chest")
    if #loot.piles == 0 then run.cleared[roomId] = true; run.loot[roomId] = nil end
    return true
  end
  run.cleared[roomId] = true
  run.loot[roomId] = nil
  if loot.kind == "reverie" and not (run.reveries or {})[loot.id] then
    events[#events + 1] = { type = "chest", contents = "reverie" }
    self:GainReverie(loot.id, events)
  elseif loot.kind == "item" then
    run.pending = { item = loot.item, source = "chest" }
    events[#events + 1] = { type = "chest", contents = "item", item = loot.item }
  else
    events[#events + 1] = { type = "chest", contents = "gold" }
    self:AddGold(loot.gold, events, "chest")
  end
  return true
end

-- A vendor's stock, rolled once per room from the floor's seed: 1 weapon, 1 armor, 1 trinket, 1 Reverie
-- the run didn't hold then, and rations. Entries: { kind = "item"|"reverie"|"ration", item, id,
-- price, sold }.
function State:Shop(roomId)
  local run = self.run
  run.shops = run.shops or {}
  if run.shops[roomId] then return run.shops[roomId] end
  local rng = ns.RNG.new(State.FloorSeed(run.seed, State.FloorKey(run)) .. "/shop/" .. roomId)
  local q = qualityRow(run, "shopQuality")
  local stock = {}
  for _, slot in ipairs(ns.Items.slots) do
    local item = Economy.NewItem(rng:pick(Economy.Bases(run, slot)), weighted(rng, q))
    stock[#stock + 1] = { kind = "item", item = item, price = Economy.Price(item) }
  end
  local rev = Economy.RollReveries(run, rng, 1)[1]
  if rev then stock[#stock + 1] = { kind = "reverie", id = rev, price = E().reveriePrice } end
  stock[#stock + 1] = { kind = "ration", price = E().rationPrice }
  local trinket = rollTrinket(run, rng)
  table.insert(stock, #ns.Items.slots + 1, { kind = "item", item = trinket, price = Economy.Price(trinket) })
  run.shops[roomId] = stock
  return stock
end

function State:CanBuy(i)
  local run = self.run
  if not self:idle() then return false, "busy" end
  if run.pending or run.offer then return false, "pending" end
  local roomId = self:VendorRoom()
  if not roomId then return false, "noVendor" end
  local e = self:Shop(roomId)[i]
  if not e then return false, "none" end
  if e.sold then return false, "sold" end
  if (run.gold or 0) < e.price then return false, "gold" end
  if e.kind == "ration" and #run.rations >= ns.Balance.run.ration.cap then return false, "cap" end
  if e.kind == "reverie" and State.HasReverie(run, e.id) then return false, "held" end
  return true
end

-- Buys stock entry i. An item becomes the pending find (Equip / To bag / Leave).
function State:Buy(i)
  local okB, why = self:CanBuy(i)
  if not okB then return false, why end
  local run = self.run
  local e = self:Shop(self:VendorRoom())[i]
  run.gold = run.gold - e.price
  local events = { { type = "bought", kind = e.kind, price = e.price, item = e.item, id = e.id } }
  if e.kind == "item" then
    e.sold = true
    run.pending = { item = e.item, source = "vendor" }
  elseif e.kind == "reverie" then
    e.sold = true
    self:GainReverie(e.id, events)
  else
    run.rations[#run.rations + 1] = "normal"
  end
  return true, events
end

-- Sells bag item i to the vendor you stand with.
function State:Sell(i)
  if not self:idle() then return false, "busy" end
  if not self:VendorRoom() then return false, "noVendor" end
  local item = self.run.bag[i]
  if not item then return false, "none" end
  table.remove(self.run.bag, i)
  local price = Economy.SellPrice(item)
  self.run.gold = (self.run.gold or 0) + price
  return true, { { type = "sold", item = item, price = price } }
end

---------------------------------------------------------------------------
-- Temper (D143): the rest site's third choice, +1 quality step on a worn piece, up to Epic
-- (a trinket: plain to +)
---------------------------------------------------------------------------

function Economy.CanTemper(run, slot)
  local item = run.gear and run.gear[slot]
  if not item then return false, "none" end
  if item.q >= Economy.MaxQ(item) and not Economy.Kindles(run, slot) then return false, "maxed" end
  return true
end

function State:CanTemper(slot) return Economy.CanTemper(self.run, slot) end

-- Could anything worn be tempered?
function Economy.AnyTemper(run)
  for _, slot in ipairs(ns.Items.worn) do if Economy.CanTemper(run, slot) then return true end end
  return false
end

-- Would a Temper here spend the Heart Ember to make a Legendary (D207)? Only a worn Epic. Returns
-- the Legendary's base, or nil.
function Economy.Kindles(run, slot)
  local item = run.gear and run.gear[slot]
  if not (run.ember and item) or Economy.IsTrinket(item) or Economy.IsLegendary(item) or item.q < E().maxQuality then return nil end
  return Economy.Legendary(run, slot)
end

-- Called from State:RestChoice once the stage checks pass.
function State:temper(slot, events)
  local okT, why = self:CanTemper(slot)
  if not okT then return false, why end
  local run = self.run
  local item = run.gear[slot]
  local legend = Economy.Kindles(run, slot)
  if legend then
    local made = Economy.NewLegendary(legend)
    run.ember = nil
    keepingHp(run, function() run.gear[slot] = made end)
    events[#events + 1] = { type = "kindled", slot = slot, item = made, from = item }
    return true
  end
  keepingHp(run, function() item.q = item.q + 1 end)
  events[#events + 1] = { type = "tempered", slot = slot, item = item }
  return true
end

