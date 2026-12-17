-- The Reports tab (D176): what still needs a look in the client. You mark each item Confirmed or
-- Discuss and can add a note. Marks live in DreamfoldDevDB.reports, outside test runs, and reach
-- the disk on /reload or logout, where the next session reads them.
--
-- ns.REPORTS is the list: a new checkpoint adds its items at the top, and confirmed ones are
-- deleted once they've been read. Keep an id stable: it's what a mark is saved under.

local ADDON, ns = ...

-- lab, optional: the fight that shows it (FightLab.lua Lab.Start), for the item's Suggested test button.
-- Its loadout puts on what the item is about: lab = { act = 1, enemies = { "brute" },
--   loadout = { gear = { weapon = { base = "wand", q = 3 } }, reveries = { "bloom" } } }
-- go, instead of lab: a place to jump to (ns.GoTo), with a loadout.

ns.REPORTS = {
  { id = "s23-warden-shield", from = "S23", title = "Warden shields from the start",
    look = "The Caster has the Warden's 6 shield on turn 1, wherever the two stand, and it's topped back up at the start of each of your turns. The Warden's tooltip says so.",
    lab = { act = 1, enemies = { "warden", "caster" } } },
  { id = "s23-passives", from = "S23", title = "Passives in YOU and the Gear strip",
    look = "Your passives sit at the start of YOU's status row, dim, then a gap before statuses: Victory Rush, then Weaponmaster. With the sword it lights before the 4th Strike, and its tooltip counts. The Gear strip is \"Passives, Relics & Reveries\". Is the bar roomier?",
    lab = { spec = "arms", act = 1, enemies = { "brute", "swarmer" }, them = true,
            loadout = { talents = { "weaponmaster" }, gear = { weapon = { base = "sword", q = 1 } }, relics = { "urn" } } } },
  { id = "s23-evade", from = "S23", title = "Evade (was \"misses you\")",
    look = "Near Miss is now Narrow Escape, with \"evade\" wording. Walk out of the Brute's reach and end the turn: the log says you evaded it, +1 Move. Does the text read right?",
    lab = { act = 1, enemies = { "brute" }, loadout = { reveries = { "sleeper" } } } },
  { id = "s23-arms-bar", from = "S23 CP1-2", title = "Arms: bar, Rage and Battle Shout",
    look = "Keys 1-4 are Strike, Mortal Strike, Overpower, Charge; Rage instead of Mana. Battle Shout shows on turn 1 only, before your Action, and doesn't use the Instant.",
    lab = { spec = "arms", act = 1, enemies = { "brute", "swarmer" }, quick = true } },
  { id = "s23-walkup", from = "S23 CP2", title = "Walk up and Strike",
    look = "Click an enemy, press 1, or pick Mortal Strike and click: you walk to the tile beside it on the most direct line and hit. No more upper-left bias.",
    lab = { spec = "arms", act = 1, enemies = { "brute", "archer" } } },
  { id = "s23-charge", from = "S23 CP2", title = "Charge preview and landing",
    look = "Hovering with Charge shows the path and the tile you'll land on, on the straightest line to the enemy.",
    lab = { spec = "arms", act = 1, enemies = { "archer", "caster" } } },
  { id = "s23-overpower", from = "S23 D224", title = "Overpower after a kill",
    look = "Kill a Swarmer: \"Overpower!\" rises from you and the button simply enables, through the end of your next turn. A spell missing you no longer lights it.",
    lab = { spec = "arms", act = 1, enemies = { "swarmer", "brute", "caster" }, foeHp = 8 } },
  { id = "s23-victoryrush", from = "S23 D225-226", title = "Victory Rush, a passive",
    look = "First in YOU's status row (dim) and in the Gear strip (steel edge); no longer on the bar. After a kill it lights up; your next melee hit heals 5. The fight's last kill heals nothing.",
    lab = { spec = "arms", act = 1, enemies = { "swarmer", "brute" }, foeHp = 8 } },
  { id = "s23-echo", from = "S23 D220", title = "The Echo copies melee",
    look = "Strike near the Echo: it walks up and hits like a Brute for half. Charge and Overpower aren't copied.",
    lab = { spec = "arms", act = 1, enemies = { "echo" }, them = true } },
  { id = "s23-rend", from = "S23 CP3", title = "Rend",
    look = "Strike: the enemy bleeds 2 at the start of each enemy phase for 3 turns (status and log line). A killing tick counts as your kill.",
    lab = { spec = "arms", act = 1, enemies = { "brute", "swarmer" }, loadout = { talents = { "rend" } } } },
  { id = "s23-wm-axe", from = "S23 CP3", title = "Weaponmaster: axe",
    look = "Mortal Strike's tooltip and hit are 4 higher.",
    lab = { spec = "arms", act = 1, enemies = { "brute" }, loadout = { talents = { "weaponmaster" }, gear = { weapon = { base = "axe", q = 1 } } } } },
  { id = "s23-wm-mace", from = "S23 CP3", title = "Weaponmaster: mace",
    look = "Your hits go straight through a shield (the Warden's, or a ward from an act-3 Caster).",
    lab = { spec = "arms", act = 3, enemies = { "warden", "caster" }, loadout = { talents = { "weaponmaster" }, gear = { weapon = { base = "mace", q = 1 } } } } },
  { id = "s23-wm-sword", from = "S23 CP3", title = "Weaponmaster: sword",
    look = "Every 4th Strike hits twice with a \"Twice!\" float; a status on you warns when the next one is.",
    lab = { spec = "arms", act = 1, enemies = { "brute" }, them = true, loadout = { talents = { "weaponmaster" }, gear = { weapon = { base = "sword", q = 1 } } } } },
  { id = "s23-hamstring", from = "S23 CP3", title = "Hamstring",
    look = "On the bar after the T2 pick. 1 Rage, 5 damage: the Brute's intent shrinks by 2 Move, and its status says so.",
    lab = { spec = "arms", act = 1, enemies = { "brute", "brute" }, loadout = { talents = { "hamstring" } } } },
  { id = "s23-sweeping", from = "S23 CP3", title = "Sweeping Strikes",
    look = "3 Rage, cooldown 5: this turn and next each melee hit also hits the weakest other enemy beside you, which flashes.",
    lab = { spec = "arms", act = 1, enemies = { "swarmer", "swarmer", "brute" }, loadout = { talents = { "sweepingstrikes" } } } },
  { id = "s23-talent-cards", from = "S23 CP3", title = "Arms talent cards",
    look = "Start an Arms run and reach the T1 and T2 picks (or Loadout, Talents): titles say \"ability\", each card's text and icon fit, and the locked cards show.",
    lab = { spec = "arms", act = 1, enemies = { "swarmer" } } },
}

