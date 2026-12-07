-- Candidate rules for the AssetProbe (M0).
-- Each rule selects listfile entries by a Lua pattern on the lowercased path.
-- maxId keeps a rule to Classic-era file IDs: Classic files were numbered
-- before later expansions, so IDs above these ceilings are newer art.
-- exclude drops companion maps (_s = specular, _h = height) that aren't ground art.

local TILE_EXCLUDE = { "_s%.blp$", "_h%.blp$" }

return {
  -- Every Classic-era icon (Ability_Ambush 132089 .. Trade_Tailoring 136249).
  { kind = "texture", category = "icon", pattern = "^interface/icons/[^/]+%.blp$", maxId = 139999 },

  -- Ground textures per biome (DESIGN.md §5.2). Mana Rift is always custom art.
  { kind = "texture", category = "tile", biome = "vault",     pattern = "^tileset/deadwind pass/[^/]+%.blp$", exclude = TILE_EXCLUDE },
  { kind = "texture", category = "tile", biome = "vault",     pattern = "^tileset/duskwood/[^/]+%.blp$",      exclude = TILE_EXCLUDE },
  { kind = "texture", category = "tile", biome = "verdant",   pattern = "^tileset/moonglade/[^/]+%.blp$",     exclude = TILE_EXCLUDE },
  { kind = "texture", category = "tile", biome = "verdant",   pattern = "^tileset/ashenvale/[^/]+%.blp$",     exclude = TILE_EXCLUDE },
  { kind = "texture", category = "tile", biome = "verdant",   pattern = "^tileset/emeralddream/[^/]+%.blp$",  exclude = TILE_EXCLUDE },
  { kind = "texture", category = "tile", biome = "nightmare", pattern = "^tileset/felwood/[^/]+%.blp$",       exclude = TILE_EXCLUDE },

  -- Classic UI frame art (dialog borders, parchment, buttons, portraits rings).
  { kind = "texture", category = "frame", pattern = "^interface/dialogframe/[^/]+%.blp$",        maxId = 139999 },
  { kind = "texture", category = "frame", pattern = "^interface/tooltips/[^/]+%.blp$",           maxId = 139999 },
  { kind = "texture", category = "frame", pattern = "^interface/buttons/[^/]+%.blp$",            maxId = 139999 },
  { kind = "texture", category = "frame", pattern = "^interface/questframe/[^/]+%.blp$",         maxId = 139999 },
  { kind = "texture", category = "frame", pattern = "^interface/paperdollinfoframe/[^/]+%.blp$", maxId = 139999 },
  { kind = "texture", category = "frame", pattern = "^interface/characterframe/[^/]+%.blp$",     maxId = 139999 },
  { kind = "texture", category = "frame", pattern = "^interface/targetingframe/[^/]+%.blp$",     maxId = 139999 },
  { kind = "texture", category = "frame", pattern = "^interface/spellbook/[^/]+%.blp$",          maxId = 139999 },
  { kind = "texture", category = "frame", pattern = "^interface/moneyframe/[^/]+%.blp$",         maxId = 139999 },
  { kind = "texture", category = "frame", pattern = "^interface/common/[^/]+%.blp$",             maxId = 139999 },
  { kind = "texture", category = "frame", pattern = "^interface/minimap/[^/]+%.blp$",            maxId = 139999 },

  -- Classic-era sounds (sound files were numbered below ~570000 when converted to IDs).
  { kind = "sound", category = "sound_ui",     pattern = "^sound/interface/.+%.ogg$",    maxId = 569999 },
  { kind = "sound", category = "sound_spell",  pattern = "^sound/spells/.+%.ogg$",       maxId = 569999 },
  { kind = "sound", category = "sound_weapon", pattern = "^sound/item/weapons/.+%.ogg$", maxId = 569999 },
}
