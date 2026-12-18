-- The economy's UI (session 13, UI/Gear.lua): the gear pane (B), the found-item card, the
-- vendor, the Reverie cards and the rest site's Temper buttons.

local wow = require("wow_stub")

local function boot()
  wow.install()
  DreamfoldRunDB = nil
  local ns = wow.loadAddon()
  wow.fire("ADDON_LOADED", "Dreamfold")
  wow.loadDevAddon() -- for its jumps (Tools/DreamfoldDev)
  wow.slash("")
  ns.GridRenderer.viewport:SetSize(600, 440)
  ns.GridRenderer.Rebuild()
  return ns
end

local function logHas(ns, text)
  for _, line in ipairs(ns.UI.logLines) do if line:find(text, 1, true) then return true end end
end

-- Starts a run on the first seed whose floor 1 has a side room with this icon; returns game, id.
local function runWith(ns, icon)
  for i = 1, 400 do
    ns.Explore.StartRun("gearui" .. i)
    local game = ns.Explore.GetGame()
    ns.State.SkipTalents(game.run)
    for id, r in ipairs(game.floor.rooms) do
      if r.kind == "side" and r.icon == icon then return game, id end
    end
    ns.Explore.Abandon()
  end
  error("no seed with a " .. icon)
end

-- Steps into room id from one of its doorways through the UI's Explore.Step.
local function enter(ns, game, roomId)
  local f = game.floor
  for _, i in ipairs(wow.sortedKeys(f.doors)) do
    if f.doors[i].room == roomId then
      local x, y = (i - 1) % f.w + 1, math.floor((i - 1) / f.w) + 1
      local r = f.rooms[roomId]
      for _, dir in ipairs({ { 1, 0 }, { -1, 0 }, { 0, 1 }, { 0, -1 } }) do
        local nx, ny = x + dir[1], y + dir[2]
        if nx >= r.x and ny >= r.y and nx < r.x + r.w and ny < r.y + r.h then
          game.run.player = { x = x, y = y }
          game:updateSight()
          ns.Explore.Step(dir[1], dir[2])
          return
        end
      end
    end
  end
end

test("B opens and closes the gear pane; it shows the starting gear, an empty bag and gold", function()
  local ns = boot()
  ns.Explore.StartRun("gearui")
  eq(DreamfoldGearPane:IsShown(), false)
  ns.Input.onAction("gear")
  eq(DreamfoldGearPane:IsShown(), true)
  ok(DreamfoldGearWorn1.name:GetText():find("Dreamwood Staff", 1, true))
  ok(DreamfoldGearWorn2.name:GetText():find("Initiate's Robe", 1, true))
  ok(DreamfoldGearPane.bagLabel:GetText():find("0/6", 1, true))
  eq(DreamfoldGearPane.gold:GetText(), "Gold 0")
  DreamfoldGearClose:Click()
  eq(DreamfoldGearPane:IsShown(), false)
  ok(ns.UI.blocks.you.status:GetText():find("^Gold 0"))
end)

