-- The M1 layout shell, against the stubbed client: open/close, sizes, saved geometry, mirror.

local wow = require("wow_stub")

local function boot(db)
  wow.install()
  DreamfoldDB = db
  local ns = wow.loadAddon()
  wow.fire("ADDON_LOADED", "Dreamfold")
  return ns
end

-- First anchor point name of a widget, e.g. "TOPRIGHT".
local function firstPoint(w) return (w:GetPoint(1)) end

test("minimum size fits a 15x11 room plus the chrome (D75)", function()
  local ns = boot()
  local w, h = ns.UI.MinSize(40)
  eq(w, 868); eq(h, 574)
  local w32, h32 = ns.UI.MinSize(32)
  local w48, h48 = ns.UI.MinSize(48)
  ok(w32 < w and w48 > w and h32 < h and h48 > h, "scales with tile size")
end)

test("/dreamfold opens and closes the window", function()
  local ns = boot()
  eq(ns.UI.IsShown(), false)
  wow.slash("")
  eq(ns.UI.IsShown(), true)
  wow.slash("")
  eq(ns.UI.IsShown(), false)
end)

test("Esc closes it: the frame is in UISpecialFrames", function()
  boot()
  wow.slash("")
  eq(UISpecialFrames[1], "DreamfoldMainFrame")
end)

test("first open uses the default size, centered", function()
  local ns = boot()
  wow.slash("")
  eq(DreamfoldMainFrame:GetWidth(), 880)
  eq(DreamfoldMainFrame:GetHeight(), 600)
  eq(firstPoint(DreamfoldMainFrame), "CENTER")
end)

test("saved geometry is restored, but never below the minimum", function()
  boot({ schemaVersion = 1, window = { point = "TOPLEFT", relativePoint = "TOPLEFT", x = 50, y = -60, width = 1200, height = 300 } })
  wow.slash("")
  eq(DreamfoldMainFrame:GetWidth(), 1200)
  eq(DreamfoldMainFrame:GetHeight(), 574, "clamped to the minimum height")
  local point, _, _, x, y = DreamfoldMainFrame:GetPoint(1)
  eq(point, "TOPLEFT"); eq(x, 50); eq(y, -60)
end)

test("a larger tile size grows the minimum", function()
  boot({ schemaVersion = 1, settings = { tileSize = 48 } })
  wow.slash("")
  local w, h = DreamfoldMainFrame:GetWidth(), DreamfoldMainFrame:GetHeight()
  ok(w >= 988 and h >= 662, ("got %dx%d"):format(w, h))
end)

test("mirror moves the column to the left and is saved", function()
  local ns = boot()
  wow.slash("")
  eq(firstPoint(ns.UI.blocks.column), "TOPRIGHT")
  wow.slash("mirror")
  eq(firstPoint(ns.UI.blocks.column), "TOPLEFT")
  eq(DreamfoldDB.settings.mirror, true)
  wow.slash("mirror")
  eq(firstPoint(ns.UI.blocks.column), "TOPRIGHT")
  eq(DreamfoldDB.settings.mirror, false)
end)

test("a saved mirror setting applies on first open", function()
  local ns = boot({ schemaVersion = 1, settings = { mirror = true } })
  wow.slash("")
  eq(firstPoint(ns.UI.blocks.column), "TOPLEFT")
  eq(firstPoint(ns.UI.blocks.grid), "TOPRIGHT")
end)

test("the window's art comes through the registry", function()
  local ns = boot()
  wow.slash("")
  eq(#ns.Assets.misses, 0)
end)

test("the log is its own panel, keeps more than the bar's old 3 lines, and clears (session 16)", function()
  local ns = boot()
  wow.slash("")
  local b = ns.UI.blocks
  eq(b.map, nil); eq(rawget(b.bar, "label"), nil, "the bar has no label")
  eq(b.log.label:GetText(), ns.L.blockLog)
  ok(b.you.status, "gold, floor and rations sit in YOU")
  for i = 1, 10 do ns.UI.Log("line " .. i) end
  eq(#ns.UI.logLines, 10)
  ns.UI.ClearLog()
  eq(#ns.UI.logLines, 0)
  for i = 1, ns.UI.LOG_MAX + 5 do ns.UI.Log("x") end
  eq(#ns.UI.logLines, ns.UI.LOG_MAX)
end)
