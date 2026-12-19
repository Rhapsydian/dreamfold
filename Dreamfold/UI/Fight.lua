-- Fights in the window (M3 UI): sends commands to the game, turns events into log lines,
-- and hands back to exploring when a fight ends. The game (Game/State.lua, Game/Combat.lua)
-- decides everything; this file only asks and reports.
--
--   * Click a lit (reachable) tile to move there; Backspace undoes your Move (D72, D80).
--   * Abilities: press 1-4 or click a bar button, then click a target (an enemy, or a tile for
--     Blink). Frost Nova has no target: press its key again or click yourself. Right-click
--     cancels. With nothing picked, clicking an enemy uses the spec's default on it (Combat.DefaultCommand).
--   * Space, "." or the End Turn button ends the turn. With your Action unused it asks for a
--     second press (D72).
--   * Arrows and the numpad step one tile.
--   * Every command plays back beat by beat (moves 0.14 s a tile, hits about 0.35 s; your
--     spells fly or spread first). The game has already resolved it all: playback only
--     shows it. Your own moves and spells finish at once on your next input, which then
--     goes through; the enemy phase locks input, and End Turn again skips it.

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
  local parent = u.splitFrom and fight.units[u.splitFrom]
  if parent then return L.shardName:format(Fight.Name(fight, parent)) end
  return L.eliteNames[u.kind] or L.creatureNames[GR.DisplayFor(fight, u)] or L.monsterKinds[u.kind] or u.kind
end

---------------------------------------------------------------------------
-- Events -> the log
---------------------------------------------------------------------------

-- Merrow's hints (D150): the first time each comes up.
local function hint(id) if ns.Hints then ns.Hints.Fire(id) end end

