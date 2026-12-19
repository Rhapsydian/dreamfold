-- The asset registry (DESIGN.md §2.2, D10). The ONLY place file paths and IDs appear.
--
-- key = { candidate, candidate, ..., "@Bundled" }
--   "Interface\\..."  a client file path, checked at runtime (path -> GetTextureFileID)
--   12345            a client file ID, trusted (ground tiles don't resolve by path; checked by eye in M0)
--   "@Name"          Dreamfold/Media/Textures/Name.tga, shipped with the add-on, always exists
-- The first candidate that exists wins. Every chain ends with a bundled "@" file.
-- Keys are added when the feature that uses them is built; Tools/check_assets.lua
-- checks every candidate against Tools/AssetInventory.lua offline.

local ADDON, ns = ...

ns.AssetData = {
  -- Main window (UI/MainFrame.lua)
  ["frame.dialog.bg"]     = { "Interface\\DialogFrame\\UI-DialogBox-Background", "@Solid" },
  ["frame.dialog.border"] = { "Interface\\DialogFrame\\UI-DialogBox-Border", "@Solid" },
  ["frame.dialog.header"] = { "Interface\\DialogFrame\\UI-DialogBox-Header", "@Solid" },

  -- Inner blocks: YOU, TARGET, map, bars (UI/Panels.lua)
  ["frame.panel.bg"]      = { "Interface\\Tooltips\\UI-Tooltip-Background", "@Solid" },
  ["frame.panel.border"]  = { "Interface\\Tooltips\\UI-Tooltip-Border", "@Solid" },

  -- Window controls (UI/MainFrame.lua)
  ["icon.settings"]       = { "Interface\\ICONS\\INV_Misc_Gear_01", "@Fallback" },
  ["ui.resize.grip"]      = { "@Grip" },

  -- The add-on's own icon (paused button, minimap button, window portrait): Dreamless Waking (Nythus the Dreambound's ability, spell 1270648 in
  -- Forever; the user's pick, session 16), asked of the client
  ["icon.addon"]          = { "spell:1270648", "Interface\\ICONS\\Ability_Druid_Dreamstate", "Interface\\ICONS\\INV_Enchant_DustDream", "@Fallback" },

  -- Vault of Echoes ground (D87: Karazhan indoor textures from the M0b probe; D78 used Duskwood). File IDs,
  -- because ground tilesets don't resolve by path (M0). Walls are tinted darker in code.
  ["ground.vault.floor"]  = { 127725, "@Solid" },  -- BM_KZN_COBBLESTONE01 (Karazhan, M0b; 127730 KZN_STONEFLOOR01 is the patch pick)
  ["ground.vault.path"]   = { 127733, "@Solid" },  -- BM_LDRN_COBBLESTONE01 (corridors, doorways)
  ["ground.vault.wall"]   = { 127818, "@Solid" },  -- JLO_KZN_MARBLEFLR

  -- Grid overlays and units (UI/GridRenderer.lua)
  ["grid.soft"]           = { "@GridSoftDark" },   -- the M0 soft dark grid, drawn at 60%
  ["unit.ring"]           = { "@Ring" },

  -- Side-room door icons (D37) and the floor exit
  ["door.fight"]          = { "Interface\\ICONS\\INV_Sword_04", "@Fallback" },
  ["door.elite"]          = { "Interface\\ICONS\\INV_Misc_Bone_HumanSkull_01", "@Fallback" },
  ["door.chest"]          = { "Interface\\ICONS\\INV_Box_02", "@Fallback" },
  ["door.shrine"]         = { "Interface\\ICONS\\Spell_Holy_HolyBolt", "@Fallback" },
  ["door.vendor"]         = { "Interface\\ICONS\\INV_Misc_Coin_02", "@Fallback" },
  ["door.event"]          = { "Interface\\ICONS\\INV_Misc_QuestionMark", "@Fallback" },
  ["floor.exit"]          = { "Interface\\ICONS\\Spell_Shadow_Teleport", "Interface\\ICONS\\Spell_Arcane_Blink", "@Fallback" },

  -- Fights (UI/Fight.lua, UI/GridRenderer.lua): Frost abilities, intents, tile marks
  ["ability.frostbolt"]   = { "Interface\\ICONS\\Spell_Frost_FrostBolt02", "Interface\\ICONS\\Spell_Frost_Frostbolt", "@Fallback" },
  ["ability.icelance"]    = { "Interface\\ICONS\\Spell_Frost_IceShard", "@Fallback" },
  ["ability.frostnova"]   = { "Interface\\ICONS\\Spell_Frost_FrostNova", "@Fallback" },
  ["ability.blink"]       = { "Interface\\ICONS\\Spell_Arcane_Blink", "@Fallback" },
  -- Arms (D201): Heroic Strike's icon for Strike, as in WoW; Battle Shout's for its status too.
  ["ability.strike"]      = { "Interface\\ICONS\\Ability_Rogue_Ambush", "@Fallback" },
  ["passive.victoryrush"] = { "Interface\\ICONS\\Ability_Warrior_VictoryRush", "@Fallback" },
  ["ability.mortalstrike"] = { "Interface\\ICONS\\Ability_Warrior_SavageBlow", "@Fallback" },
  ["ability.overpower"]   = { "Interface\\ICONS\\Ability_MeleeDamage", "@Fallback" },
  ["ability.charge"]      = { "Interface\\ICONS\\Ability_Warrior_Charge", "@Fallback" },
  ["ability.hamstring"]   = { "Interface\\ICONS\\Ability_ShockWave", "@Fallback" },
  ["ability.sweepingstrikes"] = { "Interface\\ICONS\\Ability_Rogue_SliceDice", "@Fallback" },
  ["talent.rend"]         = { "Interface\\ICONS\\Ability_Gouge", "@Fallback" },
  ["talent.weaponmaster"] = { "Interface\\ICONS\\Ability_Warrior_WeaponMastery", "@Fallback" },
  ["talent.improvedoverpower"] = { "Interface\\ICONS\\Ability_MeleeDamage", "@Fallback" },
  ["talent.hamstring"]    = { "Interface\\ICONS\\Ability_ShockWave", "@Fallback" },
  ["talent.sweepingstrikes"] = { "Interface\\ICONS\\Ability_Rogue_SliceDice", "@Fallback" },
  ["talent.spearingstrike"] = { "Interface\\ICONS\\INV_Spear_05", "@Fallback" },
  ["status.bleed"]        = { "Interface\\ICONS\\Ability_Gouge", "@Fallback" },
  ["status.slowed"]       = { "Interface\\ICONS\\Ability_ShockWave", "@Fallback" },
  ["status.sweep"]        = { "Interface\\ICONS\\Ability_Rogue_SliceDice", "@Fallback" },
  ["status.guarded"]      = { "Interface\\ICONS\\Ability_Warrior_DefensiveStance", "@Fallback" }, -- melee armor (session 23)
  ["status.evadehit"]     = { "Interface\\ICONS\\Ability_Warrior_Riposte", "@Fallback" }, -- the Sword (D212)
  ["ability.battleshout"] = { "Interface\\ICONS\\Ability_Warrior_BattleShout", "@Fallback" },
  ["status.shout"]        = { "Interface\\ICONS\\Ability_Warrior_BattleShout", "@Fallback" },
  ["ability.coneofcold"]  = { "Interface\\ICONS\\Spell_Frost_Glacier", "@Fallback" },
  ["ability.icebarrier"]  = { "Interface\\ICONS\\Spell_Ice_Lament", "@Fallback" },
  -- Talent cards (UI/Talents.lua); a talent that teaches a spell shows the spell's icon
  ["talent.iceshards"]    = { "Interface\\ICONS\\Spell_Frost_IceFloes", "@Fallback" },
  ["talent.arcticreach"]  = { "Interface\\ICONS\\Spell_Shadow_DarkRitual", "@Fallback" },
  ["talent.winterschill"] = { "Interface\\ICONS\\Spell_Frost_ChillingBlast", "@Fallback" },
  ["talent.coneofcold"]   = { "Interface\\ICONS\\Spell_Frost_Glacier", "@Fallback" },
  ["talent.icebarrier"]   = { "Interface\\ICONS\\Spell_Ice_Lament", "@Fallback" },
  ["talent.frostfirebolt"] = { "Interface\\ICONS\\Spell_Fire_FireBolt02", "@Fallback" },
  ["talent.fingersoffrost"]  = { "Interface\\ICONS\\Spell_Frost_ChainsOfIce", "@Fallback" }, -- T3 (session 25)
  ["talent.coldcalculation"] = { "Interface\\ICONS\\Spell_Frost_WizardMark", "@Fallback" },
  ["talent.shattersplash"]   = { "Interface\\ICONS\\Spell_Frost_FrostShock", "@Fallback" },
  ["talent.bloodthrill"]     = { "Interface\\ICONS\\Ability_Warrior_Rampage", "@Fallback" },
  ["talent.tacticalmastery"] = { "Interface\\ICONS\\Spell_Nature_EnchantArmor", "@Fallback" },
  ["talent.improvedcharge"]  = { "Interface\\ICONS\\Ability_Warrior_BullRush", "@Fallback" },
  -- T4: the capstones (session 25)
  ["ability.icyveins"]       = { "Interface\\ICONS\\Spell_Frost_ColdHearted", "@Fallback" },
  ["ability.blizzard"]       = { "Interface\\ICONS\\Spell_Frost_IceStorm", "@Fallback" },
  ["ability.execute"]        = { "Interface\\ICONS\\INV_Sword_48", "@Fallback" },
  ["ability.recklessness"]   = { "Interface\\ICONS\\Ability_CriticalStrike", "@Fallback" },
  ["talent.icyveins"]        = { "Interface\\ICONS\\Spell_Frost_ColdHearted", "@Fallback" },
  ["talent.blizzard"]        = { "Interface\\ICONS\\Spell_Frost_IceStorm", "@Fallback" },
  ["talent.coldsnap"]        = { "Interface\\ICONS\\Spell_Frost_Wisp", "@Fallback" },
  ["talent.execute"]         = { "Interface\\ICONS\\INV_Sword_48", "@Fallback" },
  ["talent.recklessness"]    = { "Interface\\ICONS\\Ability_CriticalStrike", "@Fallback" },
  ["talent.retaliation"]     = { "Interface\\ICONS\\Ability_Warrior_Challange", "@Fallback" },
  -- T5 and T6
  ["talent.brainfreeze"] = { "Interface\\ICONS\\Spell_Frost_FrozenCore", "@Fallback" },
  ["talent.dreamrime"] = { "Interface\\ICONS\\Spell_Frost_ArcticWinds", "@Fallback" },
  ["talent.frostbite"] = { "Interface\\ICONS\\Spell_Frost_FrostArmor", "@Fallback" },
  ["talent.veinsofice"] = { "Interface\\ICONS\\Spell_Frost_FreezingBreath", "@Fallback" },
  ["talent.lastingveins"] = { "Interface\\ICONS\\Spell_Frost_ManaRecharge", "@Fallback" },
  ["talent.deepfreeze"] = { "Interface\\ICONS\\Spell_Frost_Stun", "@Fallback" },
  ["talent.movingstorm"] = { "Interface\\ICONS\\Spell_Nature_Cyclone", "@Fallback" },
  ["talent.arcticmastery"] = { "Interface\\ICONS\\Spell_Frost_FrostWard", "@Fallback" },
  ["talent.deepwounds"] = { "Interface\\ICONS\\Ability_BackStab", "@Fallback" },
  ["talent.angermanagement"] = { "Interface\\ICONS\\Spell_Holy_BlessingOfStamina", "@Fallback" },
  ["talent.deflection"] = { "Interface\\ICONS\\Ability_Parry", "@Fallback" },
  ["talent.suddendeath"] = { "Interface\\ICONS\\Ability_Warrior_DecisiveStrike", "@Fallback" },
  ["talent.headsman"] = { "Interface\\ICONS\\Ability_Warrior_PunishingBlow", "@Fallback" },
  ["talent.lastingrecklessness"] = { "Interface\\ICONS\\Ability_Warrior_InnerRage", "@Fallback" },
  ["talent.recklessabandon"] = { "Interface\\ICONS\\Ability_Warrior_EndlessRage", "@Fallback" },
  ["talent.armsmastery"] = { "Interface\\ICONS\\Ability_SteelMelee", "@Fallback" },
  ["status.wounds"]          = { "Interface\\ICONS\\Ability_BackStab", "@Fallback" },
  ["status.veins"]           = { "Interface\\ICONS\\Spell_Frost_ColdHearted", "@Fallback" },
  ["status.reckless"]        = { "Interface\\ICONS\\Ability_CriticalStrike", "@Fallback" },
  ["intent.attack"]       = { "Interface\\ICONS\\INV_Sword_04", "@Fallback" },
  ["intent.bolt"]         = { "Interface\\ICONS\\Spell_Shadow_ShadowBolt", "@Fallback" },
  ["intent.move"]         = { "Interface\\ICONS\\Ability_Rogue_Sprint", "@Fallback" },
  ["intent.idle"]         = { "Interface\\ICONS\\Spell_Nature_Sleep", "@Fallback" },
  ["intent.charge"]       = { "Interface\\ICONS\\Ability_Warrior_Charge", "@Fallback" },      -- rank II Brute (B1)
  ["intent.pounce"]       = { "Interface\\ICONS\\Ability_Druid_SupriseAttack", "@Fallback" }, -- rank II Skirmisher
  ["intent.aim"]          = { "Interface\\ICONS\\INV_Spear_07", "@Fallback" }, -- Archer: Aimed Shot (CP3b)
  ["intent.disengage"]    = { "Interface\\ICONS\\Ability_Rogue_Feint", "@Fallback" }, -- Archer: Disengage
  ["intent.ward"]         = { "Interface\\ICONS\\Spell_Holy_PowerWordShield", "@Fallback" }, -- rank III Caster (B1 CP3)
  ["intent.roar"]         = { "Interface\\ICONS\\Ability_Druid_ChallangingRoar", "@Fallback" }, -- rank III Warden
  ["intent.shot"]         = { "Interface\\ICONS\\INV_Weapon_Bow_07", "@Fallback" },           -- any ranged shot: the rank II Warden (B1), later a ranged type
  ["status.chill"]        = { "Interface\\ICONS\\Spell_Frost_FrostArmor02", "@Fallback" },
  ["status.rooted"]       = { "Interface\\ICONS\\Ability_Ensnare", "@Fallback" }, -- a net: Hobble's root (session 18)
  ["status.frozen"]       = { "Interface\\ICONS\\Spell_Frost_FrozenCore", "@Fallback" },
  ["status.hamstrung"]    = { "Interface\\ICONS\\Ability_ShockWave", "@Fallback" }, -- the panels' debuff rows (D184)
  ["status.sundered"]     = { "Interface\\ICONS\\Ability_Warrior_Sunder", "@Fallback" },
  ["status.rally"]        = { "Interface\\ICONS\\Ability_Warrior_BattleShout", "@Fallback" },
  ["mark.collapse"]       = { "Interface\\ICONS\\Spell_Shadow_Twilight", "@Fallback" },
  ["mark.kill"]           = { "Interface\\ICONS\\INV_Misc_Bone_HumanSkull_01", "@Fallback" },
  ["mark.echo"]           = { "Interface\\ICONS\\Spell_Shadow_Teleport", "@Fallback" },
  ["mark.corpse"]         = { "Interface\\ICONS\\INV_Misc_Bone_01", "@Fallback" },      -- a bone pile (session 10)
  ["intent.raise"]        = { "Interface\\ICONS\\Spell_Shadow_RaiseDead", "@Fallback" }, -- a Necromancer's raise
  ["intent.vanish"]       = { "Interface\\ICONS\\Ability_Vanish", "@Fallback" },        -- Moroes: a Vanish and where it lands (session 11)
  ["intent.burst"]        = { "Interface\\ICONS\\Spell_Nature_WispSplode", "@Fallback" },  -- the Unformed Heart's burst (B1 CP4)
  ["intent.wave"]         = { "Interface\\ICONS\\Ability_GolemThunderClap", "@Fallback" }, -- the act 3 Heart's shockwave (D234)
  ["intent.summon"]       = { "Interface\\ICONS\\Spell_Shadow_SummonVoidWalker", "@Fallback" }, -- and an add it calls
  ["mark.guest"]          = { "Interface\\ICONS\\INV_Drink_04", "@Fallback" },          -- a dinner guest arrives here
  ["mark.chime"]          = { "Interface\\ICONS\\INV_Misc_Bell_01", "@Fallback" },      -- a lane the midnight chimes will strike

  -- The economy (session 13): gear, Reveries, gold, the bag and Emerald Bloom's flowers
  ["ability.wardingcharm"] = { "Interface\\ICONS\\INV_Jewelry_Talisman_07", "@Fallback" }, -- the trinkets (D204)
  ["ability.hourglass"]   = { 458224, "@Fallback" },
  ["ability.mirror"]      = { "item:277844", "Interface\\ICONS\\Spell_Nature_MirrorImage", "@Fallback" }, -- Mirage Mirror's
  ["ability.tidalcharm"]  = { "Interface\\ICONS\\INV_Misc_Rune_02", "@Fallback" },
  ["ability.manaruby"]    = { "Interface\\ICONS\\INV_Misc_Gem_Ruby_01", "@Fallback" },
  ["ability.diamondflask"] = { "Interface\\ICONS\\INV_Misc_Gem_Diamond_01", "@Fallback" }, -- Arms (D212)
  ["status.stunned"]      = { "Interface\\ICONS\\Spell_Frost_Stun", "@Fallback" },
  ["status.staggered"]    = { "Interface\\ICONS\\Spell_Frost_Stun", "@Fallback" },
  ["status.freespell"]    = { "Interface\\ICONS\\INV_Staff_02", "@Fallback" }, -- the Epic Staff's next spell is free
  ["item.staff"]          = { "Interface\\ICONS\\INV_Staff_02", "@Fallback" },
  ["item.wand"]           = { "Interface\\ICONS\\INV_Wand_02", "@Fallback" },
  ["item.dagger"]         = { "Interface\\ICONS\\INV_Weapon_ShortBlade_02", "@Fallback" },
  ["item.robe"]           = { "Interface\\ICONS\\INV_Chest_Cloth_05", "@Fallback" },
  ["item.vestments"]      = { "Interface\\ICONS\\INV_Chest_Cloth_02", "@Fallback" },
  ["item.garb"]           = { "Interface\\ICONS\\INV_Chest_Cloth_03", "@Fallback" },
  ["item.axe"]            = { "Interface\\ICONS\\INV_Axe_09", "@Fallback" }, -- Arms (D203)
  ["item.mace"]           = { "Interface\\ICONS\\INV_Mace_01", "@Fallback" },
  ["item.sword"]          = { "Interface\\ICONS\\INV_Sword_04", "@Fallback" },
  ["item.breastplate"]    = { "Interface\\ICONS\\INV_Chest_Plate01", "@Fallback" },
  ["item.hauberk"]        = { "Interface\\ICONS\\INV_Chest_Chain_05", "@Fallback" },
  ["item.brigandine"]     = { "Interface\\ICONS\\INV_Chest_Leather_01", "@Fallback" },
  ["item.atiesh"]         = { "item:22589", "Interface\\ICONS\\INV_Staff_30", "@Fallback" }, -- the Legendaries (D207)
  ["item.shroud"]         = { "Interface\\ICONS\\INV_Chest_Cloth_43", "@Fallback" },
  ["item.gorehowl"]       = { "Interface\\ICONS\\INV_Axe_24", "@Fallback" }, -- Arms (D212)
  ["relic.slippers"]      = { "item:10211", "Interface\\ICONS\\INV_Boots_Cloth_05", "@Fallback" }, -- Elegant Boots'. Boss relics (D205); this client has no Burning Crusade items to ask for an icon
  ["relic.signet"]        = { "Interface\\ICONS\\INV_Jewelry_Ring_43", "@Fallback" },
  ["relic.watch"]         = { "Interface\\ICONS\\INV_Misc_PocketWatch_01", "@Fallback" },
  ["relic.urn"]           = { "Interface\\ICONS\\INV_Misc_Urn_01", "@Fallback" },
  ["relic.vial"]          = { "Interface\\ICONS\\INV_Alchemy_EnchantedVial", "@Fallback" },
  ["relic.crystal"]       = { "Interface\\ICONS\\INV_Misc_Gem_Crystal_02", "@Fallback" },
  ["relic.ember"]         = { "Interface\\ICONS\\INV_Elemental_Primal_Fire", "@Fallback" },
  ["relic.boilingblood"]  = { "Interface\\ICONS\\Spell_Shadow_BloodBoil", "@Fallback" }, -- Arms (D212)
  ["relic.creed"]         = { "Interface\\ICONS\\Ability_Warrior_PunishingBlow", "@Fallback" },
  ["status.empowered"]    = { "item:22589", "Interface\\ICONS\\INV_Staff_30", "@Fallback" },
  ["status.held"]         = { "Interface\\ICONS\\INV_Misc_PocketWatch_01", "@Fallback" },
  ["reverie.mantle"]      = { "Interface\\ICONS\\INV_Shoulder_02", "@Fallback" },
  ["reverie.purse"]       = { "Interface\\ICONS\\INV_Misc_Bag_10", "@Fallback" },
  ["reverie.appetite"]    = { "Interface\\ICONS\\INV_Misc_Food_02", "@Fallback" },
  ["reverie.frayed"]      = { "Interface\\ICONS\\Spell_Shadow_SoulLeech_3", "@Fallback" },
  ["reverie.quickened"]   = { "Interface\\ICONS\\Spell_Arcane_Arcane04", "@Fallback" },
  ["reverie.opening"]     = { "Interface\\ICONS\\Ability_Rogue_Ambush", "@Fallback" },
  ["reverie.bloom"]       = { "Interface\\ICONS\\INV_Misc_Flower_02", "@Fallback" },
  ["reverie.sleeper"]     = { "Interface\\ICONS\\Spell_Shadow_ShadowWard", "@Fallback" }, -- Narrow Escape: a rogue's Evasion
  ["reverie.dominoes"]    = { "Interface\\ICONS\\INV_Misc_Rune_09", "@Fallback" },
  ["reverie.lucid"]       = { "Interface\\ICONS\\Spell_Nature_WispSplode", "@Fallback" },
  ["reverie.lingering"]   = { "Interface\\ICONS\\Ability_Warrior_EndlessRage", "@Fallback" }, -- Arms (D212)
  ["reverie.harvest"]     = { "Interface\\ICONS\\Ability_Warrior_BloodFrenzy", "@Fallback" },
  ["reverie.momentum"]    = { "Interface\\ICONS\\Ability_Rogue_Sprint", "@Fallback" },
  ["reverie.clearwater"]  = { "Interface\\ICONS\\Spell_Frost_SummonWaterElemental", "@Fallback" },
  ["reverie.motes"]       = { "Interface\\ICONS\\INV_Elemental_Mote_Mana", "@Fallback" },
  ["reverie.moment"]      = { "Interface\\ICONS\\Spell_Frost_FrozenCore", "@Fallback" },
  ["mark.mote"]           = { "Interface\\ICONS\\INV_Elemental_Mote_Mana", "@Fallback" },
  ["mark.flower"]         = { "Interface\\ICONS\\INV_Misc_Flower_02", "@Fallback" },
  ["icon.ration"]         = { "Interface\\ICONS\\INV_Misc_Food_95_Grainbread", "Interface\\ICONS\\INV_Misc_Food_02", "@Fallback" },
  ["rest.rest"]           = { "Interface\\ICONS\\Spell_Nature_Sleep", "@Fallback" },
  ["rest.forage"]         = { "Interface\\ICONS\\INV_Misc_Herb_02", "@Fallback" },
  ["icon.bag"]            = { "Interface\\ICONS\\INV_Misc_Bag_01", "@Fallback" },
  -- The bar's icon buttons (session 16)
  ["bar.gear"]            = { "Interface\\ICONS\\INV_Misc_Bag_08", "Interface\\ICONS\\INV_Misc_Bag_01", "@Fallback" },
  ["bar.eat"]             = { "Interface\\ICONS\\INV_Misc_Food_95_Grainbread", "Interface\\ICONS\\INV_Misc_Food_02", "@Fallback" },
  -- Camp: the Basic Campfire Kit's own icon (item 279981 in Forever's ItemSparse), else a campfire
  ["bar.camp"]            = { "item:279981", "Interface\\ICONS\\Spell_Fire_Fire", "@Fallback" },
  ["bar.conjure"]         = { "Interface\\ICONS\\INV_Misc_Food_73CinnamonRoll", "Interface\\ICONS\\INV_Misc_Food_10", "@Fallback" },
  -- A vendor's counter (session 13 refinement): mine planks, Shadowfang's planks as the fallback
  ["ground.vault.counter"] = { 127915, 127757, "@Solid" }, -- MM_MINEPLANKS_01, BM_SHDWFANG_WOODPLANKS_01
  ["ground.vault.counter.alt"] = { 127757, "@Solid" },     -- Shadowfang's planks, to compare (the dev add-on's /dreamfold planks)
  ["loot.gold"]           = { "Interface\\ICONS\\INV_Misc_Coin_01", "@Fallback" },

  -- The Slumbering Gate (session 15, D152, UI/Gate.lua): spec icons and the locked links
  ["spec.frost"]          = { "Interface\\ICONS\\Spell_Frost_FrostBolt02", "@Fallback" },
  ["spec.arms"]           = { "Interface\\ICONS\\Ability_Warrior_SavageBlow", "@Fallback" },
  ["spec.affliction"]     = { "Interface\\ICONS\\Spell_Shadow_DeathCoil", "@Fallback" },
  ["gate.circle"]         = { "Interface\\CharacterFrame\\TempPortraitAlphaMask", "@Ring" }, -- the gate's blob shadow
  ["grid.storm"]          = { "@Snow" }, -- a Blizzard's tiles (session 25)
  ["mask.circle.out"]     = { "@CircleOut" }, -- rounds off the hero's live model on the grid (session 15)

  -- Last resorts, referenced directly by the resolver
  ["fallback.texture"]    = { "@Fallback" },
  ["fallback.solid"]      = { "@Solid" },
}

