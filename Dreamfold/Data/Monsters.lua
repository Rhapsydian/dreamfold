-- Monster types (docs/design/enemies.md). Numbers live in Data/Balance.lua (monsters.<id>).
--   archetype  drives Game/AI.lua: "melee" closes and hits; "caster" marks a tile and bolts it

local ADDON, ns = ...

ns.Monsters = {
  brute   = { id = "brute",   archetype = "melee" },
  caster  = { id = "caster",  archetype = "caster" },
  swarmer = { id = "swarmer", archetype = "melee" },
}
