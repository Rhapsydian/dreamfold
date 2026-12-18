-- Phased rounds (D51): your phase (every friendly unit: the hero, later the pet), then the
-- enemy phase in a fixed order. You always act first. Pure Lua, no WoW API.

local ADDON, ns = ...

local Turn = {}
ns.Turn = Turn

local Combat = ns.Combat

-- Resets every friendly unit's slots; from round 2 on, regen Mana (if the spec has it) and tick cooldowns.
function Turn.StartPlayerPhase(fight, events)
  fight.phase = "player"
  Combat.ExpireShields(fight, "friend", events)
  for _, u in ipairs(Combat.Living(fight, "friend")) do
    u.moveLeft = math.max(0, Combat.MoveOf(u) - (u.hamstrung or 0)) -- Swarmer Hamstring (B1)
    if fight.round == 1 and u.mods and u.mods.firstMove then u.moveLeft = u.moveLeft + u.mods.firstMove.move end -- Vestments (D203)
    if u.missed and u.mods and u.mods.missMove then -- Narrow Escape (D206): once, however many you evaded
      u.moveLeft = u.moveLeft + u.mods.missMove
      events[#events + 1] = { type = "lightSleeper", unit = u.id, amount = u.mods.missMove }
    end
    if u.missed and u.mods and u.mods.missHit then -- the Sword (D212): your next hit deals more
      u.evadeHit = u.mods.missHit.damage
      events[#events + 1] = { type = "evadeHit", unit = u.id, amount = u.evadeHit }
    end
    u.missed = nil
    -- Overpower (D224): a kill readies it through your next turn.
    if u.litUntil and fight.round > u.litUntil then u.litUntil = nil end
    if u.rushUntil and fight.round > u.rushUntil then u.rushUntil = nil end -- Victory Rush (D226)
    if u.sweepUntil and fight.round > u.sweepUntil then u.sweepUntil = nil end -- Sweeping Strikes (D202)
    if u.veinsUntil and fight.round > u.veinsUntil then u.veinsUntil = nil end -- Icy Veins, Recklessness (T4)
    if u.recklessUntil and fight.round > u.recklessUntil then u.recklessUntil = nil end
    u.hamstrungNow, u.hamstrung = u.hamstrung, nil -- what it costs this turn, for YOU (D184)
    if u.sundered and fight.round > u.sundered.untilRound then u.sundered = nil end -- Sunder wears off (B1)
    u.action, u.instant, u.undo, u.extraActions, u.empowered = false, false, nil, nil, nil
    u.heldNow = Combat.InstantsHeld(fight, u) and true or nil
    if fight.round == 1 and u.mods then u.extraActions = u.mods.startActions end -- the Pocket Watch (D205)
    if fight.round > 1 then
      if u.mana then u.mana = math.min(u.maxMana, u.mana + Combat.Regen(u)) end
      for id, n in pairs(u.cd) do
        u.cd[id] = n > 1 and n - 1 or nil
      end
    end
  end
  -- Blizzard (T4) strikes again before the enemies plan; a kill there can win the fight.
  Combat.TickStorms(fight, events)
  if fight.phase ~= "player" then return end
  if ns.Unraveling then ns.Unraveling.OnPlayerPhase(fight, events) end
  if ns.Boss then ns.Boss.OnPlayerPhase(fight, events) end
  if ns.AI then ns.AI.WardenShields(fight, events) end -- before the intents, so they plan on it
  if ns.AI then ns.AI.Announce(fight, events) end
  events[#events + 1] = { type = "round", round = fight.round }
end

-- The missed-attack rule (D200): an enemy whose intent would have hit you as your phase began
-- (e.threatens, set by AI.Announce), and whose turn just hit nobody on your side, has missed: the
-- player-facing name is "evade" (you evaded its attack; session 23). Events and fields keep "missed".
-- That covers an attack you walked away from and one you froze or stunned it out of. A dead enemy
-- doesn't count. events from `first` on are its turn's.
local function checkMiss(fight, e, events, first)
  if not e.threatens or e.dead then return end
  for k = first, #events do
    local ev = events[k]
    if ev.type == "damage" and ev.source == e.id and fight.units[ev.unit].side == "friend" then return end
  end
  local t = fight.units[e.threatens]
  if not t or t.dead then return end
  t.missed = true
  events[#events + 1] = { type = "missed", unit = e.id, target = t.id }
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
    Combat.ExpireShields(fight, "enemy", events)
    Turn.Thaw(fight, events)
    Combat.TickBleeds(fight, events) -- Rend (D202)
    for _, e in ipairs(Turn.EnemyOrder(fight)) do
      -- The Shroud (D207) ends the phase at the blow it took: whoever is left loses this turn.
      if fight.phase ~= "enemy" or fight.graced then break end
      if not e.dead then
        local first = #events + 1
        if ns.AI then ns.AI.Act(fight, e, events) end
        e.slowed = nil -- Hamstring's slow lasts the one turn (D202)
        checkMiss(fight, e, events, first)
      end
    end
  end

  if ns.Unraveling and fight.phase == "enemy" then ns.Unraveling.OnRoundEnd(fight, events) end
  if ns.Boss and fight.phase == "enemy" then ns.Boss.OnRoundEnd(fight, events) end
  fight.graced = nil -- what ends the round still happens, but didn't hurt you either
  if fight.phase == "enemy" then
    fight.round = fight.round + 1
    Turn.StartPlayerPhase(fight, events)
  end
  return true, events
end

-- Frozen lasts through the round after it lands (session 09, fixing D27's window): an enemy
-- you freeze is rooted for its next turn and still Frozen on your following turn, the
-- Shatter window; it thaws here, as the enemy phase after that begins. Any side.
function Turn.Thaw(fight, events)
  for _, u in ipairs(fight.units) do
    if not u.dead and Combat.WillThaw(fight, u) then
      u.frozen, u.frozenRound, u.rootedBy = false, nil, nil
      events[#events + 1] = { type = "thaw", unit = u.id }
    end
    -- The hero's Chill (an Echo's copy) lasts through one turn of theirs, then clears.
    if not u.dead and u.side == "friend" and (u.chill or 0) > 0 and (u.chillRound or 0) < fight.round then
      u.chill, u.chillRound = 0, nil
      events[#events + 1] = { type = "chillEnd", unit = u.id }
    end
  end
end

-- The enemies' fixed acting order, shown as numbers on their intents (D51): unit id order.
function Turn.EnemyOrder(fight)
  return Combat.Living(fight, "enemy")
end