function Fight.Report(fight, events)
  local function name(id) return Fight.Name(fight, fight.units[id]) end
  for _, e in ipairs(events) do
    local u = e.unit and fight.units[e.unit]
    if e.type == "chill" and u and u.side == "enemy" then hint("chill")
    elseif e.type == "frozen" and u and u.side == "enemy" then hint("frozen")
    elseif e.type == "unravelMark" then hint("unravel")
    elseif e.type == "lit" then hint("overpower") end
  end
  for _, e in ipairs(events) do
    local t, u = e.type, e.unit and fight.units[e.unit]
    if t == "use" and e.again then UI.Log(L.logAgain:format(L.abilityNames[e.ability] or e.ability))
    elseif t == "use" then
      UI.Log(L.logUse:format(L.abilityNames[e.ability] or e.ability))
    elseif t == "damage" then
      local u = fight.units[e.unit]
      if e.opening then UI.Log(L.logOpening) end -- Opening Strike's bonus (session 13)
      if u.side == "friend" then
        local src = e.source and fight.units[e.source]
        if src and e.absorbed then
          UI.Log(L.logHitYouShield:format(Fight.Name(fight, src), e.amount, e.absorbed))
        elseif src then
          UI.Log(L.logHitYou:format(Fight.Name(fight, src), e.amount))
        elseif e.chime and e.absorbed then UI.Log(L.logChimeYouShield:format(e.amount, e.absorbed))
        elseif e.chime then UI.Log(L.logChimeYou:format(e.amount))
        end
      elseif e.domino then UI.Log(L.logDomino:format(name(e.unit), e.amount))
      elseif e.bleed then UI.Log(L.logBleed:format(name(e.unit), e.amount)) -- Rend's tick (D202)
      elseif e.splash then
        local tb = ns.Balance.talents[e.splash] or {}
        UI.Log(L.logSplash:format(L.talentNames[e.splash] or e.splash, name(e.unit), e.amount, tb.chill or 0))
      elseif e.shatter then
        UI.Log(L.logShatter:format(name(e.unit), e.amount))
      else
        UI.Log(L.logHitEnemy:format(name(e.unit), e.amount))
      end
    elseif t == "frozen" and fight.units[e.unit].side == "friend" then UI.Log(L.logRootYou)
    elseif t == "chill" and fight.units[e.unit].side == "friend" then UI.Log(L.logChillYou:format(e.stacks or 1, e.stacks or 1))
    elseif t == "frozen" then UI.Log(L.logFrozen:format(name(e.unit)))
    elseif t == "shield" and e.source == e.unit and fight.units[e.unit].side == "friend" then
      UI.Log(L.logShieldSelf:format(e.amount))
    elseif t == "shield" and e.source == e.unit and e.copy then
      UI.Log(L.logShieldCopy:format(name(e.unit), L.abilityNames[e.copy] or e.copy, e.amount))
    elseif t == "shield" and e.source == e.unit then UI.Log(L.logShieldItself:format(name(e.unit), e.amount))
    elseif t == "shield" then UI.Log(L.logShield:format(name(e.source), name(e.unit), e.amount))
    elseif t == "shieldLost" and fight.units[e.unit].side == "friend" then UI.Log(L.logShieldLostYou)
    elseif t == "shieldLost" then UI.Log(L.logShieldLost:format(name(e.unit)))
    elseif t == "death" and fight.units[e.unit].side == "enemy" then UI.Log((e.crumble and L.logCrumbles or L.logDies):format(name(e.unit)))
    elseif t == "bolt" and not e.hit then
      UI.Log(L.logBoltMiss:format(name(e.unit)))
    elseif t == "charge" then UI.Log(L.logCharge:format(name(e.unit)))
    elseif t == "heroCharge" then UI.Log(L.logHeroCharge:format(name(e.target)))
    elseif t == "lit" then UI.Log(e.from == "bloodthrill" and L.logLitThrill or L.logLit)
    elseif t == "fingers" then UI.Log(L.logFingers)
    elseif t == "shout" then UI.Log(L.logShout:format(e.amount))
    elseif t == "brainFreeze" then UI.Log(L.logBrainFreeze)
    elseif t == "drift" then UI.Log(L.logDrift)
    elseif t == "bleed" and e.wounds then UI.Log(L.logWounds:format(name(e.unit), e.amount, e.turns))
    elseif t == "bleed" then UI.Log(L.logRend:format(name(e.unit), e.turns))
    elseif t == "slowed" then UI.Log((e.mace and L.logMaced or L.logSlowed):format(name(e.unit), e.amount))
    elseif t == "sweep" then UI.Log(L.logSweep)
    elseif t == "veins" then UI.Log(L.logVeins:format(e.turns))
    elseif t == "reckless" then UI.Log(L.logReckless:format(e.turns))
    elseif t == "storm" and e.later then UI.Log(e.left > 0 and L.logStormAgain or L.logStormLast)
    elseif t == "swept" then UI.Log(L.logSwept:format(name(e.target)))
    elseif t == "cleaved" then UI.Log(L.logCleaved:format(name(e.target)))
    elseif t == "rageLost" then UI.Log(L.logRageLost:format(e.amount))
    elseif t == "evadeHit" then UI.Log(L.logEvadeHit:format(e.amount))
    elseif t == "twice" then UI.Log(L.logTwice)
    elseif t == "heal" and e.victoryRush then UI.Log(L.logVictoryRush:format(e.amount))
    elseif t == "hamstring" then UI.Log(L.logHamstring:format(name(e.source), e.amount))
    elseif t == "sunder" then
      local src
      for _, o in ipairs(events) do if o.type == "attack" and o.target == e.unit then src = o.unit end end
      UI.Log(L.logSunder:format(src and name(src) or "?", e.amount))
    elseif t == "rally" then UI.Log(L.logRally:format(e.amount))
    elseif t == "roar" then UI.Log(L.logRoar:format(name(e.unit), e.amount))
    elseif t == "shotMiss" then UI.Log(L.logShotMiss:format(name(e.unit)))
    elseif t == "move" and e.blink then
      UI.Log(L.logCopyMove:format(name(e.unit), L.abilityNames[e.blink] or e.blink))
    elseif t == "move" and e.leap then UI.Log(L.logPounce:format(name(e.unit)))
    elseif t == "move" and e.disengage then UI.Log(L.logDisengage:format(name(e.unit)))
    elseif t == "aim" then UI.Log(L.logAim:format(name(e.unit)))
    elseif t == "aimLost" then UI.Log(L.logAimLost:format(name(e.unit)))
    elseif t == "surprised" then UI.Log(L.logSurprised)
    elseif t == "unravelMark" and fight.unravel and fight.unravel.step == 1 then UI.Log(L.logUnravel)
    elseif t == "collapse" then UI.Log(L.logCollapse)
    elseif t == "summon" and e.raise then UI.Log(L.logRaise:format(name(e.source)))
    elseif t == "summon" and e.guest then -- the phase line says it
    elseif t == "summon" and e.called then UI.Log(L.logCalled:format(name(e.source), L.monsterKinds[fight.units[e.unit].kind]))
    elseif t == "burst" then UI.Log(L.logBurst:format(name(e.unit)))
    elseif t == "wave" then UI.Log(L.logWave:format(name(e.unit)))
    elseif t == "summon" and e.split then UI.Log(L.logSplit:format(name(e.source)))
    elseif t == "summon" then UI.Log(L.logEcho)
    elseif t == "raiseBlocked" then UI.Log(L.logRaiseBlocked:format(name(e.unit)))
    elseif t == "phaseMark" then UI.Log(UI.BossText(u.kind, "logPhaseMark")[e.phase])
    elseif t == "phase" then UI.Log(UI.BossText(u.kind, "logPhase")[e.phase])
    elseif t == "vanish" then UI.Log(L.logVanish:format(name(e.unit)))
    elseif t == "vanishCancelled" then UI.Log(L.logVanishCancelled:format(name(e.unit)))
    elseif t == "chime" then UI.Log(L.logChime)
    elseif t == "stunned" then UI.Log((e.stagger and L.logStaggered or L.logStunned):format(name(e.unit)))
    elseif t == "hastened" then UI.Log(L.logHastened:format(e.turns))
    elseif t == "manaGain" then UI.Log(L.logManaGain:format(e.amount))
    elseif t == "empowered" then UI.Log(L.logEmpowered)
    elseif t == "lastStand" then UI.Log(L.logLastStand:format(ns.Balance.items.shroud.hp))
    elseif t == "extraAction" then UI.Log(L.logExtraAction)
    elseif t == "lightSleeper" then UI.Log(L.logSleeper:format(e.amount))
    elseif t == "ready" then UI.Log(L.logReady:format(L.reverieNames[e.from or "moment"] or "", L.abilityNames[e.ability]))
    elseif t == "swap" then UI.Log(L.logSwap:format(name(e.target)))
    elseif t == "manaBack" then UI.Log(L.logManaBack:format(e.amount))
    elseif t == "actWon" then UI.Log(L.logActWon)
    elseif t == "relicPlaceholder" then UI.Log(L.logRelicPlaceholder)
    elseif t == "round" then UI.Log(L.logRound:format(e.round))
    elseif t == "fightWon" then UI.Log(L.logWon:format(e.rounds))
    elseif t == "runLost" then UI.Log(L.logFell)
    elseif t == "rationFound" and e.elite then UI.Log(e.full and L.logEliteRationFull or L.logEliteRation)
    elseif t == "rationFound" then UI.Log(e.full and L.logRationFull or L.logRationFound)
    elseif ns.Gear then ns.Gear.LogOne(e) -- gold, Reveries, flowers (session 13)
    end
  end
