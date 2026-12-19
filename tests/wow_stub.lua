-- A permissive stand-in for the WoW client API, enough to load the add-on offline.
-- Unknown widget methods are no-ops, so the stub only needs to model what tests check:
-- events, scripts, slash commands, texture-path resolution, combat state and chat output.
--
--   local wow = require("wow_stub")
--   local ns = wow.install()           -- fresh globals
--   wow.loadAddon()                    -- runs every file in Dreamfold.toc, in order
--   wow.fire("ADDON_LOADED", "Dreamfold")

local M = {}

local frames      -- every widget created since install()
M.printed = {}    -- chat lines

-- Widgets -----------------------------------------------------------------
local Widget = {}

local getters = {
  GetWidth = 0, GetHeight = 0, GetLeft = 0, GetTop = 0, GetBottom = 0, GetRight = 0,
  GetScale = 1, GetEffectiveScale = 1, GetAlpha = 1, GetNumPoints = 0, GetFrameLevel = 1,
}

Widget.__index = function(self, key)
  if key:sub(1, 1) == "_" then return nil end -- the stub's own state fields
  if getters[key] ~= nil then
    local v = getters[key]
    return function(w) return rawget(w, "_" .. key) or v end
  end
  return Widget.methods[key] or function() end
end

Widget.methods = {
  SetScript = function(self, what, fn) self._scripts[what] = fn end,
  GetScript = function(self, what) return self._scripts[what] end,
  HookScript = function(self, what, fn)
    local old = self._scripts[what]
    self._scripts[what] = function(...) if old then old(...) end fn(...) end
  end,
  RegisterEvent = function(self, e) self._events[e] = true end,
  UnregisterEvent = function(self, e) self._events[e] = nil end,
  Show = function(self) self._shown = true; local f = self._scripts.OnShow; if f then f(self) end end,
  Hide = function(self) self._shown = false; local f = self._scripts.OnHide; if f then f(self) end end,
  IsShown = function(self) return self._shown end,
  IsVisible = function(self) -- shown, and every parent too (as in WoW)
    if not self._shown then return false end
    return self._parent == nil or self._parent.IsVisible == nil or self._parent:IsVisible()
  end,
  SetShown = function(self, v) if v then self:Show() else self:Hide() end end,
  SetSize = function(self, w, h) self._GetWidth, self._GetHeight = w, h end,
  SetWidth = function(self, w) self._GetWidth = w end,
  SetAlpha = function(self, a) self._GetAlpha = a end,
  SetHeight = function(self, h) self._GetHeight = h end,
  SetText = function(self, t) self._text = t end,
  GetText = function(self) return self._text end,
  SetTextColor = function(self, r, g, b, a) self._textColor = { r, g, b, a } end,
  GetTextColor = function(self) local c = self._textColor or { 1, 1, 1, 1 }; return c[1], c[2], c[3], c[4] or 1 end,
  SetVertexColor = function(self, r, g, b) self._color = { r, g, b } end,
  SetDesaturated = function(self, v) self._desaturated = v end,
  IsDesaturated = function(self) return self._desaturated == true end,
  SetTexture = function(self, path) self._texture = path; return true end,
  GetTextureFileID = function(self)
    local p = self._texture
    if type(p) == "number" then return p end
    if p == nil then return nil end
    return M.textureFileID(p)
  end,
  SetPoint = function(self, ...) self._points = self._points or {}; table.insert(self._points, { ... }) end,
  ClearAllPoints = function(self) self._points = {} end,
  GetPoint = function(self, i)
    local p = self._points and self._points[i or 1]
    if p then return unpack(p) end
  end,
  SetHighlightTexture = function(self) self._highlight = M.newWidget("Texture", nil, self) end,
  GetHighlightTexture = function(self) return self._highlight end,
  GetName = function(self) return self._name end,
  GetParent = function(self) return self._parent end,
  CreateTexture = function(self) return M.newWidget("Texture", nil, self) end,
  CreateFontString = function(self) return M.newWidget("FontString", nil, self) end,
  CreateMaskTexture = function(self) return M.newWidget("MaskTexture", nil, self) end,
  AddMaskTexture = function(self, mask) self._masks = self._masks or {}; table.insert(self._masks, mask) end,
  SetTexCoord = function(self, ...) self._texCoord = { ... } end,
  CreateLine = function(self) return M.newWidget("Line", nil, self) end,
  SetStartPoint = function(self, point, rel, x, y) self._start = { x = x, y = y } end,
  SetEndPoint = function(self, point, rel, x, y) self._end = { x = x, y = y } end,
  CreateAnimationGroup = function(self) return M.newWidget("AnimationGroup", nil, self) end,
  CreateAnimation = function(self) return M.newWidget("Animation", nil, self) end,
  RegisterForClicks = function(self, ...) self._clicks = { ... } end,
  GetRegisteredClicks = function(self) return self._clicks end,
  Click = function(self, button)
    if self._disabled then return end -- like the client: a disabled button ignores clicks
    local f = self._scripts.OnClick; if f then f(self, button or "LeftButton") end
  end,
  SetEnabled = function(self, v) self._disabled = not v end,
  SetMotionScriptsWhileDisabled = function(self, v) self._motionDisabled = v end,
  GetMotionScriptsWhileDisabled = function(self) return self._motionDisabled == true end,
  -- Models (session 15, the Gate): what was loaded, tried on and played
  SetModel = function(self, id) self._model = id end,
  SetUnit = function(self, unit) self._unit = unit; self._tried = {} end,
  Undress = function(self) self._tried = {} end,
  UndressSlot = function(self, slot) self._bared = self._bared or {}; self._bared[slot] = (self._bared[slot] or 0) + 1 end,
  TryOn = function(self, link) self._tried = self._tried or {}; table.insert(self._tried, link) end,
  SetAnimation = function(self, id)
    self._anims = self._anims or {}; table.insert(self._anims, id); self._anim = id
  end,
  IsEnabled = function(self) return not self._disabled end,
  GetCenter = function(self) local c = self._center or { 0, 0 }; return c[1], c[2] end,
}

