-- The dev panel: /dreamfold dev. One page per tab; each file adds its own with ns.AddTab.

local ADDON, ns = ...
local D, Session = ns.game, ns.Session

local Panel = {}
ns.Panel = Panel

local WIDTH, HEIGHT = 460, 424
local REFRESH = 0.5 -- seconds between refreshes while it's open: the run changes as you play

Panel.tabs = {}

-- build(page) fills the page once; update(page), optional, brings it up to date. Returns the tab;
-- its button exists by the time build runs. at: its place in the row (last by default).
function ns.AddTab(label, build, update, at)
  local tab = { label = label, build = build, update = update }
  table.insert(Panel.tabs, at or #Panel.tabs + 1, tab)
  return tab
end

function ns.Label(parent, text, x, y, font)
  local fs = parent:CreateFontString(nil, "OVERLAY", font or "GameFontHighlight")
  fs:SetPoint("TOPLEFT", x, y)
  fs:SetJustifyH("LEFT")
  fs:SetText(text)
  return fs
end

-- A row of buttons where one is chosen: options = { { value, label }, ... }, `per` to a line.
-- row:Set(value) marks the chosen one; a click marks it and calls onPick(value).
function ns.Choices(parent, x, y, width, per, options, onPick)
  local row = { buttons = {} }
  function row:Set(value)
    self.value = value
    for _, b in ipairs(self.buttons) do
      if b.value == value then b:LockHighlight() else b:UnlockHighlight() end
    end
  end
  for i, o in ipairs(options) do
    local b = ns.Button(parent, o[2], width, function()
      row:Set(o[1])
      if onPick then onPick(o[1]) end
    end)
    b.value = o[1]
    b:SetPoint("TOPLEFT", x + ((i - 1) % per) * (width + 4), y - math.floor((i - 1) / per) * 26)
    row.buttons[i] = b
  end
  return row
end

---------------------------------------------------------------------------
-- The frame
---------------------------------------------------------------------------

local function build()
  local f = ns.MakePanel("DreamfoldDevPanel", WIDTH, HEIGHT, "Dreamfold Dev")
  Panel.frame = f
  f:SetClampedToScreen(true)
  local at = ns.db.panel
  f:ClearAllPoints()
  if at then f:SetPoint(at[1], UIParent, at[2], at[3], at[4]) else f:SetPoint("RIGHT", UIParent, "RIGHT", -20, 0) end
  f:SetScript("OnDragStop", function(self)
    self:StopMovingOrSizing()
    local point, _, rel, x, y = self:GetPoint(1)
    ns.db.panel = { point, rel, x, y }
  end)
  f.back = ns.Button(f, "Back to my run", 130, function() Session.Back() Panel.Update() end)
  f.back:SetPoint("BOTTOMRIGHT", -12, 34)
  for i, t in ipairs(Panel.tabs) do
    t.button = ns.Button(f, t.label, 84, function() Panel.Select(i) end)
    t.button:SetPoint("TOPLEFT", 12 + (i - 1) * 88, -38)
    t.page = CreateFrame("Frame", nil, f)
    t.page:SetPoint("TOPLEFT", 12, -72)
    t.page:SetPoint("BOTTOMRIGHT", -12, 62)
    t.build(t.page)
  end
  local since = 0
  f:SetScript("OnUpdate", function(_, dt)
    since = since + (dt or 0)
    if since >= REFRESH then since = 0; Panel.Update() end
  end)
end

function Panel.Select(i)
  Panel.selected = i
  for j, t in ipairs(Panel.tabs) do
    t.page:SetShown(i == j)
    if i == j then t.button:LockHighlight() else t.button:UnlockHighlight() end
  end
  Panel.Update()
end

-- Where the run on the board stands, in one line.
local function where()
  local run = D.runDB.run
  if not run then return "No run: at the Gate." end
  local stage = run.stage == "floor" and "floor " .. run.floorIndex or run.stage
  return ("Act %d, %s%s, HP %d/%d, seed %s"):format(run.act or 1, stage, run.fight and " (fight)" or "",
    run.fight and D.Combat.Hero(run.fight).hp or run.hp, D.State.MaxHp(run), tostring(run.seed))
end

function Panel.Update()
  local f = Panel.frame
  if not f or not f:IsShown() then return end
  local testing = Session.Active()
  f.title:SetText(testing and "Dreamfold Dev  |cffffa040TEST RUN|r" or "Dreamfold Dev")
  f.info:SetText(where())
  f.back:SetEnabled(testing)
  local t = Panel.tabs[Panel.selected]
  if t and t.update then t.update(t.page) end
end

function Panel.Toggle()
  if not Panel.frame then build() end
  if Panel.frame:IsShown() then Panel.frame:Hide() return end
  Panel.frame:Show()
  Panel.Select(Panel.selected or 1)
end

D.commands.dev = function() Panel.Toggle() end

-- Open at a /reload (Save & Reload UI included): it comes back, on the same tab. Not after a
-- logout. A moment after the game's own window, so it lands on top of it. Save & Reload UI reopens
-- that window by itself; after a typed /reload it's done here.
local reloads = CreateFrame("Frame")
reloads:RegisterEvent("PLAYER_LOGOUT")
reloads:RegisterEvent("PLAYER_ENTERING_WORLD")
reloads:SetScript("OnEvent", function(_, event, _, isReload)
  if event == "PLAYER_LOGOUT" then
    ns.db.reopen = Panel.frame and Panel.frame:IsShown() and Panel.selected or nil
    ns.db.reopenGame = ns.db.reopen and D.UI.IsShown() or nil
    return
  end
  local tab, window = ns.db.reopen, ns.db.reopenGame
  ns.db.reopen, ns.db.reopenGame = nil, nil
  if not isReload or not tab then return end
  C_Timer.After(D.UI.REOPEN_DELAY + 0.1, function()
    if window and not D.UI.IsShown() then D.UI.Show() end
    if Panel.frame and Panel.frame:IsShown() then return end
    Panel.selected = Panel.tabs[tab] and tab or 1
    Panel.Toggle()
  end)
end)

---------------------------------------------------------------------------
-- Go to
---------------------------------------------------------------------------

ns.AddTab("Go to", function(page)
  local acts, places = {}, {}
  for n = 1, D.Balance.run.acts do acts[n] = { n, tostring(n) } end
  for i, p in ipairs(ns.PLACES) do places[i] = { p.id, p.label } end
  ns.Label(page, "Act", 0, -5)
  page.act = ns.Choices(page, 50, 0, 40, 6, acts)
  page.act:Set(1)
  ns.Label(page, "Biome: Vault", 210, -5) -- a choice once runs have biomes (B2)
  ns.Label(page, "Place", 0, -41)
  page.place = ns.Choices(page, 50, -36, 96, 3, places)
  page.place:Set("floor1")
  ns.Label(page, "Seed", 0, -103)
  local seed = CreateFrame("EditBox", "DreamfoldDevSeed", page, "InputBoxTemplate")
  page.seed = seed
  seed:SetSize(140, 22)
  seed:SetPoint("TOPLEFT", 56, -98)
  seed:SetAutoFocus(false)
  seed:SetScript("OnEscapePressed", function(self) self:ClearFocus() end)
  seed:SetScript("OnEnterPressed", function(self) self:ClearFocus() page.go:Click() end)
  -- Off: an empty box rolls a fresh seed.
  page.keep = ns.Button(page, "", 120, function()
    page.keeping = not page.keeping
    page.keep:SetText(page.keeping and "Seed: keep" or "Seed: new")
  end)
  page.keep:SetText("Seed: new")
  page.keep:SetPoint("TOPLEFT", 210, -98)
  page.go = ns.Button(page, "Go", 96, function()
    ns.GoTo({ act = page.act.value, place = page.place.value, seed = seed:GetText() or "", keep = page.keeping })
    Panel.Update()
  end)
  page.go:SetPoint("TOPLEFT", 50, -134)
  ns.Label(page, "A seed typed in the box wins over both.", 156, -139, "GameFontDisableSmall")
end)

---------------------------------------------------------------------------
-- Assets: the probe's review screens, and the looks to compare in the game
---------------------------------------------------------------------------

local SCREENS = { "models", "portraits", "tiles", "ground", "tint", "dress", "hub", "gate", "clip", "hide" }
local LOOKS = {
  { "Next goblin", "goblin" }, { "Swap planks", "planks" },
  { "Wake: fell", "wake", "fell" }, { "Wake: won", "wake", "won" },
}

ns.AddTab("Assets", function(page)
  ns.Label(page, "Asset screens (/probe lists the rest)", 0, 0)
  for i, name in ipairs(SCREENS) do
    local b = ns.Button(page, name, 78, function() SlashCmdList.ASSETPROBE(name) end)
    b:SetPoint("TOPLEFT", ((i - 1) % 5) * 82, -20 - math.floor((i - 1) / 5) * 26)
  end
  ns.Label(page, "In the game, until /reload", 0, -84)
  for i, o in ipairs(LOOKS) do
    local b = ns.Button(page, o[1], 98, function() D.commands[o[2]](o[3]) end)
    b:SetPoint("TOPLEFT", (i - 1) * 102, -104)
  end
end)