end

---------------------------------------------------------------------------
-- Commands
---------------------------------------------------------------------------

-- Sends one command. Returns true if the game took it.
-- True while input must wait (the enemy phase is playing). Your own playback finishes at once.
function Fight.Wait()
  if Fight.busy and Fight.OwnPlaying() then Fight.Skip() end
  return Fight.busy
end

function Fight.Send(cmd)
  if Fight.Wait() then return false end
  local g = game()
  local fight = g and g:Fight()
  if not fight then return false end
  local before = Fight.PLAYBACK and Fight.Snapshot(fight) or nil
  local okDo, events = g:FightCommand(cmd)
  if not okDo then
    UI.Log(L.fightRefused[events] or tostring(events))
    return false
  end
  armed = false
  Fight.targeting = nil
  if ns.Hints then ns.Hints.OnAction() end
  local function finish(logged)
    if not logged then Fight.Report(fight, events) end
    for _, e in ipairs(events) do
      if e.type == "runLost" then ns.Explore.RunLost() changed() return end
    end
    if g:Fight() then
      GR.Follow(false)
      GR.Refresh()
    else
      GR.Follow(false) -- back to exploring: glide back toward the player
      ns.Explore.UpdateLocation()
      local run = g.run
      if not run.dead and run.hp < ns.State.MaxHp(run) then hint("rations") end
      if not run.dead and run.stage == "floor" then hint("camp") end
    end
    changed()
  end
  if before then Fight.Play(fight, events, before, finish, cmd.op ~= "end") else finish(false) end
  return true
end

function Fight.Begin()
  armed, Fight.targeting = false, nil
  local fight = Fight.Get()
  local seen = ns.FightPanels.previewed -- moused over from the doorway: still your TARGET (D195)
  if fight and seen and seen.room == fight.room then ns.FightPanels.selectedId = seen.id end
  ns.FightPanels.previewed = nil
  local boss = fight and ns.Boss.Find(fight)
  UI.Log(boss and UI.BossText(boss.kind, "logBossStart") or L.logFightStart)
  GR.Follow(false) -- glides over to center the room (session 09), no snap
  changed()
end

-- Picks an ability (a bar button or keys 1-6). Picking it again cancels, except Frost Nova
-- and other no-target abilities, where the second press casts.
function Fight.Select(id)
  local fight = Fight.Get()
  if not fight or Fight.Wait() then return end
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
  local kind = ns.Abilities[id].target
  -- Its how-to shows on the bar's instruction line while it's picked (session 16; Act.Instruction).
  hint(kind == "self" and "selfCast" or "pick")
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
  if Fight.busy then -- a press during the enemy phase skips it; during yours, finishes it
    local own = Fight.OwnPlaying()
    Fight.Skip()
    if not own then return end
  end
  local fight = Fight.Get()
  if not fight then return end
  local hero = C.Hero(fight)
  if hero and C.ActionsLeft(hero) > 0 and not armed then
    armed = true
    UI.Log(L.logEndConfirm)
    hint("endTurn")
    changed()
    return
  end
  Fight.Send({ op = "end" })