test("the bag: a click wears an item; a right-click away from a vendor asks, then throws it away", function()
  local ns = boot()
  ns.Explore.StartRun("gearui")
  local game = ns.Explore.GetGame()
  game.run.bag = { ns.Economy.NewItem("wand", 3), ns.Economy.NewItem("garb", 2) }
  ns.Gear.Toggle()
  DreamfoldGearBag1:Click("LeftButton")
  eq(game.run.gear.weapon.base, "wand"); eq(game.run.bag[1].base, "staff")
  ok(logHas(ns, "Rimecut Wand"))
  DreamfoldGearBag2:Click("RightButton")
  eq(#game.run.bag, 2, "not yet: it asks first (session 23)")
  eq(DreamfoldConfirmDiscard:IsShown(), true)
  ok(DreamfoldConfirmDiscard.text:GetText():find("Throw away", 1, true))
  DreamfoldConfirmDiscardNo:Click()
  eq(DreamfoldConfirmDiscard:IsShown(), false); eq(#game.run.bag, 2, "Keep it: kept")
  DreamfoldGearBag2:Click("RightButton")
  DreamfoldConfirmDiscardYes:Click()
  eq(#game.run.bag, 1); eq(DreamfoldConfirmDiscard:IsShown(), false)
end)

test("the vendor opens at the counter; Buy needs gold, then the find card asks where it goes", function()
  local ns = boot()
  local game, id = runWith(ns, "vendor")
  enter(ns, game, id)
  eq(DreamfoldVendorPanel:IsShown(), false, "not on the threshold")
  local x, y, dy = game:CounterFront(id)
  game.run.player = { x = x, y = y - dy }
  game:updateSight()
  ns.Explore.Step(0, dy)
  eq(DreamfoldVendorPanel:IsShown(), true)
  eq(DreamfoldGearPane:IsShown(), true, "the shop opens your bag (session 18)")
  ok(logHas(ns, ns.L.logVendor))
  eq(DreamfoldVendorBuy1:IsEnabled(), false, "no gold yet")
  game.run.gold = 100
  ns.Gear.Update()
  DreamfoldVendorBuy1:Click()
  eq(DreamfoldFindPanel:IsShown(), true); eq(DreamfoldVendorPanel:IsShown(), false, "the find comes first")
  DreamfoldFindEquip:Click()
  eq(DreamfoldFindPanel:IsShown(), false); eq(DreamfoldVendorPanel:IsShown(), true)
  eq(DreamfoldVendorBuy1:GetText(), ns.L.vendorSold)
  eq(game.run.bag[1].base, "staff", "the old staff went to the bag")
  -- Selling: right-click in the bag while at the vendor (already open).
  local gold = game.run.gold
  DreamfoldGearBag1:Click("RightButton")
  eq(game.run.gold, gold + ns.Economy.SellPrice(ns.Economy.NewItem("staff", 1)))
  DreamfoldVendorClose:Click()
  eq(DreamfoldVendorPanel:IsShown(), false)
  eq(DreamfoldGearPane:IsShown(), false, "and closes it with the shop")
end)

test("a bag you open yourself at a shop stays open when the shop closes", function()
  local ns = boot()
  local game, id = runWith(ns, "vendor")
  enter(ns, game, id)
  local x, y, dy = game:CounterFront(id)
  game.run.player = { x = x, y = y - dy }
  game:updateSight()
  ns.Explore.Step(0, dy)
  eq(DreamfoldGearPane:IsShown(), true)
  ns.Gear.Toggle(); ns.Gear.Toggle() -- closed and opened again by hand
  DreamfoldVendorClose:Click()
  eq(DreamfoldGearPane:IsShown(), true)
end)

test("a chest room's find shows on its tile; stepping on it picks it up and logs it", function()
  local ns = boot()
  local game, id = runWith(ns, "chest")
  enter(ns, game, id)
  eq(game.run.cleared[id], nil, "walking in takes nothing")
  for _, at in ipairs(game:LootTiles(id)) do
    eq(ns.GridRenderer.LootIcon(game:LootAt(id, at.x, at.y)) ~= nil, true)
    for _, dir in ipairs({ { 1, 0 }, { -1, 0 }, { 0, 1 }, { 0, -1 } }) do
      local x, y = at.x - dir[1], at.y - dir[2]
      if game:tile(x, y) == ns.MapGen.T.FLOOR then
        game.run.player = { x = x, y = y }
        ns.Explore.Step(dir[1], dir[2])
        break
      end
    end
  end
  ok(game.run.cleared[id])
  ok(logHas(ns, "gold.") or logHas(ns, "You find"))
  if game.run.pending then
    eq(DreamfoldFindPanel:IsShown(), true)
    DreamfoldFindLeave:Click()
    eq(game.run.pending, nil)
  end
end)

test("hovering a find on the floor shows what it is; leaving it hides the tooltip", function()
  local ns = boot()
  local game, id = runWith(ns, "chest")
  local at = game.floor.rooms[id].lootAt
  game.run.explored[game:index(at.x, at.y)] = true
  local GR, vp = ns.GridRenderer, ns.GridRenderer.viewport
  local over, tile = vp.IsMouseOver, GR.TileAtCursor
  vp.IsMouseOver = function() return true end
  GR.TileAtCursor = function() return at.x, at.y end
  local lines, add = {}, GameTooltip.AddLine
  GameTooltip.AddLine = function(self, text) lines[#lines + 1] = text end
  ns.Gear.PollLoot()
  local loot = game:LootAt(id, at.x, at.y) -- the find, or the first gold pile
  ok(ns.Gear.hoverLoot == loot)
  eq(lines[#lines], ns.L.lootHint)
  if loot.kind == "gold" then eq(lines[1], ns.L.lootGold:format(loot.gold)) end
  GR.TileAtCursor = function() return at.x + 100, at.y end
  ns.Gear.PollLoot()
  eq(ns.Gear.hoverLoot, nil)
  -- With the window closed, its place shows nothing (WoW's IsMouseOver ignores hiding).
  GR.TileAtCursor = function() return at.x, at.y end
  ns.UI.Hide()
  ns.Gear.PollLoot()
  eq(ns.Gear.hoverLoot, nil, "closed: no tooltip")
  ns.UI.Show()
  vp.IsMouseOver, GR.TileAtCursor, GameTooltip.AddLine = over, tile, add
end)

test("the goblin trader: drawn behind the counter, a tooltip, a click walks you up to trade", function()
  local ns = boot()
  local game, id = runWith(ns, "vendor")
  enter(ns, game, id)
  ns.GridRenderer.Refresh()
  local k, goblin = game.floor.rooms[id].keeper, nil
  for i = 1, ns.GridRenderer.unitsShown do
    local u = ns.GridRenderer.units[i]
    if u.npc == "goblin" then goblin = u end
  end
  ok(goblin, "the goblin is drawn once in sight")
  eq(goblin.tileX, k.x); eq(goblin.tileY, k.y)
  local lines, add = {}, GameTooltip.AddLine
  GameTooltip.AddLine = function(self, text) lines[#lines + 1] = text end
  goblin:GetScript("OnEnter")(goblin)
  GameTooltip.AddLine = add
  eq(lines[1], ns.L.goblinName)
  -- A click on him walks up to the counter, and the trade opens there.
  ns.GridRenderer.onClick(k.x, k.y, "LeftButton")
  wow.tick(20)
  eq(game:VendorRoom(), id)
  eq(DreamfoldVendorPanel:IsShown(), true)
  DreamfoldVendorClose:Click()
  eq(DreamfoldVendorPanel:IsShown(), false)
  -- At the counter already: a click reopens it.
  ns.GridRenderer.onClick(k.x, k.y, "LeftButton")
  eq(DreamfoldVendorPanel:IsShown(), true)
end)

test("each trader is a seeded pick of the male or female goblin; /dreamfold goblin overrides", function()
  local ns = boot()
  local list = ns.NpcData["npc.goblin"]
  eq(#list, 2)
  local seen = {}
  for i = 1, 40 do
    ns.Explore.StartRun("goblin" .. i)
    local game = ns.Explore.GetGame()
    for id, r in ipairs(game.floor.rooms) do
      if r.keeper then
        local d = ns.GridRenderer.GoblinDisplay(game, id)
        eq(ns.GridRenderer.GoblinDisplay(game, id), d, "stable")
        seen[d] = true
      end
    end
    ns.Explore.Abandon()
  end
  ok(seen[7093] and seen[7909], "both show up")
  wow.slash("goblin")
  eq(ns.GridRenderer.GoblinDisplay(), list[2])
  wow.slash("goblin 1140")
  eq(ns.GridRenderer.GoblinDisplay(), 1140)
  ns.GridRenderer.goblinOverride = nil
end)

test("the shelves show the stock with tooltips; /dreamfold planks swaps the counter's wood", function()
  local ns = boot()
  local game, id = runWith(ns, "vendor")
  local r = game.floor.rooms[id]
  local s = r.shelf[1]
  game.run.explored[game:index(s.x, s.y)] = true
  local e = ns.Gear.StockAt(game, s.x, s.y)
  eq(e, game:Shop(id)[1])
  eq(ns.GridRenderer.StockIcon(e), ns.Items.bases[e.item.base].icon)
  local GR, vp = ns.GridRenderer, ns.GridRenderer.viewport
  local over, tile = vp.IsMouseOver, GR.TileAtCursor
  vp.IsMouseOver = function() return true end
  GR.TileAtCursor = function() return s.x, s.y end
  local lines, add = {}, GameTooltip.AddLine
  GameTooltip.AddLine = function(self, text) lines[#lines + 1] = text end
  ns.Gear.PollLoot()
  eq(lines[#lines], ns.L.shelfHint:format(e.price))
  vp.IsMouseOver, GR.TileAtCursor, GameTooltip.AddLine = over, tile, add
  local T = ns.MapGen.T
  wow.slash("planks")
  eq(GR.GROUND_KEY[T.COUNTER], "ground.vault.counter.alt")
  wow.slash("planks")
  eq(GR.GROUND_KEY[T.COUNTER], "ground.vault.counter")

  -- Buying takes the item off its shelf at once, and the counter has no grid lines.
  local x, y, dy = game:CounterFront(id)
  game.run.player = { x = x, y = y - dy }
  game:updateSight()
  ns.Explore.Step(0, dy)
  GR.Follow(true)
  local function cellAt(cx, cy) return GR.cells[(cy - GR.camY) * GR.cols + (cx - GR.camX) + 1] end
  eq(cellAt(s.x, s.y).icon:IsShown(), true)
  game.run.gold = 100
  ns.Gear.Update()
  DreamfoldVendorBuy1:Click()
  ok(game:Shop(id)[1].sold)
  eq(cellAt(s.x, s.y).icon:IsShown(), false, "gone from the shelf without a step")
  local c = r.counter[1]
  eq(cellAt(c.x, c.y).grid:IsShown(), false)
  eq(cellAt(x, y).grid:IsShown(), true)
  eq(cellAt(s.x, s.y).grid:IsShown(), true, "the shelves keep theirs")
end)

test("an elite's Reverie offer shows as cards; a click takes it", function()
  local ns = boot()
  ns.Explore.StartRun("gearui")
  local game = ns.Explore.GetGame()
  game.run.offer = { ids = { "mantle", "opening", "bloom" }, source = "elite" }
  ns.Act.Update()
  eq(DreamfoldTalentPanel:IsShown(), true)
  eq(DreamfoldTalentPanel.title:GetText(), ns.L.reverieTitle)
  eq(DreamfoldTalentCard3.name:GetText(), "Emerald Bloom")
  ok(DreamfoldTalentCard3.text:GetText():find("Rare", 1, true))
  DreamfoldTalentCard1:Click()
  ok(ns.State.HasReverie(game.run, "mantle")); eq(game.run.offer, nil)
  eq(DreamfoldTalentPanel:IsShown(), false)
  ok(logHas(ns, "Dreamer's Mantle"))
end)

test("the rest site offers Temper for each worn piece; Epic can't go higher", function()
  local ns = boot()
  ns.Explore.StartRun("gearui")
  local game = ns.Explore.GetGame()
  ns.State.SkipTalents(game.run)
  game.run.stage = "rest"
  game.run.gear.armor.q = 4
  ns.Act.Update()
  eq(ns.Act.restPanel:IsShown(), true)
  -- The item, the next rarity by name in its color, and the gain (session 14).
  ok(DreamfoldRestTemper1.name:GetText():find("Dreamwood Staff", 1, true))
  local text = DreamfoldRestTemper1.text:GetText()
  ok(text:find("Common|r to |cff1eff00Uncommon|r", 1, true), text)
  ok(text:find(ns.L.restTemperDmgTip:format(0, 1), 1, true), text)
  eq(DreamfoldRestTemper2:IsEnabled(), false)
  ok(DreamfoldRestTemper2.text:GetText():find("|cffa335eeEpic|r", 1, true))
  DreamfoldRestTemper2:Click() -- maxed: nothing happens
  eq(game.run.stage, "rest")
  DreamfoldRestTemper1:Click()
  eq(game.run.gear.weapon.q, 2); eq(game.run.stage, "bossDoor")
  ok(logHas(ns, "temper"))
end)

test("the rest site's cards: Rest, Forage (greyed when full), and armor's Temper says it heals", function()
  local ns = boot()
  ns.Explore.StartRun("gearui")
  local run = ns.Explore.GetGame().run
  local cards = ns.Act.RestCards(run)
  eq(cards[1].choice, "rest"); eq(cards[2].choice, "forage")
  eq(cards[2].enabled, #run.rations < ns.Balance.run.ration.cap)
  run.rations = { "normal", "normal", "normal" }
  cards = ns.Act.RestCards(run)
  eq(cards[2].enabled, false); eq(cards[2].text, ns.L.restForageFullText:format(3, 3))
  eq(cards[4].slot, "armor")
  ok(cards[4].text:find(ns.L.restTemperHpTip:format(0, 6), 1, true))
  ok(cards[4].text:find(ns.L.restTemperHeal:format(6), 1, true))
  run.gear.weapon = nil
  eq(ns.Act.RestCards(run)[3], nil)
end)

test("the floor gate's tooltip says where it leads and whether it's open", function()
  local ns = boot()
  ns.Explore.StartRun("gearui")
  local game = ns.Explore.GetGame()
  ns.State.SkipTalents(game.run)
  local ex = game.floor.exit
  eq(ns.Gear.GateTip(game, ex.x + 1, ex.y + 1), nil, "unexplored")
  for dy = 0, 1 do for dx = 0, 1 do game.run.explored[game:index(ex.x + dx, ex.y + dy)] = true end end
  local t = ns.Gear.GateTip(game, ex.x + 1, ex.y + 1)
  eq(t[1], ns.L.gateName); eq(t[2], ns.L.gateToFloor:format(2)); eq(t[3], ns.L.gateSealed)
  eq(ns.Gear.GateTip(game, ex.x - 1, ex.y), nil, "beside the gate")
  game.run.cleared[2], game.run.cleared[3] = true, true
  game.run.floorIndex = ns.Balance.run.floorsPerAct
  t = ns.Gear.GateTip(game, ex.x, ex.y)
  eq(t[2], ns.L.gateToRest); eq(t[3], ns.L.gateOpen); eq(t.open, true)
end)

-- WoW's fonts have no arrow glyphs: one drew as a box on the Temper button (session 13).
test("no shown string uses a glyph WoW's font lacks", function()
  local ns = boot()
  local bad = { "→", "←", "↑", "↓", "⇒" }
  local function scan(t, path)
    for k, v in pairs(t) do
      if type(v) == "table" then scan(v, path .. "." .. tostring(k))
      elseif type(v) == "string" then
        for _, g in ipairs(bad) do
          if v:find(g, 1, true) then error(("%s.%s has %s"):format(path, tostring(k), g)) end
        end
      end
    end
  end
  scan(ns.L, "L")
end)

test("the gear pane shows an empty trinket slot under the worn gear (session 16)", function()
  local ns = boot()
  ns.Explore.StartRun("trinket")
  ns.State.SkipTalents(ns.Explore.GetGame().run)
  ns.Gear.Toggle()
  ok(ns.Gear.pane:IsShown())
  local tr = DreamfoldGearTrinket
  eq(tr.name:GetText(), ns.L.gearTrinket); eq(tr.effect:GetText(), ns.L.gearTrinketEmpty)
  eq(select(3, tr:GetPoint(1)), -36 - #ns.Items.slots * 56, "the row after the last worn slot")
end)

test("a worn trinket shows in the pane, the shop and at the rest site", function()
  local ns = boot()
  ns.Explore.StartRun("trinket")
  local run = ns.Explore.GetGame().run
  ns.State.SkipTalents(run)
  run.gear.trinket = { base = "hourglass", q = 1 }
  ns.Gear.Toggle()
  local tr = DreamfoldGearTrinket
  ok(tr.name:GetText():find("Hourglass Shard", 1, true)); ok(tr.epic:GetText():find("3 instead of 2", 1, true))
  ns.Gear.TipItem(tr, run.gear.trinket)
  ok(table.concat(GameTooltip._lines, "\n"):find("2 turns sooner", 1, true))
  run.stage = "rest"
  ns.Act.Update()
  ok(DreamfoldRestTemper3:IsShown())
  ok(ns.Act.restPanel:GetHeight() <= 352, "fits the smallest window: " .. ns.Act.restPanel:GetHeight())
  DreamfoldRestTemper3:Click()
  eq(run.gear.trinket.q, 2)
end)

test("a Heart's relics: cards with the drawback in red, a button to leave them, then the Gear pane (session 22)", function()
  local ns = boot()
  ns.Explore.StartRun("gearui")
  local run = ns.Explore.GetGame().run
  ns.State.SkipTalents(run)
  run.offer = { ids = { "slippers", "ember" }, source = "heart", relics = true }
  ns.Act.Update()
  eq(DreamfoldTalentPanel:IsShown(), true); eq(DreamfoldRelicLeave:IsShown(), true); eq(DreamfoldTalentPanel.hint:IsShown(), false)
  eq(ns.TalentsUI.cards[3]:IsShown(), false)
  ok(DreamfoldTalentCard1.text:GetText():find("|cffff4d4d-12 max HP.|r", 1, true))
  DreamfoldRelicLeave:Click()
  eq(run.gold, ns.Balance.economy.relicLeave); eq(run.offer, nil); eq(DreamfoldTalentPanel:IsShown(), false)
  run.offer = { ids = { "mantle" }, source = "elite" } -- a Reverie's cards have no such button
  ns.Act.Update()
  eq(DreamfoldRelicLeave:IsShown(), false); eq(DreamfoldTalentPanel.hint:IsShown(), true)
  DreamfoldTalentCard1:Click()
  ok(ns.State.HasReverie(run, "mantle"))
  run.relics, run.ember = { "urn" }, true
  run.gear.weapon = ns.Economy.NewLegendary("atiesh")
  ns.Gear.Toggle()
  eq(DreamfoldGearReverie1.id, "urn"); eq(DreamfoldGearReverie2.id, "ember"); eq(DreamfoldGearReverie3.id, "mantle")
  for i = 1, 3 do _G["DreamfoldGearReverie" .. i]:GetScript("OnEnter")(_G["DreamfoldGearReverie" .. i]); ok(#GameTooltip._lines >= 2) end
  ok(DreamfoldGearWorn1.name:GetText():find("Atiesh", 1, true)); ok(DreamfoldGearWorn1.epic:GetText():find("Legendary", 1, true))
  ok(table.concat(ns.Summary.Build(run, "won").lines, "\n"):find("The Blackened Urn", 1, true))
end)
