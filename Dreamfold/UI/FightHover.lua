-- What the mouse is over in a fight, and what would happen (M3 UI, CP4; D70, D84).
--
--   * Picking a target for an ability: the hovered target shows the outcome (damage, kill,
--     freeze, changed intents) on the board and in TARGET.
--   * With nothing picked, hovering an enemy shows the default click (Combat.DefaultCommand: Frostbolt, or Ice Lance
--     on a Frozen enemy) and its threat zone: every tile it could hit next enemy phase.
--   * Hovering a tile your Move can reach (or a Blink tile): who could hit you there, from a
--     preview of that move followed by the enemy phase. The one judgement (D63, D70).
--   * Holding Alt over an enemy: inspect. Everything else dims; the tooltip lists its stats.
--
-- Every preview runs Combat.Preview on a clone and is cached until the fight changes, so
-- holding the mouse still costs nothing and each tile is worked out once per state.

local ADDON, ns = ...
local L = ns.L
local C = ns.Combat
local key = function(x, y) return C.Key(x, y) end

local H = {}
ns.FightHover = H

H.tile = nil     -- { x, y } under the mouse, or nil
H.alt = false
H.state = nil    -- see H.Compute
local cache = {}

local function fight() return ns.Fight.Get() end

-- The fight changed (a command, a new fight): drop every cached preview.
function H.Invalidate()
  cache = {}
  H.state = nil
  if H.tile and fight() then H.Set(H.tile.x, H.tile.y, H.alt, true) end
end

local function cmdKey(cmd)
  local t = cmd.target
  if type(t) == "table" then t = t.x .. "," .. t.y end
  return table.concat({ cmd.op, cmd.ability or "", tostring(t or ""), tostring(cmd.x or ""), tostring(cmd.y or "") }, "|")
end

-- Combat.Preview, cached for the current state.
function H.Preview(cmd)
  local k = "p:" .. cmdKey(cmd)
  local hit = cache[k]
  if not hit then
    local okP, p = C.Preview(fight(), cmd)
    hit = { ok = okP, p = p }
    cache[k] = hit
  end
  return hit.ok, hit.p
end

