-- Saved data: defaults, schemaVersion and the migration chain (DESIGN.md §11.3).
--
-- DreamfoldDB     account-wide: settings, window geometry, meta progression, run history.
-- DreamfoldRunDB  account-wide (D70): the one in-progress run, or run = nil.
--
-- Each DB has an ordered chain: migrations[n] upgrades a table from version n-1 to n.
-- Version 0 means a table saved before schemaVersion existed. After migrating, missing
-- default keys are filled in; keys we don't know about are always kept.
-- A table from a NEWER add-on version is left untouched and flagged, never downgraded.

local ADDON, ns = ...

local Save = {}
ns.Save = Save

Save.defaults = {
  DreamfoldDB = {
    schemaVersion = 1,
    settings = {
      mirror = false,      -- D55: right column on the left
      tileSize = 40,       -- D67: 32 / 40 / 48
      hints = true,        -- Merrow's hints (D71, D150)
      speed = "normal",    -- fight animation speed: normal / fast / instant (D72)
      chrome = "modern",   -- the window's style: modern (the user's pick, session 16) / refined / classic
    },
    window = {},           -- point, relativePoint, x, y, width, height (UI/MainFrame.lua)
    pausedButton = {},     -- point, relativePoint, x, y
    minimap = { angle = 225, hide = false }, -- the minimap button (UI/Minimap.lua): degrees on the rim, 0 = east
    meta = {               -- Lucidity, unlocks (M6)
      hintsSeen = {},      -- Merrow's hints already shown, by id (D150)
      tutorialDone = false, -- the teaching floor has been played (D71)
    },
    history = {},          -- finished runs (M6)
  },
  DreamfoldRunDB = {
    schemaVersion = 4,
    run = nil,             -- the live run (M4)
  },
}

Save.migrations = {
  DreamfoldDB = {
    [1] = function(db) end,  -- first schema: defaults fill everything in
  },
  DreamfoldRunDB = {
    [1] = function(db) end,
    -- M3: runs carry the spec and HP between fights (D20).
    [2] = function(db)
      local run = db.run
      if type(run) == "table" then
        run.spec = run.spec or "frost"
        run.hp = run.hp or ns.State.MaxHp(run)
      end
    end,
    -- M4 (session 08): rations, Conjure, Camp, the act's stage.
    [3] = function(db)
      if type(db.run) == "table" then ns.State.FillRunDefaults(db.run) end
    end,
    -- M4 (session 13): gold, starting gear, the bag and Reveries (Game/Economy.lua).
    [4] = function(db)
      if type(db.run) == "table" then ns.State.FillRunDefaults(db.run) end
    end,
  },
}

-- Copies default keys that are missing from t (recursively), never overwriting.
local function fillDefaults(t, defaults)
  for k, v in pairs(defaults) do
    if t[k] == nil then
      if type(v) == "table" then
        t[k] = {}
        fillDefaults(t[k], v)
      else
        t[k] = v
      end
    elseif type(v) == "table" and type(t[k]) == "table" then
      fillDefaults(t[k], v)
    end
  end
end
Save.fillDefaults = fillDefaults

-- Brings `db` up to the latest version of `chain`.
-- Returns the table and a status: "fresh", "current", "migrated", "future" or "replaced".
function Save.Upgrade(db, chain, defaults)
  local target = #chain
  local status

  if db == nil then
    db, status = { schemaVersion = 0 }, "fresh"
  elseif type(db) ~= "table" then
    db, status = { schemaVersion = 0 }, "replaced"
  end

  local from = tonumber(db.schemaVersion) or 0
  if from > target then
    return db, "future"
  end
  if not status then
    status = (from == target) and "current" or "migrated"
  end

  for v = from + 1, target do
    chain[v](db)
    db.schemaVersion = v
  end
  fillDefaults(db, defaults)
  db.schemaVersion = target
  return db, status
end

-- Names of DBs written by a newer version. Their saved table is left alone and the
-- session runs on a throwaway copy of the defaults instead, so nothing can overwrite it.
Save.readOnly = {}

local function load(name)
  local db, status = Save.Upgrade(_G[name], Save.migrations[name], Save.defaults[name])
  if status == "future" then
    Save.readOnly[name] = true
    ns.Print(ns.L.saveFromFuture:format(name))
    return (Save.Upgrade(nil, Save.migrations[name], Save.defaults[name]))
  end
  _G[name] = db
  if status == "replaced" then
    ns.Print(ns.L.saveReplaced:format(name))
  end
  return db
end

-- First start-up hook: every other system can rely on ns.db and ns.runDB existing.
table.insert(ns.onLoad, 1, function()
  ns.db = load("DreamfoldDB")
  ns.runDB = load("DreamfoldRunDB")
end)
