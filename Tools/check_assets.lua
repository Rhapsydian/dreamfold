-- Checks every candidate in Dreamfold/Data/Assets.lua against the verified M0 inventory
-- (Tools/AssetInventory.lua), offline, so a typo never needs a client restart to find (D10).
-- Run from the repository root:  Tools\lua\lua5.1.exe Tools\check_assets.lua
--
-- Rules:
--   * keys look like "word.word[.word...]" (lowercase letters, digits, dots)
--   * a path candidate must be in the inventory (case-insensitive, as WoW is)
--   * a file-ID candidate must be in the inventory, or in SEEN below
--   * an "@Name" candidate must exist as Dreamfold/Media/Textures/Name.tga
--   * an "item:<id>" or "spell:<id>" candidate (its icon, asked of the client at run time) must be
--     followed by a checked candidate; an item must be in the client's tables, when Tools/listfile has them
--   * every chain ends with an "@" bundled file, so it can never come up empty
--   * every creature display in ns.CreatureData is one M0 verified as a usable portrait
-- Exits 1 if anything fails.
--
-- Tests load this file with "as-module" to get check() without running it.

local function fileExists(path)
  local f = io.open(path, "rb")
  if f then f:close() return true end
  return false
end

local function normPath(p) return (p:gsub("/", "\\"):lower()) end

-- Icons the probe missed, seen in the client's macro window (the ID is in WTF's macros-cache.txt).
local SEEN = {
  [458224] = true, -- an hourglass (session 22)
}

-- Which item IDs this client knows, from its tables (Tools/listfile, not in git), or nil without them.
-- Either table will do: old gear can have an appearance and no ItemSparse row (10211, Elegant Boots).
local function clientItems()
  local items = {}
  for name, pattern in pairs({ ItemSparse = "^(%d+),", ItemModifiedAppearance = "^%d+,(%d+)," }) do
    local f = io.open("Tools/listfile/" .. name .. ".csv", "rb")
    if not f then return nil end
    for line in f:lines() do
      local id = line:match(pattern)
      if id then items[tonumber(id)] = true end
    end
    f:close()
  end
  return items
end

-- data: the AssetData table; inventory: DreamfoldAssetInventory; exists(path) -> bool.
-- Returns a sorted list of problem strings (empty when everything passes).
local function check(data, inventory, exists)
  exists = exists or fileExists
  local paths, ids = {}, {}
  local items
  for _, section in ipairs({ "icons", "frames", "tiles", "indoorTiles" }) do
    for _, e in ipairs(inventory[section] or {}) do
      ids[e.id] = true
      if e.path then paths[normPath(e.path)] = true end
    end
  end

  local problems = {}
  local function bad(key, msg) table.insert(problems, key .. ": " .. msg) end

  for key, chain in pairs(data) do
    if type(key) ~= "string" or not key:match("^[a-z0-9]+%.[a-z0-9.]+$") or key:match("%.%.") or key:match("%.$") then
      bad(tostring(key), "key must be lowercase words joined by dots")
    end
    if type(chain) ~= "table" or #chain == 0 then
      bad(key, "empty chain")
    else
      for i, c in ipairs(chain) do
        if type(c) == "number" then
          if not ids[c] and not SEEN[c] then bad(key, ("candidate %d: file ID %d not in the inventory"):format(i, c)) end
        elseif type(c) == "string" and (c:match("^item:%d+$") or c:match("^spell:%d+$")) then
          if i == #chain then bad(key, ("candidate %d: an item icon can't end a chain"):format(i)) end
          local item = tonumber(c:match("^item:(%d+)$"))
          if item and items == nil then items = clientItems() or false end
          if item and items and not items[item] then bad(key, ("candidate %d: this client has no item %d"):format(i, item)) end
        elseif type(c) == "string" and c:sub(1, 1) == "@" then
          local file = "Dreamfold/Media/Textures/" .. c:sub(2) .. ".tga"
          if not exists(file) then bad(key, ("candidate %d: bundled file %s is missing"):format(i, file)) end
        elseif type(c) == "string" then
          if not paths[normPath(c)] then bad(key, ("candidate %d: path not in the inventory: %s"):format(i, c)) end
        else
          bad(key, ("candidate %d: must be a path, a file ID, \"item:<id>\" or \"@Name\""):format(i))
        end
      end
      local last = chain[#chain]
      if not (type(last) == "string" and last:sub(1, 1) == "@") then
        bad(key, "chain must end with a bundled \"@\" file")
      end
    end
  end
  table.sort(problems)
  return problems
end

-- Creature display chains: every ID must be a display M0 verified as a usable portrait.
local function checkCreatures(creatures, inventory)
  local ok = {}
  for _, d in ipairs(inventory.displays or {}) do
    if d.portrait then ok[d.id] = true end
  end
  local problems = {}
  for key, list in pairs(creatures or {}) do
    if not key:match("^creature%.[a-zA-Z0-9.]+$") then
      table.insert(problems, key .. ": creature keys start with \"creature.\"")
    end
    if type(list) ~= "table" or #list == 0 then table.insert(problems, key .. ": empty list") end
    for i, id in ipairs(list) do
      if not ok[id] then
        table.insert(problems, ("%s: display %s is not a verified portrait"):format(key, tostring(id)))
      end
    end
  end
  table.sort(problems)
  return problems
end

if ... == "as-module" then return check, checkCreatures end

-- Script mode --------------------------------------------------------------
dofile("Tools/AssetInventory.lua")
local ns = {}
assert(loadfile("Dreamfold/Data/Assets.lua"))("Dreamfold", ns)

local count = 0
for _ in pairs(ns.AssetData) do count = count + 1 end

local problems = check(ns.AssetData, DreamfoldAssetInventory)
for _, p in ipairs(checkCreatures(ns.CreatureData, DreamfoldAssetInventory)) do table.insert(problems, p) end
for _ in pairs(ns.CreatureData or {}) do count = count + 1 end
for _, p in ipairs(problems) do print("FAIL " .. p) end
print(("%d keys checked, %d problem(s)"):format(count, #problems))
os.exit(#problems == 0 and 0 or 1)
