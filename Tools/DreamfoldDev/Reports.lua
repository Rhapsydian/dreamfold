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
  { id = "s25-brainfreeze", from = "S25", title = "T5: Brain Freeze",
    look = "Freeze an enemy and Ice Lance it. The icon in YOU lights up, and Frostbolt works again this turn on your Instant, with no Move cost. Is it clear that the button changed slots?",
    lab = { act = 3, spec = "frost", enemies = { "brute", "warden" }, me = true, them = true, loadout = { talents = { "iceshards", "icebarrier", "fingersoffrost", "icyveins", "brainfreeze" } } } },
  { id = "s25-dreamrime", from = "S25", title = "T5: Dream-Rime",
    look = "Hover Ice Lance: the tooltip says what your 3 Reveries add (+6), and a Shatter does that much more.",
    lab = { act = 3, spec = "frost", enemies = { "brute", "warden" }, me = true, them = true, loadout = { talents = { "iceshards", "icebarrier", "fingersoffrost", "icyveins", "dreamrime" }, reveries = { "opening", "bloom", "sleeper" } } } },
  { id = "s25-deepwounds", from = "S25", title = "T5: Deep Wounds beside Rend",
    look = "Strike, then Mortal Strike the same enemy: two bleed icons in TARGET, and both tick as the enemy phase begins. Can you tell them apart?",
    lab = { act = 3, spec = "arms", enemies = { "brute", "warden" }, me = true, them = true, loadout = { talents = { "rend", "hamstring", "bloodthrill", "execute", "deepwounds" } } } },
  { id = "s25-anger", from = "S25", title = "T5: Anger Management",
    look = "With 3 Reveries you start the fight with 3 Rage.",
    lab = { act = 3, spec = "arms", enemies = { "brute" }, me = true, them = true, loadout = { talents = { "rend", "hamstring", "bloodthrill", "execute", "angermanagement" }, reveries = { "opening", "bloom", "sleeper" } } } },
  { id = "s25-veinsofice", from = "S25", title = "T6: Veins of Ice",
    look = "Icy Veins, then Frostbolt and Ice Lance the same enemy: it Shatters for its Chill alone. A plain click on a Chilled enemy casts Ice Lance while Icy Veins is on. Is that what you want?",
    lab = { act = 3, spec = "frost", enemies = { "brute", "warden" }, me = true, them = true, loadout = { talents = { "iceshards", "icebarrier", "fingersoffrost", "icyveins", "dreamrime", "veinsofice" } } } },
  { id = "s25-deepfreeze", from = "S25", title = "T6: Deep Freeze",
    look = "Enemies still in the storm as your turn begins are Frozen. Too strong against a whole group?",
    lab = { act = 3, spec = "frost", enemies = { "brute", "swarmer", "swarmer" }, me = true, them = true, loadout = { talents = { "iceshards", "icebarrier", "fingersoffrost", "blizzard", "brainfreeze", "deepfreeze" } } } },
  { id = "s25-movingstorm", from = "S25", title = "T6: Moving Storm",
    look = "The badge starts at 2. A dashed outline shows where it would drift if enemies stay put, and it moves before each later strike. Does the dashed line read as a plan, not a second storm?",
    lab = { act = 3, spec = "frost", enemies = { "brute", "swarmer", "archer" }, me = true, them = true, loadout = { talents = { "iceshards", "icebarrier", "fingersoffrost", "blizzard", "brainfreeze", "movingstorm" } } } },
  { id = "s25-masteries", from = "S25", title = "T6: Arms Mastery",
    look = "Mortal Strike's tooltip lists +4 Arms Mastery in its breakdown, and the hit matches. Arctic Mastery does the same for Frost's Shatters, in Ice Lance's tooltip.",
    lab = { act = 3, spec = "arms", enemies = { "brute", "warden" }, me = true, them = true, loadout = { talents = { "rend", "hamstring", "bloodthrill", "execute", "deepwounds", "armsmastery" } } } },
  { id = "s25-executeups", from = "S25", title = "T6: Headsman",
    look = "Kill with Execute at high Rage: half of what it spent comes back. With Sudden Death instead, the button lights at 50% HP.",
    lab = { act = 3, spec = "arms", enemies = { "swarmer", "swarmer", "brute" }, me = true, loadout = { talents = { "rend", "hamstring", "bloodthrill", "execute", "deepwounds", "headsman" } } } },
  { id = "s25-abandon", from = "S25", title = "T6: Reckless Abandon",
    look = "With Recklessness on, Mortal Strike costs 2 Rage. Is the burst too much for three turns?",
    lab = { act = 3, spec = "arms", enemies = { "brute", "warden" }, me = true, loadout = { talents = { "rend", "hamstring", "bloodthrill", "recklessness", "deepwounds", "recklessabandon" } } } },
  { id = "s25-yourow", from = "S25", title = "YOU's icons late in a run",
    look = "With five passives and Recklessness on, the icons stay on one line beside your spec's name. A passive that never lights up drops out when it gets crowded.",
    lab = { act = 3, spec = "arms", enemies = { "brute" }, me = true, them = true, loadout = { talents = { "rend", "hamstring", "bloodthrill", "recklessness", "deepwounds", "armsmastery" } } } },
  { id = "s25-t6page", from = "S25", title = "Tier 6 in the Loadout tab follows your capstone",
    look = "In the Loadout tab's Talents page, change tier 4: tier 6 offers that capstone's two upgrades and the shared one, and drops an upgrade that no longer fits. All six tiers are on the page.",
    go = { place = "rest", spec = "frost" } },
  { id = "s25-cards", from = "S25", title = "The pick screen at tiers 4 to 6",
    look = "Act 3, floor 3. If no pick comes up, set tiers 4, 5 and 6 to Ask in play in the Loadout tab: the three picks come one after another. Do the cards read well? Dream-Rime and Anger Management say what they're worth now.",
    go = { act = 3, place = "floor3", spec = "arms" } },
  { id = "s25-bar6", from = "S25", title = "Six abilities, Battle Shout and a trinket on the bar",
    look = "All eight buttons fit beside End Turn on turn 1, a little smaller than usual, and grow back once Battle Shout is gone. Key 6 works. Try the smallest window too.",
    lab = { act = 3, spec = "arms", enemies = { "brute" }, me = true, them = true,
            loadout = { talents = { "rend", "hamstring", "bloodthrill", "execute" }, gear = { trinket = { base = "wardingcharm", q = 1 } } } } },
  { id = "s25-blizzard", from = "S25", title = "T4: placing Blizzard",
    look = "Pick it, move the mouse over the room, click. Is it clear where it can go and which 9 tiles it hits? A blue edge and a badge with the strikes left stay on the ground.",
    lab = { act = 3, spec = "frost", enemies = { "brute", "swarmer", "swarmer" }, me = true, them = true, loadout = { talents = { "iceshards", "icebarrier", "fingersoffrost", "blizzard" } } } },
  { id = "s25-blizzard-later", from = "S25", title = "T4: Blizzard's second strike",
    look = "End your turn with enemies in the storm. It strikes as your next turn begins, before you act: frost flashes on its tiles, and the log says so. Is it easy to miss?",
    lab = { act = 3, spec = "frost", enemies = { "brute", "warden" }, me = true, them = true, loadout = { talents = { "iceshards", "icebarrier", "fingersoffrost", "blizzard" } } } },
  { id = "s25-icyveins", from = "S25", title = "T4: Icy Veins",
    look = "Its icon in YOU counts down 3, 2, 1. While it's on, Frostbolt costs no Move and adds 2 Chill. Do three turns feel worth a once-a-fight button?",
    lab = { act = 3, spec = "frost", enemies = { "brute", "warden" }, me = true, them = true, loadout = { talents = { "iceshards", "icebarrier", "fingersoffrost", "icyveins" } } } },
  { id = "s25-execute", from = "S25", title = "T4: Execute",
    look = "The button is grey until an enemy is below 35% HP. Its tooltip shows the damage at your current Rage. Is it clear that it spends all of it?",
    lab = { act = 3, spec = "arms", enemies = { "brute", "brute" }, me = true, loadout = { talents = { "rend", "hamstring", "bloodthrill", "execute" } } } },
  { id = "s25-reckless", from = "S25", title = "T4: Recklessness",
    look = "Use it beside an enemy: your tooltips go up by half, and the number in the enemy's intent by a quarter, at once. Does the hit you take match its intent?",
    lab = { act = 3, spec = "arms", enemies = { "brute", "warden" }, me = true, loadout = { talents = { "rend", "hamstring", "bloodthrill", "recklessness" } } } },
  { id = "s25-fingers", from = "S25", title = "T3: Fingers of Frost",
    look = "Its icon in YOU counts Chill (1, 2), then lights up: your next Ice Lance Shatters even an enemy that isn't Frozen. A plain click then casts Ice Lance.",
    lab = { act = 2, spec = "frost", enemies = { "brute", "warden" }, me = true, loadout = { talents = { "fingersoffrost" } } } },
  { id = "s25-coldcalc", from = "S25", title = "T3: Cold Calculation",
    look = "Use the charm (T) with enemies within 2 tiles: each gets 1 Chill. Its cooldown reads 1 turn shorter than in the Gear panel's item text.",
    lab = { act = 2, spec = "frost", enemies = { "brute", "swarmer" }, me = true, them = true,
            loadout = { talents = { "coldcalculation" }, gear = { trinket = { base = "wardingcharm", q = 1 } } } } },
  { id = "s25-bloodthrill", from = "S25", title = "T3: Bloodthrill, with Rend",
    look = "Its icon in YOU counts each time you damage an enemy, bleeds too. On the 3rd, Overpower is ready without a kill. Does it come up too often?",
    lab = { act = 2, spec = "arms", enemies = { "brute", "warden" }, me = true, them = true,
            loadout = { talents = { "rend", "bloodthrill" } } } },
  { id = "s25-tactical", from = "S25", title = "T3: Tactical Mastery",
    look = "Use the charm (T): it also gives 3 Rage, and comes back 1 turn sooner.",
    lab = { act = 2, spec = "arms", enemies = { "brute" }, me = true, them = true,
            loadout = { talents = { "tacticalmastery" }, gear = { trinket = { base = "wardingcharm", q = 1 } } } } },
  { id = "s24-brute-charge", from = "S24", title = "Act 3's Heart: hit, then Charge (Frost)",
    look = "It swaps between a hit and a Charge. The Charge's route is orange with one icon on you, and follows you as you move. Beside it, a Charge turn is a plain hit.",
    lab = { act = 3, spec = "frost", enemies = { "heartBrute" }, me = true, them = true } },
  { id = "s24-brute-wave", from = "S24", title = "Act 3's Heart: the shockwave grows",
    look = "In the Fight lab tab, press Next phase twice, ending your turn each time. Shockwaves are marked in red: 1 side, then 2, then 3. One side stays open and the marks don't move.",
    lab = { act = 3, spec = "frost", enemies = { "heartBrute" }, me = true, them = true } },
  { id = "s24-brute-adds", from = "S24", title = "Act 3's Heart: its Caster shields it",
    look = "From phase 2 it calls a Caster and an Archer. Below half HP, the Caster shields the Heart instead of casting bolts. Is it clear that the Caster has to go first?",
    lab = { act = 3, spec = "frost", enemies = { "heartBrute" }, me = true, them = true } },
  { id = "s24-brute-arms", from = "S24", title = "Act 3's Heart as Arms",
    look = "Fight it as Arms. From the second shockwave on, can you find the open side, and does it make you give up hits? Its numbers are a first pass.",
    lab = { act = 3, spec = "arms", enemies = { "heartBrute" }, me = true, them = true } },
  { id = "s23-card-fit", from = "S23", title = "Reverie, talent and relic cards fit their text",
    look = "When a pick offers a long card (Narrow Escape), all three cards grow taller so the text stays inside, and the panel grows with them. Short picks keep the old size.",
    go = { place = "rest", spec = "arms" } },
  { id = "s23-discard-confirm", from = "S23", title = "Throwing an item away asks first",
    look = "Right-click an item in your bag (away from a vendor): a box asks \"Throw away <item>?\". Keep it closes it; Throw away discards it. At a vendor, right-click still sells at once.",
    go = { place = "rest", spec = "arms" } },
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
