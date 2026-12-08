-- Keyboard capture (§10.2, D66). M1 only has the release side: override bindings are
-- set while the window has focus (from M2) and must ALWAYS be released when it hides,
-- when combat starts, or when the add-on hits an error, so the player never loses
-- their movement keys.
--
-- Errors: instead of replacing the global error handler (which other add-ons rely on),
-- M2's key handlers run through Input.Safe, which releases bindings if they throw.

local ADDON, ns = ...

local Input = {}
ns.Input = Input

Input.owner = CreateFrame("Frame", "DreamfoldBindingOwner", UIParent)
Input.active = false

-- Called by the grid once it takes keys (M2). Kept here so acquire and release live together.
function Input.Acquire()
  if InCombatLockdown() then return end
  Input.active = true
end

-- Bindings can't change during combat lockdown. PLAYER_REGEN_DISABLED fires just before
-- lockdown starts, which is why auto-pause releases on that event.
function Input.Release()
  if InCombatLockdown() then return end
  ClearOverrideBindings(Input.owner)
  Input.active = false
end

-- Runs fn(...); if it errors, release the keys first, then re-raise the error.
function Input.Safe(fn, ...)
  local ok, err = pcall(fn, ...)
  if not ok then
    pcall(Input.Release)
    error(err, 0)
  end
end
