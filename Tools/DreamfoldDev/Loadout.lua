-- The Loadout tab (D176): the test run's talents, gear, Reveries, gold, rations and HP, on four
-- pages (session 22). Every list comes from the game's own data, so new tiers, specs, items and
-- Reveries show up by themselves.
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

-- The bases shown for a slot: what the run's spec finds (D209), or with Show all every spec's.
Loadout.showAll = false
function Loadout.Bases(run, slot)
  if not Loadout.showAll then return D.Economy.Bases(run, slot) end
  if slot == "trinket" then return D.Items.trinkets end
  local list, seen = {}, {}
  for _, spec in ipairs({ "frost", "arms" }) do
    for _, base in ipairs(D.Specs[spec] and D.Specs[spec].gear[slot] or {}) do
      if not seen[base] then seen[base] = true; list[#list + 1] = base end
    end
  end
  for id in pairs(D.Specs) do -- any other spec's, in a stable order
    if id ~= "frost" and id ~= "arms" then
      for _, base in ipairs(D.Specs[id].gear[slot] or {}) do
        if not seen[base] then seen[base] = true; list[#list + 1] = base end
      end
    end
  end
  return list
end

-- Takes back a capstone's upgrade (T6) whose capstone isn't picked, so its tier is open again.
function Loadout.DropUpgrades(run)
  for tier, id in pairs(D.Combat.Clone(run.talents)) do
    local t = D.Talents[id]
    if t and t.needs and not D.State.HasTalent(run, t.needs) then run.talents[tier] = nil end
  end
end

-- id: a talent, State.NO_TALENT to go without, or nil to be asked in play when the tier is due.
function Loadout.Talent(tier, id)
  return Loadout.Change(function(run)
    run.talents[tier] = id
    Loadout.DropUpgrades(run)
  end)
end

-- Wears a base at a quality; either may be nil to keep what's worn. The old piece is gone. The last
-- quality is the slot's Legendary, whatever the base; going back from it wears the slot's first base.
function Loadout.Gear(slot, base, q)
  return Loadout.Change(function(run)
    local worn = run.gear[slot]
    local top = D.Balance.economy.maxQuality
    local legend = (q or 0) > top and D.Economy.Legendary(run, slot)
    if legend then run.gear[slot] = D.Economy.NewLegendary(legend) return end
    base = base or (D.Economy.IsLegendary(worn) and D.Economy.Bases(run, slot)[1]) or worn.base
    run.gear[slot] = D.Economy.NewItem(base, math.min(top, q or worn.q))
  end)
end

-- A trinket, plain (q = 1) or + (q = 2); q = 0 takes it off. Either may be nil to keep what's worn.
function Loadout.Trinket(base, q)
  return Loadout.Change(function(run)
    local worn = run.gear.trinket
    base, q = base or worn and worn.base or D.Economy.Bases(run, "trinket")[1], q or worn and worn.q or 1
    run.gear.trinket = q > 0 and D.Economy.NewItem(base, q) or nil
  end)
end

function Loadout.Reverie(id, on)
  return Loadout.Change(function(run)
    for i = #run.reveries, 1, -1 do if run.reveries[i] == id then table.remove(run.reveries, i) end end
    if on then run.reveries[#run.reveries + 1] = id end
  end)
end

-- A boss relic, or "ember": the Heart Ember.
function Loadout.Relic(id, on)
  return Loadout.Change(function(run)
    if id == "ember" then run.ember = on or nil return end
    for i = #run.relics, 1, -1 do if run.relics[i] == id then table.remove(run.relics, i) end end
    if on then run.relics[#run.relics + 1] = id end
  end)
end

function Loadout.HasRelic(run, id)
  if id == "ember" then return run.ember == true end
  return D.Economy.HasRelic(run, id)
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

-- Puts a whole loadout on a run that isn't in a fight; what o doesn't name stays as it is. For a
-- report's suggested test (Reports.lua), through Lab.Start. At full HP afterwards, or o.hp.
--   o = { talents = { id... }, gear = { [slot] = { base, q } }, bag = { { base, q }... },
--         reveries = { id... }, relics = { id... }, ember, hp }
function Loadout.Apply(run, o)
  for _, id in ipairs(o.talents or {}) do run.talents[D.Talents[id].tier] = id end
  for slot, item in pairs(o.gear or {}) do run.gear[slot] = D.Combat.Clone(item) end
  if o.bag then run.bag = D.Combat.Clone(o.bag) end
  if o.reveries then run.reveries = D.Combat.Clone(o.reveries) end
  if o.relics then run.relics = D.Combat.Clone(o.relics) end
  if o.ember ~= nil then run.ember = o.ember or nil end
  run.graceUsed = nil
  run.hp = math.min(o.hp or math.huge, D.State.MaxHp(run))
end

---------------------------------------------------------------------------
-- The tab
--
--   [Talents] [Gear] [Passives] [Run]
--   Weapon   [ic][ic][ic]
--            [Common][Uncommon][Rare]
--   ...
--   Changes apply at once, on the test run.
---------------------------------------------------------------------------

local ASK = "ask" -- a tier left for the pick screen (no entry in run.talents)
local LEFT, LINE, WIDTH = 62, 26, 436
local ICONS_PER_LINE = 11
local TOP = 4 -- above a page's first icons, so the scroll page doesn't cut their edges

local page
local refresh

-- Each page: { label, build(content, sub), update(sub, run) }. build returns the content's height;
-- sub.controls is everything on it that a fight locks (anything with SetEnabled).
local PAGES = {}

local function track(sub, control) sub.controls[#sub.controls + 1] = control return control end

-- A refused change snaps the marks back to what the run really has.
local function button(sub, text, width, x, y, fn)
  local b = track(sub, ns.Button(sub.content, text, width, function() fn() refresh() end))
  b:SetPoint("TOPLEFT", x, y)
  return b
end

local function choices(sub, parent, x, y, width, per, options, fn)
  local row = ns.Choices(parent, x, y, width, per, options, function(v) fn(v) refresh() end)
  for _, b in ipairs(row.buttons) do track(sub, b) end
  return row
end

local function icons(sub, x, y, o)
  local pick = o.pick
  o.per, o.pick = o.per or ICONS_PER_LINE, function(v) pick(v) refresh() end
  return track(sub, ns.IconGrid(sub.content, x, y, o))
end

-- Talents: a block of tiers per spec and capstone (T6 offers that one's upgrades), built the first time
-- a run with them is shown.
local CAPSTONE = 4 -- the capstones' tier
local function talentBlock(sub, spec, capstone)
  local block = CreateFrame("Frame", nil, sub.content)
  block:SetAllPoints(sub.content)
  block.tiers = {}
  local y = 0
  for tier in ipairs(D.Specs[spec].talents) do
    local options = {}
    for _, o in ipairs(D.State.TalentOptions({ spec = spec, talents = { [CAPSTONE] = capstone } }, tier)) do
      if o.available then options[#options + 1] = { o.id, D.L.talentNames[o.id] or o.id } end
    end
    options[#options + 1] = { D.State.NO_TALENT, "None" }
    options[#options + 1] = { ASK, "Ask in play" }
    ns.Label(block, "Tier " .. tier, 0, y - 5)
    local row = choices(sub, block, LEFT, y, 90, 4, options, function(id) Loadout.Talent(tier, id ~= ASK and id or nil) end)
    for _, b in ipairs(row.buttons) do
      if D.Talents[b.value] then
        b:SetMotionScriptsWhileDisabled(true)
        b:SetScript("OnEnter", function(self)
          GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
          GameTooltip:AddLine(D.L.talentNames[self.value] or self.value, 1, 1, 1)
          GameTooltip:AddLine(D.TalentsUI.Desc(self.value), 1, 0.82, 0, true)
          GameTooltip:Show()
        end)
        b:SetScript("OnLeave", function() GameTooltip:Hide() end)
      end
    end
    block.tiers[tier] = row
    y = y - LINE * math.ceil(#options / 4)
  end
  block.height = -y
  return block
end

PAGES[1] = { label = "Talents",
  build = function(sub) sub.blocks = {} return 1 end,
  update = function(sub, run)
    local spec = run.spec or "frost"
    local capstone = run.talents[CAPSTONE]
    if not D.Talents[capstone or ""] then capstone = nil end -- passed over, or asked in play
    local key = spec .. (capstone or "")
    if not sub.blocks[key] then sub.blocks[key] = talentBlock(sub, spec, capstone) end
    for id, block in pairs(sub.blocks) do block:SetShown(id == key) end
    sub.tiers = sub.blocks[key].tiers
    sub:Fit(sub.blocks[key].height)
    for tier, row in ipairs(sub.tiers) do row:Set(run.talents[tier] or ASK) end
  end }

PAGES[2] = { label = "Gear",
  build = function(sub)
    local y = -TOP
    local steps = {}
    for q in ipairs(D.Balance.economy.quality) do steps[q] = { q, D.L.quality[q] or tostring(q) } end
    sub.gear = {}
    for _, slot in ipairs(D.Items.slots) do
      ns.Label(sub.content, D.L.gearSlotNames[slot] or slot, 0, y - 8)
      local row = {}
      sub.gear[slot] = row
      row.base = icons(sub, LEFT, y, {
        icon = function(base) return D.Assets.Get(D.Items.bases[base].icon) end,
        tip = function(owner, base) D.Gear.TipItem(owner, D.Economy.NewItem(base, math.min(D.Balance.economy.maxQuality, row.quality.value or 1))) end,
        pick = function(base) Loadout.Gear(slot, base) end,
      })
      y = y - row.base:Fill(Loadout.Bases(D.runDB.run or {}, slot)) - 2
      row.quality = choices(sub, sub.content, LEFT, y, 70, 5, steps, function(q) Loadout.Gear(slot, nil, q) end)
      y = y - LINE * math.ceil(#steps / 5) - 8
    end
    ns.Label(sub.content, D.L.gearSlotNames.trinket, 0, y - 8)
    sub.trinket = icons(sub, LEFT, y, {
      icon = function(base) return D.Assets.Get(D.Items.bases[base].icon) end,
      tip = function(owner, base) D.Gear.TipItem(owner, D.Economy.NewItem(base, math.max(1, sub.plus.value or 1))) end,
      pick = function(base) Loadout.Trinket(base) end,
    })
    y = y - sub.trinket:Fill(Loadout.Bases(D.runDB.run or {}, "trinket")) - 2
    sub.plus = choices(sub, sub.content, LEFT, y, 70, 5, { { 0, "None" }, { 1, "Plain" }, { 2, "+" } },
      function(q) Loadout.Trinket(nil, q) end)
    y = y - LINE - 8
    return -y
  end,
  update = function(sub, run)
    for slot, row in pairs(sub.gear) do
      local item = run.gear[slot]
      row.base:Fill(Loadout.Bases(run, slot)) -- what this run's spec can use (D209), or all of it
      row.base:Mark(function(base) return base == item.base end)
      row.quality:Set(item.q)
    end
    local worn = run.gear.trinket
    sub.trinket:Fill(Loadout.Bases(run, "trinket"))
    sub.trinket:Mark(function(base) return worn ~= nil and base == worn.base end)
    sub.plus:Set(worn and worn.q or 0)
  end }

-- What on this page the run's spec can use (D209), from a data table with an order. With Show all
-- (Loadout.showAll), everything, whoever it's for.
local function fitting(run, data)
  local list = {}
  for _, id in ipairs(data.order) do
    if Loadout.showAll or D.Economy.Fits(run, data[id]) then list[#list + 1] = id end
  end
  return list
end

PAGES[3] = { label = "Passives",
  build = function(sub)
    ns.Label(sub.content, "Relics", 0, -8 - TOP)
    sub.relics = icons(sub, LEFT, -TOP, {
      icon = function(id) return D.Assets.Get(D.Relics[id].icon) end,
      tip = function(owner, id) D.Gear.TipRelic(owner, id) end,
      pick = function(id) Loadout.Relic(id, not Loadout.HasRelic(D.runDB.run, id)) end,
    })
    local all = {}
    for _, id in ipairs(D.Relics.order) do all[#all + 1] = id end
    all[#all + 1] = "ember"
    local y = TOP + sub.relics:Fill(all) + 8 -- under the relics, the Ember last
    ns.Label(sub.content, "Reveries", 0, -8 - y)
    sub.reveries = icons(sub, LEFT, -y, {
      icon = function(id) return D.Assets.Get(D.Reveries[id].icon) end,
      tip = function(owner, id) D.Gear.TipReverie(owner, id) end,
      pick = function(id) Loadout.Reverie(id, not D.State.HasReverie(D.runDB.run, id)) end,
    })
    sub.top = y
    return sub.reveries:Fill(D.Reveries.order) + y
  end,
  update = function(sub, run)
    local relics = fitting(run, D.Relics)
    relics[#relics + 1] = "ember"
    sub.relics:Fill(relics)
    sub.relics:Mark(function(id) return Loadout.HasRelic(run, id) end)
    sub:Fit(sub.reveries:Fill(fitting(run, D.Reveries)) + sub.top)
    sub.reveries:Mark(function(id) return D.State.HasReverie(run, id) end)
  end }

PAGES[4] = { label = "Run",
  build = function(sub)
    local y = 0
    local function row(steps, fn)
      local label = ns.Label(sub.content, "", 0, y - 5)
      for i, o in ipairs(steps) do button(sub, o[1], 48, 110 + (i - 1) * 52, y, function() fn(o[2]) end) end
      y = y - LINE
      return label
    end
    sub.gold = row({ { "-10", -10 }, { "+10", 10 }, { "+100", 100 } }, Loadout.Gold)
    sub.rations = row({ { "-1", -1 }, { "+1", 1 } }, Loadout.Rations)
    sub.hp = row({ { "-10", -10 }, { "-1", -1 }, { "+1", 1 }, { "+10", 10 }, { "Full" } }, Loadout.Hp)
    return -y
  end,
  update = function(sub, run)
    sub.gold:SetText("Gold " .. run.gold)
    sub.rations:SetText(("Rations %d/%d"):format(#run.rations, D.Balance.run.ration.cap))
    local hp = run.fight and D.Combat.Hero(run.fight).hp or run.hp
    sub.hp:SetText(("HP %d/%d"):format(hp, D.State.MaxHp(run)))
  end }

function refresh()
  local run, why = D.runDB.run, Loadout.Blocked()
  page.status:SetText(why or "Changes apply at once, on the test run.")
  local sub = page.subs[page.shown]
  if run then PAGES[page.shown].update(sub, run) end
  for _, c in ipairs(sub.controls) do c:SetEnabled(why == nil) end
end

-- Shows page i.
function Loadout.Show(i)
  page.shown = i
  for j, sub in ipairs(page.subs) do sub:SetShown(i == j) end
  page.menu:Set(i)
  refresh()
end

function Loadout.ShowAll(on)
  Loadout.showAll = on and true or false
  if page and page.all then
    if on then page.all:LockHighlight() else page.all:UnlockHighlight() end
  end
  refresh()
end

ns.AddTab("Loadout", function(p)
  page = p
  p.subs = {}
  local options = {}
  for i, def in ipairs(PAGES) do
    options[i] = { i, def.label }
    local sub = ns.ScrollPage(p, WIDTH)
    sub:SetPoint("TOPLEFT", 0, -34)
    sub:SetPoint("BOTTOMRIGHT", 0, 22)
    sub.controls = {}
    sub:Fit(def.build(sub))
    p.subs[i] = sub
  end
  p.menu = ns.Choices(p, 0, 0, 84, 5, options, Loadout.Show)
  -- Show all: every spec's gear, trinkets, relics and Reveries, past D209's filter (session 23).
  p.all = ns.Button(p, "Show all", 76, function() Loadout.ShowAll(not Loadout.showAll) end)
  p.all:SetPoint("TOPLEFT", 4 * 88, 0)
  p.status = p:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
  p.status:SetPoint("BOTTOMLEFT", 0, 4)
  p.shown = 1
  Loadout.Show(1)
end, function() refresh() end, 2)