-- What the enemy phase would do to you after cmd (a move or a Blink): the preview of cmd,
-- then of ending the turn on that result. Returns { total, from = { [enemyId] = n },
-- other = n (the Unraveling), chimes = n (the boss's), dies = bool, hits = sorted list of enemy ids }, or nil.
function H.Danger(cmd)
  local k = "d:" .. cmdKey(cmd)
  if cache[k] ~= nil then return cache[k] or nil end
  local result = false
  local okP, p = H.Preview(cmd)
  if okP then
    local hero = C.Hero(p.fight)
    -- The enemy phase on a quiet clone: the new round's intents aren't needed here.
    local after = C.Clone(p.fight)
    after.quiet = true
    local okE, events = C.Do(after, { op = "end" })
    if okE and hero then
      result = { total = 0, from = {}, other = 0, chimes = 0, hits = {} }
      for _, ev in ipairs(events) do
        if ev.type == "damage" and ev.unit == hero.id then
          result.total = result.total + ev.amount
          if ev.source then
            if not result.from[ev.source] then result.hits[#result.hits + 1] = ev.source end
            result.from[ev.source] = (result.from[ev.source] or 0) + ev.amount
          elseif ev.chime then
            result.chimes = result.chimes + ev.amount
          else
            result.other = result.other + ev.amount
          end
        end
      end
      result.dies = after.units[hero.id].dead == true
      table.sort(result.hits)
    end
  end
  cache[k] = result
  return result or nil
end

-- Every tile enemy e could hit in the next enemy phase (D84): melee, where its Move can
-- take it plus its reach; a caster, every tile it could mark from where it can move (its
-- bolt then lands a round later). A Frozen enemy is rooted but still acts (D27), so its zone
-- is its reach or range from where it stands. The boss about to Vanish hits only round his
-- mark, and nothing while he changes phase.
function H.Threat(e)
  local k = "t:" .. e.id
  if cache[k] then return cache[k] end
  local f = fight()
  local zone = {}
  local plan = e.intent and e.intent.kind
  if plan == "vanish" then
    for _, t in ipairs(ns.GridRenderer.VanishTiles(f, e, e.intent.tile)) do zone[key(t.x, t.y)] = true end
  elseif plan == "area" then -- an Echo's copied area spell: exactly the tiles it will strike
    for _, t in ipairs(e.intent.tiles or {}) do zone[key(t.x, t.y)] = true end
  elseif plan == "burst" or plan == "wave" then -- an Unformed Heart's: exactly the marked tiles
    for _, t in ipairs(e.intent.tiles or {}) do zone[key(t.x, t.y)] = true end
  elseif e.stunned ~= "stun" and plan ~= "phase" and plan ~= "summon" then -- a stunned enemy hits nothing
    local s = C.Stats(e)
    local caster = ns.Monsters[e.kind].archetype == "caster"
    local r = caster and s.range or s.reach
    if s.shot and s.shot.range > r then r, caster = s.shot.range, true end -- a rank II Warden shoots (B1)
    local far = (e.size or 1) - 1
    local move = C.MoveOf(e)
    if C.WillThaw(f, e) and not e.stunned then move = math.max(0, s.move - (e.chill or 0)) end
    if caster and not s.shot then -- a cast costs Move (D166); the bolt reaches `track` past its tile
      move = math.max(0, move - (ns.AI.SpellStat(e, "bolt", "moveCost") or 0))
      r = r + (ns.AI.SpellStat(e, "bolt", "track") or 0)
    end
    -- In sight from any tile it would stand on; its own body never blocks it.
    local function sees(t, x, y)
      for cy = t.y, t.y + far do
        for cx = t.x, t.x + far do if C.LOS(f, cx, cy, x, y, e) then return true end end
      end
      return false
    end
    local spots = ns.AI.Reachable(f, e, move)
    if far > 0 and s.charge and e.lock and e.lock.move == "charge" and not C.Stopped(e, "charge") then
      for _, t in ipairs(ns.AI.ChargeEnds(f, e, spots)) do spots[#spots + 1] = t end -- the act 3 Heart's rush too
    end
    for _, t in ipairs(spots) do
      for y = t.y - r, t.y + far + r do
        for x = t.x - r, t.x + far + r do
          local tk = key(x, y)
          if not zone[tk] and C.Open(f, x, y) and (not caster or sees(t, x, y)) then
            zone[tk] = true
          end
        end
      end
    end
  end
  cache[k] = zone
  return zone
end

-- Is (x, y) a tile the hero's Move can reach this turn?
local function reachable(f, hero, x, y)
  if f.phase ~= "player" or C.WalkLeft(hero) <= 0 or C.UnitAt(f, x, y) then return false end
  return (ns.GridRenderer.marks and ns.GridRenderer.marks.reach[key(x, y)]) or false
end

-- Works out what the hovered tile means. state = { mode, x, y, unit, cmd, preview, danger,
-- threat, inspect }; mode is "target" (an ability's target), "enemy" (an enemy, nothing
-- picked), "move" (a reachable tile) or nil.
function H.Compute(x, y, alt)
  local f = fight()
  if not f or f.phase ~= "player" then return nil end
  local hero = C.Hero(f)
  if not hero or hero.dead then return nil end
  local u = C.UnitAt(f, x, y)
  local s = { x = x, y = y, unit = u and u.id }
  local picked = ns.Fight.targeting
  if picked then
    local kind = ns.Abilities[picked].target
    local cmd
    if kind == "enemy" and u and u.side == "enemy" then -- a melee one walks up first if it must (D222)
      cmd = C.WalkUseCommand(f, picked, u.id) or { op = "use", ability = picked, target = u.id }
    elseif kind == "tile" and not u then
      cmd = { op = "use", ability = picked, target = { x = x, y = y } }
    elseif kind == "self" and (C.Dist(x, y, hero.x, hero.y) <= 1) then
      cmd = { op = "use", ability = picked }
    elseif kind == "ground" and C.CanUse(f, nil, picked, { x = x, y = y }) then -- a storm's middle (Blizzard)
      cmd = { op = "use", ability = picked, target = { x = x, y = y } }
    elseif kind == "dir" and C.CanUse(f, nil, picked, { x = x, y = y }) then -- an aim tile
      cmd = { op = "use", ability = picked, target = { x = x, y = y } }
    end
    if not cmd then return nil end
    local okP, p = H.Preview(cmd)
    if not okP then return nil end
    s.mode, s.cmd, s.preview = "target", cmd, p
    if kind == "tile" then s.danger = H.Danger(cmd) end
    return s
  end
  if u and u.side == "enemy" then
    s.mode = "enemy"
    s.threat = H.Threat(u)
    s.inspect = alt and u.id or nil
    local cmd = C.DefaultCommand(f, u.id) -- the spec's default click (Frostbolt; Arms walks up and Strikes)
    if cmd then
      local okP, p = H.Preview(cmd)
      if okP then s.cmd, s.preview = cmd, p end
    end
    return s
  end
  if reachable(f, hero, x, y) then
    local cmd = { op = "move", x = x, y = y }
    s.mode, s.cmd, s.danger = "move", cmd, H.Danger(cmd)
    return s
  end
  return nil
end

local function same(a, b)
  if a == nil or b == nil then return a == b end
  return a.x == b.x and a.y == b.y and a.mode == b.mode and a.inspect == b.inspect
end

-- The mouse is over tile (x, y) (nil: off the board). Redraws only when something changed.
function H.Set(x, y, alt, force)
  H.tile = x and { x = x, y = y } or nil
  H.alt = alt and true or false
  local s = x and H.Compute(x, y, H.alt) or nil
  if not force and same(s, H.state) then return end
  H.state = s
  ns.GridRenderer.Refresh()
  if ns.FightPanels then ns.FightPanels.UpdatePanels() end
  H.ShowTooltip()
end

---------------------------------------------------------------------------
-- What the renderer and panels read
---------------------------------------------------------------------------

-- Tile marks to add: { threat = set, danger = set } (empty sets when idle).
function H.Marks()
  local m = { threat = {}, danger = {} }
  local s = H.state
  if not s then return m end
  if s.threat then m.threat = s.threat end
  if s.danger and s.danger.total > 0 then m.danger[key(s.x, s.y)] = true end
  return m
end

-- A unit's preview overlay: { damage, kill, frozen, intent (the changed one) }, or nil.
function H.UnitPreview(id)
  local s = H.state
  local p = s and s.preview
  if not p then return nil end
  local after = p.fight.units[id]
  local out = { damage = p.damage[id], kill = p.kills[id], frozen = p.frozen[id] }
  if p.intents[id] and after and not after.dead then out.intent = after.intent end
  if not (out.damage or out.kill or out.frozen or out.intent) then return nil end
  return out
end

-- In a move preview, the enemies that would hit you; others' badges fade. nil: no fading.
function H.Hitters()
  local s = H.state
  if not s or not s.danger or s.mode == "enemy" then return nil end
  return s.danger.from
end

function H.Inspecting() return H.state and H.state.inspect end

---------------------------------------------------------------------------
-- The tooltip for a hovered tile (move and Blink danger). Units show their own (FightPanels).
---------------------------------------------------------------------------

function H.ShowTooltip()
  local s = H.state
  local GR = ns.GridRenderer
  if s and s.mode == "enemy" then -- the unit's own tooltip, full while Alt is held
    for i = 1, GR.unitsShown or 0 do
      local u = GR.units[i]
      if u.unitId == s.unit then ns.FightPanels.UnitTooltip(u, s.unit, s.inspect ~= nil) return end
    end
  end
  if not s or not s.danger or s.unit then
    if H.ownTooltip then GameTooltip:Hide(); H.ownTooltip = false end
    return
  end
  local f = fight()
  local d = s.danger
  GameTooltip:SetOwner(GR.viewport, "ANCHOR_CURSOR")
  if d.total == 0 then
    GameTooltip:AddLine(L.dangerNone, 0.5, 1, 0.5, true)
  else
    GameTooltip:AddLine(L.dangerTotal:format(d.total), 1, 0.4, 0.3, true)
    for _, id in ipairs(d.hits) do
      GameTooltip:AddLine(L.dangerFrom:format(ns.Fight.Name(f, f.units[id]), d.from[id]), 1, 0.82, 0)
    end
    if d.other > 0 then GameTooltip:AddLine(L.dangerOther:format(d.other), 0.8, 0.5, 1) end
    if d.chimes > 0 then GameTooltip:AddLine(L.dangerChimes:format(d.chimes), 1, 0.8, 0.2) end
    if d.dies then GameTooltip:AddLine(L.dangerDies, 1, 0.2, 0.2, true) end
  end
  GameTooltip:Show()
  H.ownTooltip = true
end

---------------------------------------------------------------------------
-- Polling the mouse: a small frame that runs only while a fight is on.
---------------------------------------------------------------------------

function H.Poll()
  local GR = ns.GridRenderer
  local vp = GR.viewport
  if ns.Fight.busy then return end
  -- IsMouseOver is true over a hidden frame's place too: a closed window shows no tooltips.
  if not vp or not fight() or not vp:IsVisible() or not vp:IsMouseOver() then
    if H.tile then H.Set(nil) end
    if H.ownTooltip then GameTooltip:Hide(); H.ownTooltip = false end
    return
  end
  local x, y = GR.TileAtCursor()
  local alt = IsAltKeyDown() and true or false
  if x and (not H.tile or H.tile.x ~= x or H.tile.y ~= y or alt ~= H.alt) then H.Set(x, y, alt) end
end

-- Starts or stops polling (Fight.lua calls this on every change).
function H.Track(on)
  if not H.frame then
    H.frame = CreateFrame("Frame")
    H.frame:SetScript("OnUpdate", function() H.Poll() end)
  end
  if on then H.frame:Show() else H.frame:Hide(); H.tile, H.state = nil, nil end
end
