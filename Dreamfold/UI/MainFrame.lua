-- The main window: Classic dialog frame art through the registry, movable, resizable
-- (the grid pane grows, D75), Esc closes it, size and position saved account-wide.
-- Built lazily the first time it's opened, after saved data has loaded.

local ADDON, ns = ...
local L = ns.L
local UI = ns.UI

local main -- DreamfoldMainFrame

UI.showHooks, UI.hideHooks = {}, {} -- functions run when the window shows or hides

local function settings() return ns.db.settings end

local function saveGeometry()
  local w = ns.db.window
  local point, _, relativePoint, x, y = main:GetPoint(1)
  w.point, w.relativePoint, w.x, w.y = point, relativePoint, x, y
  w.width, w.height = main:GetWidth(), main:GetHeight()
end

-- Applies the minimum size for the current tile size and grows the window if needed.
function UI.ApplyBounds()
  local minW, minH = UI.MinSize(settings().tileSize)
  main:SetResizeBounds(minW, minH)
  if main:GetWidth() < minW or main:GetHeight() < minH then
    main:SetSize(math.max(main:GetWidth(), minW), math.max(main:GetHeight(), minH))
  end
end

local function restoreGeometry()
  local w = ns.db.window
  local minW, minH = UI.MinSize(settings().tileSize)
  main:SetSize(math.max(w.width or 880, minW), math.max(w.height or 600, minH))
  main:ClearAllPoints()
  if w.point then
    main:SetPoint(w.point, UIParent, w.relativePoint or w.point, w.x or 0, w.y or 0)
  else
    main:SetPoint("CENTER")
  end
end

function UI.SetMirror(on)
  settings().mirror = on and true or false
  if main then UI.Layout(main, settings().mirror) end
end

