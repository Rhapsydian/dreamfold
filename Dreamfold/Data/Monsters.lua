-- Monster types (docs/design/enemies.md). Numbers live in Data/Balance.lua (monsters.<id>).
--   archetype  drives Game/AI.lua: "melee" closes and hits; "caster" marks a tile and bolts it

local ADDON, ns = ...

ns.Monsters = {
  brute   = { id = "brute",   archetype = "melee" },
  caster  = { id = "caster",  archetype = "caster" },
  swarmer = { id = "swarmer", archetype = "melee" },
  skirmisher = { id = "skirmisher", archetype = "melee" }, -- melee with a retreat leg (Balance)
  warden  = { id = "warden",  archetype = "melee", guard = true }, -- guards (Game/AI.lua planWarden)
  echo    = { id = "echo",    archetype = "caster", mimic = true }, -- copies your last Action (planEcho)
}

-- Group compositions for path fights (combat.md: normal fights hold 2-3 enemies; Swarmers
-- come in packs). A room uses at most as many as it has spots (MapGen gives 2-4).
ns.Encounters = {
  normal = {
    { "brute", "caster" },
    { "brute", "swarmer", "swarmer" },
    { "caster", "swarmer", "swarmer" },
    { "brute", "caster", "swarmer" },
    { "swarmer", "swarmer", "swarmer" },
    { "skirmisher", "caster" },
    { "skirmisher", "brute" },
    { "skirmisher", "swarmer", "swarmer" },
    { "warden", "caster" },
    { "warden", "caster", "swarmer" },
    { "warden", "skirmisher" },
    { "echo", "brute" },
    { "echo", "swarmer", "swarmer" },
    { "echo", "skirmisher" },
  },
}
