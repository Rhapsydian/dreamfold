-- The end-of-run summary (session 14, F&F 1): how the run went and a one-line copy box testers
-- paste into a bug report. Since session 15 it slides in at the Gate once you've woken (D66,
-- UI/Gate.lua). The last summary is kept in DreamfoldDB, so the Gate's Summary button and
-- `/dreamfold summary` reopen it after a /reload.
--
--   ┌──────────────────────────── You fell ─────────────────────────────┐
--   │                 You emerge from the Slumbering Gate.               │
--   │  Frost Mage · seed 1765432109 · Dreamfold 0.2.0-ff1                │
--   │  Fell on floor 2, fight 2, round 4                                 │
--   │  Talents / Gear / Reveries / Gold and rations                      │
--   │  [ Dreamfold 0.2.0-ff1 | frost | seed ... | fell F2 fight2 R4 ...] │
--   │       Click the box, then Ctrl+C to copy it for a bug report.      │
--   │                [ Enter the fold ]      [ Close ]                   │
--   └────────────────────────────────────────────────────────────────────┘

local ADDON, ns = ...
local L = ns.L
local UI = ns.UI

local Summary = {}
ns.Summary = Summary

local function version()
  local get = (C_AddOns and C_AddOns.GetAddOnMetadata) or GetAddOnMetadata
  local v = get and get(ADDON or "Dreamfold", "Version")
  return type(v) == "string" and v or "dev"
end

local function list(t, sep)
  return #t > 0 and table.concat(t, sep or ", ") or L.summaryNone
end

-- Where the run ended: shown and copied forms.
local function ending(run, outcome)
  if outcome == "won" then
    local acts = run.act or 1
    return L.summaryWon:format(acts, run.bossRounds or 0, run.hp or 0, ns.State.MaxHp(run)),
      ("won A%d R%d hp%d/%d"):format(acts, run.bossRounds or 0, run.hp or 0, ns.State.MaxHp(run))
  end
  local e = run.endedAt or {}
  local act, floor, round = e.act or run.act or 1, e.floor or run.floorIndex or 1, e.round or 0
  if e.where == "boss" then
    return L.summaryFellBoss:format(act, e.phase or 1, round), ("fell A%d boss P%d R%d"):format(act, e.phase or 1, round)
  elseif e.where == "side" then
    local what = e.kind == "elite" and L.summaryElite or L.summarySideFight
    return L.summaryFellSide:format(act, floor, what, round),
      ("fell A%dF%d %s R%d"):format(act, floor, e.kind == "elite" and "elite" or "side", round)
  end
  return L.summaryFellPath:format(act, floor, e.path or 1, round),
    ("fell A%dF%d fight%d R%d"):format(act, floor, e.path or 1, round)
end

