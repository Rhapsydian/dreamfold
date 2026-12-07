-- Curated creature types per biome and archetype (DESIGN.md §5.2, §5.3), for the AssetProbe (M0).
-- Each entry names creature model folders (creature/<folder>/...). build_candidates.lua resolves
-- them to real display IDs through Forever's CreatureDisplayInfo and CreatureModelData tables
-- (wago.tools, branch wowf), taking up to PER_MODEL displays (skins) per model.
-- Archetypes: brute, skirmisher, caster, swarmer, warden, echo.

return {
  PER_MODEL = 3,
  groups = {
    -- Vault of Echoes: Karazhan's ruined halls and libraries.
    { biome = "vault", archetype = "brute",      models = { "fleshgolem", "gargoyle" } },
    { biome = "vault", archetype = "skirmisher", models = { "darkhound", "worgen" } },
    { biome = "vault", archetype = "caster",     models = { "skeletonmage", "necromancer", "lich" } },
    { biome = "vault", archetype = "swarmer",    models = { "rat", "cockroach", "skeletonnaked" } },
    { biome = "vault", archetype = "warden",     models = { "shade", "wight" } },
    { biome = "vault", archetype = "echo",       models = { "ghost", "banshee" } },

    -- Verdant Hush: peaceful Emerald Dream glades.
    { biome = "verdant", archetype = "brute",      models = { "ent", "direfurbolg" } },
    { biome = "verdant", archetype = "skirmisher", models = { "cat", "stag" } },
    { biome = "verdant", archetype = "caster",     models = { "dryad", "keeperofthegrove" } },
    { biome = "verdant", archetype = "swarmer",    models = { "wisp", "firefly", "lasher" } },
    { biome = "verdant", archetype = "warden",     models = { "ancientprotector", "ancientofwar" } },
    { biome = "verdant", archetype = "echo",       models = { "faeriedragon", "owlghost_green" } },

    -- Mana Rift: fractured arcane space.
    { biome = "mana", archetype = "brute",      models = { "arcanegolem", "manafiend" } },
    { biome = "mana", archetype = "skirmisher", models = { "manawurm", "manawurm2" } },
    { biome = "mana", archetype = "caster",     models = { "flyingbook", "manafiend2" } },
    { biome = "mana", archetype = "swarmer",    models = { "lessermanafiend", "arcaneanomaly" } },
    { biome = "mana", archetype = "warden",     models = { "golemstone" } },
    { biome = "mana", archetype = "echo",       models = { "arcanevoidwraith" } },

    -- Nightmare Bloom: dream corruption.
    { biome = "nightmare", archetype = "brute",      models = { "felbeast", "nightmare" } },
    { biome = "nightmare", archetype = "skirmisher", models = { "satyr", "felhound" } },
    { biome = "nightmare", archetype = "caster",     models = { "dreadlord", "imp" } },
    { biome = "nightmare", archetype = "swarmer",    models = { "larva", "felbat" } },
    { biome = "nightmare", archetype = "warden",     models = { "infernal", "doomguard" } },
    { biome = "nightmare", archetype = "echo",       models = { "shade", "fogcreature" } },

    -- Story: dream-echoes of canon figures (DESIGN.md §3.2).
    { biome = "story", archetype = "echo", models = { "medivh" } },
  },
}
