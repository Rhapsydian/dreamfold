-- Resolves registry keys (Data/Assets.lua) to something a texture can show.
-- Lazy: a key is checked the first time it's asked for, then cached for the session.
-- A candidate that doesn't exist is skipped and logged; /dreamfold assets lists the misses.
--
-- The existence check is the one M0 proved works in Forever: set the texture by path and
-- read GetTextureFileID(). SetTexture's return value and IsObjectLoaded() can't be trusted.

local ADDON, ns = ...

local Assets = {}
ns.Assets = Assets

Assets.MEDIA = "Interface\\AddOns\\" .. ADDON .. "\\Media\\Textures\\"

local cache = {}
Assets.misses = {}   -- { key = ..., candidate = ... } in the order they happened

-- An item's or a spell's icon file ID ("item:279981", "spell:1270648"), asked of the client
-- (session 16), or nil.
-- An item the client doesn't have can come back as the red question mark instead of nothing.
local QUESTION_MARK = 134400
local function itemIcon(candidate)
  local kind, n = candidate:match("^(%a+):(%d+)$")
  local id = tonumber(n or "")
  if not id then return nil end
  local get
  if kind == "item" then get = (C_Item and C_Item.GetItemIconByID) or GetItemIcon
  elseif kind == "spell" then get = (C_Spell and C_Spell.GetSpellTexture) or GetSpellTexture end
  local icon = get and get(id)
  if icon == 0 or icon == QUESTION_MARK then return nil end
  return icon
end
local function isLookup(candidate)
  return candidate:sub(1, 5) == "item:" or candidate:sub(1, 6) == "spell:"
end

-- Turns "@Name" into the bundled file's path and "item:<id>" / "spell:<id>" into that icon;
-- anything else is returned as is.
function Assets.Expand(candidate)
  if type(candidate) == "string" and candidate:sub(1, 1) == "@" then
    return Assets.MEDIA .. candidate:sub(2) .. ".tga"
  end
  if type(candidate) == "string" and isLookup(candidate) then
    return itemIcon(candidate) or Assets.Expand("@Fallback")
  end
  return candidate
end

local probe -- one hidden texture reused for every check
function Assets.Exists(candidate)
  if type(candidate) == "number" then return true end            -- trusted file ID
  if candidate:sub(1, 1) == "@" then return true end              -- shipped with the add-on
  if isLookup(candidate) then return itemIcon(candidate) ~= nil end
  if not probe then
    local holder = CreateFrame("Frame")
    holder:Hide()
    probe = holder:CreateTexture()
  end
  probe:SetTexture(nil)
  probe:SetTexture(candidate)
  local id = probe:GetTextureFileID()
  return id ~= nil and id ~= 0
end

local function miss(key, candidate)
  table.insert(Assets.misses, { key = key, candidate = candidate })
end

-- Returns the path or file ID for `key`, always something drawable.
function Assets.Get(key)
  local hit = cache[key]
  if hit ~= nil then return hit end

  local chain = ns.AssetData[key]
  local result
  if not chain then
    miss(key, "(no such key)")
    result = Assets.Expand("@Fallback")
  else
    for _, candidate in ipairs(chain) do
      if Assets.Exists(candidate) then
        result = Assets.Expand(candidate)
        break
      end
      miss(key, candidate)
    end
    result = result or Assets.Expand("@Fallback")
  end
  cache[key] = result
  return result
end

-- Convenience: tex:SetTexture through the registry.
function Assets.SetTexture(tex, key)
  tex:SetTexture(Assets.Get(key))
end

-- For tests and for /reload-free experiments.
function Assets.ClearCache()
  cache = {}
  Assets.misses = {}
end

ns.commands.assets = function()
  if #Assets.misses == 0 then
    ns.Print(ns.L.assetsNoMisses)
    return
  end
  ns.Print(ns.L.assetsMisses:format(#Assets.misses))
  for _, m in ipairs(Assets.misses) do
    ns.Print(("  %s  ->  %s"):format(m.key, tostring(m.candidate)))
  end
end
