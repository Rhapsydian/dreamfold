-- Gear and Reveries (session 13, D136-D142). Their numbers live in Data/Balance.lua
-- (economy, reveries); names and text in Data/Strings.lua.
--
-- An item in a run is plain data: { base = "staff", q = 1 } (q: the quality step, Balance
-- economy.quality). Each base has one effect, dormant until Epic (D203); its numbers are
-- Balance.items[base]. Which bases a spec finds is on the spec (Data/Specs, `gear`; D209).
--
--   effect  the fight rule the hero carries once it's awake (Economy.HeroMods, Combat)
--   longReach  Arctic Reach's extra range (a staff)
--
-- A trinket (D204) is an item too, in the slot "trinket": q = 1 is plain, q = 2 its + version. In a
-- fight it's an ability with the base's own id, below, so targeting, previews and playback treat it
-- as one. Its numbers are Balance.abilities[id], with `plus` laid over them for a +.

local ADDON, ns = ...

ns.Items = {
  slots = { "weapon", "armor" },            -- the two with quality steps, filled from the start
  worn = { "weapon", "armor", "trinket" },  -- every slot; the trinket's may be empty
  trinkets = { "wardingcharm", "hourglass", "mirror", "tidalcharm", "manaruby" }, -- a fixed order, for seeded picks
  bases = {
    staff  = { slot = "weapon", icon = "item.staff",  effect = "freeSpell", longReach = true },
    wand   = { slot = "weapon", icon = "item.wand",   effect = "killMana" },
    dagger = { slot = "weapon", icon = "item.dagger", effect = "near" },
    robe   = { slot = "armor",  icon = "item.robe",   effect = "startShield" },
    vestments = { slot = "armor", icon = "item.vestments", effect = "firstMove" },
    garb   = { slot = "armor",  icon = "item.garb",   effect = "lowShield" },
    -- `resource` or `spec`: who finds it (D209); neither, everyone.
    wardingcharm = { slot = "trinket", icon = "ability.wardingcharm" },
    hourglass    = { slot = "trinket", icon = "ability.hourglass" },
    mirror       = { slot = "trinket", icon = "ability.mirror" },
    tidalcharm   = { slot = "trinket", icon = "ability.tidalcharm" },
    manaruby     = { slot = "trinket", icon = "ability.manaruby", resource = "mana" },
  },
}

-- The trinkets as abilities (fields as in Data/Specs). They take the Instant, and an Echo never
-- copies one. `needs`: it can't be used when it would do nothing. `notBoss`: bosses are no target.
ns.Abilities = ns.Abilities or {}
local A = ns.Abilities
A.wardingcharm = { id = "wardingcharm", slot = "instant", target = "self", trinket = true,
                   delivery = "self", effects = { "shield" } }
A.hourglass    = { id = "hourglass", slot = "instant", target = "self", trinket = true,
                   delivery = "self", effects = { "hasten" }, needs = "cooldown" }
A.mirror       = { id = "mirror", slot = "instant", target = "enemy", trinket = true,
                   delivery = "swap", effects = {}, notBoss = true }
A.tidalcharm   = { id = "tidalcharm", slot = "instant", target = "enemy", trinket = true,
                   delivery = "bolt", effects = { "stun" } }
A.manaruby     = { id = "manaruby", slot = "instant", target = "self", trinket = true,
                   delivery = "self", effects = { "mana" }, needs = "mana" }

-- Reveries: run passives (progression.md). One may name who it's for, and is then offered to no
-- one else (D199, D209): `resource` (any spec with it: "mana") or `spec`. The rest are
-- spec-neutral (D141) and hook only generic data:
--   hp        max HP (State.MaxHp)            gold   fight gold (State, EndFight)
--   ration    ration heals (State.RationHeal) fight  a fight rule the hero unit carries (Combat)
-- The list is in a fixed order for seeded picks.
ns.Reveries = {
  order = { "mantle", "purse", "appetite", "frayed", "quickened", "opening", "bloom",
            "sleeper", "dominoes", "lucid", "clearwater", "motes", "moment" },
  mantle    = { rarity = "common",   hook = "hp",     icon = "reverie.mantle" },
  purse     = { rarity = "common",   hook = "gold",   icon = "reverie.purse" },
  appetite  = { rarity = "common",   hook = "ration", icon = "reverie.appetite" },
  frayed    = { rarity = "common",   hook = "fight",  icon = "reverie.frayed" },
  quickened = { rarity = "uncommon", hook = "fight",  icon = "reverie.quickened" },
  opening   = { rarity = "uncommon", hook = "fight",  icon = "reverie.opening" },
  bloom     = { rarity = "rare",     hook = "fight",  icon = "reverie.bloom" },
  -- Session 22 (D206). `resource` or `spec`: who finds it (D209). readies: what a Shatter makes ready.
  sleeper    = { rarity = "uncommon", hook = "fight", icon = "reverie.sleeper" },
  dominoes   = { rarity = "uncommon", hook = "fight", icon = "reverie.dominoes" },
  lucid      = { rarity = "rare",     hook = "fight", icon = "reverie.lucid" },
  clearwater = { rarity = "common",   hook = "fight", icon = "reverie.clearwater", resource = "mana" },
  motes      = { rarity = "uncommon", hook = "fight", icon = "reverie.motes", resource = "mana" },
  moment     = { rarity = "rare",     hook = "fight", icon = "reverie.moment", spec = "frost", readies = "blink" },
}
