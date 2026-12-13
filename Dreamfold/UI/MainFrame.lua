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
  ns.Assets.SetTexture(header, "frame.dialog.header")
  header:SetSize(320, 64)
  header:SetPoint("TOP", 0, 12)
  local title = main:CreateFontString(nil, "OVERLAY", "GameFontNormal")
  title:SetPoint("TOP", header, "TOP", 0, -14)
  title:SetText(L.title)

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

  -- Close and settings cog on the right of the strip.
  local close = CreateFrame("Button", nil, strip, "UIPanelCloseButton")
  close:SetPoint("RIGHT", -4, 0) -- clear of the frame border
  close:SetScript("OnClick", function() UI.Hide() end)

  local cog = CreateFrame("Button", nil, strip)
  cog:SetSize(20, 20)
  cog:SetPoint("RIGHT", close, "LEFT", -2, 0)
  cog.icon = cog:CreateTexture(nil, "ARTWORK")
  cog.icon:SetAllPoints()
  ns.Assets.SetTexture(cog.icon, "icon.settings")
  cog:SetHighlightTexture(ns.Assets.Get("fallback.solid"), "ADD")
  cog:GetHighlightTexture():SetAlpha(0.2)
  cog:SetScript("OnClick", openMenu)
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

  restoreGeometry()
  UI.ApplyBounds()
  UI.Layout(main, settings().mirror)
  UI.frame = main
end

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