-- Stops walking (so you're saved standing on a tile) and reloads the interface. A note in the
-- saved settings reopens the window once the add-on loads again.
function UI.SaveReload()
  if ns.Explore and ns.Explore.StopWalking then ns.Explore.StopWalking() end
  if ns.db then ns.db.reopen = true end
  ReloadUI()
end

-- Reopens once the world is in: earlier, the player's model isn't ready and the hero's token
-- dresses an empty model (session 15). Half a second more for the model to load.
UI.REOPEN_DELAY = 0.5
ns.On("PLAYER_ENTERING_WORLD", function()
  if not (ns.db and ns.db.reopen) then return end
  ns.db.reopen = nil
  if C_Timer and C_Timer.After then C_Timer.After(UI.REOPEN_DELAY, UI.Show) else UI.Show() end
end)

local function openMenu(owner)
  if MenuUtil and MenuUtil.CreateContextMenu then
    MenuUtil.CreateContextMenu(owner, function(_, root)
      root:CreateTitle(L.title)
      root:CreateCheckbox(L.mirrorLayout,
        function() return settings().mirror end,
        function() UI.SetMirror(not settings().mirror) end)
      root:CreateCheckbox(L.menuHints,
        function() return settings().hints ~= false end,
        function() ns.Hints.SetEnabled(settings().hints == false) end)
      root:CreateButton(L.menuReplay, function() ns.Hints.Reset() end)
      if ns.MinimapButton and ns.MinimapButton.button then -- session 17, D156
        root:CreateCheckbox(L.menuMinimap,
          function() return ns.MinimapButton.IsShown() end,
          function() ns.MinimapButton.SetShown(not ns.MinimapButton.IsShown()) end)
      end
      -- Save & Reload UI (D153): the run is saved as you play; a reload writes it to disk.
      root:CreateButton(L.menuSaveReload, function() UI.SaveReload() end)
      root:CreateDivider()
      root:CreateTitle(L.tileSize)
      for _, size in ipairs(UI.TILE_SIZES) do
        root:CreateRadio(L.tileSizeOption:format(size),
          function() return settings().tileSize == size end,
          function() UI.SetTileSize(size) end)
      end
      root:CreateDivider()
      root:CreateTitle(L.speedTitle)
      for _, s in ipairs(UI.SPEEDS) do
        root:CreateRadio(L.speedNames[s],
          function() return (settings().speed or "normal") == s end,
          function() settings().speed = s end)
      end
    end)
  else
    UI.SetMirror(not settings().mirror) -- no menu API: the cog just toggles mirror
  end
end

-- The cog's menu, also opened by the minimap button's right-click (UI/Minimap.lua).
function UI.OpenMenu(owner) openMenu(owner) end

local function build()
  main = CreateFrame("Frame", "DreamfoldMainFrame", UIParent, "BackdropTemplate")
  main:Hide()
  main:SetFrameStrata("HIGH")
  main:SetToplevel(true)
  main:SetClampedToScreen(true)
  main:SetMovable(true)
  main:SetResizable(true)
  main:EnableMouse(true)
  main:SetBackdrop({
    bgFile = ns.Assets.Get("frame.dialog.bg"),
    edgeFile = ns.Assets.Get("frame.dialog.border"),
    tile = true, tileSize = 32, edgeSize = 32,
    insets = { left = 11, right = 12, top = 12, bottom = 11 },
  })
  table.insert(UISpecialFrames, "DreamfoldMainFrame") -- Esc closes it

  -- Classic header plate with the title, sitting on the top edge.
  local header = main:CreateTexture(nil, "ARTWORK")
  main.header = header
  ns.Assets.SetTexture(header, "frame.dialog.header")
  header:SetSize(320, 64)
  header:SetPoint("TOP", 0, 12)
  local title = main:CreateFontString(nil, "OVERLAY", "GameFontNormal")
  title:SetPoint("TOP", header, "TOP", 0, -14)
  title:SetText(L.title)
  main.titleText = title

  local blocks = UI.BuildPanels(main)
  ns.GridRenderer.Attach(blocks.grid)

  -- Drag by the top strip and the header plate only, so later clicks on the grid never
  -- move the window. The strip's hit area reaches out over the frame border to the very
  -- top and side edges; a handle over the plate covers the part that sticks out above.
  local strip = blocks.strip
  local pad = UI.CHROME.pad
  local function makeDraggable(f)
    f:EnableMouse(true)
    f:RegisterForDrag("LeftButton")
    f:SetScript("OnDragStart", function() main:StartMoving() end)
    f:SetScript("OnDragStop", function() main:StopMovingOrSizing(); saveGeometry() end)
  end
  makeDraggable(strip)
  strip:SetHitRectInsets(-pad, -pad, -pad, 0)

  local handle = CreateFrame("Frame", nil, main)
  handle:SetPoint("TOP", header, "TOP", 0, 0)
  handle:SetSize(240, 40)
  makeDraggable(handle)
  main.handle = handle
  main.makeDraggable = makeDraggable

  -- Close and settings cog on the right of the strip.
  local close = CreateFrame("Button", nil, strip, "UIPanelCloseButton")
  close:SetPoint("RIGHT", -4, 0) -- clear of the frame border
  close:SetScript("OnClick", function() UI.Hide() end)
  main.close = close

  local cog = CreateFrame("Button", nil, strip)
  cog:SetSize(20, 20)
  cog:SetPoint("RIGHT", close, "LEFT", -2, 0)
  cog.icon = cog:CreateTexture(nil, "ARTWORK")
  cog.icon:SetAllPoints()
  ns.Assets.SetTexture(cog.icon, "icon.settings")
  cog:SetHighlightTexture(ns.Assets.Get("fallback.solid"), "ADD")
  cog:GetHighlightTexture():SetAlpha(0.2)
  cog:SetScript("OnClick", openMenu)
  strip.cog = cog -- the Unraveling and the boss bar sit left of it (UI/FightPanels.lua)
  cog:SetScript("OnEnter", function(self)
    GameTooltip:SetOwner(self, "ANCHOR_BOTTOMLEFT")
    GameTooltip:SetText(L.settings)
    GameTooltip:Show()
  end)
  cog:SetScript("OnLeave", function() GameTooltip:Hide() end)

  -- Resize grip, bottom-right corner.
  local grip = CreateFrame("Button", nil, main)
  grip:SetSize(16, 16)
  grip:SetPoint("BOTTOMRIGHT", -6, 6)
  grip:SetFrameLevel(main:GetFrameLevel() + 10)
  grip.tex = grip:CreateTexture(nil, "OVERLAY")
  grip.tex:SetAllPoints()
  ns.Assets.SetTexture(grip.tex, "ui.resize.grip")
  grip:SetScript("OnMouseDown", function() main:StartSizing("BOTTOMRIGHT") end)
  grip:SetScript("OnMouseUp", function() main:StopMovingOrSizing(); saveGeometry() end)

  -- Show/hide hooks: other files add functions to these lists (keys, walking, the run).
  main:SetScript("OnShow", function()
    for _, fn in ipairs(UI.showHooks) do fn() end
  end)
  main:SetScript("OnHide", function()
    for _, fn in ipairs(UI.hideHooks) do fn() end
  end)

  UI.frame = main
  UI.ApplyChrome(settings().chrome or "modern", true)
  restoreGeometry()
  UI.ApplyBounds()
  UI.Layout(main, settings().mirror)
end

---------------------------------------------------------------------------
-- Chrome styles (session 16, a preview to choose from): /dreamfold chrome classic | refined | modern
--   classic: the Classic dialog frame, see-through, panels in gold-edged tooltip borders (M1).
--   refined: the same frame, solid behind, panels quieter (dim edges, solid fills).
--   modern:  Blizzard's current PortraitFrameTemplate (metal NineSlice, title bar, round
--            portrait), panels as dark wells with a flat 1 px edge. The user's pick (session 16).
-- All flat textures: no frame cost to speak of.
---------------------------------------------------------------------------

