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
        if src and e.absorbed then
          UI.Log(L.logHitYouShield:format(Fight.Name(fight, src), e.amount, e.absorbed))
        elseif src then
          UI.Log(L.logHitYou:format(Fight.Name(fight, src), e.amount))
        end
      elseif e.shatter then
        UI.Log(L.logShatter:format(name(e.unit), e.amount))
      else
        UI.Log(L.logHitEnemy:format(name(e.unit), e.amount))
      end
    elseif t == "slide" and e.hit then
      local p = ns.Furnishings.PropById(fight, e.prop)
      local what = L.propNames[p and p.kind] or ""
      if fight.units[e.hit].side == "friend" then UI.Log(L.logSlideHitYou:format(what))
      else UI.Log(L.logSlideHit:format(what, name(e.hit))) end
    elseif t == "frozen" and fight.units[e.unit].side == "friend" then UI.Log(L.logRootYou)
    elseif t == "chill" and fight.units[e.unit].side == "friend" then UI.Log(L.logChillYou)
    elseif t == "frozen" then UI.Log(L.logFrozen:format(name(e.unit)))
    elseif t == "shield" then UI.Log(L.logShield:format(name(e.source), name(e.unit), e.amount))
    elseif t == "shieldLost" then UI.Log(L.logShieldLost:format(name(e.unit)))
    elseif t == "death" and fight.units[e.unit].side == "enemy" then UI.Log(L.logDies:format(name(e.unit)))
    elseif t == "bolt" and not e.hit then
      UI.Log(L.logBoltMiss:format(name(e.unit)))
    elseif t == "surprised" then UI.Log(L.logSurprised)
    elseif t == "unravelMark" and fight.unravel and fight.unravel.step == 1 then UI.Log(L.logUnravel)
    elseif t == "collapse" then UI.Log(L.logCollapse)
    elseif t == "summon" then UI.Log(L.logEcho)
    elseif t == "round" then UI.Log(L.logRound:format(e.round))
    elseif t == "fightWon" then UI.Log(L.logWon:format(e.rounds))
    elseif t == "runLost" then UI.Log(L.logFell)
    elseif t == "rationFound" then UI.Log(e.full and L.logRationFull or L.logRationFound)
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
    end
    changed()
  end
  if before then Fight.Play(fight, events, before, finish, cmd.op ~= "end") else finish(false) end
  return true
end

function Fight.Begin()
  armed, Fight.targeting = false, nil
  UI.Log(L.logFightStart)
  GR.Follow(false) -- glides over to center the room (session 09), no snap
  changed()
end

-- Picks an ability (a bar button or keys 1-4). Picking it again cancels, except Frost Nova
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
  if Fight.busy then -- a press during the enemy phase skips it; during yours, finishes it
    local own = Fight.OwnPlaying()
    Fight.Skip()
    if not own then return end
  end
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
  if not fight or Fight.Wait() then return end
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

---------------------------------------------------------------------------
-- Enemy-phase playback (CP5)
---------------------------------------------------------------------------

Fight.PLAYBACK = true
Fight.BEAT_STEP = 0.14 -- a tile of movement, the same pace as walking
Fight.BEAT_HIT = 0.35  -- an attack, bolt, collapse or echo
Fight.BEAT_CAST = 0.2  -- a spell on its way: Frostbolt's flight, Nova's spread, Blink's fade
Fight.MISSILES = { frostbolt = true, icelance = true }
Fight.busy = false
local play -- { beats, i, timer, view, fight, finish }

-- Where every unit is before the command: { [id] = { x, y, hp, dead } }.
function Fight.Snapshot(fight)
  local s = {}
  for _, u in ipairs(fight.units) do s[u.id] = { x = u.x, y = u.y, hp = u.hp, dead = u.dead } end
  return s
end

