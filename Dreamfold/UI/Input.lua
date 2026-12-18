-- Keyboard capture (§10.2, D66). Override bindings are set while the game window is shown
-- and ALWAYS released when it hides, when combat starts, or when a key handler errors,
-- so the player never loses their movement keys.
--
-- Each bound key "clicks" a hidden button of ours (SetOverrideBindingClick), the standard
-- way for an add-on to own a key. Movement buttons repeat while held.
--
-- Errors: instead of replacing the global error handler (which other add-ons rely on),
-- key handlers run through Input.Safe, which releases bindings if they throw.

local ADDON, ns = ...

local Input = {}
ns.Input = Input

Input.owner = CreateFrame("Frame", "DreamfoldBindingOwner", UIParent)
Input.active = false

-- Arrows and the numpad (diagonals on 7/9/1/3), D49's 8 directions.
Input.MOVE_KEYS = {
  UP = { 0, -1 }, DOWN = { 0, 1 }, LEFT = { -1, 0 }, RIGHT = { 1, 0 },
  NUMPAD8 = { 0, -1 }, NUMPAD2 = { 0, 1 }, NUMPAD4 = { -1, 0 }, NUMPAD6 = { 1, 0 },
  NUMPAD7 = { -1, -1 }, NUMPAD9 = { 1, -1 }, NUMPAD1 = { -1, 1 }, NUMPAD3 = { 1, 1 },
}
Input.REPEAT_DELAY, Input.REPEAT_RATE = 0.25, 0.1 -- seconds before repeating, then between steps

Input.onMove = nil -- function(dx, dy), set by UI/Explore.lua

-- Fight keys (§10.2, D66): pressed once, no repeat. Backspace undo isn't in D66's map yet.
Input.ACTION_KEYS = {
  SPACE = "endTurn", PERIOD = "endTurn", BACKSPACE = "undo",
  ["1"] = "ability1", ["2"] = "ability2", ["3"] = "ability3", ["4"] = "ability4", ["5"] = "ability5", ["6"] = "ability6",
  TAB = "cycle", B = "gear", T = "trinket", S = "opening",
}
Input.onAction = nil -- function(action), set by UI/Fight.lua

-- Runs fn(...); if it errors, release the keys first, then re-raise the error.
function Input.Safe(fn, ...)
  local ok, err = pcall(fn, ...)
  if not ok then
    pcall(Input.Release)
    error(err, 0)
  end
end

local held -- the key currently repeating
local repeatTimer

local function stopRepeat()
  held = nil
  if repeatTimer then repeatTimer:Cancel(); repeatTimer = nil end
end
Input.StopRepeat = stopRepeat

local function move(dir)
  if Input.onMove then Input.Safe(Input.onMove, dir[1], dir[2]) end
end

local buttons = {}
local function buttonFor(key, dir)
  local b = buttons[key]
  if not b then
    b = CreateFrame("Button", "DreamfoldKey_" .. key, Input.owner)
    b:RegisterForClicks("AnyDown", "AnyUp")
    b:SetScript("OnClick", function(_, _, down)
      if down then
        stopRepeat()
        held = key
        move(dir)
        -- After a short delay, keep stepping while the key is held.
        repeatTimer = C_Timer.NewTimer(Input.REPEAT_DELAY, function()
          if held ~= key then return end
          repeatTimer = C_Timer.NewTicker(Input.REPEAT_RATE, function()
            if held == key then move(dir) else stopRepeat() end
          end)
        end)
      elseif held == key then
        stopRepeat()
      end
    end)
    buttons[key] = b
  end
  return b
end

local function actionButton(key, action)
  local b = buttons[key]
  if not b then
    b = CreateFrame("Button", "DreamfoldKey_" .. key, Input.owner)
    -- Binding clicks arrive on key down; a Button only listens for LeftButtonUp unless
    -- told otherwise, so without this the key does nothing (the first CP1 build's bug).
    b:RegisterForClicks("AnyDown")
    b:SetScript("OnClick", function(_, _, down)
      if down == false then return end
      if Input.onAction then Input.Safe(Input.onAction, action) end
    end)
    buttons[key] = b
  end
  return b
end

function Input.Acquire()
  if InCombatLockdown() or Input.active then return end
  for key, dir in pairs(Input.MOVE_KEYS) do
    SetOverrideBindingClick(Input.owner, true, key, buttonFor(key, dir):GetName())
  end
  for key, action in pairs(Input.ACTION_KEYS) do
    SetOverrideBindingClick(Input.owner, true, key, actionButton(key, action):GetName())
  end
  Input.active = true
end

-- Bindings can't change during combat lockdown. PLAYER_REGEN_DISABLED fires just before
-- lockdown starts, which is why auto-pause releases on that event.
function Input.Release()
  stopRepeat()
  if InCombatLockdown() then return end
  ClearOverrideBindings(Input.owner)
  Input.active = false
end
