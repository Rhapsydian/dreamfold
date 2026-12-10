-- Frost Mage (docs/design/specs/frost-mage.md): the starting kit's structure.
-- Numbers (cost, range, damage, cooldown) live in Data/Balance.lua under the same ids.
--
-- Ability fields:
--   slot    "action" | "instant"                        (combat.md, D73)
--   target  "enemy"  a living enemy in range and line of sight
--           "self"   no target (Frost Nova hits everything adjacent)
--           "tile"   an empty, passable tile in range and line of sight (Blink)

local ADDON, ns = ...

ns.Specs = ns.Specs or {}

ns.Specs.frost = {
  id = "frost",
  abilities = { "frostbolt", "icelance", "frostnova", "blink" }, -- bar order (keys 1-4)
  control = { slow = true, root = true }, -- the kinds it has (Data/Monsters.lua, D125)
  freezes = true, -- its root is Frozen, built up with Chill: the UI shows Chill thresholds
}

ns.Abilities = ns.Abilities or {}
local A = ns.Abilities

A.frostbolt = { id = "frostbolt", slot = "action",  target = "enemy", frost = true }
A.icelance  = { id = "icelance",  slot = "action",  target = "enemy", frost = true }
A.frostnova = { id = "frostnova", slot = "action",  target = "self",  frost = true }
A.blink     = { id = "blink",     slot = "instant", target = "tile" }
