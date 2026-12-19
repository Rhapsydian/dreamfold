-- Arms Warrior (docs/design/specs/arms-warrior.md, D200-D202, D210): the starting kit's structure.
-- Numbers live in Data/Balance.lua under the same ids. Field meanings are in FrostMage.lua; Arms adds:
--   delivery "melee"   one adjacent enemy (range 1), struck where it stands. An Echo copies it as a
--                      walk-up melee hit (D220)
--            "charge"  the caster rushes to the free tile beside an enemy 2-5 tiles away and hits it for a flat amount (Combat)
--   lit      usable only once a kill has readied it, through your next turn (Overpower, D224)
--   opening  usable only on turn 1 before your first Action, once per act (Battle Shout, D221)
--   effects  "shout": your hits deal more for the rest of the fight

local ADDON, ns = ...

ns.Specs = ns.Specs or {}

ns.Specs.arms = {
  id = "arms",
  abilities = { "strike", "mortalstrike", "overpower", "charge" }, -- bar order (keys 1-4)
  opening = "battleshout", -- the perk between fights (D210), used as the fight opens (D221)
  control = {}, -- no slow, root or stun in the kit; Hamstring (T2) brings a slow
  resource = "rage",
  click = { ability = "strike", walk = true }, -- walk up and Strike (D222)
  passives = { "victoryrush" }, -- built in, always on: shown first in the Gear strip and at the bar's end (D225)
  gear = { weapon = { "axe", "mace", "sword" }, armor = { "breastplate", "hauberk", "brigandine" } },
  startGear = { weapon = "axe", armor = "breastplate" },
  -- The Gate dresses your character in this (D91): Battlegear of Heroism, Dungeon Set 2 (T0.5).
  outfit = { 21994, 21995, 21996, 21997, 21998, 21999, 22000, 22001 },
  talents = {
    { kind = "modify", options = { "rend", "weaponmaster", "improvedoverpower" } },
    { kind = "learn",  options = { "hamstring", "sweepingstrikes", "spearingstrike" } },
    { kind = "modify", options = { "bloodthrill", "tacticalmastery", "improvedcharge" } },
    { kind = "learn",  options = { "execute", "recklessness", "retaliation" } },
    { kind = "modify", options = { "deepwounds", "angermanagement", "deflection" } },
    { kind = "modify", options = { "suddendeath", "headsman", "lastingrecklessness", "recklessabandon", "armsmastery" } },
  },
}

ns.Talents = ns.Talents or {}
local T = ns.Talents
T.rend              = { id = "rend",              tier = 1, star = true,  modifies = { strike = true } }
T.weaponmaster      = { id = "weaponmaster",      tier = 1, star = true,  modifies = { mortalstrike = true, strike = true } }
T.improvedoverpower = { id = "improvedoverpower", tier = 1, star = false } -- quest talent: the mastery track (M6)
T.hamstring         = { id = "hamstring",         tier = 2, star = true,  learns = "hamstring" }
T.sweepingstrikes   = { id = "sweepingstrikes",   tier = 2, star = true,  learns = "sweepingstrikes" }
T.spearingstrike    = { id = "spearingstrike",    tier = 2, star = false } -- unlockable (M6)
T.bloodthrill       = { id = "bloodthrill",       tier = 3, star = true }
T.tacticalmastery   = { id = "tacticalmastery",   tier = 3, star = true, trinket = true }
T.improvedcharge    = { id = "improvedcharge",    tier = 3, star = false } -- unlockable (M6)

T.execute           = { id = "execute",           tier = 4, star = true, learns = "execute" }
T.recklessness      = { id = "recklessness",      tier = 4, star = true, learns = "recklessness" }
T.retaliation       = { id = "retaliation",       tier = 4, star = false } -- unlockable (M6)
T.deepwounds        = { id = "deepwounds",        tier = 5, star = true }
T.angermanagement   = { id = "angermanagement",   tier = 5, star = true }
T.deflection        = { id = "deflection",        tier = 5, star = false } -- unlockable (M6)
T.suddendeath       = { id = "suddendeath",       tier = 6, star = true, needs = "execute" }
T.headsman          = { id = "headsman",          tier = 6, star = true, needs = "execute" }
T.lastingrecklessness = { id = "lastingrecklessness", tier = 6, star = true, needs = "recklessness" }
T.recklessabandon   = { id = "recklessabandon",   tier = 6, star = true, needs = "recklessness" }
T.armsmastery       = { id = "armsmastery",       tier = 6, star = true }

ns.Abilities = ns.Abilities or {}
local A = ns.Abilities

A.strike       = { id = "strike",       slot = "action",  target = "enemy", delivery = "melee",  effects = { "damage" } }
A.mortalstrike = { id = "mortalstrike", slot = "action",  target = "enemy", delivery = "melee",  effects = { "damage" } }
A.overpower    = { id = "overpower",    slot = "instant", target = "enemy", delivery = "melee",  lit = true, effects = { "damage" } }
A.charge       = { id = "charge",       slot = "instant", target = "enemy", delivery = "charge", effects = {} }
A.hamstring    = { id = "hamstring",    slot = "action",  target = "enemy", delivery = "melee",  effects = { "damage", "hamstring" } }
A.sweepingstrikes = { id = "sweepingstrikes", slot = "instant", target = "self", delivery = "self", effects = { "sweep" } }
-- Its numbers have `below` (only on an enemy under that share of its HP) and `perRage` (spends all your Rage).
A.execute      = { id = "execute",      slot = "action",  target = "enemy", delivery = "melee",  effects = { "damage" } }
A.recklessness = { id = "recklessness", slot = "instant", target = "self",  delivery = "self",   noCopy = true, effects = { "reckless" } }
A.battleshout  = { id = "battleshout",  slot = "free",    target = "self",  delivery = "self",   opening = true, effects = { "shout" } }
