-- The Reports tab (D176): what still needs a look in the client. You mark each item Confirmed or
-- Discuss and can add a note. Marks live in DreamfoldDevDB.reports, outside test runs, and reach
-- the disk on /reload or logout, where the next session reads them.
--
-- ns.REPORTS is the list: a new checkpoint adds its items at the top, and confirmed ones are
-- deleted once they've been read. Keep an id stable: it's what a mark is saved under.

local ADDON, ns = ...

ns.REPORTS = {
  { id = "dev-jump", from = "Dev CP1", title = "Your run survives a jump",
    look = "With a run going, press Go, then Back to my run: same floor, HP, gear and log-free board." },
  { id = "dev-death", from = "Dev CP1", title = "Your run survives a test death",
    look = "Die on a test run, then go back. Your run is there, and the Gate's last summary is your own." },
  { id = "dev-reload", from = "Dev CP1", title = "A /reload mid-test",
    look = "/reload on a test run: the panel still says TEST RUN, and Back to my run still works." },
  { id = "dev-probe", from = "Dev CP1", title = "The asset screens still open",
    look = "The Assets tab's buttons open the same screens /probe did." },
  { id = "dev-off", from = "Dev CP1", title = "No dev commands without this add-on",
    look = "Turn Dreamfold Dev off and /reload: /dreamfold act 2 just prints the help line." },
  { id = "s18-charge", from = "Session 18", title = "The new Charge",
    look = "It walks to line you up, then rushes. Beside the line or after a chase it hits normally. "
      .. "Only every 3 rounds. A Frost Nova stops it without using it up." },
  { id = "s18-hamstring", from = "Session 18", title = "Hamstring from two Swarmers",
    look = "Bitten by both, you lose only 1 Move." },
  { id = "s18-aimed", from = "Session 18", title = "Aimed Shot, and freezing it",
    look = "\"Aiming...\" with the Aim icon, then 18 damage next turn. A Freeze while it aims spoils the shot." },
  { id = "s18-sunder", from = "Session 18", title = "Sunder",
    look = "\"Sundered +2\" on YOU, and the other enemies' numbers go up." },
  { id = "s18-rally", from = "Session 18", title = "Rally",
    look = "Each Swarmer that falls gives the rest +1 damage, stacking." },
  { id = "s18-rooted", from = "Session 18", title = "Rooted, but casting",
    look = "The net icon shows, and you can still cast while rooted." },
  { id = "s18-shard", from = "Session 18", title = "A Split Echo's Shard",
    look = "Named \"<name> Shard\", wearing its parent's portrait." },
  { id = "s18-bolts", from = "Session 18", title = "Offset bolts",
    look = "Two bolt-casters never mark the same spot." },
  { id = "s18-packs", from = "Session 18", title = "The new pack groups",
    look = "Skirmisher + 3 Swarmers and Archer + 3 Swarmers, from act 1 floor 3 on." },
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
  refresh()
end, refresh)
