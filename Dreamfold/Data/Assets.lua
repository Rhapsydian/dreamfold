-- The asset registry (DESIGN.md §2.2, D10). The ONLY place file paths and IDs appear.
--
-- key = { candidate, candidate, ..., "@Bundled" }
--   "Interface\\..."  a client file path, checked at runtime (path -> GetTextureFileID)
--   12345            a client file ID, trusted (ground tiles don't resolve by path; checked by eye in M0)
--   "@Name"          Dreamfold/Media/Textures/Name.tga, shipped with the add-on, always exists
-- The first candidate that exists wins. Every chain ends with a bundled "@" file.
-- Keys are added when the feature that uses them is built; Tools/check_assets.lua
-- checks every candidate against Tools/AssetInventory.lua offline.

local ADDON, ns = ...

ns.AssetData = {
  -- Main window (UI/MainFrame.lua)
  ["frame.dialog.bg"]     = { "Interface\\DialogFrame\\UI-DialogBox-Background", "@Solid" },
  ["frame.dialog.border"] = { "Interface\\DialogFrame\\UI-DialogBox-Border", "@Solid" },
  ["frame.dialog.header"] = { "Interface\\DialogFrame\\UI-DialogBox-Header", "@Solid" },

  -- Inner blocks: YOU, TARGET, map, bars (UI/Panels.lua)
  ["frame.panel.bg"]      = { "Interface\\Tooltips\\UI-Tooltip-Background", "@Solid" },
  ["frame.panel.border"]  = { "Interface\\Tooltips\\UI-Tooltip-Border", "@Solid" },

  -- Window controls (UI/MainFrame.lua)
  ["icon.settings"]       = { "Interface\\ICONS\\INV_Misc_Gear_01", "@Fallback" },
  ["ui.resize.grip"]      = { "@Grip" },

  -- The add-on's own icon (paused button; minimap icon in M9)
  ["icon.addon"]          = { "Interface\\ICONS\\Ability_Druid_Dreamstate", "Interface\\ICONS\\INV_Enchant_DustDream", "@Fallback" },

  -- Vault of Echoes ground (D78: the verified outdoor set until a later probe). File IDs,
  -- because ground tilesets don't resolve by path (M0). Walls are tinted darker in code.
  ["ground.vault.floor"]  = { 187071, "@Solid" },  -- DuskwoodCobblestone
  ["ground.vault.path"]   = { 187072, "@Solid" },  -- DuskwoodCobblestone2 (corridors, doorways)
  ["ground.vault.wall"]   = { 187095, "@Solid" },  -- DuskwoodRockBase

  -- Grid overlays and units (UI/GridRenderer.lua)
  ["grid.soft"]           = { "@GridSoftDark" },   -- the M0 soft dark grid, drawn at 60%
  ["unit.ring"]           = { "@Ring" },

  -- Side-room door icons (D37) and the floor exit
  ["door.fight"]          = { "Interface\\ICONS\\INV_Sword_04", "@Fallback" },
  ["door.elite"]          = { "Interface\\ICONS\\INV_Misc_Bone_HumanSkull_01", "@Fallback" },
  ["door.chest"]          = { "Interface\\ICONS\\INV_Box_02", "@Fallback" },
  ["door.shrine"]         = { "Interface\\ICONS\\Spell_Holy_HolyBolt", "@Fallback" },
  ["door.vendor"]         = { "Interface\\ICONS\\INV_Misc_Coin_02", "@Fallback" },
  ["door.event"]          = { "Interface\\ICONS\\INV_Misc_QuestionMark", "@Fallback" },
  ["floor.exit"]          = { "Interface\\ICONS\\Spell_Shadow_Teleport", "Interface\\ICONS\\Spell_Arcane_Blink", "@Fallback" },

  -- Last resorts, referenced directly by the resolver
  ["fallback.texture"]    = { "@Fallback" },
  ["fallback.solid"]      = { "@Solid" },
}

-- Creature display IDs for grid portraits (D1: SetPortraitTextureFromCreatureDisplayID).
-- Every ID here was verified as a usable portrait in M0; check_assets checks them against
-- the inventory's displays. M2's stub fights draw a mix of Vault creatures.
ns.CreatureData = {
  ["creature.vault.stub"] = { 1061, 7533, 3916, 202, 1245, 16279, 7919, 1141, 7550 },
}