end

function Fight.Undo() Fight.Send({ op = "undo" }) end

function Fight.Step(dx, dy) Fight.Send({ op = "step", dx = dx, dy = dy }) end

-- A click on a tile. Right-click cancels targeting. With an ability picked, the click is its
-- target; otherwise an enemy gets the spec's default (Combat.DefaultCommand: Frostbolt, or Ice Lance
-- if Frozen; Arms walks up and Strikes, D222) and an empty tile is walked to.
function Fight.Click(x, y, button)
  local fight = Fight.Get()
  if not fight or Fight.Wait() then return end
  if button ~= "LeftButton" then Fight.Cancel() return end
  local u = C.UnitAt(fight, x, y)
  local id = Fight.targeting
  if id then
    local kind = ns.Abilities[id].target
    if kind == "enemy" and u and u.side == "enemy" then
      ns.FightPanels.selectedId = u.id -- a melee one walks up first if it must (D222)
      Fight.Send(C.WalkUseCommand(fight, id, u.id) or { op = "use", ability = id, target = u.id })
    elseif kind == "tile" and not u then
      Fight.Send({ op = "use", ability = id, target = { x = x, y = y } })
    elseif kind == "ground" then -- a refusal says why (too far, out of sight)
      Fight.Send({ op = "use", ability = id, target = { x = x, y = y } })
    elseif kind == "self" and u and u.side == "friend" then
      Fight.Send({ op = "use", ability = id })
    elseif kind == "dir" and C.CanUse(fight, nil, id, { x = x, y = y }) then -- one of the 4 aim tiles
      Fight.Send({ op = "use", ability = id, target = { x = x, y = y } })
    else
      UI.Log(L.fightRefused.target)
    end
    return
  end
  if u and u.side == "enemy" then
    local cmd = C.DefaultCommand(fight, u.id)
    local spec = ns.Specs[C.Hero(fight).kind]
    -- With nothing it can do, the plain ability is sent anyway, so the log says why not.
    Fight.Send(cmd or { op = "use", ability = spec.click.ability, target = u.id })
  elseif not u then
    Fight.Send({ op = "move", x = x, y = y })
  end
end

ns.Input.onAction = function(action)
  if action == "gear" then -- the gear pane works in and out of fights (session 13)
    if ns.Gear then ns.Gear.Toggle() end
    return
  end
  if not Fight.Active() then return end
  if action == "endTurn" then Fight.EndTurn()
  elseif action == "undo" then Fight.Undo()
  elseif action == "cycle" then ns.FightPanels.Cycle()
  elseif action == "opening" then ns.FightPanels.UseOpening()
  elseif action == "trinket" then
    local id = ns.FightPanels.TrinketId(Fight.Get())
    if id then Fight.Select(id) end
  elseif action:match("^ability%d$") then
    local id = ns.FightPanels.BarIds(Fight.Get())[tonumber(action:sub(-1))]
    if id then Fight.Select(id) end
  end
end

---------------------------------------------------------------------------
-- Enemy-phase playback (CP5)
---------------------------------------------------------------------------

Fight.PLAYBACK = true
Fight.BEAT_STEP = 0.14 -- a tile of movement, the same pace as walking
Fight.BEAT_HIT = 0.35  -- an attack, bolt, collapse or echo
Fight.BEAT_WAVE = 0.08 -- a shockwave's way out, per tile
Fight.WAVE_TRAIL = { 1, 0.6, 0.32, 0.14 } -- how strong its front is, and the rows behind it
Fight.BEAT_CAST = 0.2  -- a spell on its way: Frostbolt's flight, Nova's spread, Blink's fade
-- The animation speed setting (D72, session 14): scales every beat. Instant plays the beats
-- at once, so the board jumps to where it ends. Walking and the camera keep their pace.
Fight.SPEEDS = { normal = 1, fast = 0.5, instant = 0 }
function Fight.SpeedFactor()
  local s = ns.db and ns.db.settings.speed
  return Fight.SPEEDS[s] or 1
end
Fight.busy = false
local play -- { beats, i, timer, view, fight, finish }

-- Where every unit is before the command, and s.storms: { [id] = { x, y, hp, dead, phase } } (phase: the boss).
function Fight.Snapshot(fight)
  local s = {}
  for _, u in ipairs(fight.units) do s[u.id] = { x = u.x, y = u.y, hp = u.hp, dead = u.dead, phase = u.phase } end
  s.storms = ns.Combat.Clone(fight.storms or {}) -- the storms on the ground, as they were
  return s
end

