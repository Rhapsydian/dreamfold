-- The way into the game (D176). Dreamfold sets one global, DreamfoldNS, and the TOC lists it as a
-- dependency, so it has always loaded first. Everything here reaches the game through ns.game.
--
-- ns.commands and ns.Print belong to the asset probe (/probe). The game's own commands are
-- ns.game.commands: the ones added there only exist while this add-on is on.

local ADDON, ns = ...

local D = DreamfoldNS
ns.game = D

function ns.Say(msg) print("|cff9f7fffDreamfold Dev|r: " .. msg) end

-- Functions to run once DreamfoldDevDB exists. Dreamfold's own saved data is loaded by then.
ns.onLoad = {}
local loader = CreateFrame("Frame")
loader:RegisterEvent("ADDON_LOADED")
loader:SetScript("OnEvent", function(self, _, name)
  if name ~= ADDON then return end
  self:UnregisterEvent("ADDON_LOADED")
  DreamfoldDevDB = DreamfoldDevDB or {}
  ns.db = DreamfoldDevDB
  for _, fn in ipairs(ns.onLoad) do fn() end
end)

-- /dreamfold help gains a line for the dev commands.
local HELP = "dev (the panel), act <n> [rest|boss] [keep], floor <n>, boss [display], seed <text>, "
  .. "back (your own run), goblin [display], planks, wake fell|won, anim <id>. Asset screens: /probe."
local help = D.commands.help
D.commands.help = function(...)
  help(...)
  ns.Say(HELP)
end
