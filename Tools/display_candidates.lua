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

    -------------------------------------------------------------------------
    -- Round 2 (M0b). A DRAFT for review; the gallery decides what survives.
    -- Folders with no display in Forever's tables (so not in this client) were swapped
    -- out: frostnymph, firedancer, firesprite, revenantfire, sporebat, fungalgiant,
    -- tempscourgemalenpc, humanmalewizard.
    -------------------------------------------------------------------------
    -- Frozen Reverie: Winterspring and Dun Morogh, remembered.
    { round = 2, biome = "frozen", archetype = "brute",      models = { "yeti", "wendigo" } },
    { round = 2, biome = "frozen", archetype = "skirmisher", models = { "frostsabre", "wolf" } },
    { round = 2, biome = "frozen", archetype = "caster",     models = { "troll", "kobold" } },
    { round = 2, biome = "frozen", archetype = "swarmer",    models = { "owl", "snowman" } },
    { round = 2, biome = "frozen", archetype = "warden",     models = { "mountaingiant", "waterelemental" } },
    { round = 2, biome = "frozen", archetype = "echo",       models = { "airelemental" } },

    -- Ashen Memory: Burning Steppes and Searing Gorge.
    { round = 2, biome = "ashen", archetype = "brute",      models = { "ogre", "thunderlizard" } },
    { round = 2, biome = "ashen", archetype = "skirmisher", models = { "direwolf", "hyena" } },
    { round = 2, biome = "ashen", archetype = "caster",     models = { "imp" } },
    { round = 2, biome = "ashen", archetype = "swarmer",    models = { "basilisk" } },
    { round = 2, biome = "ashen", archetype = "warden",     models = { "elementalearth", "infernal" } },
    { round = 2, biome = "ashen", archetype = "echo",       models = { "fireelemental" } },

    -- Drowned Memory: Swamp of Sorrows and Dustwallow.
    { round = 2, biome = "drowned", archetype = "brute",      models = { "bogbeast", "hydra" } },
    { round = 2, biome = "drowned", archetype = "skirmisher", models = { "crocodile", "murloc" } },
    { round = 2, biome = "drowned", archetype = "caster",     models = { "nagafemale", "nagamale" } },
    { round = 2, biome = "drowned", archetype = "swarmer",    models = { "babycrocodile", "slime" } },
    { round = 2, biome = "drowned", archetype = "warden",     models = { "turtle", "seagiant" } },
    { round = 2, biome = "drowned", archetype = "echo",       models = { "serpent" } },

    -- Primordial Dream: Un'Goro as the Dream remembers it.
    { round = 2, biome = "primordial", archetype = "brute",      models = { "gorilla", "diemetradon" } },
    { round = 2, biome = "primordial", archetype = "skirmisher", models = { "raptor", "pterrordax" } },
    { round = 2, biome = "primordial", archetype = "caster",     models = { "windserpent", "ancientoflore" } },
    { round = 2, biome = "primordial", archetype = "swarmer",    models = { "silithid", "silithidwasp", "tarantula" } },
    { round = 2, biome = "primordial", archetype = "warden",     models = { "mountaingiantcrystal", "stonekeeper" } },
    { round = 2, biome = "primordial", archetype = "echo",       models = { "wisp" } },

    -- Blighted Echo: the Plaguelands.
    { round = 2, biome = "blighted", archetype = "brute",      models = { "fleshbeast", "fleshtitan" } },
    { round = 2, biome = "blighted", archetype = "skirmisher", models = { "ghoul", "darkhound" } },
    { round = 2, biome = "blighted", archetype = "caster",     models = { "lich", "necromancer" } },
    { round = 2, biome = "blighted", archetype = "swarmer",    models = { "zombie", "boneworm", "giantspider" } },
    { round = 2, biome = "blighted", archetype = "warden",     models = { "skeleton", "gargoyle" } },
    { round = 2, biome = "blighted", archetype = "echo",       models = { "banshee" } },

    -- Nightmare Bloom, round 2: creatures of the Nightmare itself (corrupted dragonkin, fungal growth).
    { round = 2, biome = "nightmare", archetype = "brute",   models = { "dragonspawn" } },
    { round = 2, biome = "nightmare", archetype = "swarmer", models = { "dragonwhelp", "lasher" } },

    -- Boss stand-ins: Karazhan's own displays (Moroes 16540, Attumen 16416, Midnight 16040)
    -- are not in Forever's tables, so these are the candidates.
    { round = 2, biome = "story", archetype = "boss:moroes",   models = { "humanmalenoble", "humanmalecaster" } },
    { round = 2, biome = "story", archetype = "boss:attumen",  models = { "mountedknight", "mounteddeathknight" } },
    { round = 2, biome = "story", archetype = "boss:midnight", models = { "horse", "ridinghorse", "undeadhorse" } },
    -- The host: Merrow Vale (hub-and-story.md).
    { round = 2, biome = "story", archetype = "host:merrow",   models = { "humanfemalecaster" } },
  },

  -- Displays pinned by ID, for models that share a folder (creature/Dragon holds the
  -- green dragons) or need a specific skin. Each was checked against Forever's
  -- CreatureDisplayInfo: 15363 -> Taerar.M2; 15364, 15365 -> Lethon.M2 (two skins);
  -- 15366 -> Dragon.M2 (Emeriss's skin).
  pinned = {
    { id = 15366, name = "emeriss", biome = "story", archetype = "boss:emeriss" },
    { id = 15365, name = "lethon",  biome = "story", archetype = "boss:lethon" },
    { id = 15363, name = "taerar",  biome = "story", archetype = "boss:taerar" },
    { id = 15364, name = "ysondre", biome = "story", archetype = "boss:ysondre" },
    -- Somnaris's true form: other green Dragon.M2 skins (Emeriss above is a candidate too).
    { id = 1687,  name = "greendragon", biome = "story", archetype = "host:somnaris" },
    { id = 2717,  name = "greendragon", biome = "story", archetype = "host:somnaris" },
    { id = 8574,  name = "greendragon", biome = "story", archetype = "host:somnaris" },
    { id = 13992, name = "greendragon", biome = "story", archetype = "host:somnaris" },
  },
}