-- The tiles unit u covers when its top-left tile is at p, and the middle of them (a spell flies there).
local function footprint(u, p)
  local list, n = {}, u.size or 1
  for y = p.y, p.y + n - 1 do
    for x = p.x, p.x + n - 1 do list[#list + 1] = { x = x, y = y } end
  end
  return list
end

local function middle(u, p)
  local half = ((u.size or 1) - 1) / 2
  return { x = p.x + half, y = p.y + half }
end

-- Turns events into beats. Each beat: { dur, fx = list, log = events to report }.
-- fx: { kind = "pos", unit, x, y } | { kind = "hp", unit, hp, amount } | { kind = "dead", unit }
--     | { kind = "show", unit, x, y, hp } | { kind = "flash", tiles, color = "frost" or a share of the wash's strength }
--     | { kind = "missile", icon, from, to } | { kind = "alpha", unit, a } | { kind = "float", unit, text, color }
--     | { kind = "phase", unit, phase } (the boss) | { kind = "storms", list } (the storms on the ground now)
-- own: your command (no opening pause: your first step shows at once).
function Fight.Beats(fight, events, before, own)
  local sim = {}
  for id, v in pairs(before) do
    if id ~= "storms" then sim[id] = { x = v.x, y = v.y, hp = v.hp } end
  end
  local storms = ns.Combat.Clone(before.storms or {})
  local function stormAt(p)
    for _, s in ipairs(storms) do if s.x == p.x and s.y == p.y then return s end end
  end
  local beats = { { dur = own and 0 or Fight.BEAT_STEP, fx = {}, log = {} } } -- the board as it was
  local cur = beats[1]
  local function beat(dur, hit)
    cur = { dur = dur, fx = {}, log = {}, hit = hit }
    beats[#beats + 1] = cur
    return cur
  end
  local function add(fx) cur.fx[#cur.fx + 1] = fx end
  local rolling -- a shockwave on its way: { at = { [unit] = its ring }, beats, last }
  for _, e in ipairs(events) do
    local t = e.type
    if rolling and beats[#beats] == rolling.last then
      local ring = (t == "damage" or t == "death") and rolling.at[e.unit]
      cur = ring and rolling.beats[ring] or rolling.last
    end
    if t == "move" and sim[e.unit] then
      for _, st in ipairs(e.path) do
        beat(Fight.BEAT_STEP)
        add({ kind = "pos", unit = e.unit, x = st.x, y = st.y })
        sim[e.unit].x, sim[e.unit].y = st.x, st.y
      end
    elseif t == "area" then -- an Echo's copied area spell: its marked tiles, in frost
      beat(Fight.BEAT_HIT, true)
      add({ kind = "flash", tiles = e.tiles, color = "frost" })
    elseif t == "attack" then
      local v = sim[e.target]
      local from = sim[e.unit]
      if e.ranged and from and v then -- a rank II Warden's shot flies (B1)
        beat(Fight.BEAT_CAST)
        add({ kind = "missile", icon = "intent.shot", from = middle(fight.units[e.unit], from), to = { x = v.x, y = v.y } })
      end
      beat(Fight.BEAT_HIT, true)
      if v then add({ kind = "flash", tiles = { { x = v.x, y = v.y } } }) end
    elseif t == "bolt" then
      local from = sim[e.unit]
      -- A hit flies to its target, wherever it stood in the zone (D85); a miss, to the tile.
      local v = e.hit and sim[e.target]
      local to = v and { x = v.x, y = v.y } or e.tile
      if from then
        beat(Fight.BEAT_CAST)
        add({ kind = "missile", icon = e.ability and ("ability." .. e.ability) or "intent.bolt",
              from = middle(fight.units[e.unit], from), to = to })
      end
      beat(Fight.BEAT_HIT, true)
      add({ kind = "flash", tiles = { to } })
    elseif t == "collapse" then
      beat(Fight.BEAT_HIT, true)
      add({ kind = "flash", tiles = e.tiles })
    elseif t == "summon" then
      local u = fight.units[e.unit]
      beat(Fight.BEAT_HIT, true)
      if e.raise or e.guest or e.called then add({ kind = "flash", tiles = { { x = u.x, y = u.y } } }) end
      add({ kind = "show", unit = e.unit, x = u.x, y = u.y, hp = u.maxHp })
      sim[e.unit] = { x = u.x, y = u.y, hp = u.maxHp }
    elseif t == "shunt" and sim[e.unit] then
      add({ kind = "pos", unit = e.unit, x = e.to.x, y = e.to.y })
      sim[e.unit].x, sim[e.unit].y = e.to.x, e.to.y
    elseif t == "damage" and sim[e.unit] then
      if not cur.hit then beat(Fight.BEAT_HIT, true) end
      sim[e.unit].hp = math.max(0, sim[e.unit].hp - e.amount)
      add({ kind = "hp", unit = e.unit, hp = sim[e.unit].hp, amount = e.amount, absorbed = e.absorbed })
    elseif t == "death" then
      add({ kind = "dead", unit = e.unit })
    elseif t == "use" and sim[e.unit] then
      local from = sim[e.unit]
      local target = type(e.target) == "number" and sim[e.target]
      local ab = ns.Abilities[e.ability]
      if ab and ab.delivery == "bolt" and target then -- a missile flies to it
        beat(Fight.BEAT_CAST)
        add({ kind = "missile", icon = "ability." .. e.ability, from = middle(fight.units[e.unit], from),
              to = middle(fight.units[e.target], target) })
      elseif ab and ab.delivery == "melee" and target then -- a swing: its target's tiles flash as it lands
        beat(Fight.BEAT_HIT, true)
        add({ kind = "flash", tiles = footprint(fight.units[e.target], target) })
      elseif ab and ab.opening then
        add({ kind = "float", unit = e.unit, text = L.floatShout, color = "gold" })
      elseif ab and ab.delivery == "area" then
        local u = fight.units[e.unit]
        local tiles = ns.Combat.AreaTiles(fight, u, e.ability, type(e.target) == "table" and e.target or nil, from)
        beat(Fight.BEAT_HIT, true) -- the shape in frost; its hits land on the same beat
        add({ kind = "flash", tiles = tiles, color = "frost" })
      end
    elseif t == "storm" then -- Blizzard (T4): its tiles in frost; its hits land on the same beat
      beat(Fight.BEAT_HIT, true)
      add({ kind = "flash", tiles = e.tiles, color = "frost" })
      local s = e.later and stormAt(e)
      if s then s.left = e.left else storms[#storms + 1] = { x = e.x, y = e.y, left = e.left } end
      add({ kind = "storms", list = ns.Combat.Clone(storms) }) -- its last strike still shows where it was
    elseif t == "drift" then -- Moving Storm (T6)
      beat(Fight.BEAT_CAST)
      local s = stormAt(e.from)
      if s then s.x, s.y = e.to.x, e.to.y end
      add({ kind = "storms", list = ns.Combat.Clone(storms) })
    elseif (t == "veins" or t == "reckless") and sim[e.unit] then
      add({ kind = "float", unit = e.unit, text = t == "veins" and L.abilityNames.icyveins or L.abilityNames.recklessness,
            color = t == "veins" and "frost" or "gold" })
    elseif t == "splash" and sim[e.unit] and sim[e.from] then -- a shard flies on to the neighbour
      beat(Fight.BEAT_CAST)
      add({ kind = "missile", icon = "talent." .. e.talent, from = middle(fight.units[e.from], sim[e.from]),
            to = middle(fight.units[e.unit], sim[e.unit]) })
      beat(Fight.BEAT_HIT, true) -- its damage lands on this beat
      add({ kind = "flash", tiles = footprint(fight.units[e.unit], sim[e.unit]), color = "frost" })
    elseif (t == "swept" or t == "twice" or t == "cleaved") and sim[e.target] then -- another swing lands (D202, D212)
      beat(Fight.BEAT_HIT, true)
      add({ kind = "flash", tiles = footprint(fight.units[e.target], sim[e.target]) })
      if t == "twice" then add({ kind = "float", unit = e.unit, text = L.floatTwice, color = "gold" }) end
    elseif t == "heroCharge" and sim[e.unit] then -- a rush along its path, twice walking pace
      for _, st in ipairs(e.path or {}) do
        beat(Fight.BEAT_STEP / 2)
        add({ kind = "pos", unit = e.unit, x = st.x, y = st.y })
      end
      sim[e.unit].x, sim[e.unit].y = e.to.x, e.to.y
    elseif t == "lit" and sim[e.unit] then -- a kill readies Overpower (D224)
      add({ kind = "float", unit = e.unit, text = L.floatLit, color = "gold" })
    elseif t == "brainFreeze" and sim[e.unit] then -- T5: the next Frostbolt is an Instant
      add({ kind = "float", unit = e.unit, text = L.talentNames.brainfreeze, color = "frost" })
    elseif t == "fingers" and sim[e.unit] then -- Fingers of Frost has its charge (T3)
      add({ kind = "float", unit = e.unit, text = L.floatFingers, color = "frost" })
    elseif t == "blink" and sim[e.unit] then
      beat(Fight.BEAT_CAST)
      add({ kind = "alpha", unit = e.unit, a = 0.15 })
      beat(Fight.BEAT_CAST)
      add({ kind = "pos", unit = e.unit, x = e.to.x, y = e.to.y })
      add({ kind = "alpha", unit = e.unit, a = 1 })
      add({ kind = "flash", tiles = { e.to }, color = "frost" })
      sim[e.unit].x, sim[e.unit].y = e.to.x, e.to.y
    elseif t == "swap" and sim[e.unit] and sim[e.target] then -- both fade, and come back in each other's place
      beat(Fight.BEAT_CAST)
      add({ kind = "alpha", unit = e.unit, a = 0.15 }); add({ kind = "alpha", unit = e.target, a = 0.15 })
      beat(Fight.BEAT_CAST)
      add({ kind = "pos", unit = e.unit, x = e.to.x, y = e.to.y }); add({ kind = "pos", unit = e.target, x = e.from.x, y = e.from.y })
      add({ kind = "alpha", unit = e.unit, a = 1 }); add({ kind = "alpha", unit = e.target, a = 1 })
      add({ kind = "flash", tiles = { e.from, e.to }, color = "frost" })
      sim[e.unit].x, sim[e.unit].y, sim[e.target].x, sim[e.target].y = e.to.x, e.to.y, e.from.x, e.from.y
    elseif t == "domino" and sim[e.unit] and sim[e.from] then -- the leftover damage flies on
      beat(Fight.BEAT_CAST)
      add({ kind = "missile", icon = "reverie.dominoes", from = middle(fight.units[e.from], sim[e.from]),
            to = middle(fight.units[e.unit], sim[e.unit]) })
    elseif t == "lastStand" and sim[e.unit] then
      beat(Fight.BEAT_HIT)
      add({ kind = "float", unit = e.unit, text = L.floatLastStand, color = "frost" })
    elseif t == "extraAction" and sim[e.unit] then
      add({ kind = "float", unit = e.unit, text = L.floatExtraAction, color = "frost" })
    elseif t == "stunned" and sim[e.unit] then
      beat(Fight.BEAT_HIT, true)
      add({ kind = "float", unit = e.unit, text = e.stagger and L.floatStaggered or L.floatStunned, color = "frost" })
    elseif (t == "phaseMark" or t == "phase") and sim[e.unit] then -- announced, then done
      local u = fight.units[e.unit]
      beat(Fight.BEAT_HIT)
      add({ kind = "flash", tiles = footprint(u, sim[e.unit]) })
      if t == "phase" then
        add({ kind = "phase", unit = e.unit, phase = e.phase })
        add({ kind = "float", unit = e.unit, text = L.floatPhase:format(e.phase) })
      end
    elseif t == "vanish" and sim[e.unit] then -- he fades out, then strikes round the mark
      beat(Fight.BEAT_CAST)
      add({ kind = "alpha", unit = e.unit, a = 0.15 })
      beat(Fight.BEAT_HIT, true) -- its hits land on the same beat
      add({ kind = "pos", unit = e.unit, x = e.to.x, y = e.to.y })
      add({ kind = "alpha", unit = e.unit, a = 1 })
      add({ kind = "flash", tiles = GR.VanishTiles(fight, fight.units[e.unit], e.tile) })
      sim[e.unit].x, sim[e.unit].y = e.to.x, e.to.y
    elseif t == "vanishCancelled" and sim[e.unit] then
      beat(Fight.BEAT_HIT)
      add({ kind = "float", unit = e.unit, text = L.floatCancelled, color = "frost" })
    elseif t == "chime" then
      beat(Fight.BEAT_HIT, true)
      add({ kind = "flash", tiles = GR.ChimeTiles(fight, e.lanes) })
    elseif t == "wave" and sim[e.unit] then -- it rolls out from the Heart to the wall, a tile at a time, fading behind
      local at, n, rings, far = sim[e.unit], fight.units[e.unit].size or 1, {}, 0
      for _, tile in ipairs(e.tiles) do
        local out = math.max(at.x - tile.x, tile.x - (at.x + n - 1), at.y - tile.y, tile.y - (at.y + n - 1), 1)
        rings[out] = rings[out] or {}
        table.insert(rings[out], tile)
        far = math.max(far, out)
      end
      rolling = { at = {}, beats = {} }
      for out = 1, far + #Fight.WAVE_TRAIL - 1 do
        beat(Fight.BEAT_WAVE, true).wave = out > 1
        rolling.beats[out] = cur
        for back, share in ipairs(Fight.WAVE_TRAIL) do
          local ring = rings[out - back + 1]
          if ring then add({ kind = "flash", tiles = ring, color = share }) end
        end
      end
      beat(Fight.BEAT_HIT, true).wave = true -- it's gone; the numbers stay a moment
      -- Each one it hits is hit as it gets there.
      for id, v in pairs(sim) do
        for _, p in ipairs(footprint(fight.units[id], v)) do
          for out = 1, far do
            for _, tile in ipairs(rings[out] or {}) do
              if tile.x == p.x and tile.y == p.y then rolling.at[id] = math.min(rolling.at[id] or out, out) end
            end
          end
        end
      end
      rolling.last = cur
    elseif t == "burst" or t == "wave" then -- its hits land on the same beat
      beat(Fight.BEAT_HIT, true)
      add({ kind = "flash", tiles = e.tiles })
    elseif t == "raiseBlocked" then -- the raise fizzles on whoever covers the bones
      beat(Fight.BEAT_HIT, true)
      add({ kind = "flash", tiles = { e.tile } })
      for id, v in pairs(sim) do
        if v.x == e.tile.x and v.y == e.tile.y and not v.dead then
          add({ kind = "float", unit = id, text = L.floatBlocked, color = "frost" })
        end
      end
    elseif (t == "frozen" or t == "shatter") and sim[e.unit] then
      add({ kind = "float", unit = e.unit, text = t == "shatter" and L.floatShatter or e.root and L.floatRooted or L.floatFrozen, color = "frost" })
    end
    cur.log[#cur.log + 1] = e
  end
  return beats
end

local function applyBeat(b)
  local view = play.view
  GR.flash, GR.floats, GR.missile = {}, b.wave and GR.floats or {}, nil -- numbers stay up while a shockwave rolls on
  for _, fx in ipairs(b.fx) do
    local v = view[fx.unit]
    if fx.kind == "pos" and v then v.x, v.y = fx.x, fx.y
    elseif fx.kind == "hp" and v then
      v.hp = fx.hp
      local f = GR.floats[fx.unit]
      GR.floats[fx.unit] = { text = (fx.absorbed and L.floatShielded:format(-fx.amount, fx.absorbed) or "-" .. fx.amount) .. (f and (" " .. f.text) or ""), color = f and f.color }
    elseif fx.kind == "float" and v then
      local f = GR.floats[fx.unit]
      GR.floats[fx.unit] = { text = (f and (f.text .. " ") or "") .. fx.text, color = fx.color }
    elseif fx.kind == "alpha" and v then v.alpha = fx.a
    elseif fx.kind == "phase" and v then v.phase = fx.phase
    elseif fx.kind == "missile" then GR.missile = fx
    elseif fx.kind == "storms" then GR.playStorms = fx.list
    elseif fx.kind == "dead" and v then v.dead = true
    elseif fx.kind == "show" then view[fx.unit] = { x = fx.x, y = fx.y, hp = fx.hp }
    elseif fx.kind == "flash" then
      for _, t in ipairs(fx.tiles) do GR.flash[C.Key(t.x, t.y)] = fx.color or true end
    end
  end
  Fight.Report(play.fight, b.log)
end

local function stop()
  local p = play
  play, Fight.busy = nil, false
  GR.positions, GR.playing, GR.flash, GR.floats, GR.missile, GR.playFight = nil, false, nil, nil, nil, nil
  GR.playStorms = nil
  GR.ShowMissile(nil)
  p.finish(true)
end

local function step()
  local p = play
  if not p then return end
  p.i = p.i + 1
  local b = p.beats[p.i]
  if not b then stop() return end
  applyBeat(b)
  GR.Refresh()
  local dur = b.dur * Fight.SpeedFactor()
  GR.ShowMissile(GR.missile, dur)
  if ns.FightPanels then ns.FightPanels.UpdatePanels() end
  if dur > 0 then
    p.timer = C_Timer.NewTimer(dur, step)
  else
    step()
  end
end

-- Plays a command's events, then calls finish(true) (the log is already written).
-- own: your command rather than the enemy phase. Nothing to show: finishes at once.
function Fight.Play(fight, events, before, finish, own)
  local beats = Fight.Beats(fight, events, before, own)
  if #beats < 2 then finish(false) return end
  local view = {}
  for id, v in pairs(before) do
    if id ~= "storms" then view[id] = { x = v.x, y = v.y, hp = v.hp, dead = v.dead, phase = v.phase } end
  end
  for _, u in ipairs(fight.units) do
    if not view[u.id] then view[u.id] = { x = u.x, y = u.y, hp = u.hp, dead = true } end -- not yet echoed
  end
  play = { beats = beats, i = 0, view = view, fight = fight, finish = finish, own = own }
  Fight.busy = true
  GR.positions, GR.playing, GR.playFight = view, true, fight
  GR.playStorms = before.storms
  if ns.FightHover then ns.FightHover.Track(false) end
  if ns.FightPanels then ns.FightPanels.Update() end
  if own and fight == Fight.Get() then GR.Follow(false) end -- the camera heads where you're going
  step()
end

-- Shows the rest at once.
function Fight.Skip()
  local p = play
  if not p then return end
  if p.timer then p.timer:Cancel() end
  while p.beats[p.i + 1] do
    p.i = p.i + 1
    applyBeat(p.beats[p.i])
  end
  stop()
end

function Fight.IsPlaying() return play ~= nil end
function Fight.OwnPlaying() return play ~= nil and play.own == true end
function Fight.Locked() return Fight.busy and not Fight.OwnPlaying() end
