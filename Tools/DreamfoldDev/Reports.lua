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
  { id = "s22-relic-pick", from = "CP4", title = "A Heart's relic pick",
    look = "Moroes has 8 HP. Kill him: three cards (this one has a Heart Ember) and a Leave button, before act 2. Is the red drawback easy to tell apart?",
    lab = { act = 1, enemies = { "moroes" }, foeHp = 8, me = true, seed = "relics2", loadout = { relics = {}, ember = false } } },
  { id = "s22-relic-icons", from = "CP4", title = "Relic icons and the Gear pane",
    look = "B: relics come first, with gold edges, then Reveries. Do the icons fit? See all of them in Loadout, Passives.",
    lab = { act = 1, enemies = { "brute" }, loadout = { relics = { "slippers", "urn" }, ember = true, reveries = { "bloom", "motes" } } } },
  { id = "s22-slippers", from = "CP4", title = "Ruby Slippers and The Violet Signet",
    look = "6 Move every turn and 48 max HP. Your hits do 3 more, and the enemy's marked damage and its hits 2 more.",
    lab = { act = 1, enemies = { "brute", "caster" }, loadout = { relics = { "slippers", "signet" } } } },
  { id = "s22-watch", from = "CP4", title = "Moroes' Lucky Pocket Watch",
    look = "Turn 1: Action x2. Blink is greyed out until turn 3, and a status icon on you says so.",
    lab = { act = 1, enemies = { "brute", "brute" }, them = true, loadout = { relics = { "watch" } } } },
  { id = "s22-vial", from = "CP4", title = "Bottomless Vial",
    look = "You start at 5 of 10 Mana, and get 5 back a turn instead of 3.",
    lab = { act = 1, enemies = { "brute", "brute" }, them = true, loadout = { relics = { "vial" } } } },
  { id = "s22-crystal", from = "CP4", title = "Unmelting Crystal",
    look = "The Necromancer freezes at 2 Chill instead of 3. Blink's cooldown is 5.",
    lab = { act = 1, enemies = { "necromancer" }, them = true, loadout = { relics = { "crystal" } } } },
  { id = "s22-urn", from = "CP4", title = "The Blackened Urn",
    look = "At the rest site Rest is greyed out, Forage says it comes with your Temper, and a Temper also gives a ration.",
    go = { act = 1, place = "rest", loadout = { relics = { "urn" } } } },
  { id = "s22-ember", from = "CP4", title = "Heart Ember",
    look = "With an Epic worn and the Ember held, the rest site offers Atiesh or the Shroud. Does the text fit its card?",
    go = { act = 2, place = "rest", loadout = { ember = true, gear = { weapon = { base = "wand", q = 4 }, armor = { base = "garb", q = 4 },
      trinket = { base = "mirror", q = 1 } } } } },
  { id = "s22-atiesh", from = "CP4", title = "Atiesh",
    look = "Blink, then Frostbolt: free, no Move, and two bolts. If the first kills, the second flies to the nearest enemy in reach.",
    lab = { act = 2, enemies = { "brute", "swarmer", "swarmer" }, loadout = { gear = { weapon = { base = "atiesh", q = 5 } } } } },
  { id = "s22-shroud", from = "CP4", title = "Shroud of the Last Guardian",
    look = "You start at 10 HP. Take the first Brute's hit: you stand at 1 HP, the second Brute doesn't act, and it's your turn.",
    lab = { act = 1, enemies = { "brute", "brute" }, me = false, them = true, loadout = { gear = { armor = { base = "shroud", q = 5 } }, hp = 10 } } },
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
