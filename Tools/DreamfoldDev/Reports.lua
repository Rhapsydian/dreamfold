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

ns.REPORTS = {
  { id = "s22-pane", from = "CP1", title = "Gear pane and find card fit",
    look = "B: three lines per piece, the Epic one grey until Epic; nothing overlaps the bag. The Dev Gear and Passives icons aren't cut off now." },
  { id = "s22-merge", from = "CP1", title = "Merging",
    look = "Two of the same item at the same quality show a green +. Shift-click makes one of the next quality; a worn one stays worn. A find that matches has a Merge button, even with a full bag." },
  { id = "s22-staff", from = "CP1", title = "Epic Staff: every 3rd Mana spell free",
    look = "After two spells with a cost, an icon in YOU says the next is free, and its tooltip shows no cost.",
    lab = { act = 1, enemies = { "brute", "brute" }, them = true, loadout = { gear = { weapon = { base = "staff", q = 4 } } } } },
  { id = "s22-wand", from = "CP1", title = "Epic Wand: a kill gives 3 Mana",
    look = "Kill a Swarmer with less than full Mana: the bar and the log show it.",
    lab = { act = 1, enemies = { "swarmer", "swarmer", "swarmer" }, loadout = { gear = { weapon = { base = "wand", q = 4 } } } } },
  { id = "s22-dagger", from = "CP1", title = "Epic Dagger: +3 up close",
    look = "The damage preview is 3 higher within 2 tiles than from further off.",
    lab = { act = 1, enemies = { "brute" }, loadout = { gear = { weapon = { base = "dagger", q = 4 } } } } },
  { id = "s22-robe", from = "CP1", title = "Epic Robe: a 6-point shield at the start",
    look = "The shield shows from turn 1 and adds to Warm Glow if you Camped.",
    lab = { act = 1, enemies = { "brute" }, loadout = { gear = { armor = { base = "robe", q = 4 } } } } },
  { id = "s22-vestments", from = "CP1", title = "Epic Vestments: +2 Move on turn 1",
    look = "6 Move on the first turn, 4 after it.",
    lab = { act = 1, enemies = { "brute" }, loadout = { gear = { armor = { base = "vestments", q = 4 } } } } },
  { id = "s22-garb", from = "CP1", title = "Epic Garb: a 12-point shield when low",
    look = "The first hit to leave you under 30% HP gives the shield, once a fight. Lower your HP in the Fight lab first.",
    lab = { act = 1, enemies = { "brute", "caster" }, loadout = { gear = { armor = { base = "garb", q = 4 } } } } },
  { id = "s22-reach", from = "CP1", title = "Arctic Reach: +2 with a staff or wand",
    look = "Frostbolt and Ice Lance reach 8 tiles with a staff or wand, 7 with a dagger.",
    lab = { act = 1, enemies = { "caster" }, loadout = { talents = { "arcticreach" } } } },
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
    page.start:SetEnabled(item.lab ~= nil)
    page.start:SetText(item.lab and "Suggested test" or "No test set up")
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
