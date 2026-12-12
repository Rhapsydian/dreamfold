-- Merrow's hints (D71, refined by D150 in session 14): one line the first time each mechanic
-- comes up, once per account. A small bubble from her portrait at the grid's top-left; it
-- closes on its ×, when the next hint replaces it, or 12 s after your next action. Every hint
-- is also logged in her colour, and hints that fire together queue up. Only the × takes clicks.
--
--   ┌────┐╭──────────────────────────────────────╮ [×]
--   │ M  ││ Merrow: Each enemy shows what it will │
--   │109 ││ do next. Read them before you move.   │
--   └────┘╰──────────────────────────────────────╯

local ADDON, ns = ...
local L = ns.L
local UI = ns.UI

local Hints = {}
ns.Hints = Hints

Hints.PORTRAIT = 109   -- Merrow Vale (D91)
Hints.FADE = 12        -- seconds after your next action
Hints.queue = {}

-- The hint ids, in the order D150 lists them.
Hints.IDS = { "intents", "chill", "frozen", "telegraph", "rations", "camp", "unravel", "talent",
              "find", "vendor", "rest", "bossDoor", "pick", "selfCast", "endTurn" }

local function meta() return ns.db and ns.db.meta end

function Hints.Enabled()
  return ns.db ~= nil and ns.db.settings.hints ~= false
end

function Hints.Seen(id)
  local m = meta()
  return m ~= nil and type(m.hintsSeen) == "table" and m.hintsSeen[id] == true
end

---------------------------------------------------------------------------
-- The bubble
---------------------------------------------------------------------------

function Hints.Build()
  if Hints.frame or not UI.blocks then return end
  local f = CreateFrame("Frame", "DreamfoldHint", UI.blocks.grid.overlay, "BackdropTemplate")
  f:SetSize(360, 52)
  f:SetPoint("TOPLEFT", 8, -8)
  if f.SetFrameLevel and UI.blocks.grid.overlay.GetFrameLevel then
    f:SetFrameLevel(UI.blocks.grid.overlay:GetFrameLevel() + 30)
  end
  f:EnableMouse(false) -- clicks fall through to the grid; only the × takes them
  f.portrait = f:CreateTexture(nil, "ARTWORK")
  f.portrait:SetSize(44, 44)
  f.portrait:SetPoint("LEFT", 4, 0)
  f.bubble = CreateFrame("Frame", nil, f, "BackdropTemplate")
  f.bubble:SetPoint("TOPLEFT", f.portrait, "TOPRIGHT", 6, 2)
  f.bubble:SetPoint("BOTTOMRIGHT", -24, 2)
  if f.bubble.SetBackdrop then
    f.bubble:SetBackdrop({
      bgFile = ns.Assets.Get("frame.panel.bg"), edgeFile = ns.Assets.Get("frame.panel.border"),
      tile = true, tileSize = 16, edgeSize = 10, insets = { left = 2, right = 2, top = 2, bottom = 2 },
    })
    f.bubble:SetBackdropColor(0.06, 0.1, 0.08, 0.95)
    f.bubble:SetBackdropBorderColor(0.45, 0.8, 0.55, 0.9)
  end
  f.bubble:EnableMouse(false)
  f.text = f.bubble:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
  f.text:SetPoint("TOPLEFT", 8, -6)
  f.text:SetPoint("BOTTOMRIGHT", -8, 6)
  f.text:SetJustifyH("LEFT")
  f.close = CreateFrame("Button", "DreamfoldHintClose", f, "UIPanelCloseButton")
  f.close:SetSize(22, 22)
  f.close:SetPoint("TOPRIGHT", 0, 0)
  f.close:SetScript("OnClick", function() Hints.Next() end)
  f:Hide()
  Hints.frame = f
end

local function show(id)
  Hints.Build()
  local f = Hints.frame
  if not f then return end
  if Hints.timer then Hints.timer:Cancel(); Hints.timer = nil end
  Hints.current = id
  SetPortraitTextureFromCreatureDisplayID(f.portrait, Hints.PORTRAIT)
  f.text:SetText(L.hintSpeaker .. " " .. (L.hints[id] or id))
  f:Show()
end

-- Closes the current bubble and shows the next queued hint, if any.
function Hints.Next()
  if Hints.timer then Hints.timer:Cancel(); Hints.timer = nil end
  Hints.current = nil
  local id = table.remove(Hints.queue, 1)
  if id then show(id)
  elseif Hints.frame then Hints.frame:Hide() end
end

function Hints.IsShown()
  return Hints.frame ~= nil and Hints.frame:IsShown() == true
end

---------------------------------------------------------------------------
-- Firing
---------------------------------------------------------------------------

-- The first time `id` comes up on this account (and hints are on): mark it seen, log it in
-- Merrow's colour, and show it (or queue it behind the one on screen).
function Hints.Fire(id)
  if not Hints.Enabled() or Hints.Seen(id) then return false end
  local m = meta()
  if not m then return false end
  m.hintsSeen = type(m.hintsSeen) == "table" and m.hintsSeen or {}
  m.hintsSeen[id] = true
  UI.Log(L.hintLog:format(L.hints[id] or id))
  if Hints.current then
    table.insert(Hints.queue, id)
  else
    show(id)
  end
  return true
end

-- Your next action after a hint starts its fade.
function Hints.OnAction()
  if not Hints.current or Hints.timer then return end
  Hints.timer = C_Timer.NewTimer(Hints.FADE, function()
    Hints.timer = nil
    Hints.Next()
  end)
end

-- Replay tutorial: every hint again, and the next run starts on the teaching floor.
function Hints.Reset()
  local m = meta()
  if not m then return end
  m.hintsSeen = {}
  m.tutorialDone = false
  Hints.queue = {}
  Hints.Next()
  UI.Log(L.hintReplay)
end

-- Hints off also clears what's on screen.
function Hints.SetEnabled(on)
  ns.db.settings.hints = on and true or false
  if not on then
    Hints.queue = {}
    Hints.Next()
  end
end
