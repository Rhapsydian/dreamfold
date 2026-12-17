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
  { id = "s23-tip-damage", from = "S23", title = "Tooltips show the damage you deal",
    look = "With an Epic axe and the Signet, Strike says more than 8, with a grey breakdown (8 base, + weapon, + Violet Signet) and a line for the axe below half HP. Use Battle Shout: the number turns green. Try Frostbolt in a Frost run too.",
    lab = { spec = "arms", act = 1, enemies = { "brute" }, them = true,
            loadout = { gear = { weapon = { base = "axe", q = 4 } }, relics = { "signet" } } } },
  { id = "s23-axe", from = "S23 CP4", title = "Epic axe: +3 below half HP",
    look = "Strike the Brute down past half HP: your hits on it then deal 3 more. Its tooltip in Gear says so.",
    lab = { spec = "arms", act = 1, enemies = { "brute" }, them = true, loadout = { gear = { weapon = { base = "axe", q = 4 } } } } },
  { id = "s23-mace", from = "S23 CP4", title = "Epic mace: the first hit slows",
    look = "Your first hit on each enemy: \"Your mace staggers...\" in the log, a Slowed status, and its intent 2 Move shorter. Only once per enemy.",
    lab = { spec = "arms", act = 1, enemies = { "brute", "brute" }, loadout = { gear = { weapon = { base = "mace", q = 4 } } } } },
  { id = "s23-sword", from = "S23 CP4", title = "Epic sword: +4 after you evade",
    look = "Walk out of a Brute's reach and end the turn: the log says your next hit deals +4, and an Evaded status shows on you until it lands.",
    lab = { spec = "arms", act = 1, enemies = { "brute" }, loadout = { gear = { weapon = { base = "sword", q = 4 } } } } },
  { id = "s23-gorehowl", from = "S23 CP4", title = "Gorehowl (Legendary)",
    look = "Mortal Strike with two or three enemies beside you: all of them are hit (flashes, \"Gorehowl also hits\") and you get 1 Rage back for each. The Heart Ember offers it to Arms.",
    lab = { spec = "arms", act = 1, enemies = { "swarmer", "swarmer", "brute" }, them = true, loadout = { gear = { weapon = { base = "gorehowl", q = 5 } } } } },
  { id = "s23-flask", from = "S23 CP4", title = "Diamond Flask",
    look = "Key T: +4 Rage (+6 for a +), cooldown 5. At full Rage it's greyed out with \"Your Rage is already full.\"",
    lab = { spec = "arms", act = 1, enemies = { "brute" }, them = true, loadout = { gear = { trinket = { base = "diamondflask", q = 1 } } } } },
  { id = "s23-boiling", from = "S23 CP4", title = "Boiling Blood",
    look = "You start with 5 Rage. Each enemy hit on you costs 1 Rage (log line) instead of giving 1. Red text in the relic tooltip.",
    lab = { spec = "arms", act = 1, enemies = { "brute", "swarmer" }, loadout = { relics = { "boilingblood" } } } },
  { id = "s23-creed", from = "S23 CP4", title = "Executioner's Creed",
    look = "Mortal Strike's tooltip says 24 damage and 7 Rage; it's greyed out below 7.",
    lab = { spec = "arms", act = 1, enemies = { "brute" }, them = true, loadout = { relics = { "creed" } } } },
  { id = "s23-arms-reveries", from = "S23 CP4", title = "Lingering Rage, Red Harvest, Momentum",
    look = "Kill a Swarmer: +2 Rage, and if Charge is cooling down it's ready again (\"Momentum: Charge is ready again.\"). End the fight with Rage left: up to 3 of it is there in the next fight.",
    lab = { spec = "arms", act = 1, enemies = { "swarmer", "swarmer", "brute" }, loadout = { reveries = { "lingering", "harvest", "momentum" } } } },
  { id = "s23-showall", from = "S23 CP4", title = "Loadout: Show all",
    look = "In Loadout, Show all (top right) lists every spec's gear, trinkets, relics and Reveries, not just this run's. Click again to go back." },
  { id = "s23-rend-text", from = "S23", title = "Rend's wording and the Strike note",
    look = "Rend's card says \"your Strike ability\". With Rend picked, Strike's tooltip has a blue Rend line; with Weaponmaster and a sword, a line for the double.",
    lab = { spec = "arms", act = 1, enemies = { "brute" },
            loadout = { talents = { "rend" }, gear = { weapon = { base = "sword", q = 1 } } } } },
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
