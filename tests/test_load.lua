-- Loads the whole add-on against the stubbed client, the way WoW does, and pokes the
-- start-up path. Catches syntax errors, load-order mistakes and nil globals offline.

local wow = require("wow_stub")

test("every TOC file exists and loads in order", function()
  wow.install()
  local ns = wow.loadAddon()
  ok(ns.L and ns.L.title, "strings loaded")
  ok(ns.On and ns.commands, "core loaded")
end)

test("ADDON_LOADED for another add-on is ignored", function()
  wow.install()
  local ns = wow.loadAddon()
  local ran = false
  table.insert(ns.onLoad, function() ran = true end)
  wow.fire("ADDON_LOADED", "SomethingElse")
  eq(ran, false)
  wow.fire("ADDON_LOADED", "Dreamfold")
  eq(ran, true)
end)

test("/dreamfold help prints the help line", function()
  wow.install()
  local ns = wow.loadAddon()
  wow.fire("ADDON_LOADED", "Dreamfold")
  wow.slash("help")
  ok(wow.printed[#wow.printed]:find("/dreamfold", 1, true), "help printed")
end)

test("unknown subcommands fall back to help", function()
  wow.install()
  wow.loadAddon()
  wow.fire("ADDON_LOADED", "Dreamfold")
  wow.slash("nonsense")
  ok(wow.printed[#wow.printed]:find("/dreamfold", 1, true))
end)