-- The summary of a finished run: { outcome, title, lines (shown), copy (one plain line) }.
function Summary.Build(run, outcome)
  local G = ns.Gear
  local spec = run.spec or "frost"
  local shownEnd, copyEnd = ending(run, outcome)
  local talents, talentIds = {}, {}
  for tier = 1, 6 do
    local id = run.talents and run.talents[tier]
    if id then
      talents[#talents + 1] = L.talentNames[id] or id
      talentIds[#talentIds + 1] = id
    end
  end
  local gear, gearIds = {}, {}
  for _, slot in ipairs(ns.Items.worn) do
    local item = run.gear and run.gear[slot]
    if item then
      gear[#gear + 1] = L.summaryItem:format(G.ItemName(item), G.Grade(item))
      gearIds[#gearIds + 1] = item.base .. ":" .. item.q
    end
  end
  local revs, revIds = {}, {}
  for _, id in ipairs(run.reveries or {}) do
    revs[#revs + 1] = G.ReverieName(id)
    revIds[#revIds + 1] = id
  end
  local relics = {}
  for _, id in ipairs(run.relics or {}) do relics[#relics + 1] = L.relicNames[id] end
  local cap = ns.Balance.run.ration.cap
  local rations = #(run.rations or {})
  local lines = {
    L.summaryHead:format(L.specNames[spec] or spec, tostring(run.seed), version()),
    shownEnd,
    L.summaryTalents:format(list(talents)),
    L.summaryGear:format(list(gear)),
    L.summaryReveries:format(list(revs)),
    L.summaryPurse:format(run.gold or 0, rations, cap),
  }
  if #relics > 0 then table.insert(lines, #lines, L.summaryRelics:format(list(relics))) end
  local copy = table.concat({
    "Dreamfold " .. version(), spec, "seed " .. tostring(run.seed), copyEnd,
    "talents " .. (#talentIds > 0 and table.concat(talentIds, ",") or "-"),
    "gear " .. (#gearIds > 0 and table.concat(gearIds, ",") or "-"),
    "reveries " .. (#revIds > 0 and table.concat(revIds, ",") or "-"),
    "relics " .. (#relics > 0 and table.concat(run.relics, ",") or "-") .. (run.ember and "+ember" or ""),
    ("gold %d"):format(run.gold or 0), ("rations %d/%d"):format(rations, cap),
  }, " | ")
  return {
    outcome = outcome,
    title = outcome == "won" and L.summaryTitleWon or L.summaryTitleFell,
    lines = lines,
    copy = copy,
  }
end

---------------------------------------------------------------------------
-- The panel
---------------------------------------------------------------------------

local function button(parent, name, text)
  local b = CreateFrame("Button", name, parent, "UIPanelButtonTemplate")
  b:SetSize(150, 26)
  b:SetText(text)
  return b
end

function Summary.Build_UI()
  if Summary.panel or not UI.blocks then return end
  local p = CreateFrame("Frame", "DreamfoldSummary", UI.blocks.top, "BackdropTemplate")
  p:SetSize(540, 300)
  p:SetPoint("CENTER", UI.blocks.grid, "CENTER", 0, 10)
  if p.SetFrameLevel and UI.blocks.top.GetFrameLevel then
    p:SetFrameLevel(UI.blocks.top:GetFrameLevel() + 20) -- above the Gate and the grid
  end
  UI.Skin(p, "panel", 0.97)
  p:EnableMouse(true)
  p.title = p:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
  p.title:SetPoint("TOP", 0, -12)
  p.sub = p:CreateFontString(nil, "OVERLAY", "GameFontDisable")
  p.sub:SetPoint("TOP", p.title, "BOTTOM", 0, -4)
  p.sub:SetText(L.summaryPlaceholder)
  p.body = p:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
  p.body:SetPoint("TOPLEFT", 24, -58)
  p.body:SetWidth(492)
  p.body:SetJustifyH("LEFT")
  if p.body.SetSpacing then p.body:SetSpacing(3) end

  local box = CreateFrame("EditBox", "DreamfoldSummaryCopy", p, "InputBoxTemplate")
  box:SetSize(480, 22)
  box:SetPoint("BOTTOM", 0, 66)
  box:SetAutoFocus(false)
  if box.SetFontObject then box:SetFontObject("GameFontHighlightSmall") end
  box:SetScript("OnEditFocusGained", function(self) self:HighlightText() end)
  box:SetScript("OnMouseUp", function(self) self:HighlightText() end)
  box:SetScript("OnEscapePressed", function(self) self:ClearFocus() end)
  box:SetScript("OnEnterPressed", function(self) self:ClearFocus() end)
  -- Read-only: any typing puts the line back.
  box:SetScript("OnTextChanged", function(self, user)
    if user and Summary.shown then self:SetText(Summary.shown.copy); self:HighlightText() end
  end)
  p.copy = box
  p.hint = p:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
  p.hint:SetPoint("TOP", box, "BOTTOM", 0, -4)
  p.hint:SetText(L.summaryCopyHint)

  p.enter = button(p, "DreamfoldSummaryEnter", L.enterFold)
  p.enter:SetPoint("BOTTOMRIGHT", p, "BOTTOM", -8, 14)
  p.enter:SetScript("OnClick", function() ns.Input.Safe(Summary.Dismiss, true) end)
  p.close = button(p, "DreamfoldSummaryClose", L.summaryClose)
  p.close:SetPoint("BOTTOMLEFT", p, "BOTTOM", 8, 14)
  p.close:SetScript("OnClick", function() ns.Input.Safe(Summary.Dismiss, false) end)
  p:Hide()
  Summary.panel = p
end
Summary.SLIDE = 40
Summary.SLIDE_TIME = 0.35

-- Shows a summary (and remembers it as the last one, across /reload).
-- The panel's final place: centred near the top of the Gate when it's up (session 15, the
-- user's ask: clear of your character), else over the grid. dy shifts it (the slide in).
-- Session 16: the user's pick is the spot a run's end showed it at. The old Translation slide
-- came to rest SLIDE px below its 8 px anchor (its re-anchor on finish didn't stick in the
-- client), while the Summary button used the anchor itself; now both use this one spot.
Summary.GATE_TOP = 48 -- px below the Gate's top edge
local function anchor(p, dy)
  p:ClearAllPoints()
  local gate = ns.Gate and ns.Gate.IsShown() and ns.Gate.frame
  if gate then
    p:SetPoint("TOP", gate, "TOP", 0, -Summary.GATE_TOP + (dy or 0))
  else
    p:SetPoint("CENTER", UI.blocks.grid, "CENTER", 0, 10 + (dy or 0))
  end
end

-- slide: rise and fade in (after a wake, session 15) instead of appearing at once.
function Summary.Show(data, save, slide)
  Summary.Build_UI()
  if not Summary.panel or not data then return end
  if save and ns.db then ns.db.lastSummary = data end
  Summary.shown = data
  local p = Summary.panel
  p.title:SetText(data.title)
  p.body:SetText(table.concat(data.lines, "\n"))
  p.copy:SetText(data.copy)
  if p.copy.SetCursorPosition then p.copy:SetCursorPosition(0) end
  p:SetScript("OnUpdate", nil)
  p:SetAlpha(1)
  if slide then
    -- Rise SLIDE px and fade in, by script (session 16), so it ends exactly on its anchor.
    local t = 0
    anchor(p, -Summary.SLIDE)
    p:SetAlpha(0)
    p:SetScript("OnUpdate", function(self, dt)
      t = t + (dt or 0)
      local k = math.min(1, t / Summary.SLIDE_TIME)
      local e = 1 - (1 - k) * (1 - k) -- ease out
      anchor(self, -Summary.SLIDE * (1 - e))
      self:SetAlpha(e)
      if k >= 1 then self:SetScript("OnUpdate", nil) end
    end)
  else
    anchor(p)
  end
  p:Show()
  if ns.Explore.UpdateEnterButton then ns.Explore.UpdateEnterButton() end
end

function Summary.IsShown()
  return Summary.panel ~= nil and Summary.panel:IsShown() == true
end

-- Closes the summary. A won run still on the board ends here; Enter starts a new run.
function Summary.Dismiss(enter)
  if Summary.panel then
    Summary.panel:SetScript("OnUpdate", nil)
    Summary.panel.copy:ClearFocus()
    Summary.panel:Hide()
  end
  Summary.shown = nil
  local g = ns.Explore.GetGame()
  if g and g.run.stage == "won" then ns.Explore.EndWonRun() end
  if enter then
    if ns.Gate and ns.Gate.IsShown() then ns.Gate.Depart() else ns.Explore.StartRun() end
  end
  if ns.Explore.UpdateEnterButton then ns.Explore.UpdateEnterButton() end
end

-- /dreamfold summary: the last finished run's summary again.
ns.commands.summary = function()
  local data = ns.db and ns.db.lastSummary
  if type(data) ~= "table" or type(data.lines) ~= "table" then ns.Print(L.summaryNoneYet) return end
  if not UI.frame or not UI.frame:IsShown() then UI.Show() end
  Summary.Show(data, false)
end