-- Turns events into beats. Each beat: { dur, fx = list, log = events to report }.
-- fx: { kind = "pos", unit, x, y } | { kind = "hp", unit, hp, amount } | { kind = "dead", unit }
--     | { kind = "show", unit, x, y, hp } | { kind = "flash", tiles }
--     | { kind = "missile", icon, from, to } | { kind = "alpha", unit, a } | { kind = "float", unit, text, color }
-- own: your command (no opening pause: your first step shows at once).
function Fight.Beats(fight, events, before, own)
  local sim = {}
  for id, v in pairs(before) do sim[id] = { x = v.x, y = v.y, hp = v.hp } end
  local beats = { { dur = own and 0 or Fight.BEAT_STEP, fx = {}, log = {} } } -- the board as it was
  local cur = beats[1]
  local function beat(dur, hit)
    cur = { dur = dur, fx = {}, log = {}, hit = hit }
    beats[#beats + 1] = cur
    return cur
  end
  local function add(fx) cur.fx[#cur.fx + 1] = fx end
  for _, e in ipairs(events) do
    local t = e.type
    if t == "move" and sim[e.unit] then
      for _, st in ipairs(e.path) do
        beat(Fight.BEAT_STEP)
        add({ kind = "pos", unit = e.unit, x = st.x, y = st.y })
        sim[e.unit].x, sim[e.unit].y = st.x, st.y
      end
    elseif t == "attack" and e.ability == "frostnova" and sim[e.unit] then
      local from = sim[e.unit] -- an Echo's copied Nova: the same ring of frost, round it
      local tiles = {}
      for _, d in ipairs(ns.Pathfinding.DIRS) do tiles[#tiles + 1] = { x = from.x + d[1], y = from.y + d[2] } end
      beat(Fight.BEAT_HIT, true)
      add({ kind = "flash", tiles = tiles, color = "frost" })
    elseif t == "attack" then
      local v = sim[e.target]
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
              from = { x = from.x, y = from.y }, to = to })
      end
      beat(Fight.BEAT_HIT, true)
      add({ kind = "flash", tiles = { to } })
    elseif t == "collapse" then
      beat(Fight.BEAT_HIT, true)
      add({ kind = "flash", tiles = e.tiles })
    elseif t == "slide" then -- a prop slides tile by tile; what it reaches is hit
      for _, st in ipairs(e.path) do
        beat(Fight.BEAT_STEP)
        add({ kind = "prop", prop = e.prop, x = st.x, y = st.y })
      end
      local v = e.hit and sim[e.hit]
      if v then
        beat(Fight.BEAT_HIT, true)
        add({ kind = "flash", tiles = { { x = v.x, y = v.y } } })
      end
    elseif t == "summon" then
      local u = fight.units[e.unit]
      beat(Fight.BEAT_HIT, true)
      add({ kind = "show", unit = e.unit, x = u.x, y = u.y, hp = u.maxHp })
      sim[e.unit] = { x = u.x, y = u.y, hp = u.maxHp }
    elseif t == "shunt" and sim[e.unit] then
      add({ kind = "pos", unit = e.unit, x = e.to.x, y = e.to.y })
      sim[e.unit].x, sim[e.unit].y = e.to.x, e.to.y
    elseif t == "damage" and sim[e.unit] then
      if not cur.hit then beat(Fight.BEAT_HIT, true) end
      sim[e.unit].hp = math.max(0, sim[e.unit].hp - e.amount)
      add({ kind = "hp", unit = e.unit, hp = sim[e.unit].hp, amount = e.amount })
    elseif t == "death" then
      add({ kind = "dead", unit = e.unit })
    elseif t == "use" and sim[e.unit] then
      local from = sim[e.unit]
      local target = type(e.target) == "number" and sim[e.target]
      if Fight.MISSILES[e.ability] and target then
        beat(Fight.BEAT_CAST)
        add({ kind = "missile", icon = "ability." .. e.ability, from = { x = from.x, y = from.y },
              to = { x = target.x, y = target.y } })
      elseif e.ability == "frostnova" then
        local tiles = {}
        for _, d in ipairs(ns.Pathfinding.DIRS) do tiles[#tiles + 1] = { x = from.x + d[1], y = from.y + d[2] } end
        beat(Fight.BEAT_HIT, true) -- the ring of frost; its hits land on the same beat
        add({ kind = "flash", tiles = tiles, color = "frost" })
      end
    elseif t == "blink" and sim[e.unit] then
      beat(Fight.BEAT_CAST)
      add({ kind = "alpha", unit = e.unit, a = 0.15 })
      beat(Fight.BEAT_CAST)
      add({ kind = "pos", unit = e.unit, x = e.to.x, y = e.to.y })
      add({ kind = "alpha", unit = e.unit, a = 1 })
      add({ kind = "flash", tiles = { e.to }, color = "frost" })
      sim[e.unit].x, sim[e.unit].y = e.to.x, e.to.y
    elseif (t == "frozen" or t == "shatter") and sim[e.unit] then
      add({ kind = "float", unit = e.unit, text = t == "frozen" and L.floatFrozen or L.floatShatter, color = "frost" })
    end
    cur.log[#cur.log + 1] = e
  end
  return beats
end

local function applyBeat(b)
  local view = play.view
  GR.flash, GR.floats, GR.missile = {}, {}, nil
  for _, fx in ipairs(b.fx) do
    local v = view[fx.unit]
    if fx.kind == "pos" and v then v.x, v.y = fx.x, fx.y
    elseif fx.kind == "hp" and v then
      v.hp = fx.hp
      local f = GR.floats[fx.unit]
      GR.floats[fx.unit] = { text = "-" .. fx.amount .. (f and (" " .. f.text) or ""), color = f and f.color }
    elseif fx.kind == "float" and v then
      local f = GR.floats[fx.unit]
      GR.floats[fx.unit] = { text = (f and (f.text .. " ") or "") .. fx.text, color = fx.color }
    elseif fx.kind == "alpha" and v then v.alpha = fx.a
    elseif fx.kind == "missile" then GR.missile = fx
    elseif fx.kind == "prop" then GR.propPositions[fx.prop] = { x = fx.x, y = fx.y }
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
  GR.propPositions = nil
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
  GR.ShowMissile(GR.missile, b.dur)
  if ns.FightPanels then ns.FightPanels.UpdatePanels() end
  if b.dur > 0 then
    p.timer = C_Timer.NewTimer(b.dur, step)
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
    view[id] = { x = v.x, y = v.y, hp = v.hp, dead = v.dead }
  end
  for _, u in ipairs(fight.units) do
    if not view[u.id] then view[u.id] = { x = u.x, y = u.y, hp = u.hp, dead = true } end -- not yet echoed
  end
  -- Props start where they were before the command: a slide's first tile is its `from`.
  GR.propPositions = {}
  for _, e in ipairs(events) do
    if e.type == "slide" then GR.propPositions[e.prop] = { x = e.from.x, y = e.from.y } end
  end
  play = { beats = beats, i = 0, view = view, fight = fight, finish = finish, own = own }
  Fight.busy = true
  GR.positions, GR.playing, GR.playFight = view, true, fight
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
