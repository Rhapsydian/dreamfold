-- Gear and Reveries (session 13, D136-D142). Their numbers live in Data/Balance.lua
-- (economy, reveries); names and text in Data/Strings.lua.
--
-- An item in a run is plain data: { base = "staff", q = 1 } (q: the quality step, Balance
-- economy.quality). Each base has one effect, dormant until Epic (D203); its numbers are
-- Balance.items[base]. Which bases a spec finds is on the spec (Data/Specs, `gear`; D209).
--
--   effect  the fight rule the hero carries once it's awake (Economy.HeroMods, Combat)
--   ranged  Arctic Reach's "staff or wand"

local ADDON, ns = ...

ns.Items = {
  slots = { "weapon", "armor" },
  bases = {
    staff  = { slot = "weapon", icon = "item.staff",  effect = "freeSpell", ranged = true },
    wand   = { slot = "weapon", icon = "item.wand",   effect = "killMana",  ranged = true },
    dagger = { slot = "weapon", icon = "item.dagger", effect = "near" },
    robe   = { slot = "armor",  icon = "item.robe",   effect = "startShield" },
    vestments = { slot = "armor", icon = "item.vestments", effect = "firstMove" },
    garb   = { slot = "armor",  icon = "item.garb",   effect = "lowShield" },
  },
}

-- Reveries: run passives (progression.md). One may name who it's for, and is then offered to no
-- one else (D199, D209): `resource` (any spec with it: "mana") or `spec`. The rest are
-- spec-neutral (D141) and hook only generic data:
--   hp        max HP (State.MaxHp)            gold   fight gold (State, EndFight)
--   ration    ration heals (State.RationHeal) fight  a fight rule the hero unit carries (Combat)
-- The list is in a fixed order for seeded picks.
ns.Reveries = {
  order = { "mantle", "purse", "appetite", "frayed", "quickened", "opening", "bloom" },
  mantle    = { rarity = "common",   hook = "hp",     icon = "reverie.mantle" },
  purse     = { rarity = "common",   hook = "gold",   icon = "reverie.purse" },
  appetite  = { rarity = "common",   hook = "ration", icon = "reverie.appetite" },
  frayed    = { rarity = "common",   hook = "fight",  icon = "reverie.frayed" },
  quickened = { rarity = "uncommon", hook = "fight",  icon = "reverie.quickened" },
  opening   = { rarity = "uncommon", hook = "fight",  icon = "reverie.opening" },
  bloom     = { rarity = "rare",     hook = "fight",  icon = "reverie.bloom" },
}
