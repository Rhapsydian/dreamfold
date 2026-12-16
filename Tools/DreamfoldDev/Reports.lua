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
  { id = "s22-toast", from = "CP2", title = "Damage toasts show your shield",
    look = "Use the charm, then end your turn: a hit your shield takes part of reads like -5 (7 shielded), a fully soaked one 0 (12 shielded).",
    lab = { act = 1, enemies = { "brute", "brute" }, loadout = { gear = { trinket = { base = "wardingcharm", q = 2 } } } } },
  { id = "s22-reach-staff", from = "CP2", title = "Arctic Reach: +2 with a staff only",
    look = "Frostbolt and Ice Lance reach 8 tiles with a staff, 7 with a wand or dagger.",
    lab = { act = 1, enemies = { "caster" }, loadout = { talents = { "arcticreach" } } } },
  { id = "s22-trinket-bar", from = "CP2", title = "The trinket on the bar and in the Gear pane",
    look = "T, after your Instants: nothing overlaps at the smallest window, a + shows on it, and its cooldown counts down. B: the trinket row, and merging two into a +." },
  { id = "s22-charm", from = "CP2", title = "Warding Charm",
    look = "An 8-point shield until your next turn. It takes your Instant, so no Blink that turn.",
    lab = { act = 1, enemies = { "brute", "brute" }, loadout = { gear = { trinket = { base = "wardingcharm", q = 1 } } } } },
  { id = "s22-hourglass", from = "CP2", title = "Hourglass Shard",
    look = "Greyed until something is on cooldown. Blink, then use it next turn: Blink is ready 2 turns sooner.",
    lab = { act = 1, enemies = { "brute" }, them = true, loadout = { gear = { trinket = { base = "hourglass", q = 1 } } } } },
  { id = "s22-mirror", from = "CP2", title = "Trickster's Mirror",
    look = "You and the enemy trade places, and its plan is redrawn from its new tile. Try it on a Caster that has marked you.",
    lab = { act = 1, enemies = { "caster", "brute" }, them = true, loadout = { gear = { trinket = { base = "mirror", q = 1 } } } } },
  { id = "s22-tidal", from = "CP2", title = "Tidal Charm: stun",
    look = "The enemy loses its next turn; its icon, TARGET and the log say so. Once a fight: it stays grey.",
    lab = { act = 1, enemies = { "brute", "swarmer" }, loadout = { gear = { trinket = { base = "tidalcharm", q = 2 } } } } },
  { id = "s22-stagger", from = "CP2", title = "Tidal Charm on a boss: Stagger",
    look = "He stays put and a Vanish fails, but his cane still hits if you stay beside him. Freezing him then takes 1 more Chill.",
    lab = { act = 1, enemies = { "moroes" }, me = true, loadout = { gear = { trinket = { base = "tidalcharm", q = 2 } } } } },
  { id = "s22-ruby", from = "CP2", title = "Mana Ruby",
    look = "+5 Mana. Greyed at full Mana.",
    lab = { act = 1, enemies = { "brute" }, them = true, loadout = { gear = { trinket = { base = "manaruby", q = 1 } } } } },
  { id = "s22-trinket-shop", from = "CP2", title = "Finding, buying and Tempering trinkets",
    look = "The goblin has five rows now, one a trinket for 45 gold. At a rest site with a trinket on, the three Temper cards fit their text." },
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