local Reports = {}
ns.Reports = Reports

Reports.ROWS = 8
Reports.STATES = { { "open", "To check" }, { "ok", "Confirmed" }, { "discuss", "Discuss" } }
local MARK = { open = "|cffaaaaaa[ ]|r", ok = "|cff40c040[OK]|r", discuss = "|cffffa040[?]|r" }

-- An item's saved mark: { state, note }, made on first use.
function Reports.Get(id)
  ns.db.reports = ns.db.reports or {}
  local r = ns.db.reports[id]
  if not r then r = { state = "open", note = "" }; ns.db.reports[id] = r end
  return r
end

function Reports.Mark(id, state)
  Reports.Get(id).state = state
  Reports.Get(id).at = GetServerTime()
end

-- How many still need a look, and how many are up for discussion.
function Reports.Count()
  local open, discuss = 0, 0
  for _, item in ipairs(ns.REPORTS) do
    local s = Reports.Get(item.id).state
    if s == "open" then open = open + 1 elseif s == "discuss" then discuss = discuss + 1 end
  end
  return open, discuss
end

-- The list as shown: what's left to check, then what's to discuss, then the confirmed ones.
function Reports.Sorted()
  local list = {}
  for _, state in ipairs({ "open", "discuss", "ok" }) do
    for _, item in ipairs(ns.REPORTS) do
      if Reports.Get(item.id).state == state then list[#list + 1] = item end
    end
  end
  return list
end

-- Starts an item's fight, or jumps to its place. Talents not picked yet are skipped, so no pick screen is in the way.
function Reports.Start(id)
  for _, item in ipairs(ns.REPORTS) do
    if item.id == id and item.go then
      if not ns.GoTo(item.go) then return false end
      local run = ns.game.runDB.run
      ns.game.State.SkipTalents(run)
      ns.Loadout.Apply(run, item.go.loadout or {})
      ns.game.FightPanels.Update()
      return true
    elseif item.id == id and item.lab then
      local o = { quick = true }
      for k, v in pairs(item.lab) do o[k] = v end
      return ns.FightLab.Start(o)
    end
  end
  return false
end

local tab, page
local at, chosen = 1, nil -- the page of rows, and the chosen item's id

local function find(id)
  for _, item in ipairs(ns.REPORTS) do if item.id == id then return item end end
end

local function refresh()
  local open, discuss = Reports.Count()
  tab.button:SetText(open > 0 and ("Reports (%d)"):format(open) or "Reports")
  local list = Reports.Sorted()
  local pages = math.max(1, math.ceil(#list / Reports.ROWS))
  at = math.max(1, math.min(at, pages))
  page.head:SetText(("%d to check, %d to discuss. Page %d/%d"):format(open, discuss, at, pages))
  for i, b in ipairs(page.rows) do
    local item = list[(at - 1) * Reports.ROWS + i]
    b.item = item
    b:SetShown(item ~= nil)
    if item then
      b.text:SetText(("%s  %s  |cff888888%s|r"):format(MARK[Reports.Get(item.id).state], item.title, item.from))
      if item.id == chosen then b:LockHighlight() else b:UnlockHighlight() end
    end
  end
  local item = find(chosen)
  page.detail:SetShown(item ~= nil)
  if item then
    page.look:SetText(item.look)
    page.state:Set(Reports.Get(item.id).state)
    page.start:SetEnabled((item.lab or item.go) ~= nil)
    page.start:SetText((item.lab or item.go) and "Suggested test" or "No test set up")
  end
end

function Reports.Choose(id)
  chosen = id
  page.note:ClearFocus()
  page.note:SetText(Reports.Get(id).note)
  refresh()
end

tab = ns.AddTab("Reports", function(p)
  page = p
  p.head = ns.Label(p, "", 0, -5)
  local prev = ns.Button(p, "<", 28, function() at = at - 1; refresh() end)
  prev:SetPoint("TOPRIGHT", -32, 0)
  local nxt = ns.Button(p, ">", 28, function() at = at + 1; refresh() end)
  nxt:SetPoint("TOPRIGHT", 0, 0)
  p.rows = {}
  for i = 1, Reports.ROWS do
    local b = CreateFrame("Button", nil, p)
    b:SetSize(436, 19)
    b:SetPoint("TOPLEFT", 0, -26 - (i - 1) * 19)
    b:SetHighlightTexture("Interface\\QuestFrame\\UI-QuestTitleHighlight", "ADD")
    b.text = b:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    b.text:SetPoint("LEFT", 4, 0)
    b:SetScript("OnClick", function(self) if self.item then Reports.Choose(self.item.id) end end)
    p.rows[i] = b
  end
  local d = CreateFrame("Frame", nil, p)
  p.detail = d
  d:SetPoint("TOPLEFT", 0, -184)
  d:SetPoint("BOTTOMRIGHT", 0, 0)
  p.look = ns.Label(d, "", 4, 0, "GameFontNormalSmall")
  p.look:SetWidth(428)
  p.look:SetHeight(40)
  p.look:SetJustifyV("TOP")
  ns.Label(d, "Note", 4, -49)
  local note = CreateFrame("EditBox", "DreamfoldDevNote", d, "InputBoxTemplate")
  p.note = note
  note:SetSize(380, 22)
  note:SetPoint("TOPLEFT", 48, -44)
  note:SetAutoFocus(false)
  note:SetMaxLetters(500)
  note:SetScript("OnTextChanged", function(self, byUser)
    if byUser and chosen then Reports.Get(chosen).note = self:GetText() end
  end)
  note:SetScript("OnEscapePressed", function(self) self:ClearFocus() end)
  note:SetScript("OnEnterPressed", function(self) self:ClearFocus() end)
  p.state = ns.Choices(d, 4, -72, 100, 3, Reports.STATES, function(state)
    Reports.Mark(chosen, state)
    refresh()
  end)
  p.start = ns.Button(d, "Suggested test", 118, function() Reports.Start(chosen) end)
  p.start:SetPoint("TOPLEFT", 316, -72)
  refresh()
end, refresh)