-- NPC portraits (session 13 refinement): goblin displays from the client's CreatureDisplayInfo
-- (Character/Goblin models), picked by the user in the client; check_assets leaves them out
-- (they aren't in the M0 portrait inventory). Each vendor room picks one, seeded per room.
-- /dreamfold goblin steps through them (or takes any ID) to compare.
ns.NpcData = {
  ["npc.goblin"] = { 7093, 7909 }, -- a male and a female goblin
}

-- The Gate's portal and rune rings (session 15, D152): picked by the user in /probe gate, set by
-- FileDataID (spell-effect textures and doodad models don't resolve by path in Forever). Not in
-- the M0 inventory, so check_assets leaves them out. Positions are in the probe's 520x420 stage
-- and scale with the Gate's height. Rings: speed is seconds per turn (+ clockwise), size px.
ns.GateArt = {
  portal = { model = 197068, -- WorldTreePortal01, the Great Tree Emerald Dream portal
             zoom = 12.4, facing = 0, pitch = math.pi / 2, roll = -0.075, x = 0.25, y = 2, z = 6.5 },
  rings = {
    { tex = 165638, size = 224, speed = 40,  color = { 0.75, 0.5, 1 },   add = true },  -- AuraRune_A, violet
    { tex = 165639, size = 240, speed = -25, color = { 0.5, 0.75, 1 },   add = true },  -- AuraRune_B, blue
    { tex = 165624, size = 296, speed = 15,  color = { 0.45, 1, 0.55 },  add = false }, -- AURARUNE1, green
  },
  ringsY = 0,
  room = { floor = "ground.vault.floor", wall = "ground.vault.wall", horizon = 120, tile = 80,
           wallTile = 72, wallShade = 0.3 },
  shadow = { width = 520, y = 55, alpha = 0.7 },
  you = { w = 180, h = 260, y = -20,   -- your character's frame, bottom-anchored
          top = 90, side = 50 },         -- headroom the model may draw into (raised arms, a cheer)
  stage = { w = 520, h = 420 },
}

-- Creature display IDs for grid portraits (D1: SetPortraitTextureFromCreatureDisplayID).
-- Every ID here was verified as a usable portrait in M0; check_assets checks them against
-- the inventory's displays. M2's stub fights draw a mix of Vault creatures.
ns.CreatureData = {
  ["creature.vault.stub"] = { 1061, 7533, 3916, 202, 1245, 16279, 7919, 1141, 7550 },
  -- Fight portraits per type (M3); a unit picks one by its id, so a fight looks stable.
  ["creature.vault.brute"]   = { 1061, 7533 },
  ["creature.vault.caster"]  = { 1245, 16279 },
  ["creature.vault.swarmer"] = { 1141, 7550 },
  ["creature.vault.skirmisher"] = { 3916, 202 }, -- darkhound, worgen
  ["creature.vault.warden"] = { 4629, 10433 }, -- shade, wight
  ["creature.vault.echo"] = { 146, 915 }, -- ghost, banshee
  ["creature.vault.archer"] = { 158, 201 }, -- skeletons (blighted list, portrait-verified); stand-ins, CP3b
  ["creature.vault.necromancer"] = { 16279 }, -- the Bone Choir Necromancer (elite, session 10)
  ["creature.vault.raised"] = { 7550 },       -- its raised skeletons (Rattling Bones)
  -- Stand-ins (D89). Moroes is undead: a wight, not the Warden's. "/dreamfold boss <ID>" tries another;
  -- verified ones: wight 14697, 15297; zombie 1196-1198; ghoul 137, 414, 519. His guests are human.
  ["creature.vault.moroes"] = { 14697 },
  ["creature.vault.guest"] = { 227, 429 },
  ["creature.vault.guestCaster"] = { 108, 190 },
  ["creature.vault.heartBrute"] = { 473 }, -- act 3's version wears the same golem
  ["creature.vault.heartCaster"] = { 473 }, -- the Unformed Heart: a stone golem, whatever the biome (D186)
}
