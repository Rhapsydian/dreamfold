-- Gear and Reveries (session 13, D136-D142). Their numbers live in Data/Balance.lua
-- (economy, reveries); names and text in Data/Strings.lua.
--
-- An item in a run is plain data: { base = "staff", q = 1 } (q: the quality step, Balance
-- economy.quality). Bases differ only in look and name in M4; dormant Epic effects are M5.

local ADDON, ns = ...

ns.Items = {
  slots = { "weapon", "armor" },
  bases = {
    staff  = { slot = "weapon", icon = "item.staff" },
    wand   = { slot = "weapon", icon = "item.wand" },
    dagger = { slot = "weapon", icon = "item.dagger" },
    robe   = { slot = "armor",  icon = "item.robe" },
    vestments = { slot = "armor", icon = "item.vestments" },
    garb   = { slot = "armor",  icon = "item.garb" },
  },
  -- Base ids per slot, in a fixed order (seeded rolls pick from these lists, never pairs()).
  bySlot = { weapon = { "staff", "wand", "dagger" }, armor = { "robe", "vestments", "garb" } },
  -- What every hero starts the run in: white, so +0 (D136).
  start = { weapon = "staff", armor = "robe" },
}

-- Reveries: run passives (progression.md). D141: spec-neutral. Each hooks only generic data:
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
