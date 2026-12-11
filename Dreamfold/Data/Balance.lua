-- Every tuning number in one table (D63). The headless sim (Tools/sim.lua) sweeps these,
-- so game code reads them at use time and never copies them at load.
--
-- Enemy numbers come from D62's relative units (enemies.md): HP in Frostbolt hits, damage as
-- a share of the hero's HP. All of it is placeholder until the sim and the M4 playtest.

local ADDON, ns = ...

ns.Balance = {
  -- Shared rules
  move = 4,                 -- every spec's Move (combat.md)
  freezeAt = 2,             -- Chill stacks that freeze a normal enemy (D27; 3 -> 2, session 10)
  heroFreezeAt = 3,         -- Chill stacks that root the hero (an Echo's copied Frostbolt)
  resolve = { elite = 3, boss = 4 }, -- Chill to freeze elites and bosses; +1 per freeze (D53)
  novaResolveChill = 2,     -- Frost Nova adds this much Chill to elites and bosses instead
  calm = { normal = 6, elite = 8 }, -- Unraveling calm rounds (D56); bosses have none

  -- Fight budgets in Actions to kill (session 10): the hero has one Action a turn, so a group's
  -- cost is about how many rounds it lasts (Combat.GroupCost). { least, most }, by floor.
  encounters = {
    budget = { { 3, 4 }, { 4, 5 }, { 5, 5 } },
    elite = { 6, 7 },
    guardMelee = 1,         -- extra Actions a Warden's shield costs when its ward is a melee enemy
    spots = 4,              -- enemy spots in every fight room, so no group is ever cut short
  },

  -- The run between fights (core-loop.md; M4, session 08). Shares are of max HP.
  run = {
    floorsPerAct = 3,       -- path floors before the rest site and the boss door
    ration = { heal = 0.33, start = 2, cap = 3, conjuredHeal = 0.5 }, -- conjured heals half (D57)
    rationDrop = 0,         -- chance a won path fight drops a ration (swept by Tools/runsim.lua)
    warmGlow = 0.10,        -- Camp's shield for the next fight (D59)
    rest = 0.40,            -- the rest site's Rest (D40)
    -- When each talent tier is picked (State:DueTier). T1 after floor 1 as D30 says; T2 at the
    -- rest site, a slice-only change (session 12): D30 puts it after the act 1 boss.
    talentPicks = { { tier = 1, floor = 2 }, { tier = 2, stage = "rest" } },
  },

  -- Heroes, by spec id. A spec that manages a resource sets mana and regen, and its abilities
  -- a cost; Frost has none (D114): slots and cooldowns are its economy.
  heroes = {
    frost = { hp = 60 },
  },

  -- Abilities, by id (structure lives in Data/Specs/). moveCost: Move spent to stand for a
  -- cast time, about the WoW cast in seconds; paid in full or not castable (D86). Unset = 0.
  abilities = {
    frostbolt = { moveCost = 2, range = 6, damage = 8, chill = 1 },
    icelance  = { range = 6, damage = 4, shatter = 4 },
    frostnova = { damage = 3, cooldown = 4 },
    blink     = { range = 4, cooldown = 3 },
    -- Learned at T2 (session 12; D114 took their Mana costs, cooldowns stand in).
    coneofcold = { damage = 5, chill = 1, cooldown = 3 }, -- 7 tiles: 1, then 3, then 3 (Combat.SHAPES.cone)
    icebarrier = { shield = 15, cooldown = 5 },           -- a "fight" shield layer
  },

  -- Talents that modify an ability (session 12; frost-mage.md). Learned ones are abilities above.
  talents = {
    iceshards   = { share = 0.5, chill = 1 },     -- Frostbolt's splash on one adjacent enemy
    arcticreach = { range = 1, rangeWeapon = 2 }, -- Frostbolt and Ice Lance; rangeWeapon waits for gear (M5)
  },

  -- Enemies, rank I (act 1), by type. Tuned with the sim in session 04 (D82, D83):
  -- hits are about 20% / 15% / 7% of the hero's HP. The Brute dies to 2 Frostbolts and a
  -- Shatter but takes 4 plain Frostbolts, so the combo pays off on it (D113).
  monsters = {
    brute   = { hp = 27, damage = 12, move = 3, reach = 1 }, -- Nova + Shatter + Frostbolt is exactly 27 (D117)
    caster  = { hp = 16, damage = 9,  move = 3, range = 6 },
    swarmer = { hp = 8,  damage = 4,  move = 4, reach = 1 },
    -- retreat: tiles it steps back after a hit (less Chill; none while Frozen), session 09.
    skirmisher = { hp = 16, damage = 5, move = 4, reach = 1, retreat = 2 },
    -- shield: tops its ward's shield up to this on its turn, if beside it; gone when it dies.
    warden     = { hp = 24, damage = 6, move = 2, reach = 1, shield = 6 }, -- 32 -> 24 (session 09 runsim)
    -- mimic: share of your ability's damage its copy deals; reach is for its copied Nova.
    echo       = { hp = 16, damage = 0, move = 3, range = 6, reach = 1, mimic = 0.5 },
    -- The Vault elite (session 10; tuned in D116: 40 HP is 3 Frostbolts and a Shatter). raiseCap: its raised skeletons alive at once; corpses:
    -- bone piles seeded in its room; skeleton: the type it raises (Swarmer stats).
    necromancer = { hp = 40, damage = 9, move = 3, range = 6, raiseCap = 2, corpses = 1, skeleton = "swarmer" },
    -- The act 1 boss (session 11, Game/Boss.lua), tuned in D126.
    -- damage is the cane; vanish strikes within 1 of its marked 2x2; chime lanes are marked
    -- each round in phase 3, width rows or columns wide (odd). phaseAt: the share of HP where phases 2 and 3 begin. guests arrive once, in phase 2.
    moroes      = { hp = 72, phaseAt = { [2] = 0.75, [3] = 0.5 }, damage = 9, move = 3, reach = 1, vanish = { damage = 12 },
                    chime = { damage = 7, lanes = 2, width = 3 }, guests = { "guest", "guestCaster" } },
    guest       = { hp = 8, damage = 4, move = 4, reach = 1 },
    guestCaster = { hp = 8, damage = 9, move = 3, range = 6 },
  },

  -- Enemy spells, by id: defaults any monster entry above can override with a table of the
  -- same name (e.g. caster = { ..., bolt = { track = 2 } }), read through AI.SpellStat (D85).
  enemySpells = {
    bolt = { track = 1 }, -- hits its target within this radius of the locked tile (3x3 at 1)
  },
}