function M.newWidget(kind, name, parent)
  local w = setmetatable({ _kind = kind, _name = name, _parent = parent, _scripts = {}, _events = {}, _shown = true }, Widget)
  table.insert(frames, w)
  if name then _G[name] = w end
  return w
end

-- Default texture check: every path resolves. Tests override this after install().
local function everyPathExists(path) return 1 end
M.textureFileID = everyPathExists

-- Install -----------------------------------------------------------------
function M.install()
  frames = {}
  M.printed = {}
  M.inCombat = false
  M.timers = {}
  M.textureFileID = everyPathExists

  UIParent = M.newWidget("Frame", "UIParent")
  GameTooltip = M.newWidget("GameTooltip", "GameTooltip")
  GameTooltip._lines = {}
  GameTooltip.AddLine = function(self, text) table.insert(self._lines, text) end
  GameTooltip.ClearLines = function(self) self._lines = {} end
  GameTooltip.SetOwner = function(self) self._lines = {} end
  Minimap = M.newWidget("Frame", "Minimap") -- the minimap button's parent: 140 wide, centred at 1000, 600
  Minimap._GetWidth, Minimap._center = 140, { 1000, 600 }
  AddonCompartmentFrame = nil
  CreateFrame = function(kind, name, parent) return M.newWidget(kind, name, parent) end
  print = function(...)
    local parts = {}
    for i = 1, select("#", ...) do parts[i] = tostring((select(i, ...))) end
    table.insert(M.printed, table.concat(parts, " "))
  end
  SlashCmdList = {}
  UISpecialFrames = {}
  M.shift = false
  IsShiftKeyDown = function() return M.shift end
  InCombatLockdown = function() return M.inCombat end
  GetScreenWidth = function() return 1920 end
  GetScreenHeight = function() return 1080 end
  GetServerTime = function() return 1765100000 end
  GetBuildInfo = function() return "1.60.1", "71309", "Dec 4 2026", 16001 end
  M.bindingsCleared = 0
  ClearOverrideBindings = function()
    if M.inCombat then error("ClearOverrideBindings blocked in combat lockdown") end
    M.bindingsCleared = M.bindingsCleared + 1
    M.bindings = {}
  end
  M.bindings = {} -- key -> button name, while bound
  SetOverrideBinding = function() end
  SetOverrideBindingClick = function(owner, priority, key, buttonName)
    if M.inCombat then error("SetOverrideBindingClick blocked in combat lockdown") end
    M.bindings[key] = buttonName
  end
  hooksecurefunc = function() end
  M.cursor = { 0, 0 }
  GetCursorPosition = function() return M.cursor[1], M.cursor[2] end
  IsAltKeyDown = function() return M.alt end
  M.reloads = 0
  ReloadUI = function() M.reloads = M.reloads + 1 end
  SetPortraitTexture = function(tex, unit) tex._portrait = unit end
  SetPortraitTextureFromCreatureDisplayID = function(tex, id) tex._portrait = id end
  -- Timers don't run on their own: tests advance them with M.tick() / M.flushTimers().
  M.tickers = {}
  local function newHandle(fn, repeating)
    local h = { fn = fn, repeating = repeating, cancelled = false }
    h.Cancel = function(self) self.cancelled = true end
    h.IsCancelled = function(self) return self.cancelled end
    table.insert(M.tickers, h)
    return h
  end
  -- Item icons (session 16: the Assets registry's "item:<id>" candidates): any item has one.
  C_Item = { GetItemIconByID = function(id) return 900000 + id end }
  C_Spell = { GetSpellTexture = function(id) return 800000 + id end }
  C_Timer = {
    After = function(_, fn) table.insert(M.timers, fn) end,
    NewTimer = function(_, fn) return newHandle(fn, false) end,
    NewTicker = function(_, fn) return newHandle(fn, true) end,
  }
  DreamfoldDB, DreamfoldRunDB = nil, nil
  DreamfoldNS, DreamfoldDevDB, AssetProbeDB = nil, nil, nil -- the dev add-on's (loadDevAddon)
  return M
end

-- Fires every live timer and ticker once (one "interval" passes for all of them).
-- One-shot timers are then done; tickers stay live until cancelled.
function M.tick(times)
  for _ = 1, times or 1 do
    local live = {}
    for _, h in ipairs(M.tickers) do if not h.cancelled then live[#live + 1] = h end end
    for _, h in ipairs(live) do
      if not h.cancelled then
        h.fn(h)
        if not h.repeating then h.cancelled = true end
      end
    end
  end
end

-- Runs queued C_Timer callbacks once (enough for "after combat" style delays).
function M.flushTimers()
  local t = M.timers
  M.timers = {}
  for _, fn in ipairs(t) do fn() end
end

-- Like the client, PLAYER_REGEN_DISABLED fires just BEFORE lockdown begins (handlers can
-- still release bindings), and lockdown has ended by the time PLAYER_REGEN_ENABLED fires.
function M.fire(event, ...)
  if event == "PLAYER_REGEN_ENABLED" then M.inCombat = false end
  for _, w in ipairs(frames) do
    if w._events[event] and w._scripts.OnEvent then
      w._scripts.OnEvent(w, event, ...)
    end
  end
  if event == "PLAYER_REGEN_DISABLED" then M.inCombat = true end
end

function M.slash(msg)
  SlashCmdList.DREAMFOLD(msg or "")
end

-- Loads the add-on the way the client does: each TOC file gets (addonName, ns).
-- A table's keys in sorted order: loops that pick "the first" of something (a doorway) then
-- pick the same one under Lua 5.1 and LuaJIT, whose pairs() orders differ.
function M.sortedKeys(t)
  local keys = {}
  for k in pairs(t) do keys[#keys + 1] = k end
  table.sort(keys)
  return keys
end

function M.tocFiles(tocPath)
  local files = {}
  for line in io.lines(tocPath) do
    line = line:gsub("%s+$", "")
    if line ~= "" and not line:match("^#") then
      table.insert(files, (line:gsub("\\", "/")))
    end
  end
  return files
end

function M.loadAddon(root)
  root = root or "Dreamfold"
  local ns = {}
  for _, file in ipairs(M.tocFiles(root .. "/Dreamfold.toc")) do
    local chunk, err = loadfile(root .. "/" .. file)
    if not chunk then error("load " .. file .. ": " .. err, 2) end
    chunk("Dreamfold", ns)
  end
  M.ns = ns
  return ns
end

-- Loads the dev add-on on top (after loadAddon and Dreamfold's ADDON_LOADED), as the client does.
-- Its files are parsed once and run again for each fresh client.
local devChunks
function M.loadDevAddon()
  local root, ns = "Tools/DreamfoldDev", {}
  if not devChunks then
    devChunks = {}
    for i, file in ipairs(M.tocFiles(root .. "/DreamfoldDev.toc")) do
      devChunks[i] = assert(loadfile(root .. "/" .. file))
    end
  end
  strtrim = strtrim or function(s) return (s:gsub("^%s+", ""):gsub("%s+$", "")) end
  for _, chunk in ipairs(devChunks) do chunk("DreamfoldDev", ns) end
  M.fire("ADDON_LOADED", "DreamfoldDev")
  return ns
end

-- Loads single add-on files into a given namespace (for unit tests of one module).
function M.loadFiles(ns, ...)
  for _, file in ipairs({ ... }) do
    local chunk, err = loadfile("Dreamfold/" .. file)
    if not chunk then error("load " .. file .. ": " .. err, 2) end
    chunk("Dreamfold", ns)
  end
  return ns
end

return M