UI.CHROMES = { "classic", "refined", "modern" }

local function mainBackdrop(solid)
  main:SetBackdrop({
    bgFile = ns.Assets.Get(solid and "fallback.solid" or "frame.dialog.bg"),
    edgeFile = ns.Assets.Get("frame.dialog.border"),
    tile = true, tileSize = 32, edgeSize = 32,
    insets = { left = 11, right = 12, top = 12, bottom = 11 },
  })
  main:SetBackdropColor(solid and 0.03 or 1, solid and 0.03 or 1, solid and 0.045 or 1, 1)
end

-- The modern frame: built once, behind everything else in the window.
local function modernFrame()
  if main._modern ~= nil then return main._modern or nil end
  local okF, f = pcall(CreateFrame, "Frame", "DreamfoldChromeModern", main, "PortraitFrameTemplate")
  if not okF or not f then main._modern = false; return nil end
  f:SetAllPoints(main)
  f:SetFrameLevel(main:GetFrameLevel())
  -- The template's parts are plain fields (rawget: the test stub answers every name).
  local titleBox, portrait, closeB = rawget(f, "TitleContainer"), rawget(f, "PortraitContainer"), rawget(f, "CloseButton")
  if f.SetTitle then f:SetTitle(L.title)
  elseif titleBox and titleBox.TitleText then titleBox.TitleText:SetText(L.title) end
  local icon = ns.Assets.Get("icon.addon")
  if f.SetPortraitToAsset then pcall(f.SetPortraitToAsset, f, icon)
  elseif portrait and portrait.portrait then portrait.portrait:SetTexture(icon) end
  if closeB then closeB:SetScript("OnClick", function() UI.Hide() end) end
  if titleBox then main.makeDraggable(titleBox) end
  main._modern = f
  return f
end

