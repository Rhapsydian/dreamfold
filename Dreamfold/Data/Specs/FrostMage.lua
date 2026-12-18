-- Frost Mage (docs/design/specs/frost-mage.md): the starting kit's structure.
-- Numbers (cost, range, damage, cooldown) live in Data/Balance.lua under the same ids.
--
-- Ability fields:
--   slot    "action" | "instant"                        (combat.md, D73)
--   target  "enemy"  a living enemy in range and line of sight
--           "self"   no target (Frost Nova hits everything adjacent)
--           "tile"   an empty, passable tile in range and line of sight (Blink)
--           "ground" a tile in range and line of sight, whoever stands on it (Blizzard)
--           "dir"    one of the 4 tiles orthogonally beside the caster: the aim (Cone of Cold)
--   delivery  how it reaches what it hits (session 12): the engine, the Echo's copies, the grid
--             overlay, playback and the sim bot all work from this, never from the ability id
--           "bolt"  one enemy at range            "area"  a shape of tiles (see shape)
--           "self"  the caster                    "move"  the caster goes to the target tile
--           "storm" 3x3 tiles round the target tile, struck now and as your next phase begins
--   shape   for "area": "around" (the 8 tiles around the caster; no aim) or "cone" (1, then 3,
--           then 3 tiles along a cardinal aim). Combat.SHAPES
--   effects what it does to each unit it hits, in order (Combat.EFFECTS); the numbers are in
--           Balance under the same names: damage (a Frozen enemy Shatters when the ability has
--           a `shatter` multiplier), chill, freeze (Resolve tiers take Chill instead), shield
--   noCopy  an Echo never copies it (Icy Veins, Recklessness)

local ADDON, ns = ...

ns.Specs = ns.Specs or {}

ns.Specs.frost = {
  id = "frost",
  abilities = { "frostbolt", "icelance", "frostnova", "blink" }, -- bar order (keys 1-4)
  control = { slow = true, root = true }, -- the kinds it has (Data/Monsters.lua, D125)
  freezes = true, -- its root is Frozen, built up with Chill: the UI shows Chill thresholds
  click = { ability = "frostbolt", frozen = "icelance" }, -- a plain click on an enemy (Combat.DefaultCommand)
  -- The bases it finds, per slot, in a fixed order (seeded rolls pick from these lists; D209),
  -- and what it starts a run in: white, so +0 (D136).
  gear = { weapon = { "staff", "wand", "dagger" }, armor = { "robe", "vestments", "garb" } },
  startGear = { weapon = "staff", armor = "robe" },
  -- The Gate dresses your character in this (D91, D152): Sorcerer's, Dungeon Set 2 (T0.5).
  outfit = { 22065, 22068, 22069, 22063, 22062, 22066, 22067, 22064 },
  -- Talent tiers (D30, session 12): ids in card order. Only `star` options are offered until
  -- the mastery track exists (M6); unbuilt ones show as locked cards.
  talents = {
    { kind = "modify", options = { "iceshards", "arcticreach", "winterschill" } },
    { kind = "learn",  options = { "coneofcold", "icebarrier", "frostfirebolt" } },
    { kind = "modify", options = { "fingersoffrost", "coldcalculation", "shattersplash" } },
    { kind = "learn",  options = { "icyveins", "blizzard", "coldsnap" } },
    { kind = "modify", options = { "brainfreeze", "dreamrime", "frostbite" } },
    -- The mastery tier: your capstone's two upgrades (needs), then the shared one. Cold Snap's come with it (M6).
    { kind = "modify", options = { "veinsofice", "lastingveins", "deepfreeze", "movingstorm", "arcticmastery" } },
  },
}

-- Talents, by id. modify: the abilities whose numbers it changes (Combat.Stat). learn: the
-- ability it adds to the bar. trinket: it works through your trinket (Combat.TrinketTalents; its card
-- warns when none is worn). needs: a T6 upgrade, offered only with that capstone (State.TalentOptions).
ns.Talents = ns.Talents or {}
local T = ns.Talents
-- splash: a bolt rider (Combat's bolt delivery); its numbers are Balance.talents[id].
T.iceshards     = { id = "iceshards",     tier = 1, star = true,  modifies = { frostbolt = true }, splash = true }
T.arcticreach   = { id = "arcticreach",   tier = 1, star = true,  modifies = { frostbolt = true, icelance = true } }
T.winterschill  = { id = "winterschill",  tier = 1, star = false } -- quest talent: the mastery track (M6)
T.coneofcold    = { id = "coneofcold",    tier = 2, star = true,  learns = "coneofcold" }
T.icebarrier    = { id = "icebarrier",    tier = 2, star = true,  learns = "icebarrier" }
T.frostfirebolt = { id = "frostfirebolt", tier = 2, star = false } -- needs damage over time (later)
T.fingersoffrost  = { id = "fingersoffrost",  tier = 3, star = true }
T.coldcalculation = { id = "coldcalculation", tier = 3, star = true, trinket = true }
T.shattersplash   = { id = "shattersplash",   tier = 3, star = false } -- unlockable (M6)

T.icyveins = { id = "icyveins", tier = 4, star = true, learns = "icyveins" }
T.blizzard = { id = "blizzard", tier = 4, star = true, learns = "blizzard" }
T.coldsnap = { id = "coldsnap", tier = 4, star = false } -- unlockable (M6)
T.brainfreeze = { id = "brainfreeze", tier = 5, star = true }
T.dreamrime   = { id = "dreamrime",   tier = 5, star = true }
T.frostbite   = { id = "frostbite",   tier = 5, star = false } -- unlockable (M6)
T.veinsofice    = { id = "veinsofice",    tier = 6, star = true, needs = "icyveins" }
T.lastingveins  = { id = "lastingveins",  tier = 6, star = true, needs = "icyveins" }
T.deepfreeze    = { id = "deepfreeze",    tier = 6, star = true, needs = "blizzard" }
T.movingstorm   = { id = "movingstorm",   tier = 6, star = true, needs = "blizzard" }
T.arcticmastery = { id = "arcticmastery", tier = 6, star = true }

ns.Abilities = ns.Abilities or {}
local A = ns.Abilities

A.frostbolt  = { id = "frostbolt",  slot = "action",  target = "enemy", frost = true,
                 delivery = "bolt", effects = { "damage", "chill" } }
A.icelance   = { id = "icelance",   slot = "action",  target = "enemy", frost = true,
                 delivery = "bolt", effects = { "damage" } } -- Shatters a Frozen enemy (Balance.shatter)
A.frostnova  = { id = "frostnova",  slot = "action",  target = "self",  frost = true,
                 delivery = "area", shape = "around", effects = { "damage", "freeze" } }
A.blink      = { id = "blink",      slot = "instant", target = "tile",
                 delivery = "move", effects = {} }
A.coneofcold = { id = "coneofcold", slot = "action",  target = "dir",   frost = true,
                 delivery = "area", shape = "cone", effects = { "damage", "chill" } }
A.icebarrier = { id = "icebarrier", slot = "instant", target = "self",
                 delivery = "self", effects = { "shield" } }
-- WoW's Blizzard is channeled; here it's a storm you leave on the ground and walk away from, a
-- deliberate change (D237).
A.blizzard   = { id = "blizzard",   slot = "action",  target = "ground", frost = true,
                 delivery = "storm", effects = { "damage", "chill" } }
A.icyveins   = { id = "icyveins",   slot = "instant", target = "self", noCopy = true,
                 delivery = "self", effects = { "veins" } }
