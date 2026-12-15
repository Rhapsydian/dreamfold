-- Namespace, event dispatch and the /dreamfold slash command.
-- Other files register handlers with ns.On(event, fn) and subcommands in ns.commands.

local ADDON, ns = ...
local L = ns.L

ns.ADDON = ADDON

-- The one hook for the separate dev add-on (Tools/DreamfoldDev, D176): every debug command and
-- test tool lives there, never in this folder, and reaches the game through this table.
DreamfoldNS = ns

function ns.Print(msg)
  print(L.chatPrefix .. msg)
end

---------------------------------------------------------------------------
-- Events: one hidden frame, any number of handlers per event.
---------------------------------------------------------------------------
local handlers = {}
local eventFrame = CreateFrame("Frame")
ns.eventFrame = eventFrame

function ns.On(event, fn)
  if not handlers[event] then
    handlers[event] = {}
    eventFrame:RegisterEvent(event)
  end
  table.insert(handlers[event], fn)
end

eventFrame:SetScript("OnEvent", function(_, event, ...)
  for _, fn in ipairs(handlers[event]) do
    fn(...)
  end
end)

-- Hooks for the start-up sequence: ns.onLoad runs once our SavedVariables exist.
ns.onLoad = {}
ns.On("ADDON_LOADED", function(name)
  if name ~= ADDON then return end
  for _, fn in ipairs(ns.onLoad) do fn() end
end)

---------------------------------------------------------------------------
-- /dreamfold [subcommand]
---------------------------------------------------------------------------
ns.commands = {}

ns.commands.help = function() ns.Print(L.help) end

-- Bare /dreamfold toggles the window (replaced by the UI in CP4).
ns.commands[""] = function()
  if ns.Toggle then ns.Toggle() else ns.Print(L.notBuiltYet) end
end

SLASH_DREAMFOLD1 = "/dreamfold"
SlashCmdList.DREAMFOLD = function(msg)
  local cmd, rest = (msg or ""):match("^%s*(%S*)%s*(.-)%s*$")
  local fn = ns.commands[cmd:lower()] or ns.commands.help
  fn(rest)
end
