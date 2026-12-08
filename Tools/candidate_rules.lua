-- Candidate rules for the AssetProbe (M0).
-- Each rule selects listfile entries by a Lua pattern on the lowercased path.
-- maxId keeps a rule to Classic-era file IDs: Classic files were numbered
-- before later expansions, so IDs above these ceilings are newer art.
-- exclude drops companion maps (_s = specular, _h = height) that aren't ground art.

local TILE_EXCLUDE = { "_s%.blp$", "_h%.blp$" }
-- Round 2 indoor rules keep only file names with one of these words (any match).
-- Every file in floor/ and walls/ says "floor" or "wall", so only material words count.
local FLOOR_WORDS = { "stone", "tile", "marble", "cobble", "slate", "plank" }
local WALL_WORDS  = { "stone", "brick", "marble", "slate" }
-- Round 2 rules carry round = 2; rules without it are round 1 (M0).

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

  -- Round 2 (M0b): ground for the five biomes still marked "probe" (enemies.md).
  -- No Dun Morogh or Searing Gorge tileset folder exists; Ironforge and the Badlands stand in.
  { round = 2, kind = "texture", category = "tile", biome = "frozen",     pattern = "^tileset/winterspring grove/[^/]+%.blp$", exclude = TILE_EXCLUDE },
  { round = 2, kind = "texture", category = "tile", biome = "frozen",     pattern = "^tileset/ironforge/[^/]+%.blp$",          exclude = TILE_EXCLUDE },
  { round = 2, kind = "texture", category = "tile", biome = "ashen",      pattern = "^tileset/burningstepps/[^/]+%.blp$",      exclude = TILE_EXCLUDE },
  { round = 2, kind = "texture", category = "tile", biome = "ashen",      pattern = "^tileset/the badlands/[^/]+%.blp$",       exclude = TILE_EXCLUDE },
  { round = 2, kind = "texture", category = "tile", biome = "drowned",    pattern = "^tileset/swamp of sorrows/[^/]+%.blp$",   exclude = TILE_EXCLUDE },
  { round = 2, kind = "texture", category = "tile", biome = "drowned",    pattern = "^tileset/duskwallow marsh/[^/]+%.blp$",   exclude = TILE_EXCLUDE },
  { round = 2, kind = "texture", category = "tile", biome = "primordial", pattern = "^tileset/ungoro/[^/]+%.blp$",             exclude = TILE_EXCLUDE },
  { round = 2, kind = "texture", category = "tile", biome = "primordial", pattern = "^tileset/emeralddreamcanyon/[^/]+%.blp$", exclude = TILE_EXCLUDE },
  { round = 2, kind = "texture", category = "tile", biome = "blighted",   pattern = "^tileset/plaguelands[^/]*/[^/]+%.blp$",   exclude = TILE_EXCLUDE },

  -- Round 2: indoor floors and walls for the Vault (replacing D78's outdoor set if any pass).
  -- Dungeon (WMO) textures may resolve by path, unlike tilesets, so /probe auto checks them
  -- first and only the survivors reach the eye review. `include` keeps it to likely surfaces.
  { round = 2, kind = "texture", category = "indoor", biome = "vault", pattern = "^dungeons/textures/floor/[^/]+%.blp$",        exclude = TILE_EXCLUDE, include = FLOOR_WORDS, maxId = 199999 },
  { round = 2, kind = "texture", category = "indoor", biome = "vault", pattern = "^dungeons/textures/walls/[^/]+%.blp$",        exclude = TILE_EXCLUDE, include = WALL_WORDS, maxId = 199999 },
  { round = 2, kind = "texture", category = "indoor", biome = "vault", pattern = "^dungeons/textures/brick/[^/]+%.blp$",        exclude = TILE_EXCLUDE, maxId = 199999 },
  { round = 2, kind = "texture", category = "indoor", biome = "vault", pattern = "^dungeons/textures/stormwind/[^/]+%.blp$",    exclude = TILE_EXCLUDE, maxId = 199999 },
  { round = 2, kind = "texture", category = "indoor", biome = "vault", pattern = "^dungeons/textures/dalaran/[^/]+%.blp$",      exclude = TILE_EXCLUDE, maxId = 199999 },
  { round = 2, kind = "texture", category = "indoor", biome = "vault", pattern = "^dungeons/textures/7du_karazhan/[^/]+%.blp$", exclude = TILE_EXCLUDE },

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
