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

  -- Last resorts, referenced directly by the resolver
  ["fallback.texture"]    = { "@Fallback" },
  ["fallback.solid"]      = { "@Solid" },
}
