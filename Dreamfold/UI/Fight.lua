-- Fights in the window (M3 UI): sends commands to the game, turns events into log lines,
-- and hands back to exploring when a fight ends. The game (Game/State.lua, Game/Combat.lua)
-- decides everything; this file only asks and reports.
--
--   * Click a lit (reachable) tile to move there; Backspace undoes your Move (D72, D80).
--   * Abilities: press 1-4 or click a bar button, then click a target (an enemy, or a tile for
--     Blink). Frost Nova has no target: press its key again or click yourself. Right-click
--     cancels. With nothing picked, clicking an enemy Frostbolts it (Ice Lance if Frozen).
--   * Space, "." or the End Turn button ends the turn. With your Action unused it asks for a
--     second press (D72).
--   * Arrows and the numpad step one tile.

local ADDON, ns = ...
local L = ns.L
local UI, GR = ns.UI, ns.GridRenderer
local C = ns.Combat

local Fight = {}
ns.Fight = Fight

local armed = false -- End Turn safety: the next End Turn goes through
Fight.targeting = nil -- the ability waiting for a target, or nil

function Fight.IsArmed() return armed end

local function changed()
  if ns.FightHover then
    ns.FightHover.Track(Fight.Active())
    ns.FightHover.Invalidate() -- previews were of the old state
  end
  if ns.FightPanels then ns.FightPanels.Update() end
  if Fight.onChange then Fight.onChange() end
end

local function game() return ns.Explore.GetGame() end

function Fight.Get()
  local g = game()
  return g and g:Fight()
end

function Fight.Active() return Fight.Get() ~= nil end

-- A unit's display name: "You", or the creature's name from its portrait.
function Fight.Name(fight, u)
  if u.side == "friend" then return L.you end
  return L.creatureNames[GR.DisplayFor(fight, u)] or L.monsterKinds[u.kind] or u.kind
end

---------------------------------------------------------------------------
-- Events -> the log
---------------------------------------------------------------------------

function Fight.Report(fight, events)
  local function name(id) return Fight.Name(fight, fight.units[id]) end
  for _, e in ipairs(events) do
    local t = e.type
    if t == "use" then
      UI.Log(L.logUse:format(L.abilityNames[e.ability] or e.ability))
    elseif t == "damage" then
      local u = fight.units[e.unit]
      if u.side == "friend" then
        local src = e.source and fight.units[e.source]
        if src then UI.Log(L.logHitYou:format(Fight.Name(fight, src), e.amount)) end
      elseif e.shatter then
        UI.Log(L.logShatter:format(name(e.unit), e.amount))
      else
        UI.Log(L.logHitEnemy:format(name(e.unit), e.amount))
      end
    elseif t == "frozen" then UI.Log(L.logFrozen:format(name(e.unit)))
    elseif t == "death" and fight.units[e.unit].side == "enemy" then UI.Log(L.logDies:format(name(e.unit)))
    elseif t == "bolt" and not C.UnitAt(fight, e.tile.x, e.tile.y) then
      UI.Log(L.logBoltMiss:format(name(e.unit)))
    elseif t == "surprised" then UI.Log(L.logSurprised)
    elseif t == "unravelMark" and fight.unravel and fight.unravel.step == 1 then UI.Log(L.logUnravel)
    elseif t == "collapse" then UI.Log(L.logCollapse)
    elseif t == "echo" then UI.Log(L.logEcho)
    elseif t == "round" then UI.Log(L.logRound:format(e.round))
    elseif t == "fightWon" then UI.Log(L.logWon:format(e.rounds))
    elseif t == "runLost" then UI.Log(L.logFell)
    end
  end
end

---------------------------------------------------------------------------
-- Commands
---------------------------------------------------------------------------

-- Sends one command. Returns true if the game took it.
function Fight.Send(cmd)
  local g = game()
  local fight = g and g:Fight()
  if not fight then return false end
  local okDo, events = g:FightCommand(cmd)
  if not okDo then
    UI.Log(L.fightRefused[events] or tostring(events))
    return false
  end
  armed = false
  Fight.targeting = nil
  Fight.Report(fight, events)
  for _, e in ipairs(events) do
    if e.type == "runLost" then ns.Explore.RunLost() return true end
  end
  if g:Fight() then
    GR.Follow(false)
    GR.Refresh()
  else
    GR.Follow(true) -- back to exploring: re-center on the player
  end
  changed()
  return true
end

function Fight.Begin()
  armed, Fight.targeting = false, nil
  UI.Log(L.logFightStart)
  GR.Follow(true)
  changed()
end

-- Picks an ability (a bar button or keys 1-4). Picking it again cancels, except Frost Nova
-- and other no-target abilities, where the second press casts.
function Fight.Select(id)
  local fight = Fight.Get()
  if not fight then return end
  if Fight.targeting == id then
    if ns.Abilities[id].target == "self" then
      Fight.Send({ op = "use", ability = id })
    else
      Fight.Cancel()
    end
    return
  end
  local okReady, why = C.Ready(fight, nil, id)
  if not okReady then
    UI.Log(L.fightRefused[why] or tostring(why))
    return
  end
  Fight.targeting = id
  local name = L.abilityNames[id] or id
  UI.Log((ns.Abilities[id].target == "self" and L.targetSelf or L.targetPick):format(name))
  GR.Refresh()
  changed()
end

function Fight.Cancel()
  if not Fight.targeting then return end
  Fight.targeting = nil
  GR.Refresh()
  changed()
end

function Fight.EndTurn()
  local fight = Fight.Get()
  if not fight then return end
  local hero = C.Hero(fight)
  if hero and not hero.action and not armed then
    armed = true
    UI.Log(L.logEndConfirm)
    changed()
    return
  end
  Fight.Send({ op = "end" })
end

function Fight.Undo() Fight.Send({ op = "undo" }) end

function Fight.Step(dx, dy) Fight.Send({ op = "step", dx = dx, dy = dy }) end

-- A click on a tile. Right-click cancels targeting. With an ability picked, the click is its
-- target; otherwise an enemy is Frostbolted and an empty tile is walked to.
function Fight.Click(x, y, button)
  local fight = Fight.Get()
  if not fight then return end
  if button ~= "LeftButton" then Fight.Cancel() return end
  local u = C.UnitAt(fight, x, y)
  local id = Fight.targeting
  if id then
    local kind = ns.Abilities[id].target
    if kind == "enemy" and u and u.side == "enemy" then
      ns.FightPanels.selectedId = u.id
      Fight.Send({ op = "use", ability = id, target = u.id })
    elseif kind == "tile" and not u then
      Fight.Send({ op = "use", ability = id, target = { x = x, y = y } })
    elseif kind == "self" and u and u.side == "friend" then
      Fight.Send({ op = "use", ability = id })
    else
      UI.Log(L.fightRefused.target)
    end
    return
  end
  if u and u.side == "enemy" then
    local ability = (u.frozen and C.CanUse(fight, nil, "icelance", u.id)) and "icelance" or "frostbolt"
    Fight.Send({ op = "use", ability = ability, target = u.id })
  elseif not u then
    Fight.Send({ op = "move", x = x, y = y })
  end
end

ns.Input.onAction = function(action)
  if not Fight.Active() then return end
  if action == "endTurn" then Fight.EndTurn()
  elseif action == "undo" then Fight.Undo()
  elseif action == "cycle" then ns.FightPanels.Cycle()
  elseif action:match("^ability%d$") then
    local id = ns.Specs.frost.abilities[tonumber(action:sub(-1))]
    if id then Fight.Select(id) end
  end
end
