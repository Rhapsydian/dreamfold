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
  { id = "s25-storm-look", from = "S25", title = "Blizzard: snow inside a white line",
    look = "Restart the game first (new art). Cast Blizzard near yourself: its tiles show falling snow in a white outline, also on your own token's tile. End your turn: it stays up through the enemies' turn. Can you still mix it up with your Move area?",
    lab = { act = 3, spec = "frost", enemies = { "brute", "swarmer", "swarmer" }, me = true, them = true, loadout = { talents = { "iceshards", "icebarrier", "fingersoffrost", "blizzard", "brainfreeze" } } } },
  { id = "s25-drift-look", from = "S25", title = "Moving Storm on the new look",
    look = "The dashed outline is where it would drift. During the enemies' turn the storm stays, moves as your turn begins, then strikes. Is it clear now?",
    lab = { act = 3, spec = "frost", enemies = { "brute", "swarmer", "archer" }, me = true, them = true, loadout = { talents = { "iceshards", "icebarrier", "fingersoffrost", "blizzard", "brainfreeze", "movingstorm" } } } },
  { id = "s25-shatter-line", from = "S25", title = "Ice Lance's tooltip adds up its Shatter",
    look = "Hover Ice Lance: a grey line gives the Shatter's damage and its parts, Arctic Mastery and Dream-Rime among them. A Shatter on a Frozen enemy does that much.",
    lab = { act = 3, spec = "frost", enemies = { "brute", "warden" }, me = true, them = true, loadout = { talents = { "iceshards", "icebarrier", "fingersoffrost", "icyveins", "dreamrime", "arcticmastery" }, reveries = { "opening", "bloom", "sleeper" } } } },
  { id = "s25-wave-roll", from = "S25", title = "Act 3's Heart: the shockwave rolls outward",
    look = "Press Next phase twice in the Fight lab tab, ending your turn each time. When the shockwave goes off, the flash runs from the Heart to the wall, and the hit lands as it gets there. Is the pace right?",
    lab = { act = 3, spec = "frost", enemies = { "heartBrute" }, me = true, them = true } },
  { id = "s25-bare-hands", from = "S25", title = "Coming back after a loss without your own weapon",
    look = "Lose the fight: end your turn until you fall. As you drop out of the portal, your hands should be empty. Try both specs if you can.",
    lab = { act = 1, spec = "arms", enemies = { "brute", "brute" }, them = true, loadout = { hp = 1 } } },
  { id = "s25-bar-size", from = "S25", title = "Full-size buttons with Battle Shout",
    look = "At the smallest window, turn 1: six abilities, the trinket and Battle Shout keep their size, closer together. Nothing touches End Turn.",
    lab = { act = 3, spec = "arms", enemies = { "brute" }, me = true, them = true,
            loadout = { talents = { "rend", "hamstring", "bloodthrill", "execute" }, gear = { trinket = { base = "wardingcharm", q = 1 } } } } },
  { id = "s25-armor-line", from = "S25", title = "Melee armor only when it matters",
    look = "Hover Strike: the line says 2 less on elites, with no word of bosses. In a normal fight, or between fights, it isn't there.",
    lab = { act = 1, spec = "arms", enemies = { "necromancer" }, me = true, them = true } },
  { id = "s25-borders", from = "S25", title = "Panel borders at any window size",
    look = "Drag the window to a few sizes: each panel keeps its thin border on all four sides. If a side still goes missing, note which panel.",
    go = { place = "rest", spec = "frost" } },
  { id = "s25-discard", from = "S25", title = "Throwing an item away asks first",
    look = "Your bag has a Mace. Right-click it here: a box asks before it's gone. Beside a vendor's counter, right-click sells at once instead, with no box, and the log says so.",
    go = { place = "rest", spec = "arms", loadout = { bag = { { base = "mace", q = 1 } } } } },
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
