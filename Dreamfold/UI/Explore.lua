-- Wires the exploring state (Game/State.lua) to the grid and input.
-- M2 CP3: only a dev preview, /dreamfold floor [seed], which shows an unsaved floor and
-- jumps along the click path. CP4 replaces it with real runs, walking and saving.

local ADDON, ns = ...
local GR = ns.GridRenderer

local Explore = {}
ns.Explore = Explore

ns.commands.floor = function(arg)
  local seed = (arg ~= "" and arg) or tostring(GetServerTime())
  local game = ns.State.Load(ns.State.NewRun(seed))
  ns.Pause.Open()
  GR.SetGame(game)
  GR.onClick = function(x, y)
    local path = game:PathTo(x, y)
    if not path then return end
    for _, s in ipairs(path) do game:StepTo(s.x, s.y) end
    GR.Follow()
  end
  ns.Print(("Dev floor, seed %s (not saved)."):format(seed))
end
