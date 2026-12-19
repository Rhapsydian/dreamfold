-- The fight's controls in the bottom bar (§10.1): the ability bar (keys 1-6), Undo Move and
-- End Turn, plus the tooltips for abilities and units. Shown only during a fight; it reads
-- the fight and calls UI/Fight.lua, never the game directly.
--
--   ┌ bar ─────────────────────────────────────────────────────┐
--   │ [1][2][3][4]                                [Undo Move]  │
--   │ log line 1                                               │
--   │ log line 2                                  [ End Turn ] │
--   │ log line 3                                               │
--   └──────────────────────────────────────────────────────────┘

local ADDON, ns = ...
local L = ns.L
local UI = ns.UI

-- "Swarmer, Archer" for a list of enemy kinds.
local function kindNames(kinds)
  local names = {}
  for k, kind in ipairs(kinds) do names[k] = ns.L.monsterKinds[kind] end
  return table.concat(names, ", ")
end
local C = ns.Combat

local FP = {}
ns.FightPanels = FP

FP.BUTTON = UI.ICON -- ability button size in pixels (40 since session 16, like the bar's other icons)

local bar -- UI.blocks.bar

local function fight() return ns.Fight.Get() end

---------------------------------------------------------------------------
-- Tooltips
---------------------------------------------------------------------------

-- The talents that change ability id for hero h, as names ("Arctic Reach"), or nil.
local function changedBy(h, id)
  local names = {}
  for _, tid in ipairs(h and h.talents or {}) do
    local t = ns.Talents[tid]
    if t and t.modifies and t.modifies[id] then names[#names + 1] = L.talentNames[tid] or tid end
  end
  return #names > 0 and table.concat(names, ", ") or nil
end

-- An ability's description with its numbers (bal: Combat.Stat's), by id. Text lives in L.abilityDesc.
local DESC_ARGS = {
  frostbolt  = function(b) return b.damage, b.chill, ns.Balance.freezeAt end,
  icelance   = function(b) return b.damage, b.shatter end,
  frostnova  = function(b) return b.damage, ns.Balance.novaResolveChill end,
  blink      = function(b) return b.range end,
  coneofcold = function(b) return b.damage, b.chill end,
  icebarrier = function(b) return b.shield end,
  strike       = function(b) return b.damage, b.rage end,
  mortalstrike = function(b) return b.damage, b.cost end,
  overpower    = function(b) return b.damage end,
  charge       = function(b) return b.minRange, b.range, b.damage, b.rage end,
  battleshout  = function(b) return b.damage end,
  hamstring    = function(b) return b.damage, b.slow, b.cost end,
  sweepingstrikes = function(b) return b.cost end,
  blizzard     = function(b) return b.damage, b.chill, L.stormWhen[b.strikes] or "" end,
  icyveins     = function(b) return b.turns, b.chill end,
  execute      = function(b) return b.damage, math.floor(b.below * 100 + 0.5), ns.Balance.abilities.execute.damage, b.perRage end,
  recklessness = function(b) return b.turns, math.floor(b.deal * 100 + 0.5), math.floor(b.taken * 100 + 0.5) end,
}
-- green: show the first number (the damage, for every ability in HITS) green, as a buffed stat.
function FP.AbilityText(id, bal, green)
  local d, args = L.abilityDesc[id] or "", DESC_ARGS[id]
  if green then d = d:gsub("%%d", "|cff40ff40%%d|r", 1) end
  if args then return d:format(args(bal)) end
  return d
end

-- The abilities whose description starts with the damage of a hit (session 23): their number is
-- what you deal now, bonuses included (Combat.HitBonuses).
local HITS = { frostbolt = true, icelance = true, frostnova = true, coneofcold = true,
               strike = true, mortalstrike = true, overpower = true, hamstring = true, blizzard = true, execute = true }

-- Does hero h fight in melee (an ability on its bar with the melee delivery)?
function FP.HasMelee(h)
  for _, id in ipairs(h.abilities or {}) do
    if ns.Abilities[id] and ns.Abilities[id].delivery == "melee" then return true end
  end
  return false
end

-- Hero h's hit with ability id: { total, temp (a buff is in it), parts (the breakdown), ifs (lines
-- for bonuses that depend on the target) }, or nil if it isn't a hit.
function FP.HitInfo(h, id, bal)
  if not (h and HITS[id] and bal and bal.damage) then return nil end
  local base = ns.Balance.abilities[id].damage or 0
  local total, temp, parts, ifs = bal.damage, false, { L.hitBase:format(base) }, {}
  local m = h.mods or {}
  if id == "mortalstrike" and C.HasTalent(h, "weaponmaster") and C.WeaponKind(h) == "axe" then
    parts[#parts + 1] = L.hitParts.weaponmaster:format(ns.Balance.talents.weaponmaster.axe)
  end
  if id == "icelance" and C.HasTalent(h, "arcticmastery") then parts[#parts + 1] = L.hitParts.arcticmastery:format(ns.Balance.talents.arcticmastery.damage) end
  if id == "mortalstrike" and C.HasTalent(h, "armsmastery") then parts[#parts + 1] = L.hitParts.armsmastery:format(C.ArmsMasteryBonus()) end
  if id == "mortalstrike" and m.creed then parts[#parts + 1] = L.hitParts.creed:format(m.creed.damage) end
  if bal.perRage and (bal.cost or 0) > 0 then parts[#parts + 1] = L.hitParts.rage:format(bal.cost * bal.perRage, bal.cost) end
  for _, b in ipairs(C.HitBonuses(h, nil)) do
    total = total + b.amount
    temp = temp or b.temp == true
    parts[#parts + 1] = L.hitParts[b.id]:format(b.amount)
  end
  local reckless = C.RecklessBonus(h, total)
  if reckless > 0 then
    total, temp = total + reckless, true
    parts[#parts + 1] = L.hitParts.reckless:format(reckless)
  end
  if m.lowHit then ifs[#ifs + 1] = L.hitIfAxe:format(m.lowHit.damage, math.floor(m.lowHit.below * 100 + 0.5)) end
  local ma = ns.Balance.meleeArmor
  if ma and ns.Abilities[id].delivery == "melee" then -- only while you face one
    local f, facing = fight(), {}
    for _, e in ipairs(f and C.Living(f, "enemy") or {}) do facing[e.tier or ""] = true end
    for _, tier in ipairs({ "elite", "boss" }) do
      if facing[tier] and ma[tier] then ifs[#ifs + 1] = L.hitIfGuarded[tier]:format(ma[tier]) end
    end
  end
  if m.near then ifs[#ifs + 1] = L.hitIfNear:format(m.near.damage, m.near.range) end
  return { total = total, temp = temp, parts = #parts > 1 and parts or nil, ifs = ifs }
end

-- Ice Lance's Shatter in one line: its damage now, then what makes it up (its base, Dream-Rime,
-- gear), or nil if nothing adds to it.
function FP.ShatterLine(h, bal)
  local base, total = bal.damage * bal.shatter, C.ShatterDamage(h, bal.damage, bal)
  local rime = C.RimeBonus(h)
  local parts = { L.shatterParts.base:format(base, bal.damage, bal.shatter) }
  if rime > 0 then parts[#parts + 1] = L.shatterParts.dreamrime:format(rime, h.mods and h.mods.reveries or 0) end
  for _, b in ipairs(C.HitBonuses(h, nil)) do
    total = total + b.amount
    parts[#parts + 1] = L.hitParts[b.id]:format(b.amount)
  end
  if #parts == 1 then return nil end
  return L.shatterHit:format(total) .. "  ·  " .. table.concat(parts, "  ·  ")
end

-- What the T5 and T6 talents add to an ability's tooltip: { ability, talent, the line's numbers }.
local RIDERS = {
  { "icelance", "veinsofice" },
  { "blizzard", "deepfreeze", function() return ns.Balance.novaResolveChill end },
  { "blizzard", "movingstorm", function(h, t) return t.drift end },
  { "mortalstrike", "deepwounds", function(h, t)
    return math.floor(C.Stat(h, "mortalstrike").damage * t.share + 0.5), t.turns
  end },
  { "mortalstrike", "recklessabandon", function(h, t) return t.cost end },
  { "execute", "headsman" },
}

function FP.AbilityTooltip(owner, id, slotIndex)
  local f0 = fight()
  local h0 = (f0 and C.Hero(f0)) or (not f0 and FP.RunHero()) or nil
  local ab, bal = ns.Abilities[id], C.Stat(h0, id) or ns.Balance.abilities[id]
  local base = ns.Balance.abilities[id]
  GameTooltip:SetOwner(owner, "ANCHOR_TOP")
  GameTooltip:AddLine(L.abilityNames[id] or id, 1, 1, 1)
  GameTooltip:AddLine(ab.trinket and L.trinketSlot or L.slotNames[h0 and C.SlotOf(h0, id) or ab.slot], 0.6, 0.8, 1)
  local parts = {}
  if (bal.cost or 0) > 0 and h0 and h0.mana then parts[1] = L.abilityCost:format(bal.cost) end
  if (bal.cost or 0) > 0 and h0 and h0.rage then parts[1] = L.abilityRageCost:format(bal.cost) end
  if (bal.rage or 0) > 0 and h0 and h0.rage then parts[#parts + 1] = L.abilityRageGain:format(bal.rage) end
  if (bal.moveCost or 0) > 0 then parts[#parts + 1] = L.abilityMoveCost:format(bal.moveCost) end -- D86
  if bal.range and ab.delivery == "melee" then
    parts[#parts + 1] = L.abilityMelee
  elseif bal.range then
    local r = L.abilityRange:format(bal.range)
    if bal.minRange then r = L.abilityRangeFrom:format(bal.minRange, bal.range) end
    if bal.range ~= base.range and not ab.trinket then r = r .. " " .. L.abilityRangeBy:format(changedBy(h0, id) or "") end
    parts[#parts + 1] = r
  end
  if bal.cooldown then parts[#parts + 1] = L.abilityCd:format(bal.cooldown) end
  if bal.once then parts[#parts + 1] = L.abilityOnce end
  if #parts > 0 then GameTooltip:AddLine(table.concat(parts, "  ·  "), 0.8, 0.8, 0.8) end
  local hit = not ab.trinket and FP.HitInfo(h0, id, bal)
  local shown = bal
  if hit then shown = C.Clone(bal); shown.damage = hit.total end
  local desc = ab.trinket and ns.Gear.TrinketText(id, bal) or FP.AbilityText(id, shown, hit and hit.temp)
  GameTooltip:AddLine(desc, 1, 0.82, 0, true)
  if hit and hit.parts then GameTooltip:AddLine(table.concat(hit.parts, "  ·  "), 0.6, 0.6, 0.6, true) end
  local shatter = id == "icelance" and h0 and FP.ShatterLine(h0, bal)
  if shatter then GameTooltip:AddLine(shatter, 0.6, 0.6, 0.6, true) end
  for _, line in ipairs(hit and hit.ifs or {}) do GameTooltip:AddLine(line, 0.6, 0.8, 1, true) end
  if id == "frostbolt" and h0 and C.HasTalent(h0, "iceshards") then
    local tb = ns.Balance.talents.iceshards
    GameTooltip:AddLine(L.talentRider.iceshards:format(math.floor(bal.damage * tb.share + 0.5), tb.chill), 0.6, 0.8, 1, true)
  end
  if id == "strike" and h0 and C.HasTalent(h0, "rend") then -- Rend (D202)
    local tb = ns.Balance.talents.rend
    GameTooltip:AddLine(L.talentRider.rend:format(tb.damage, tb.turns), 0.6, 0.8, 1, true)
  end
  if id == "strike" and h0 and C.HasTalent(h0, "weaponmaster") and C.WeaponKind(h0) == "sword" then
    local every = ns.Balance.talents.weaponmaster.every
    GameTooltip:AddLine(L.talentRider.weaponmaster:format(every, ns.TalentsUI.Ordinal(every)), 0.6, 0.8, 1, true)
  end
  -- The T3 talents (session 25).
  local TB, rider = ns.Balance.talents, nil
  local ordinal = ns.TalentsUI.Ordinal
  if id == "icelance" and h0 and C.HasTalent(h0, "fingersoffrost") then
    local n = TB.fingersoffrost.every
    rider = h0.fingersReady and L.talentRider.fingersReady or L.talentRider.fingersoffrost:format(n, ordinal(n))
  elseif id == "overpower" and h0 and C.HasTalent(h0, "bloodthrill") then
    rider = L.talentRider.bloodthrill:format(TB.bloodthrill.every, ordinal(TB.bloodthrill.every))
  elseif ab.trinket and h0 and C.HasTalent(h0, "coldcalculation") then
    rider = L.talentRider.coldcalculation:format(TB.coldcalculation.chill, TB.coldcalculation.range)
  elseif ab.trinket and h0 and C.HasTalent(h0, "tacticalmastery") then
    rider = L.talentRider.tacticalmastery:format(TB.tacticalmastery.rage)
  end
  if rider then GameTooltip:AddLine(rider, 0.6, 0.8, 1, true) end
  for _, r in ipairs(RIDERS) do
    if r[1] == id and h0 and C.HasTalent(h0, r[2]) then
      local line = L.talentRider[r[2]]
      GameTooltip:AddLine(r[3] and line:format(r[3](h0, TB[r[2]])) or line, 0.6, 0.8, 1, true)
    end
  end
  if id == "frostbolt" and h0 and C.HasTalent(h0, "brainfreeze") then
    local now = C.SlotOf(h0, id) == "instant" and "brainNow" or h0.brainReady and "brainWaits" or "brainfreeze"
    GameTooltip:AddLine(L.talentRider[now], 0.6, 0.8, 1, true)
  end
  local f = fight()
  local hero = f and C.Hero(f)
  if hero and (hero.cd[id] or 0) > 0 then
    GameTooltip:AddLine(L.abilityCdLeft:format(hero.cd[id]), 1, 0.3, 0.3)
  end
  if hero and hero.mana and f.phase == "player" and hero.mana < (bal.cost or 0) then
    GameTooltip:AddLine(L.abilityNeedsMana:format(bal.cost, hero.mana), 1, 0.3, 0.3)
  end
  if hero and hero.rage and f.phase == "player" and hero.rage < (bal.cost or 0) then
    GameTooltip:AddLine(L.abilityNeedsRage:format(bal.cost, hero.rage), 1, 0.3, 0.3)
  end
  if hero and ab.lit and f.phase == "player" and not hero.litUntil then
    GameTooltip:AddLine(L.fightRefused.notLit, 1, 0.3, 0.3, true)
  end
  if hero and bal.below and f.phase == "player" and select(2, C.Ready(f, nil, id)) == "healthy" then -- Execute (T4)
    GameTooltip:AddLine(L.fightRefused.healthy, 1, 0.3, 0.3, true)
  end
  if hero and f.phase == "player" and hero.moveLeft < (bal.moveCost or 0) then
    GameTooltip:AddLine(L.abilityNeedsMove:format(bal.moveCost, hero.moveLeft), 1, 0.3, 0.3)
  end
  if hero and hero.spent and hero.spent[id] then GameTooltip:AddLine(L.fightRefused.spent, 1, 0.3, 0.3) end
  -- A trinket that would do nothing now (Diamond Flask, Mana Ruby): the red line says why.
  if hero and ab.needs == "rage" and (hero.rage or 0) >= (hero.maxRage or 0) then GameTooltip:AddLine(L.fightRefused.fullRage, 1, 0.3, 0.3) end
  if hero and ab.needs == "mana" and (hero.mana or 0) >= (hero.maxMana or 0) then GameTooltip:AddLine(L.fightRefused.fullMana, 1, 0.3, 0.3) end
  if not f0 then GameTooltip:AddLine(L.abilityCombatOnly, 1, 0.3, 0.3) end -- read between fights (session 18)
  local keyText = ab.trinket and L.trinketKey or ab.opening and L.openingKey or L.abilityKey:format(slotIndex)
  GameTooltip:AddLine(keyText, 0.5, 0.5, 0.5, true)
  GameTooltip:Show()
end

-- A Frozen enemy's line: Ice Lance's Shatter is named only for a spec that has it.
function FP.FrozenText(f, thaws)
  if FP.CanFreeze(f) then return thaws and L.unitFrozenThaws or L.unitFrozen end
  return thaws and L.unitFrozenThawsPlain or L.unitFrozenPlain
end

-- Can your spec freeze enemies? Advice about freezing shows only if it can.
function FP.CanFreeze(f)
  local h = f and C.Hero(f)
  local spec = h and ns.Specs[h.kind]
  return spec ~= nil and spec.freezes == true
end

-- Which of your kinds of control stop an ability (an intent kind), in words (D125). nil when
-- none of yours do, or your spec has none worth naming.
function FP.StopText(f, ability)
  local h, def = C.Hero(f), ns.EnemyAbilities[ability]
  local mine = h and ns.Specs[h.kind] and ns.Specs[h.kind].control or {}
  if not def then return nil end
  local via, names, any = L.controlVia[h and h.kind] or {}, {}, false
  for _, kind in ipairs({ "root", "interrupt", "stun", "displace" }) do
    any = any or mine[kind] == true
    if mine[kind] and def.stoppedBy[kind] then names[#names + 1] = via[kind] or L.controlNames[kind] end
  end
  if any and next(def.stoppedBy) == nil then return L.controlNothing end
  return #names > 0 and L.controlStops:format(table.concat(names, ", ")) or nil
end

-- An enemy's type, with its rank from II up (B1): "Brute II".
function FP.KindText(u)
  local kind = L.monsterKinds[u.kind] or u.kind
  local rank = u.rank and not ns.Boss.Is(u) and L.rankNames[u.rank] -- a boss is tuned for its act, not by rank
  return rank and L.monsterRank:format(kind, rank) or kind
end

-- The rank tricks an enemy has, one line each, for Alt inspect (B1).
function FP.TrickLines(u)
  local s, lines = C.Stats(u), {}
  if s.charge and (u.size or 1) > 1 then lines[#lines + 1] = L.trickBigCharge:format(s.charge.length, s.charge.damage) -- in its order, not on a cooldown
  elseif s.charge then lines[#lines + 1] = L.trickCharge:format(s.charge.cooldown, s.charge.length, s.charge.damage) end
  if s.pounce then lines[#lines + 1] = L.trickPounce:format(s.pounce.range, s.pounce.damage) end
  if s.twin then lines[#lines + 1] = (s.twin.third and L.trickTriple or L.trickTwin):format(s.twin.spread, s.twin.damage) end
  if s.hamstring then lines[#lines + 1] = L.trickHamstring:format(s.hamstring) end
  if s.shot then lines[#lines + 1] = (ns.Monsters[u.kind].archer and L.trickArcherShot or L.trickShot):format(s.shot.range, s.shot.damage) end
  if s.copyMove then lines[#lines + 1] = L.trickCopyMove end
  if s.sunder then lines[#lines + 1] = L.trickSunder:format(s.sunder) end
  if s.hobble then lines[#lines + 1] = L.trickHobble:format(s.hobble.cooldown) end
  if s.ward then lines[#lines + 1] = L.trickWard:format(s.ward.shield) end
  if s.rally then lines[#lines + 1] = L.trickRally:format(s.rally) end
  if s.split then lines[#lines + 1] = L.trickSplit end
  if s.disengage then lines[#lines + 1] = L.trickDisengage:format(s.disengage) end
  if s.aimed then lines[#lines + 1] = L.trickAimed:format(s.aimed.cooldown, s.aimed.damage) end
  if s.roar then lines[#lines + 1] = L.trickRoar:format(s.roar.cooldown, s.roar.pull, s.roar.range) end
  if s.burst then lines[#lines + 1] = L.trickBurst:format(s.burst.radius, s.burst.damage) end
  if s.wave then lines[#lines + 1] = L.trickWave:format(s.wave.damage, s.wave.sides) end
  if s.adds then lines[#lines + 1] = L.trickAdds:format(kindNames(s.adds.kinds), s.adds.cap) end
  return lines
end

-- What an enemy's intent means, in words, with what stops it.
function FP.IntentText(f, e)
  local i = e.intent
  local text = FP.IntentBody(f, e)
  if not text or i.surprised then return text end
  if e.stunned == "stun" then return L.intentStunned end
  if e.stunned == "stagger" then return i.kind == "idle" and L.intentStaggered or L.intentStaggered .. " " .. text end
  if i.cancelled then text = L.intentVanishCancelled .. " " .. text end
  if i.selfCopy then -- a rank II Echo's copied self Instant (D167)
    local name = L.abilityNames[i.selfCopy] or i.selfCopy
    local line = i.selfShield and L.intentSelfShield:format(name, i.selfShield) or L.intentSelfCopy:format(name)
    text = line .. " " .. text
  end
  local stop = FP.StopText(f, i.kind)
  return stop and (text .. " " .. stop) or text
end

-- Rank III riders on a hit (CP3): Sunder, Hobble.
function FP.RiderText(i, text)
  if i.sunder then text = text .. " " .. L.intentSunder:format(i.sunder) end
  if i.hobble then text = text .. " " .. L.intentHobble end
  return text
end

function FP.IntentBody(f, e)
  local i = e.intent
  if not i then return nil end
  if i.surprised then return L.intentSurprised end
  if i.kind == "phase" then return ns.UI.BossText(e.kind, "intentPhase")[i.phase] end
  if i.kind == "summon" then
    local kinds = {}
    for k, g in ipairs(i.guests) do kinds[k] = g.kind end
    return L.intentSummon:format(kindNames(kinds))
  end
  if i.kind == "burst" then return L.intentBurst:format(#i.centres, i.damage, L.burstOut[math.min(#i.centres, #L.burstOut)]) end
  if i.kind == "wave" then return L.intentWave:format(i.sides, i.damage, L.waveOut[math.min(i.sides, #L.waveOut)]) end
  if i.kind == "vanish" then return L.intentVanish:format(i.damage) end
  if i.mimic then
    local copy = i.blink and (L.intentBlink:format(L.abilityNames[i.blink] or i.blink) .. " ") or ""
    -- One line per delivery (session 12); the extra comes from the ability's effects.
    local name = L.abilityNames[i.mimic] or i.mimic
    local extra = ""
    for _, eff in ipairs(ns.Abilities[i.mimic] and ns.Abilities[i.mimic].effects or {}) do
      extra = extra .. (L.mimicEffect[eff] or "")
    end
    if i.kind == "area" then
      local steps = (i.path and not i.blink) and #i.path or 0 -- a jump isn't counted as steps
      local text = steps > 0 and L.intentMimicAreaMove:format(name, steps, i.damage or 0, extra)
                   or L.intentMimicArea:format(name, i.damage or 0, extra)
      text = copy .. text
      return i.short and (text .. " " .. L.intentMimicShort) or text
    elseif i.kind == "bolt" then
      local steps = (i.path and not i.blink) and #i.path or 0
      local first = steps > 0 and (L.intentMovesFirst:format(steps) .. " ") or ""
      return copy .. first .. L.intentMimic:format(name, i.damage or 0, extra)
    elseif i.kind == "idle" then
      return L.intentMimicStopped:format(name)
    end
  end
  if ns.Monsters[e.kind].mimic and i.kind ~= "bolt" and i.kind ~= "attack" and not f.lastAction then
    return L.intentMimicWait
  end
  local copy = i.blink and (L.intentBlink:format(L.abilityNames[i.blink] or i.blink) .. " ") or ""
  if i.kind == "attack" then
    local steps = i.path and #i.path or 0
    local text
    if i.ranged and not i.damage then
      text = L.intentShotMiss:format(i.shot or 0, i.range or 0)
    elseif i.ranged then
      text = steps > 0 and L.intentShotMove:format(steps, i.damage) or L.intentShot:format(i.damage)
    else
      text = steps > 0 and L.intentAttackMove:format(steps, i.damage) or L.intentAttack:format(i.damage)
    end
    if i.aimed then text = L.intentAimed .. " " .. text end
    if i.disengage then text = L.intentDisengage .. " " .. text end
    if i.hamstring then text = text .. " " .. L.intentHamstring:format(i.hamstring) end
    text = FP.RiderText(i, text)
    if i.retreat then text = text .. " " .. L.intentRetreat:format(#i.retreat) end
    return text
  elseif i.kind == "charge" then
    local text = L.intentCharge:format(i.damage)
    return FP.RiderText(i, text)
  elseif i.kind == "pounce" then
    local text = i.hit and L.intentPounce:format(i.damage) or L.intentPounceMiss
    text = FP.RiderText(i, text)
    if i.retreat then text = text .. " " .. L.intentRetreat:format(#i.retreat) end
    return text
  elseif i.kind == "ward" then -- a rank III Caster (CP3)
    local w = f.units[i.ward]
    return L.intentWardCast:format(w and ns.Fight.Name(f, w) or "?", i.shield or 0)
  elseif i.kind == "aim" then -- a rank III Archer (CP3b)
    return L.intentAim:format(i.shot or 0, i.range or 0)
  elseif i.kind == "idle" and i.aimed and i.cancelled then
    return L.intentAimLost
  elseif i.kind == "roar" then -- a rank III Warden
    return L.intentRoar:format(i.pull or 0)
  elseif i.kind == "bolt" then -- it may walk first (D166)
    local steps = i.path and #i.path or 0
    local first = steps > 0 and (L.intentMovesFirst:format(steps) .. " ") or ""
    return first .. (i.tile3 and L.intentTriple or i.tile2 and L.intentTwin or L.intentBolt):format(i.damage, i.track or 0)
  elseif i.kind == "move" and i.blink then
    return L.intentBlinkMove:format(L.abilityNames[i.blink] or i.blink)
  elseif i.kind == "move" then
    return ns.Monsters[e.kind].archetype == "caster" and L.intentMoveCaster or L.intentMove
  elseif i.kind == "raise" then
    return (i.tile and C.UnitAt(f, i.tile.x, i.tile.y)) and L.intentRaiseBlocked or L.intentRaise
  end
  return L.intentIdle
end

function FP.UnitTooltip(owner, unitId, full)
  local f = fight()
  local u = f and f.units[unitId]
  if u and not u.dead then FP.ShowUnit(owner, f, u, full) end
end

-- From outside its room (D195): the same lines in full, less what needs a running fight.
function FP.PreviewTooltip(owner)
  local f, u = FP.PreviewUnit()
  if u then FP.ShowUnit(owner, f, u, true, true) end
end

function FP.ShowUnit(owner, f, u, full, preview)
  GameTooltip:SetOwner(owner, "ANCHOR_RIGHT")
  GameTooltip:AddLine(ns.Fight.Name(f, u), 1, 1, 1)
  if u.side == "enemy" then
    GameTooltip:AddLine(FP.KindText(u), 0.7, 0.7, 0.7)
  end
  GameTooltip:AddLine(L.unitHp:format(u.hp, u.maxHp), 0.3, 1, 0.3)
  if u.side == "friend" then
    if u.mana then GameTooltip:AddLine(L.unitMana:format(u.mana, u.maxMana), 0.4, 0.6, 1) end
    GameTooltip:AddLine(L.unitMoveLeft:format(u.moveLeft), 0.8, 0.8, 0.8)
  else
    local text = FP.IntentText(f, u)
    if text then GameTooltip:AddLine(text, 1, 0.82, 0, true) end
    local i = u.intent
    if i and i.ward and i.kind ~= "ward" and f.units[i.ward] then -- a Warden's (a Caster's Ward says it in its intent)
      local w = f.units[i.ward]
      local wname = L.monsterKinds[w.kind] or w.kind
      GameTooltip:AddLine(L.intentWard:format(wname), 0.6, 0.8, 1, true)
      if i.shield then GameTooltip:AddLine(L.intentShield:format(wname, i.shield), 0.6, 0.8, 1, true) end
    elseif i and i.guard then
      GameTooltip:AddLine(L.intentGuard, 0.6, 0.8, 1, true)
    end
    if u.intent and u.intent.order and not u.intent.surprised then
      GameTooltip:AddLine(L.intentOrder:format(L.ordinals[u.intent.order] or tostring(u.intent.order)), 0.8, 0.8, 0.8)
    end
    if u.frozen and u.rootedBy then
      GameTooltip:AddLine(L.unitRooted, 0.7, 0.6, 0.4, true)
    elseif u.frozen then
      GameTooltip:AddLine(FP.FrozenText(f, C.WillThaw(f, u)), 0.5, 0.8, 1, true)
    elseif (u.chill or 0) > 0 then
      if u.tier ~= "normal" then
        GameTooltip:AddLine(L.unitChillResolve:format(u.chill, C.FreezeAt(u)), 0.5, 0.8, 1)
      else
        GameTooltip:AddLine(L.unitChill:format(u.chill, C.MoveOf(u)), 0.5, 0.8, 1)
      end
    end
    if ns.Boss.Is(u) then
      local at2, at3, order = ns.Boss.PhaseHp(u, 2), ns.Boss.PhaseHp(u, 3), C.Stats(u).order
      if order then -- the Unformed Heart: this phase's moves, in turn
        local moves = {}
        local melee = ns.Monsters[u.kind].archetype == "melee"
        for k, m in ipairs(order[u.phase or 1]) do moves[k] = L.heartMoves[m == "attack" and melee and "hit" or m] end
        GameTooltip:AddLine(UI.BossText(u.kind, "unitBoss"):format(table.concat(moves, ", "), at2, at3), 1, 0.8, 0.2, true)
      else
        GameTooltip:AddLine(L.unitBoss:format(at2, at3), 1, 0.8, 0.2, true)
      end
      if FP.CanFreeze(f) then GameTooltip:AddLine(L.unitBossFreeze, 1, 0.8, 0.2, true) end
      if (u.phase or 1) >= 3 and C.Stats(u).chime then
        GameTooltip:AddLine(L.unitBossChimes:format(ns.Balance.monsters[u.kind].chime.damage), 1, 0.8, 0.2, true)
      end
    end
    if ns.Monsters[u.kind].raise then
      GameTooltip:AddLine(L.unitRaiser:format(ns.Balance.monsters[u.kind].raiseCap or 0), 0.6, 0.85, 0.5, true)
    end
    if u.raisedBy then GameTooltip:AddLine(L.unitRaised, 0.6, 0.85, 0.5, true)
    elseif u.calledBy then GameTooltip:AddLine(L.unitCalled, 1, 0.8, 0.2, true)
    elseif ns.Monsters[u.kind].guest then GameTooltip:AddLine(L.unitGuest, 1, 0.8, 0.2, true)
    elseif u.summoned then GameTooltip:AddLine(L.unitEcho, 0.7, 0.5, 0.9, true) end
    if (u.shield or 0) > 0 then GameTooltip:AddLine(L.unitShield:format(u.shield), 0.6, 0.8, 1, true) end
    if full then -- Alt inspect (D84)
      local s = C.Stats(u)
      if ns.Monsters[u.kind].mimic then
        GameTooltip:AddLine(L.inspectEcho:format(C.MoveOf(u), math.floor((s.mimic or 0.5) * 100 + 0.5)), 0.9, 0.9, 0.9, true)
      elseif ns.Monsters[u.kind].archer then
        GameTooltip:AddLine(L.inspectArcher:format(C.MoveOf(u), s.shot.damage, s.shot.range), 0.9, 0.9, 0.9, true)
      elseif ns.Monsters[u.kind].archetype == "caster" then
        GameTooltip:AddLine(L.inspectCaster:format(C.MoveOf(u), s.damage, s.range), 0.9, 0.9, 0.9, true)
      else
        GameTooltip:AddLine(L.inspectMelee:format(C.MoveOf(u), s.damage, s.reach), 0.9, 0.9, 0.9, true)
      end
      for _, line in ipairs(FP.TrickLines(u)) do GameTooltip:AddLine(line, 1, 0.6, 0.3, true) end
      if (u.armor or 0) > 0 then GameTooltip:AddLine(L.inspectArmor:format(u.armor, u.armor), 0.9, 0.9, 0.9, true) end
      if FP.CanFreeze(f) then GameTooltip:AddLine(L.inspectFreeze:format(C.FreezeAt(u)), 0.5, 0.8, 1) end
      if not preview then GameTooltip:AddLine(L.inspectZone, 1, 0.4, 0.3, true) end
    else
      local hero = C.Hero(f)
      local hint = hero and L.unitClickHints[hero.kind]
      if hint and not ns.Fight.targeting then GameTooltip:AddLine(hint, 0.5, 0.5, 0.5, true) end
      GameTooltip:AddLine(L.inspectHint, 0.5, 0.5, 0.5, true)
    end
  end
  GameTooltip:Show()
end

---------------------------------------------------------------------------
-- Building and updating the bar
---------------------------------------------------------------------------

-- Out of a fight (session 18): a stand-in hero built from the run as a fight would build it,
-- so the bar and its tooltips show your abilities with your talents. Nil without a live run.
function FP.RunHero()
  local g = ns.Explore and ns.Explore.GetGame and ns.Explore.GetGame()
  local run = g and g.run
  if not run or run.dead then return nil end
  return C.AddHero({ units = {} }, { spec = run.spec or "frost", talents = ns.State.TalentList(run),
                                     rage = run.carryRage, -- Lingering Rage: what the next fight starts with
                                     mods = ns.Economy and ns.Economy.HeroMods(run) or nil })
end

-- The bar's abilities, in key order: the hero's own (the spec's kit plus what talents taught,
-- Combat.AddHero), else the spec's kit; Actions first, then Instants (session 18).
FP.BAR_MAX = 6
FP.END_TURN = 110 -- the End Turn button's width
function FP.BarIds(f)
  local h = (f and C.Hero(f)) or (not f and FP.RunHero()) or nil
  local list = (h and h.abilities and #h.abilities > 0) and h.abilities or ns.Specs[(h and h.kind) or "frost"].abilities
  local out = {}
  for _, slot in ipairs({ "action", "instant" }) do
    for _, id in ipairs(list) do
      local ab = ns.Abilities[id]
      if ab and ab.slot == slot and not ab.trinket then out[#out + 1] = id end
    end
  end
  for _, id in ipairs(list) do -- anything else, last
    local ab = ns.Abilities[id]
    if not ab or (ab.slot ~= "action" and ab.slot ~= "instant") then out[#out + 1] = id end
  end
  return out
end

-- The spec's opening perk (Battle Shout), while it can be used now, or nil.
function FP.OpeningId(f)
  local h = f and C.Hero(f)
  local id = h and ns.Specs[h.kind] and ns.Specs[h.kind].opening
  return id and f.phase == "player" and C.Ready(f, nil, id) and id or nil
end

-- Uses it (it needs no target): the button and key S.
function FP.UseOpening()
  local id = FP.OpeningId(fight())
  if id and not ns.Fight.Locked() then ns.Fight.Send({ op = "use", ability = id }) end
end

-- The worn trinket's ability (key T), or nil.
function FP.TrinketId(f)
  local h = (f and C.Hero(f)) or (not f and FP.RunHero()) or nil
  return h and h.mods and h.mods.trinket and h.mods.trinket.id or nil
end

local function abilityButton(parent, index)
  local b = CreateFrame("Button", "DreamfoldAbility" .. index, parent)
  b:SetSize(FP.BUTTON, FP.BUTTON)
  b.selected = b:CreateTexture(nil, "BACKGROUND")
  b.selected:SetPoint("TOPLEFT", -3, 3); b.selected:SetPoint("BOTTOMRIGHT", 3, -3)
  b.selected:SetColorTexture(0.35, 0.7, 1, 0.9)
  b.icon = b:CreateTexture(nil, "ARTWORK")
  b.icon:SetAllPoints()
  b.key = b:CreateFontString(nil, "OVERLAY", "NumberFontNormalSmall")
  b.key:SetPoint("TOPLEFT", 2, -2)
  b.key:SetText(tostring(index))
  b.cd = b:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
  b.cd:SetPoint("CENTER")
  b.index, b.abilityId = index, false -- false: no ability on this button
  b:SetScript("OnClick", function(self)
    if self.abilityId and fight() then ns.Input.Safe(ns.Fight.Select, self.abilityId) end
  end)
  b:SetScript("OnEnter", function(self)
    if not self.abilityId then return end
    FP.AbilityTooltip(self, self.abilityId, index)
    FP.hoverAbility = self.abilityId; FP.UpdatePanels()
  end)
  b:SetScript("OnLeave", function()
    GameTooltip:Hide()
    FP.hoverAbility = nil; FP.UpdatePanels()
  end)
  return b
end


-- Puts ability id (nil: none) on button b.
local function setAbility(b, id)
  id = id or false
  if b.abilityId == id then return end
  b.abilityId = id
  if id then b.icon:SetTexture(ns.Assets.Get("ability." .. id)) end
end

function FP.Build()
  if FP.built or not UI.blocks then return end
  bar = UI.blocks.bar
  FP.abilities = {}
  for i = 1, FP.BAR_MAX do
    FP.abilities[i] = abilityButton(bar, i) -- placed by FP.Update, around the divider
  end
  FP.trinket = abilityButton(bar, "T") -- after them, when you wear one (D204)
  FP.trinket.plus = FP.trinket:CreateFontString(nil, "OVERLAY", "GameFontGreenLarge")
  FP.trinket.plus:SetPoint("BOTTOMRIGHT", 0, -1)
  FP.trinket.plus:SetText("+")
  -- The opening perk (Battle Shout, D221): after them, only while it can be used (turn 1, key S).
  FP.opening = abilityButton(bar, "S")
  FP.opening:SetScript("OnClick", function() ns.Input.Safe(FP.UseOpening) end)
  -- A thin line between your Actions and your Instants (session 18).
  FP.divider = bar:CreateTexture(nil, "ARTWORK")
  FP.divider:SetColorTexture(0.75, 0.75, 0.8, 0.5)
  FP.divider:SetSize(2, FP.BUTTON - 6)
  FP.divider:Hide()

  FP.endTurn = CreateFrame("Button", "DreamfoldEndTurn", bar, "UIPanelButtonTemplate")
  FP.endTurn:SetSize(FP.END_TURN, 26)
  FP.endTurn:SetPoint("BOTTOMRIGHT", -10, 10)
  FP.endTurn:SetText(L.endTurn)
  FP.endTurn:SetScript("OnClick", function() ns.Input.Safe(ns.Fight.EndTurn) end)
  FP.endTurn:SetScript("OnEnter", function(self)
    GameTooltip:SetOwner(self, "ANCHOR_TOP"); GameTooltip:AddLine(L.endTurnTip, 1, 1, 1, true); GameTooltip:Show()
  end)
  FP.endTurn:SetScript("OnLeave", function() GameTooltip:Hide() end)

  FP.undo = CreateFrame("Button", "DreamfoldUndoMove", bar, "UIPanelButtonTemplate")
  FP.undo:SetSize(110, 22)
  FP.undo:SetPoint("BOTTOMRIGHT", FP.endTurn, "TOPRIGHT", 0, 6)
  FP.undo:SetText(L.undoMove)
  FP.undo:SetScript("OnClick", function() ns.Input.Safe(ns.Fight.Undo) end)
  FP.undo:SetScript("OnEnter", function(self)
    GameTooltip:SetOwner(self, "ANCHOR_TOP"); GameTooltip:AddLine(L.undoTip, 1, 1, 1, true); GameTooltip:Show()
  end)
  FP.undo:SetScript("OnLeave", function() GameTooltip:Hide() end)

  FP.BuildPanels()
  FP.built = true
  bar:HookScript("OnSizeChanged", function() FP.Update() end) -- a resized window has more or less room
  FP.Update()
end

-- Re-reads the fight: shows or hides the controls, greys what can't be used now.
function FP.Update()
  if not FP.built then return end
  local f = fight()
  local hero = f and C.Hero(f)
  local inFight = f ~= nil and f.phase == "player" and not ns.Fight.Locked()
  -- Between fights the bar still shows your abilities, to read (session 18): full colour, no keys.
  local runHero = not f and FP.RunHero() or nil
  local ids = (f or runHero) and FP.BarIds(f) or {}
  local x, divided = 10, false
  FP.divider:Hide()
  local trinket = (f or runHero) and FP.TrinketId(f) or nil
  setAbility(FP.trinket, trinket)
  FP.trinket:SetShown(trinket ~= nil)
  local opening = FP.OpeningId(f)
  -- The buttons keep their size and their gaps, and move closer together only as far as this window
  -- leaves them too little room beside End Turn.
  local gap, size, split, apart = 8, FP.BUTTON, 14, 6
  local n = #ids + (trinket and 1 or 0) + (opening and 1 or 0)
  local room = (bar:GetWidth() or 0) - FP.END_TURN - 18
  local over = 10 + n * size + (n - 1) * gap + split + (opening and apart or 0) - room
  if room > 0 and over > 0 and n > 1 then
    x, split, apart = 6, 7, 1
    gap = math.max(2, math.min(gap, math.floor((room - x - n * size - split - (opening and apart or 0)) / (n - 1))))
  end
  local function show(b) -- at x, as it can be used now
    b:ClearAllPoints()
    b:SetPoint("TOPLEFT", x, -8)
    b:SetSize(size, size)
    x = x + size + gap
    local ready = (inFight and C.Ready(f, nil, b.abilityId)) or (not f)
    b.icon:SetDesaturated(not ready)
    b.icon:SetVertexColor(ready and 1 or 0.5, ready and 1 or 0.5, ready and 1 or 0.5)
    local cd = hero and hero.cd[b.abilityId]
    b.cd:SetText(cd and cd > 0 and tostring(cd) or "")
    b.selected:SetShown(ns.Fight.targeting == b.abilityId)
  end
  for i, b in ipairs(FP.abilities) do
    setAbility(b, ids[i])
    b:SetShown(b.abilityId ~= false)
    if b:IsShown() then
      local slot = ns.Abilities[b.abilityId].slot
      if slot ~= "action" and not divided and i > 1 then -- the gap and line before the Instants
        divided = true
        FP.divider:ClearAllPoints()
        FP.divider:SetPoint("TOPLEFT", x + 2, -11)
        FP.divider:Show()
        x = x + split
      end
      if slot ~= "action" then divided = true end
      show(b)
    end
  end
  if trinket then
    show(FP.trinket)
    FP.trinket.plus:SetShown((hero or runHero).mods.trinket.q > 1)
  end
  setAbility(FP.opening, opening)
  FP.opening:SetShown(opening ~= nil)
  if opening then x = x + apart; show(FP.opening) end
  FP.barWidth = x - gap -- how far the buttons reach (tests)
  FP.endTurn:SetShown(f ~= nil)
  FP.undo:SetShown(f ~= nil)
  if f then
    if ns.Fight.Locked() then
      FP.endTurn:SetText(L.skipPlayback) -- End Turn again skips the enemy-phase playback
    else
      FP.endTurn:SetText(ns.Fight.IsArmed() and L.endTurnArmed or L.endTurn)
    end
    if FP.undo.SetEnabled then FP.undo:SetEnabled(inFight and hero and hero.undo ~= nil) end
  end
  if not f then FP.hoverId, FP.selectedId = nil, nil end
  FP.UpdatePanels()
  if ns.Act then ns.Act.Update() end -- the between-fight buttons hide and show with fights
end

---------------------------------------------------------------------------
-- YOU, TARGET and the Unraveling bar (§10.1, D54, D55)
--
--   YOU                          TARGET
--   Frost Mage                   [portrait] Flesh Golem
--   [HP ▓▓▓▓▓▓▓▓│░░ 48/60]                  Brute
--   [Mana ▓▓▓▓▓▓▓▓▓░ 90/100]*    [HP ▓▓▓▓▓▓░░ 12/16]
--   Move 4 · Action · Instant    Chill 1: Move 2
--                                Will move 2 and hit you for 12.
--                                Acts 2nd in the enemy phase.
-- * only for a hero with Mana, as Frost (D198); without it the pips move up.
-- The strip (right side): Calm 5 ▮▮▮▮▮▯  ·  then "Unraveling" (a boss fight has none, D56)
-- The boss as TARGET (session 16; the strip's boss bar is gone):
--   Moroes  /  Boss · Phase 2 of 3  /  [HP ▓▓▓▓|▓▓░░|░░░░ 41/72], a mark where each phase begins
---------------------------------------------------------------------------

FP.hoverId, FP.selectedId = nil, nil

local BAR_W = 216

-- A bar: a mouse-aware frame with a background, a fill, an optional marker and centered text.
local function makeBar(parent, h, r, g, b, tip, w)
  local f = CreateFrame("Frame", nil, parent)
  f.w = w or BAR_W
  f:SetSize(f.w, h)
  f.bg = f:CreateTexture(nil, "BACKGROUND"); f.bg:SetAllPoints(); f.bg:SetColorTexture(0, 0, 0, 0.7)
  f.fill = f:CreateTexture(nil, "ARTWORK"); f.fill:SetPoint("TOPLEFT"); f.fill:SetPoint("BOTTOMLEFT")
  f.fill:SetColorTexture(r, g, b, 0.9)
  f.marker = f:CreateTexture(nil, "OVERLAY"); f.marker:SetColorTexture(1, 1, 1, 1); f.marker:SetSize(2, h + 4)
  f.marker:Hide()
  f.text = f:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall"); f.text:SetPoint("CENTER")
  f:EnableMouse(true)
  f:SetScript("OnEnter", function(self)
    GameTooltip:SetOwner(self, "ANCHOR_LEFT")
    for _, line in ipairs(tip()) do GameTooltip:AddLine(line, 1, 1, 1, true) end
    GameTooltip:Show()
  end)
  f:SetScript("OnLeave", function() GameTooltip:Hide() end)
  return f
end

local function setBar(f, value, max)
  local frac = max > 0 and math.max(0, math.min(1, value / max)) or 0
  f.fill:SetWidth(math.max(1, f.w * frac))
  f.fill:SetShown(frac > 0)
  f.text:SetText(L.barValue:format(value, max))
end

local function heroNow()
  local f = fight()
  if f then return C.Hero(f), f end
end

---------------------------------------------------------------------------
-- Debuff icons (D184): one row in YOU, one in TARGET
---------------------------------------------------------------------------

-- What's on unit u, in display order: { id (Assets "status.<id>", L.statusNames), text (the
-- tooltip's, with the numbers) }. Yours: what holds this turn.
-- Your passives (D225, session 23), ahead of your statuses in YOU: dim, lit while waiting to
-- go off. Outside a fight (f nil) they're all shown lit.
function FP.PassiveStatuses(f, u, out)
  out = out or {}
  for _, id in ipairs(ns.Gear and ns.Gear.Passives(u.kind, u.talents) or {}) do
    out[#out + 1] = { count = f and ns.Gear.PassiveCount(id, u) or nil, id = id, passive = true, icon = ns.Gear.PassiveIcon(id), spec = u.kind,
                      hero = f and u or nil, dim = f ~= nil and not ns.Gear.PassiveWaiting(id, u) }
  end
  return out
end

FP.STATUS_MAX = 6 -- what fits beside your spec's name in YOU
function FP.Statuses(f, u)
  local out = {}
  -- count: a timed buff's turns left, shown on the icon.
  local function add(id, text, count) out[#out + 1] = { id = id, text = text, count = count, timed = count ~= nil or nil } end
  local chill = u.chill or 0
  if u.side == "friend" then
    FP.PassiveStatuses(f, u, out)
    local ham, sunder = u.hamstrungNow or 0, C.SunderBonus(f, u)
    if ham > 0 then add("hamstrung", L.youHamstrung:format(ham)) end
    if sunder > 0 then add("sundered", L.youSundered:format(sunder)) end
    if u.frozen then
      if u.rootedBy then add("rooted", L.youRooted) else add("frozen", L.youFrozen) end
    elseif chill > 0 then
      add("chill", L.youChill:format(chill, C.FreezeAt(u), chill))
    end
    if u.empowered then add("empowered", L.youEmpowered) end
    if (u.shout or 0) > 0 then add("shout", L.youShout:format(u.shout)) end
    local veins, reckless = C.BuffLeft(f, u, "veinsUntil"), C.BuffLeft(f, u, "recklessUntil") -- T4
    if veins > 0 then add("veins", L.youVeins:format(ns.Balance.abilities.icyveins.chill, veins), veins) end
    if reckless > 0 then
      local r = ns.Balance.abilities.recklessness
      add("reckless", L.youReckless:format(math.floor(r.deal * 100 + 0.5), math.floor(r.taken * 100 + 0.5), reckless), reckless)
    end
    if u.sweepUntil and f.round <= u.sweepUntil then add("sweep", L.youSweep) end
    if u.evadeHit then add("evadehit", L.youEvadeHit:format(u.evadeHit)) end -- the Sword (D212)
    local held = C.InstantsHeld(f, u)
    if held then add("held", L.youHeld:format(held + 1)) end
    if C.NextSpellFree(u) then add("freespell", L.youFreeSpell:format(L.itemNames.staff)) end
    -- A crowded row (late in a run) drops the passives that never light up; the Gear strip has them all.
    for i = #out, 1, -1 do
      if #out > FP.STATUS_MAX and out[i].passive and not ns.Gear.PassiveLights(out[i].id) then table.remove(out, i) end
    end
    return out
  end
  if u.frozen then
    local thaws = C.WillThaw(f, u)
    if u.rootedBy then add("rooted", thaws and L.foeRootedThaws or L.unitRooted)
    else add("frozen", FP.FrozenText(f, thaws)) end
  elseif chill > 0 then
    add("chill", L.foeChill:format(chill, C.FreezeAt(u), chill))
  end
  if u.stunned == "stun" then add("stunned", L.intentStunned)
  elseif u.stunned then add("staggered", L.intentStaggered) end
  if (u.rallied or 0) > 0 then add("rally", L.foeRally:format(u.rallied)) end
  if u.bleed then add("bleed", L.foeBleed:format(u.bleed.damage, u.bleed.turns)) end -- Rend (D202)
  if u.wounds then add("wounds", L.foeWounds:format(C.WoundTick(u.wounds), u.wounds.turns)) end -- Deep Wounds (T5)
  if (u.slowed or 0) > 0 then add("slowed", L.foeSlowed:format(u.slowed)) end -- Hamstring (D202)
  -- Melee armor (session 23), shown when you fight in melee.
  local guard = ns.Balance.meleeArmor and ns.Balance.meleeArmor[u.tier]
  local h = C.Hero(f)
  if guard and h and FP.HasMelee(h) then add("guarded", L.foeGuarded:format(guard)) end
  return out
end

local STATUS_SIZE = 16

local function makeStatusRow(parent)
  local row = CreateFrame("Frame", nil, parent)
  row:SetSize(1, 1)
  row.icons = {}
  return row
end

-- Shows `list` in the row. An empty row is 1 px high, so what's anchored under it moves up.
local function setStatusRow(row, list)
  for i, st in ipairs(list) do
    local b = row.icons[i]
    if not b then
      b = CreateFrame("Frame", nil, row)
      b.icon = b:CreateTexture(nil, "ARTWORK")
      b.icon:SetAllPoints()
      b.count = b:CreateFontString(nil, "OVERLAY", "NumberFontNormalSmall") -- a counting passive's number
      b.count:SetPoint("BOTTOMRIGHT", 3, -3)
      b:SetSize(STATUS_SIZE, STATUS_SIZE)
      b:EnableMouse(true)
      b:SetScript("OnEnter", function(self)
        local st = self.status
        if st.passive then return ns.Gear.TipPassive(self, st.id, st.spec, "ANCHOR_LEFT", st.hero) end
        GameTooltip:SetOwner(self, "ANCHOR_LEFT")
        GameTooltip:AddLine(L.statusNames[self.status.id], 1, 1, 1)
        GameTooltip:AddLine(self.status.text, 1, 0.82, 0, true)
        GameTooltip:Show()
      end)
      b:SetScript("OnLeave", function() GameTooltip:Hide() end)
      row.icons[i] = b
    end
    b.status = st
    b.icon:SetTexture(ns.Assets.Get(st.icon or ("status." .. st.id)))
    local dim = st.dim == true
    b.count:SetText((dim or st.timed) and (st.count or 0) > 0 and tostring(st.count) or "") -- a lit passive is ready: no number
    b.icon:SetDesaturated(dim)
    b.icon:SetVertexColor(dim and 0.6 or 1, dim and 0.6 or 1, dim and 0.6 or 1)
    -- Passives first, then a wider gap before your statuses.
    local prev = list[i - 1]
    b:ClearAllPoints()
    if i == 1 then b:SetPoint("LEFT")
    else b:SetPoint("LEFT", row.icons[i - 1], "RIGHT", (prev.passive and not st.passive) and 10 or 4, 0) end
    b:Show()
  end
  for i = #list + 1, #row.icons do row.icons[i]:Hide() end
  row:SetSize(BAR_W, #list > 0 and STATUS_SIZE or 1)
end

function FP.BuildPanels()
  local b = UI.blocks
  -- YOU
  local you = b.you
  you.spec = you:CreateFontString(nil, "OVERLAY", "GameFontNormal")
  you.spec:SetPoint("TOPLEFT", 10, -22)
  you.debuffs = makeStatusRow(you)
  you.debuffs:SetPoint("LEFT", you.spec, "RIGHT", 8, 0)
  you.hp = makeBar(you, 14, 0.2, 0.75, 0.2, function()
    local lines = { L.hpTip }
    local h = heroNow()
    if h and h.ceiling < h.maxHp then lines[#lines + 1] = L.ceilingTip:format(h.ceiling) end
    local g = ns.Explore.GetGame()
    if h and (h.shield or 0) > 0 then
      lines[#lines + 1] = L.shieldTip:format(h.shield)
    elseif not h and g and (g.run.shield or 0) > 0 then
      lines[#lines + 1] = L.shieldPendingTip:format(g.run.shield)
    end
    return lines
  end)
  you.hp:SetPoint("TOPLEFT", 10, -42)
  you.hp.gain = you.hp:CreateTexture(nil, "ARTWORK") -- what the hovered Eat or Conjure would add
  you.hp.gain:SetColorTexture(0.8, 1, 0.8, 0.55)
  you.hp.gain:Hide()
  -- The resource bar: Mana (Frost) or Rage (Arms, D200), coloured by FP.Resource.
  you.mana = makeBar(you, 10, 0.25, 0.5, 1, function()
    local h = heroNow() or FP.RunHero()
    if h and h.rage then return { L.rageTip:format(ns.Balance.heroes[h.kind].rageHit or 0) } end
    return { L.manaTip:format(h and C.Regen(h) or 0) }
  end)
  you.mana.gain = you.mana:CreateTexture(nil, "ARTWORK", nil, 1) -- the Rage the hovered ability would give
  you.mana.gain:SetColorTexture(1, 0.8, 0.3, 0.75)
  you.mana.gain:Hide()
  you.mana:SetPoint("TOPLEFT", you.hp, "BOTTOMLEFT", 0, -6)
  you.mana.spend = you.mana:CreateTexture(nil, "ARTWORK", nil, 1) -- what the hovered cast would cost
  you.mana.spend:SetColorTexture(0.75, 0.88, 1, 0.8)
  you.mana.spend:Hide()
  you.pips = CreateFrame("Frame", nil, you)
  you.pips:SetSize(BAR_W, 16)
  you.pips:SetPoint("TOPLEFT", you.mana, "BOTTOMLEFT", 0, -10)
  you.pips:EnableMouse(true)
  you.pips:SetScript("OnEnter", function(self)
    GameTooltip:SetOwner(self, "ANCHOR_LEFT"); GameTooltip:AddLine(L.pipTip, 1, 1, 1, true); GameTooltip:Show()
  end)
  you.pips:SetScript("OnLeave", function() GameTooltip:Hide() end)
  you.pipMove = you.pips:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
  you.pipMove:SetPoint("LEFT")
  you.pipAction = you.pips:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
  you.pipAction:SetPoint("LEFT", you.pipMove, "RIGHT", 14, 0)
  you.pipInstant = you.pips:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
  you.pipInstant:SetPoint("LEFT", you.pipAction, "RIGHT", 14, 0)

  -- TARGET
  local t = b.target
  t.portrait = t:CreateTexture(nil, "ARTWORK")
  t.portrait:SetSize(40, 40); t.portrait:SetPoint("TOPLEFT", 10, -22)
  t.ring = t:CreateTexture(nil, "OVERLAY")
  t.ring:SetTexture(ns.Assets.Get("unit.ring"))
  t.ring:SetPoint("TOPLEFT", t.portrait, "TOPLEFT", -3, 3); t.ring:SetPoint("BOTTOMRIGHT", t.portrait, "BOTTOMRIGHT", 3, -3)
  t.name = t:CreateFontString(nil, "OVERLAY", "GameFontNormal")
  t.name:SetPoint("TOPLEFT", t.portrait, "TOPRIGHT", 10, -4)
  t.kind = t:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
  t.kind:SetPoint("TOPLEFT", t.name, "BOTTOMLEFT", 0, -3)
  t.hp = makeBar(t, 12, 0.85, 0.2, 0.2, function()
    local _, e = FP.ShownTarget()
    return { (e and ns.Boss.Is(e)) and L.bossTip or L.hpTip }
  end)
  t.hp:SetPoint("TOPLEFT", 10, -70)
  -- A boss's phase marks on his HP bar: mark i is where phase i + 1 begins.
  t.marks = {}
  for i = 1, ns.Boss.PHASES - 1 do
    local m = t.hp:CreateTexture(nil, "OVERLAY")
    m:SetColorTexture(1, 0.8, 0.2, 1); m:SetSize(2, 12)
    m:Hide()
    t.marks[i] = m
  end
  t.debuffs = makeStatusRow(t)
  t.debuffs:SetPoint("TOPLEFT", t.hp, "BOTTOMLEFT", 0, -5)
  t.intent = t:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
  t.intent:SetPoint("TOPLEFT", t.debuffs, "BOTTOMLEFT", 0, -3)
  t.intent:SetWidth(BAR_W); t.intent:SetJustifyH("LEFT")
  t.order = t:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
  t.order:SetPoint("TOPLEFT", t.intent, "BOTTOMLEFT", 0, -2)
  t.preview = t:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
  t.preview:SetPoint("TOPLEFT", t.intent, "BOTTOMLEFT", 0, -3) -- in the acting order's place
  t.preview:SetWidth(BAR_W); t.preview:SetJustifyH("LEFT")
  t.preview:SetTextColor(1, 0.95, 0.6)
  t.empty = t:CreateFontString(nil, "OVERLAY", "GameFontDisable")
  t.empty:SetPoint("CENTER", 0, -6)

  -- The Unraveling, on the strip's right, left of the cog (and the close button, in classic).
  local s = b.strip
  local u = CreateFrame("Frame", nil, s)
  u:SetSize(150, 18); u:SetPoint("RIGHT", s.cog or s, s.cog and "LEFT" or "RIGHT", s.cog and -10 or -56, 0)
  u.text = u:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
  u.text:SetPoint("LEFT")
  u.pips = {}
  for i = 1, 8 do
    local p = u:CreateTexture(nil, "ARTWORK")
    p:SetSize(7, 12)
    p:SetPoint("LEFT", u.text, "RIGHT", 6 + (i - 1) * 9, 0)
    u.pips[i] = p
  end
  u:EnableMouse(true)
  u:SetScript("OnEnter", function(self)
    local f = fight()
    local left = f and ns.Unraveling.CalmLeft(f)
    if not left then return end
    GameTooltip:SetOwner(self, "ANCHOR_BOTTOM")
    GameTooltip:AddLine(left > 0 and L.unravelTip:format(left) or L.unravelTipNow, 1, 1, 1, true)
    GameTooltip:Show()
  end)
  u:SetScript("OnLeave", function() GameTooltip:Hide() end)
  s.unravel = u

  FP.panelsBuilt = true
end

-- The enemy TARGET shows: the hovered one, else the last one hovered or picked with Tab or a click
-- (D185), else the one that acts first.
function FP.TargetUnit(f)
  if not f then return nil end
  local function live(id)
    local u = id and f.units[id]
    if u and not u.dead and u.side == "enemy" then return u end
  end
  local picked = live(FP.hoverId) or live(FP.selectedId)
  if picked then return picked end
  local first
  for _, e in ipairs(C.Living(f, "enemy")) do
    if e.intent and e.intent.order == 1 then return e end
    first = first or e
  end
  return first
end

-- Outside a fight, the enemy last moused over (D195): { floor, room, id }, its id the one it will
-- have in the fight. The grid forgets it once it's out of sight.
FP.previewed = nil

-- It and the fight its room holds, built afresh so a new Reverie counts; nil when there's none.
function FP.PreviewUnit()
  local p, g = FP.previewed, ns.Explore.GetGame()
  if not p or not g or fight() or p.floor ~= g.floor or g.run.cleared[p.room] then return nil end
  local f = g:BuildFight(p.room, true)
  return f, f.units[p.id]
end

function FP.SetPreviewed(room, id)
  local g = ns.Explore.GetGame()
  FP.previewed = room and g and { floor = g.floor, room = room, id = id } or nil
  FP.UpdatePanels()
end

-- What TARGET shows: the running fight and its enemy, else the previewed one.
function FP.ShownTarget()
  local f = fight()
  if f then return f, FP.TargetUnit(f) end
  return FP.PreviewUnit()
end

-- What the hovered ability or click would do to e, in words (CP4), or nil.
function FP.PreviewText(f, e)
  local H = ns.FightHover
  local s = H and H.state
  if not (s and s.preview and s.cmd and s.cmd.ability) then return nil end
  local name = L.abilityNames[s.cmd.ability] or s.cmd.ability
  local p = s.preview
  if p.kills[e.id] then return L.previewKill:format(name) end
  local lines = {}
  if p.damage[e.id] then
    lines[#lines + 1] = L.previewHit:format(name, p.damage[e.id], p.fight.units[e.id].hp)
  end
  if p.frozen[e.id] then lines[#lines + 1] = L.previewFreeze:format(name) end
  if p.stunned[e.id] then
    return (p.fight.units[e.id].stunned == "stun" and L.previewStun or L.previewStagger):format(name) .. " "
      .. L.previewThen:format(FP.IntentText(p.fight, p.fight.units[e.id]))
  end
  if s.unit == e.id and ns.Abilities[s.cmd.ability].delivery == "swap" then lines[#lines + 1] = L.previewSwap:format(name) end
  local after = p.fight.units[e.id]
  if e.tier ~= "normal" and not p.frozen[e.id] and (after.chill or 0) > (e.chill or 0) then
    lines[#lines + 1] = L.previewChill:format(after.chill, C.FreezeAt(after)) -- short of a freeze (D53)
  end
  if p.intents[e.id] then
    local text = after and FP.IntentText(p.fight, after)
    if text then lines[#lines + 1] = L.previewThen:format(text) end
  end
  if #lines == 0 then
    if s.unit ~= e.id then return nil end
    return L.previewNothing:format(name)
  end
  return table.concat(lines, " ")
end

-- Tab: the next living enemy after the current one, by acting order.
function FP.Cycle()
  local f = fight()
  if not f then return end
  local list = ns.Turn.EnemyOrder(f)
  if #list == 0 then return end
  local cur = FP.TargetUnit(f)
  local nextOne = list[1]
  for i, e in ipairs(list) do
    if cur and e.id == cur.id then nextOne = list[i % #list + 1] break end
  end
  FP.selectedId, FP.hoverId = nextOne.id, nil
  FP.UpdatePanels()
end

-- The ability about to be cast: the hovered button, else the default click on a hovered enemy,
-- else the picked ability. nil when there's none, or it can't be cast now.
function FP.PendingAbility(f)
  local id = FP.hoverAbility
  if not id then
    local s = ns.FightHover and ns.FightHover.state
    local cmd = s and s.cmd
    id = (cmd and (cmd.op == "use" or cmd.op == "walkUse") and cmd.ability) or (ns.Fight and ns.Fight.targeting)
  end
  return id and f and C.Ready(f, nil, id) and id or nil
end

-- The Move (D86) and the Mana (D198) it would spend; 0 when it costs none. A default click that
-- walks up first (D222) also spends the walk.
function FP.PendingMoveCost(f)
  local id, h = FP.PendingAbility(f), f and C.Hero(f)
  local s = ns.FightHover and ns.FightHover.state
  local cmd = s and s.cmd
  local walk = 0
  if h and cmd and cmd.op == "walkUse" and not FP.hoverAbility then
    local path = C.PathFor(f, h, cmd.x, cmd.y)
    walk = path and #path or 0
  end
  return (id and h and C.Stat(h, id).moveCost or 0) + walk
end

function FP.PendingManaCost(f)
  local id, h = FP.PendingAbility(f), f and C.Hero(f)
  return id and h and (h.mana or h.rage) and C.Stat(h, id).cost or 0
end

-- The Rage it would give (Strike, Charge; D200), up to what the pool has room for.
function FP.PendingRageGain(f)
  local id, h = FP.PendingAbility(f), f and C.Hero(f)
  if not (id and h and h.rage) then return 0 end
  return math.min(h.maxRage - h.rage, C.Stat(h, id).rage or 0)
end

-- A hero's resource: value, max, kind ("mana" | "rage"), or nil for none.
function FP.Resource(h)
  if not h then return nil end
  if h.mana then return h.mana, h.maxMana, "mana" end
  if h.rage then return h.rage, h.maxRage, "rage" end
end
FP.RESOURCE_COLOR = { mana = { 0.25, 0.5, 1 }, rage = { 0.85, 0.15, 0.1 } }

-- A bar's piece from value `from` to `to`, shown on texture x.
local function setPiece(f, x, from, to, max)
  local per = f.w / max
  x:ClearAllPoints()
  x:SetPoint("TOPLEFT", from * per, 0); x:SetPoint("BOTTOMLEFT", from * per, 0)
  x:SetWidth((to - from) * per)
end

local function setPip(fs, text, available)
  fs:SetText(text)
  if available then fs:SetTextColor(1, 1, 1) else fs:SetTextColor(0.4, 0.4, 0.4) end
end

-- Eat or Conjure is under the mouse (its name), or no longer (nil): YOU's bar shows what it adds.
function FP.HoverHeal(name)
  FP.hoverHeal = name
  FP.UpdatePanels()
end

function FP.UpdatePanels()
  if not FP.panelsBuilt then return end
  local b = UI.blocks
  local f = fight()
  local g = ns.Explore.GetGame()
  local you, t, u = b.you, b.target, b.strip.unravel

  -- YOU: in a fight, the hero; exploring, the run's carried HP.
  local h = f and C.Hero(f)
  you.spec:SetShown(g ~= nil); you.hp:SetShown(g ~= nil)
  you.spec:SetText(L.specNames[(g and g.run.spec) or "frost"] or "")
  if h then
    local shown = ns.GridRenderer.positions and ns.GridRenderer.positions[h.id] -- playback
    setBar(you.hp, shown and shown.hp or h.hp, h.maxHp)
    you.hp.marker:ClearAllPoints()
    you.hp.marker:SetPoint("CENTER", you.hp, "LEFT", BAR_W * h.ceiling / h.maxHp, 0)
    you.hp.marker:SetShown(h.ceiling < h.maxHp) -- D54: the fight's healing ceiling
    local now, max, kind = FP.Resource(h)
    if now then
      local c = FP.RESOURCE_COLOR[kind]
      you.mana.fill:SetColorTexture(c[1], c[2], c[3], 0.9)
      setBar(you.mana, now, max)
      local cost, gain = FP.PendingManaCost(f), FP.PendingRageGain(f)
      if cost > 0 then
        setPiece(you.mana, you.mana.spend, now - cost, now, max)
        you.mana.text:SetText(L.barPreview:format(now, now - cost, max))
      elseif gain > 0 then
        setPiece(you.mana, you.mana.gain, now, now + gain, max)
        you.mana.text:SetText(L.barPreview:format(now, now + gain, max))
      end
      you.mana.spend:SetShown(cost > 0)
      you.mana.gain:SetShown(cost == 0 and gain > 0)
    end
    you.pips:ClearAllPoints()
    you.pips:SetPoint("TOPLEFT", now and you.mana or you.hp, "BOTTOMLEFT", 0, -10)
    local spend = FP.PendingMoveCost(f)
    local moveText = spend > 0 and L.pipMoveSpend:format(h.moveLeft, h.moveLeft - spend)
      or L.pipMove:format(h.moveLeft)
    local less = (h.hamstrungNow or 0) + (h.chill or 0) -- what Hamstring and Chill took this turn
    if h.frozen then moveText = L.pipMoveRooted:format(h.moveLeft)
    elseif less > 0 and spend == 0 then moveText = L.pipMoveLess:format(h.moveLeft, less) end
    setPip(you.pipMove, moveText, h.moveLeft > 0)
    local actions = C.ActionsLeft(h)
    setPip(you.pipAction, actions > 1 and L.pipActions:format(actions) or L.pipAction, actions > 0)
    setPip(you.pipInstant, L.pipInstant, not h.instant and not C.InstantsHeld(f, h))
  elseif g then
    setBar(you.hp, g.run.hp or 0, ns.State.MaxHp(g.run))
    you.hp.marker:Hide()
  end
  -- Between fights the resource bar stays as the next fight starts it: Mana full (D198), Rage empty.
  local rested = not h and g and FP.RunHero()
  local rNow, rMax, rKind = FP.Resource(rested)
  if rNow then
    local c = FP.RESOURCE_COLOR[rKind]
    you.mana.fill:SetColorTexture(c[1], c[2], c[3], 0.9)
    setBar(you.mana, rNow, rMax)
    you.mana.spend:Hide(); you.mana.gain:Hide()
  end
  local gain = g and not h and FP.hoverHeal and g:HealPreview(FP.hoverHeal) or 0
  if gain > 0 then
    local hp, max = g.run.hp, ns.State.MaxHp(g.run)
    setPiece(you.hp, you.hp.gain, hp, hp + gain, max)
    you.hp.text:SetText(L.barPreview:format(hp, hp + gain, max))
  end
  you.hp.gain:SetShown(gain > 0)
  -- Warm Glow (D59): the shield in a fight, or the one waiting for the next fight.
  local shield = (h and h.shield) or (g and not f and g.run.shield) or 0
  if shield > 0 then you.hp.text:SetText(you.hp.text:GetText() .. L.shieldSuffix:format(shield)) end
  local rh = not h and not f and FP.RunHero() or nil
  setStatusRow(you.debuffs, h and FP.Statuses(f, h) or rh and FP.PassiveStatuses(nil, rh) or {})
  local who = h or rested
  you.mana:SetShown(FP.Resource(who) ~= nil); you.pips:SetShown(h ~= nil)

  -- TARGET
  local tf, e = FP.ShownTarget()
  for _, w in ipairs({ t.portrait, t.ring, t.name, t.kind, t.hp, t.debuffs, t.intent, t.order }) do w:SetShown(e ~= nil) end
  t.empty:SetShown(f ~= nil and e == nil)
  t.empty:SetText(L.targetNone)
  if e then
    local id = ns.GridRenderer.DisplayFor(tf, e)
    if t.portraitId ~= id then SetPortraitTextureFromCreatureDisplayID(t.portrait, id); t.portraitId = id end
    local ring = e.tier ~= "normal" and ns.GridRenderer.RING.elite or ns.GridRenderer.RING.hostile
    t.ring:SetVertexColor(ring[1], ring[2], ring[3])
    t.name:SetText(ns.Fight.Name(tf, e))
    t.kind:SetText(FP.KindText(e))
    local shownE = ns.GridRenderer.positions and ns.GridRenderer.positions[e.id]
    setBar(t.hp, shownE and shownE.hp or e.hp, e.maxHp)
    if (e.shield or 0) > 0 then t.hp.text:SetText(t.hp.text:GetText() .. L.shieldSuffix:format(e.shield)) end
    -- A boss: his phase beside his kind, and where each phase begins on his HP bar (session 16,
    -- moved here from the strip). During playback the phase follows what's on screen.
    local boss = ns.Boss.Is(e)
    if boss then
      local phase = (shownE and shownE.phase) or e.phase or 1
      t.kind:SetText(t.kind:GetText() .. "  ·  " .. L.bossPhase:format(phase, ns.Boss.PHASES))
    end
    -- A rank III Echo that hasn't split yet: a mark where it will (half HP, CP3).
    local splits = not boss and C.Stats(e).split and not e.didSplit
    for i, m in ipairs(t.marks) do
      local show = boss or (splits and i == 1) or false
      m:SetShown(show)
      if boss then
        m:ClearAllPoints()
        m:SetPoint("CENTER", t.hp, "LEFT", BAR_W * ns.Boss.PhaseHp(e, i + 1) / e.maxHp, 0)
      elseif show then
        m:ClearAllPoints()
        m:SetPoint("CENTER", t.hp, "LEFT", BAR_W * 0.5, 0)
      end
    end
    setStatusRow(t.debuffs, FP.Statuses(tf, e))
    t.intent:SetText(FP.IntentText(tf, e) or "") -- blank for a preview: it has none yet
    local o = e.intent and not e.intent.surprised and e.intent.order
    t.order:SetText(o and L.intentOrder:format(L.ordinals[o] or tostring(o)) or "")
    local pt = f and FP.PreviewText(f, e)
    t.preview:SetText(pt or "")
    t.order:SetShown(pt == nil)
  end
  t.preview:SetShown(e ~= nil)

  -- The Unraveling bar (D55): calm rounds left, then "Unraveling".
  local left = f and ns.Unraveling.CalmLeft(f)
  u:SetShown(left ~= nil)
  if left then
    local calm = ns.Unraveling.Calm(f)
    if left > 0 then
      u.text:SetText(L.unravelCalm:format(left)); u.text:SetTextColor(0.8, 0.8, 1)
    else
      u.text:SetText(L.unravelNow); u.text:SetTextColor(1, 0.35, 0.9)
    end
    for i, p in ipairs(u.pips) do
      p:SetShown(i <= calm)
      if i <= left then p:SetColorTexture(0.6, 0.6, 1, 0.9) else p:SetColorTexture(0.25, 0.1, 0.3, 0.9) end
    end
  end
end
