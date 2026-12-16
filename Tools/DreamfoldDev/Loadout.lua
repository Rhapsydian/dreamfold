-- The Loadout tab (D176): the test run's talents, gear, Reveries, gold, rations and HP. Every
-- list comes from the game's own data, so new tiers, items and Reveries show up by themselves.
--
-- Between fights only: a fight copies the hero when it starts, so a change made during one
-- wouldn't reach it. The first change starts a test run, as a jump does.

local ADDON, ns = ...
local D, Session = ns.game, ns.Session

local Loadout = {}
ns.Loadout = Loadout

-- Why the loadout can't change right now, or nil.
function Loadout.Blocked()
  local run = D.runDB.run
  if not run or run.dead then return "No run: use Go to first." end
  if run.fight then return "Locked during a fight: change it before one." end
end

-- Runs fn(run) on the test run and redraws. Max HP changes move current HP along, as in play.
-- Returns false when it can't change now.
function Loadout.Change(fn)
  local why = Loadout.Blocked()
  if why then ns.Say(why) return false end
  if not Session.Ready() then return false end
  Session.Begin()
  local run = D.runDB.run
  D.Economy.KeepingHp(run, function() fn(run) end)
  D.FightPanels.Update()
  D.GridRenderer.Refresh()
  return true
end

-- id: a talent, State.NO_TALENT to go without, or nil to be asked in play when the tier is due.
function Loadout.Talent(tier, id)
  return Loadout.Change(function(run) run.talents[tier] = id end)
end

-- Wears a base at a quality; either may be nil to keep what's worn. The old piece is gone.
function Loadout.Gear(slot, base, q)
  return Loadout.Change(function(run)
    local worn = run.gear[slot]
    run.gear[slot] = D.Economy.NewItem(base or worn.base, q or worn.q)
  end)
end

