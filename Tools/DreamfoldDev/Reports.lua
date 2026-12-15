-- The Reports tab (D176): what still needs a look in the client. You mark each item Confirmed or
-- Discuss and can add a note. Marks live in DreamfoldDevDB.reports, outside test runs, and reach
-- the disk on /reload or logout, where the next session reads them.
--
-- ns.REPORTS is the list: a new checkpoint adds its items at the top, and confirmed ones are
-- deleted once they've been read. Keep an id stable: it's what a mark is saved under.

local ADDON, ns = ...

-- lab, optional: the fight that shows it (FightLab.lua Lab.Start), for the item's Start button.

ns.REPORTS = {
  { id = "dev-reopen", from = "Dev CP3", title = "The panel comes back after a reload",
    look = "Save & Reload UI with this panel open: it returns on the same tab, over the game's window." },
  { id = "dev-lab", from = "Dev CP3", title = "A lab fight starts as set up",
    look = "Fight lab: pick an act and some enemies, press Start, walk in. Those enemies are there. "
      .. "Restart puts you back outside with the same room, HP and loadout, even after a death." },
  { id = "dev-lab-tools", from = "Dev CP3", title = "The in-fight tools",
    look = "HP, Cooldowns and Refill turn act at once. With \"can't die\" on, hits show real numbers and a "
      .. "killing blow refills HP instead." },
  { id = "dev-lab-phase", from = "Dev CP3", title = "Next phase",
    look = "Moroes drops to his next phase's HP, and announces it when your next turn starts.",
    lab = { act = 1, enemies = { "moroes" }, me = true, them = true } },
  { id = "s18-charge", from = "Session 18", title = "The new Charge",
    look = "It walks to line you up, then rushes. Beside the line or after a chase it hits normally. "
      .. "Only every 3 rounds. A Frost Nova stops it without using it up.",
    lab = { act = 2, enemies = { "brute" }, me = true, them = true } },
  { id = "s18-hamstring", from = "Session 18", title = "Hamstring from two Swarmers",
    look = "Bitten by both, you lose only 1 Move.",
    lab = { act = 2, enemies = { "swarmer", "swarmer" }, me = true, them = true } },
  { id = "s18-aimed", from = "Session 18", title = "Aimed Shot, and freezing it",
    look = "\"Aiming...\" with the Aim icon, then 18 damage next turn. A Freeze while it aims spoils the shot.",
    lab = { act = 3, enemies = { "archer" }, me = true, them = true } },
  { id = "s18-sunder", from = "Session 18", title = "Sunder",
    look = "\"Sundered +2\" on YOU, and the other enemies' numbers go up.",
    lab = { act = 3, enemies = { "brute", "swarmer" }, me = true, them = true } },
  { id = "s18-rally", from = "Session 18", title = "Rally",
    look = "Each Swarmer that falls gives the rest +1 damage, stacking.",
    lab = { act = 3, enemies = { "swarmer", "swarmer", "swarmer" }, me = true, them = false } },
  { id = "s18-rooted", from = "Session 18", title = "Rooted, but casting",
    look = "The net icon shows, and you can still cast while rooted.",
    lab = { act = 3, enemies = { "skirmisher" }, me = true, them = true } },
  { id = "s18-shard", from = "Session 18", title = "A Split Echo's Shard",
    look = "Named \"<name> Shard\", wearing its parent's portrait. It tears off below half HP.",
    lab = { act = 3, enemies = { "echo" }, me = true, them = false } },
  { id = "s18-bolts", from = "Session 18", title = "Offset bolts",
    look = "Two bolt-casters never mark the same spot.",
    lab = { act = 2, enemies = { "caster", "caster" }, me = true, them = true } },
  { id = "s18-pack-skirmisher", from = "Session 18", title = "New pack: Skirmisher + 3 Swarmers",
    look = "How it feels in act 1, where it turns up from floor 3 on. You can die in this one.",
    lab = { act = 1, enemies = { "skirmisher", "swarmer", "swarmer", "swarmer" }, me = false, them = false } },
  { id = "s18-pack-archer", from = "Session 18", title = "New pack: Archer + 3 Swarmers",
    look = "How it feels in act 1, where it turns up from floor 3 on. You can die in this one.",
    lab = { act = 1, enemies = { "archer", "swarmer", "swarmer", "swarmer" }, me = false, them = false } },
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

-- The list as shown: confirmed ones sink to the bottom, otherwise in order.
function Reports.Sorted()
  local list, done = {}, {}
  for _, item in ipairs(ns.REPORTS) do
    local into = Reports.Get(item.id).state == "ok" and done or list
    into[#into + 1] = item
  end
  for _, item in ipairs(done) do list[#list + 1] = item end
  return list
end

-- Starts an item's fight. Talents not picked yet are skipped, so no pick screen is in the way.
function Reports.Start(id)
  for _, item in ipairs(ns.REPORTS) do
    if item.id == id and item.lab then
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
    page.start:SetShown(item.lab ~= nil)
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
  p.start = ns.Button(d, "Start", 96, function() Reports.Start(chosen) end)
  p.start:SetPoint("TOPLEFT", 332, -72)
  refresh()
end, refresh)
