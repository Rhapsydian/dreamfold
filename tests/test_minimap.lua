-- The minimap button (session 17, D156): UI/Minimap.lua.

local wow = require("wow_stub")

local function boot(db, runDb)
  wow.install()
  DreamfoldDB, DreamfoldRunDB = db, runDb
  local ns = wow.loadAddon()
  wow.fire("ADDON_LOADED", "Dreamfold")
  return ns
end

-- A /reload: the saved tables carried into a fresh client.
local function reload()
  return boot(DreamfoldDB, DreamfoldRunDB)
end

local function near(a, b) return math.abs(a - b) < 0.01 end

local function offset()
  local p = { DreamfoldMinimapButton:GetPoint(1) }
  return p[4], p[5]
end

test("it builds on the minimap at load, shown, bottom-left by default", function()
  local ns = boot()
  ok(DreamfoldMinimapButton, "built"); eq(DreamfoldMinimapButton:GetParent(), Minimap)
  eq(ns.MinimapButton.IsShown(), true)
  eq(ns.db.minimap.angle, 225)
  local x, y = offset()
  ok(x < 0 and y < 0, "bottom-left of the centre")
  ok(near(math.sqrt(x * x + y * y), 70 + ns.MinimapButton.RIM), "on the rim")
end)

test("left-click opens the window, again closes it; right-click opens the cog menu", function()
  local ns = boot()
  DreamfoldMinimapButton:Click("LeftButton")
  eq(ns.UI.IsShown(), true)
  DreamfoldMinimapButton:Click("LeftButton")
  eq(ns.UI.IsShown(), false)
  local owner
  local real = ns.UI.OpenMenu
  ns.UI.OpenMenu = function(o) owner = o end
  DreamfoldMinimapButton:Click("RightButton")
  ns.UI.OpenMenu = real
  eq(owner, DreamfoldMinimapButton); eq(ns.UI.IsShown(), false)
end)

test("in combat a left-click is refused, and the window opens when combat ends", function()
  local ns = boot()
  wow.fire("PLAYER_REGEN_DISABLED")
  DreamfoldMinimapButton:Click("LeftButton")
  eq(ns.UI.IsShown(), false)
  ok(wow.printed[#wow.printed]:find(ns.L.combatRefused, 1, true), "says why")
  wow.fire("PLAYER_REGEN_ENABLED")
  eq(ns.UI.IsShown(), true)
end)

test("dragging follows the cursor around the rim, and a reload keeps the spot", function()
  local ns = boot()
  local b = DreamfoldMinimapButton
  b:GetScript("OnDragStart")(b)
  wow.cursor = { 1000, 700 } -- straight above the centre
  b:GetScript("OnUpdate")(b, 0.02)
  ok(near(ns.db.minimap.angle, 90))
  wow.cursor = { 900, 600 } -- due west
  b:GetScript("OnDragStop")(b)
  ok(near(ns.db.minimap.angle, 180)); eq(b:GetScript("OnUpdate"), nil, "no OnUpdate once dropped")
  ns = reload()
  ok(near(ns.db.minimap.angle, 180))
  local x, y = offset()
  ok(near(x, -(70 + ns.MinimapButton.RIM)) and near(y, 0), "west on the rim")
end)

test("/dreamfold minimap hides it, the hide survives a reload, and again shows it", function()
  local ns = boot()
  wow.slash("minimap")
  eq(ns.MinimapButton.IsShown(), false)
  eq(wow.printed[#wow.printed], ns.L.chatPrefix .. ns.L.minimapHidden)
  ns = reload()
  eq(ns.MinimapButton.IsShown(), false)
  wow.slash("minimap")
  eq(ns.MinimapButton.IsShown(), true); eq(ns.db.minimap.hide, false)
  ns.MinimapButton.SetShown(false) -- the cog menu's checkbox
  eq(DreamfoldMinimapButton:IsShown(), false)
end)

test("the tooltip says where the run is, or the Gate with none", function()
  local ns = boot()
  local b = DreamfoldMinimapButton
  b:GetScript("OnEnter")(b)
  eq(GameTooltip._lines[1], ns.L.title); eq(GameTooltip._lines[2], ns.L.minimapNoRun)
  ns.runDB.run = { floorIndex = 2 }
  b:GetScript("OnEnter")(b)
  eq(GameTooltip._lines[2], ns.L.minimapRun:format(1, 2))
  ns.runDB.run = { floorIndex = 1, teaching = true }
  eq(ns.MinimapButton.Status(), ns.L.minimapTeaching)
end)

test("with an Addon Compartment it registers once, and its click toggles the window", function()
  wow.install()
  local entries = {}
  AddonCompartmentFrame = { RegisterAddon = function(self, info) entries[#entries + 1] = info end }
  DreamfoldDB, DreamfoldRunDB = nil, nil
  local ns = wow.loadAddon()
  wow.fire("ADDON_LOADED", "Dreamfold")
  eq(#entries, 1); eq(entries[1].text, ns.L.title); ok(entries[1].icon ~= nil, "an icon")
  entries[1].func(nil, { buttonName = "LeftButton" })
  eq(ns.UI.IsShown(), true)
end)

test("without an Addon Compartment nothing is registered", function()
  local ns = boot()
  eq(ns.MinimapButton.compartment, nil)
end)