function Loadout.Reverie(id, on)
  return Loadout.Change(function(run)
    for i = #run.reveries, 1, -1 do if run.reveries[i] == id then table.remove(run.reveries, i) end end
    if on then run.reveries[#run.reveries + 1] = id end
  end)
end

function Loadout.Gold(by)
  return Loadout.Change(function(run) run.gold = math.max(0, run.gold + by) end)
end

function Loadout.Rations(by)
  return Loadout.Change(function(run)
    if by < 0 then table.remove(run.rations)
    elseif #run.rations < D.Balance.run.ration.cap then run.rations[#run.rations + 1] = "normal" end
  end)
end

-- by: a number of HP, or nil for full. Never below 1.
function Loadout.Hp(by)
  return Loadout.Change(function(run)
    local max = D.State.MaxHp(run)
    run.hp = by and math.max(1, math.min(max, run.hp + by)) or max
  end)
end

-- Frost's Mana trial (D197): a pool of MANA, or the game's own (none). It's a Balance number, so a
-- fight already on keeps what it started with. Kept in the dev settings across a /reload.
Loadout.MANA = 10
local ownMana = D.Balance.heroes.frost.mana

local function applyMana() D.Balance.heroes.frost.mana = ns.db.mana and Loadout.MANA or ownMana end

function Loadout.Mana(on)
  ns.db.mana = on or nil
  applyMana()
  if D.FightPanels then D.FightPanels.Update() end
end
ns.onLoad[#ns.onLoad + 1] = applyMana

---------------------------------------------------------------------------
-- The tab
---------------------------------------------------------------------------

local ASK = "ask" -- a tier left for the pick screen (no entry in run.talents)
local LEFT, LINE = 62, 26

local page

local function refresh()
  local run, why = D.runDB.run, Loadout.Blocked()
  page.status:SetText(why or "Changes apply at once, on the test run.")
  for _, b in ipairs(page.buttons) do b:SetEnabled(why == nil) end
  page.mana:Set(ns.db.mana == true)
  if not run then return end
  for tier, row in ipairs(page.tiers) do row:Set(run.talents[tier] or ASK) end
  for slot, row in pairs(page.gear) do
    local item = run.gear[slot]
    row.base:SetText(D.L.itemNames[item.base] or item.base)
    row.quality:Set(item.q)
  end
  for id, b in pairs(page.reveries) do
    if D.State.HasReverie(run, id) then b:LockHighlight() else b:UnlockHighlight() end
  end
  page.gold:SetText("Gold " .. run.gold)
  page.rations:SetText(("Rations %d/%d"):format(#run.rations, D.Balance.run.ration.cap))
  local hp = run.fight and D.Combat.Hero(run.fight).hp or run.hp
  page.hp:SetText(("HP %d/%d"):format(hp, D.State.MaxHp(run)))
end

-- The base after the worn one, in the game's order.
local function nextBase(slot)
  local list, worn = D.Items.bySlot[slot], D.runDB.run.gear[slot].base
  for i, base in ipairs(list) do if base == worn then return list[i % #list + 1] end end
  return list[1]
end

ns.AddTab("Loadout", function(p)
  page = p
  p.buttons, p.tiers, p.gear, p.reveries = {}, {}, {}, {}
  local y = 0
  -- A refused change snaps the marks back to what the run really has.
  local function button(text, width, x, fn)
    local b = ns.Button(p, text, width, function() fn() refresh() end)
    b:SetPoint("TOPLEFT", x, y)
    p.buttons[#p.buttons + 1] = b
    return b
  end
  local function choices(x, width, per, options, fn)
    local row = ns.Choices(p, x, y, width, per, options, function(v) fn(v) refresh() end)
    for _, b in ipairs(row.buttons) do p.buttons[#p.buttons + 1] = b end
    return row
  end

  local spec = D.runDB.run and D.runDB.run.spec or "frost"
  for tier in ipairs(D.Specs[spec].talents) do
    local options = {}
    for _, o in ipairs(D.State.TalentOptions({ spec = spec }, tier)) do
      if o.available then options[#options + 1] = { o.id, D.L.talentNames[o.id] or o.id } end
    end
    options[#options + 1] = { D.State.NO_TALENT, "None" }
    options[#options + 1] = { ASK, "Ask in play" }
    ns.Label(p, "Tier " .. tier, 0, y - 5)
    p.tiers[tier] = choices(LEFT, 90, 4, options, function(id) Loadout.Talent(tier, id ~= ASK and id or nil) end)
    y = y - LINE * math.ceil(#options / 4)
  end

  local steps = {}
  for q in ipairs(D.Balance.economy.quality) do steps[q] = { q, D.L.quality[q] or tostring(q) } end
  for _, slot in ipairs(D.Items.slots) do
    ns.Label(p, slot:sub(1, 1):upper() .. slot:sub(2), 0, y - 5)
    local row = {}
    p.gear[slot] = row
    row.base = button("", 136, LEFT, function() Loadout.Gear(slot, nextBase(slot)) end)
    row.quality = choices(LEFT + 142, 74, 3, steps, function(q) Loadout.Gear(slot, nil, q) end)
    y = y - LINE
  end

  ns.Label(p, "Reveries", 0, y - 5)
  for i, id in ipairs(D.Reveries.order) do
    p.reveries[id] = button(D.L.reverieNames[id] or id, 121, LEFT + ((i - 1) % 3) * 125, function()
      Loadout.Reverie(id, not D.State.HasReverie(D.runDB.run, id))
    end)
    if i % 3 == 0 or i == #D.Reveries.order then y = y - LINE end
  end

  p.gold = ns.Label(p, "", 0, y - 5)
  button("-10", 44, 96, function() Loadout.Gold(-10) end)
  button("+10", 44, 144, function() Loadout.Gold(10) end)
  button("+100", 44, 192, function() Loadout.Gold(100) end)
  p.rations = ns.Label(p, "", 250, y - 5)
  button("-", 30, 350, function() Loadout.Rations(-1) end)
  button("+", 30, 384, function() Loadout.Rations(1) end)
  y = y - LINE
  p.hp = ns.Label(p, "", 0, y - 5)
  button("-10", 44, 96, function() Loadout.Hp(-10) end)
  button("-1", 44, 144, function() Loadout.Hp(-1) end)
  button("+1", 44, 192, function() Loadout.Hp(1) end)
  button("+10", 44, 240, function() Loadout.Hp(10) end)
  button("Full", 60, 288, function() Loadout.Hp() end)
  y = y - LINE
  ns.Label(p, "Mana", 0, y - 5)
  p.mana = ns.Choices(p, LEFT, y, 60, 2, { { false, "Off" }, { true, "On" } }, function(v) Loadout.Mana(v) refresh() end)
  ns.Label(p, "Frost's Mana trial: from the next fight.", LEFT + 136, y - 5, "GameFontDisableSmall")
  y = y - LINE
  p.status = ns.Label(p, "", 0, y - 4, "GameFontDisableSmall")
end, function() refresh() end, 2)
