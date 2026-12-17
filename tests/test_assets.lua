-- Asset registry resolver (Core/Assets.lua) and the offline checker (Tools/check_assets.lua).

local wow = require("wow_stub")

-- Loads the add-on with a custom registry and a set of client paths that "exist".
local function setup(data, known)
  wow.install()
  wow.textureFileID = function(path) return known[path] end
  local ns = wow.loadAddon()
  ns.AssetData = data
  ns.Assets.ClearCache()
  return ns
end

test("the first existing candidate wins", function()
  local ns = setup({ ["a.b"] = { "Interface\\X", "Interface\\Y", "@Solid" } },
                   { ["Interface\\X"] = 11, ["Interface\\Y"] = 12 })
  eq(ns.Assets.Get("a.b"), "Interface\\X")
  eq(#ns.Assets.misses, 0)
end)

test("a missing candidate falls through and is logged", function()
  local ns = setup({ ["a.b"] = { "Interface\\Gone", "Interface\\Y", "@Solid" } },
                   { ["Interface\\Y"] = 12 })
  eq(ns.Assets.Get("a.b"), "Interface\\Y")
  eq(#ns.Assets.misses, 1)
  eq(ns.Assets.misses[1].candidate, "Interface\\Gone")
end)

test("when nothing in the client exists the bundled file is used", function()
  local ns = setup({ ["a.b"] = { "Interface\\Gone", "@Solid" } }, {})
  eq(ns.Assets.Get("a.b"), "Interface\\AddOns\\Dreamfold\\Media\\Textures\\Solid.tga")
end)

test("file IDs are trusted without a check", function()
  local ns = setup({ ["tile.x"] = { 123456, "@Solid" } }, {})
  eq(ns.Assets.Get("tile.x"), 123456)
end)

test("an unknown key returns the checker fallback and is logged", function()
  local ns = setup({}, {})
  eq(ns.Assets.Get("no.such"), "Interface\\AddOns\\Dreamfold\\Media\\Textures\\Fallback.tga")
  eq(ns.Assets.misses[1].key, "no.such")
end)

test("results are cached: a key is checked only once", function()
  local calls = 0
  wow.install()
  wow.textureFileID = function(path) calls = calls + 1; return 1 end
  local ns = wow.loadAddon()
  ns.AssetData = { ["a.b"] = { "Interface\\X", "@Solid" } }
  ns.Assets.ClearCache()
  ns.Assets.Get("a.b"); ns.Assets.Get("a.b"); ns.Assets.Get("a.b")
  eq(calls, 1)
end)

test("/dreamfold assets lists misses", function()
  local ns = setup({ ["a.b"] = { "Interface\\Gone", "@Solid" } }, {})
  ns.Assets.Get("a.b")
  wow.slash("assets")
  ok(wow.printed[#wow.printed]:find("Interface\\Gone", 1, true))
end)

-- The real registry ----------------------------------------------------------

local check = assert(loadfile("Tools/check_assets.lua"))("as-module")

test("the shipped registry passes check_assets against the inventory", function()
  dofile("Tools/AssetInventory.lua")
  local ns = {}
  assert(loadfile("Dreamfold/Data/Assets.lua"))("Dreamfold", ns)
  local problems = check(ns.AssetData, DreamfoldAssetInventory)
  eq(#problems, 0, problems[1])
end)

test("check_assets catches typos, unknown IDs, missing bundles and open chains", function()
  local inventory = { frames = { { id = 1, path = "Interface\\Real" } }, icons = {}, tiles = {} }
  local problems = check({
    ["ok.key"]    = { "interface\\REAL", "@Solid" },   -- case-insensitive match
    ["typo.key"]  = { "Interface\\Reel", "@Solid" },
    ["id.key"]    = { 999, "@Solid" },
    ["bundle.key"] = { "@Nope" },
    ["open.key"]  = { "Interface\\Real" },
    ["Bad Key"]   = { "@Solid" },
  }, inventory, function(path) return path:find("Solid", 1, true) ~= nil end)
  eq(#problems, 5, table.concat(problems, " | "))
end)

test("an item: candidate is that item's icon, and is skipped when the client has none (session 16)", function()
  local ns = setup({ ["c.d"] = { "item:279981", "Interface\\Y", "@Solid" } }, { ["Interface\\Y"] = 12 })
  eq(ns.Assets.Get("c.d"), 900000 + 279981)
  C_Item.GetItemIconByID = function() return nil end
  ns.Assets.ClearCache()
  eq(ns.Assets.Get("c.d"), "Interface\\Y")
end)

test("an item this client doesn't know, answered with a question mark, falls through to the next icon", function()
  wow.install()
  local ns = wow.loadAddon()
  C_Item.GetItemIconByID = function() return 134400 end
  eq(ns.Assets.Exists("item:28528"), false)
  ns.AssetData["test.item"] = { "item:28528", "Interface\\ICONS\\INV_Misc_Urn_01", "@Fallback" }
  eq(ns.Assets.Get("test.item"), "Interface\\ICONS\\INV_Misc_Urn_01")
end)