function UI.ApplyChrome(style, quiet)
  if not main then settings().chrome = style; return true end
  local modern = style == "modern" and modernFrame() or nil
  if style == "modern" and not modern then return false end
  settings().chrome = style
  if main._modern then main._modern:SetShown(modern ~= nil) end

  -- The window itself.
  if modern then
    main:SetBackdrop(nil)
  else
    mainBackdrop(style == "refined")
  end
  main.header:SetShown(not modern); main.titleText:SetShown(not modern); main.handle:SetShown(not modern)
  main.close:SetShown(not modern)
  -- The cog takes the close button's place when the frame has its own (modern), and the
  -- location line sits level with the fan-made note and the cog, as no header plate is there.
  local strip = UI.blocks.strip
  strip.cog:ClearAllPoints()
  if modern then strip.cog:SetPoint("RIGHT", strip, "RIGHT", -4, 0)
  else strip.cog:SetPoint("RIGHT", main.close, "LEFT", -2, 0) end
  strip.location:ClearAllPoints()
  -- Centred under the title (session 16). The title is centred on its bar (58 px in from the
  -- left, 24 from the right: 17 px right of the window's middle) and the strip on itself (58 in,
  -- 12 from the right: 23 px right), so the line moves 6 px left to match.
  if modern then strip.location:SetPoint("CENTER", strip, "CENTER", -6, 0)
  else strip.location:SetPoint("BOTTOM", strip, "BOTTOM", 0, 1) end -- below the header plate
  UI.chromeTop = modern and 14 or 0   -- under the title bar
  UI.chromeLeft = modern and 46 or 0  -- clear of the portrait

  -- The panels, cards and bubbles (UI/Panels.lua's skin).
  UI.Reskin()

  if not quiet then
    UI.ApplyBounds()
    UI.Layout(main, settings().mirror)
    if ns.Gate and ns.Gate.Anchor then ns.Gate.Anchor() end
  end
  return true
end

ns.commands.chrome = function(arg)
  arg = arg and arg:lower()
  for _, s in ipairs(UI.CHROMES) do
    if s == arg then
      if UI.ApplyChrome(s) then ns.Print(L.chromeSet:format(s)) else ns.Print(L.chromeMissing:format(s)) end
      return
    end
  end
  ns.Print(L.chromeUsage)
end

---------------------------------------------------------------------------
-- Fade through black (session 16): over the window's inside (below the strip), fade to black,
-- swap what's shown, and fade back. Used between the Gate and a run, both ways. Fast halves
-- it; Instant, or a window that isn't on screen, swaps at once. Clicks are held while it runs.
---------------------------------------------------------------------------

UI.FADE = 0.25 -- seconds each way at Normal speed

local curtain
local function getCurtain()
  if curtain then return curtain end
  local c = CreateFrame("Frame", "DreamfoldCurtain", main)
  c:SetPoint("TOPLEFT", UI.blocks.strip, "BOTTOMLEFT", -UI.chromeLeft, -UI.CHROME.gap)
  c:SetPoint("BOTTOMRIGHT", main, "BOTTOMRIGHT", -UI.CHROME.pad, UI.CHROME.pad)
  c:SetFrameLevel(main:GetFrameLevel() + 60) -- over the Gate and the grid, under the summary
  c.tex = c:CreateTexture(nil, "OVERLAY")
  c.tex:SetAllPoints()
  c.tex:SetColorTexture(0, 0, 0, 1)
  c:Hide()
  curtain = c
  return c
end

-- Runs swap() behind a fade to black and back. A second call while one runs swaps at once
-- and lets the running fade finish.
function UI.FadeThrough(swap)
  local factor = ns.Fight and ns.Fight.SpeedFactor() or 1
  local t = UI.FADE * factor
  if t <= 0 or not main or not main:IsVisible() then swap() return end
  local c = getCurtain()
  c:ClearAllPoints() -- the strip's inset can change with the chrome
  c:SetPoint("TOPLEFT", UI.blocks.strip, "BOTTOMLEFT", -UI.chromeLeft, -UI.CHROME.gap)
  c:SetPoint("BOTTOMRIGHT", main, "BOTTOMRIGHT", -UI.CHROME.pad, UI.CHROME.pad)
  if c._swap then swap() return end
  c._swap, c._time, c._t = swap, t, 0
  c:SetAlpha(0)
  c:EnableMouse(true)
  c:Show()
  c:SetScript("OnUpdate", function(self, dt)
    self._t = self._t + (dt or 0)
    local p = self._t / self._time -- 0..1 to black, then 1..2 back
    if self._swap and p >= 1 then
      local fn = self._swap
      self._swap = false
      fn()
    end
    if p >= 2 then UI.EndFade() return end
    self:SetAlpha(p < 1 and p or 2 - p)
  end)
end

-- Ends a fade now: its swap if still due, then the curtain away. The window hiding mid-fade
-- (Esc, combat) calls it, so a run is never left half-swapped.
function UI.EndFade()
  local c = curtain
  if not c or c._swap == nil then return end
  local fn = c._swap
  c._swap = nil
  c:SetScript("OnUpdate", nil)
  c:EnableMouse(false)
  c:Hide()
  if fn then fn() end
end

function UI.IsFading() return curtain ~= nil and curtain._swap ~= nil end
table.insert(UI.hideHooks, function() UI.EndFade() end)

function UI.Show()
  if not main then build() end
  main:Show()
end

function UI.Hide()
  if main then main:Hide() end
end

function UI.IsShown()
  return main ~= nil and main:IsShown()
end

-- ns.Toggle (the /dreamfold handler) lives in UI/Pause.lua, which refuses it in combat.

UI.TILE_SIZES = { 32, 40, 48 } -- D67

ns.commands.tiles = function(arg)
  local size = tonumber(arg)
  for _, s in ipairs(UI.TILE_SIZES) do
    if s == size then
      UI.SetTileSize(size)
      ns.Print(L.tileSizeSet:format(size))
      return
    end
  end
  ns.Print(L.tileSizeUsage)
end

-- The fight animation speed (D72): /dreamfold speed normal | fast | instant.
UI.SPEEDS = { "normal", "fast", "instant" }
ns.commands.speed = function(arg)
  arg = arg and arg:lower()
  for _, s in ipairs(UI.SPEEDS) do
    if s == arg then
      settings().speed = s
      ns.Print(L.speedSet:format(L.speedNames[s]))
      return
    end
  end
  ns.Print(L.speedUsage)
end

ns.commands.mirror = function()
  UI.SetMirror(not settings().mirror)
  ns.Print(settings().mirror and L.mirrorOn or L.mirrorOff)
end
