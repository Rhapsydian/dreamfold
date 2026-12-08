-- Phased rounds (D51): your phase (every friendly unit: the hero, later the pet), then the
-- enemy phase in a fixed order. You always act first. Pure Lua, no WoW API.

local ADDON, ns = ...

local Turn = {}
ns.Turn = Turn

local Combat = ns.Combat

-- Resets every friendly unit's slots; from round 2 on, regen Mana and tick cooldowns.
function Turn.StartPlayerPhase(fight, events)
  fight.phase = "player"
  for _, u in ipairs(Combat.Living(fight, "friend")) do
    u.moveLeft = Combat.MoveOf(u)
    u.action, u.instant, u.undo = false, false, nil
    if fight.round > 1 then
      local stats = ns.Balance.heroes[u.kind]
      u.mana = math.min(u.maxMana, u.mana + (stats and stats.regen or 0))
      for id, n in pairs(u.cd) do
        u.cd[id] = n > 1 and n - 1 or nil
      end
    end
  end
  if ns.Unraveling then ns.Unraveling.OnPlayerPhase(fight, events) end
  if ns.AI then ns.AI.Announce(fight, events) end
  events[#events + 1] = { type = "round", round = fight.round }
end

-- Ends your phase: the enemies act in order, then a new round begins.
-- Returns true, events (or false, reason).
function Turn.EndTurn(fight)
  if fight.phase ~= "player" then return false, "phase" end
  local events = { { type = "endTurn" } }
  fight.phase = "enemy"

  if fight.surprised then
    fight.surprised = nil -- D51: Surprised enemies skip their first phase
    events[#events + 1] = { type = "surprised" }
  else
    for _, e in ipairs(Turn.EnemyOrder(fight)) do
      if fight.phase ~= "enemy" then break end
      if not e.dead then
        if ns.AI then ns.AI.Act(fight, e, events) end
        -- Frozen lasts until the end of the enemy's next turn (D27).
        if e.frozen then
          e.frozen = false
          events[#events + 1] = { type = "thaw", unit = e.id }
        end
      end
    end
  end

  if ns.Unraveling and fight.phase == "enemy" then ns.Unraveling.OnRoundEnd(fight, events) end
  if fight.phase == "enemy" then
    fight.round = fight.round + 1
    Turn.StartPlayerPhase(fight, events)
  end
  return true, events
end

-- The enemies' fixed acting order, shown as numbers on their intents (D51): unit id order.
function Turn.EnemyOrder(fight)
  return Combat.Living(fight, "enemy")
end
