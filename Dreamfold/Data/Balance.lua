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
  -- Melee armor (session 23): elites and bosses take this much less from each melee hit, as Resolve
  -- blunts control. Tuned by runsim; per-boss, per-spec HP (bossHp) is the fallback knob.
  meleeArmor = { elite = 2, boss = 4 }, -- runsim: act 1 boss won 70% (Frost 71%), 11.2 rounds (11.4)
  -- Per-boss, per-spec HP (session 23, D223's fallback): bossHp[spec][boss kind] scales that boss's HP
  -- in that spec's runs. Empty = every spec fights the same bosses.
  bossHp = { arms = { heartCaster = 1.3 } }, -- runsim: Arms beat act 2's Heart 99% (Frost 89%); now 86%
  novaResolveChill = 2,     -- Frost Nova adds this much Chill to elites and bosses instead
  calm = { normal = 6, elite = 8 }, -- Unraveling calm rounds (D56); bosses have none
  unraveling = false,       -- the Unraveling is set aside (D156); true brings it back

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
    acts = 3,               -- a run's acts (B1, D158); the last Heart wins the run
    floorsPerAct = 3,       -- path floors before the rest site and the boss door
    ration = { heal = 0.33, start = 2, cap = 3, conjuredHeal = 0.5 }, -- conjured heals half (D57)
    rationDrop = 0,         -- chance a won path fight drops a ration (swept by Tools/runsim.lua)
    warmGlow = 0.10,        -- Camp's shield for the next fight (D59)
    rest = 0.40,            -- the rest site's Rest (D40)
    -- When each talent tier is picked (State:DueTier): two an act, as you arrive on its floors 2 and
    -- 3 (D244), so every portal gives something: a talent, a talent, then the rest site.
    talentPicks = { { tier = 1, act = 1, floor = 2 }, { tier = 2, act = 1, floor = 3 },
                    { tier = 3, act = 2, floor = 2 }, { tier = 4, act = 2, floor = 3 },
                    { tier = 5, act = 3, floor = 2 }, { tier = 6, act = 3, floor = 3 } },
  },

  -- The economy (session 13, D136-D143): gold, gear and Reveries. Gold is the run's own and is
  -- lost when the run ends (D22). Quality is a step: 1 white, 2 green, 3 blue, 4 Epic, where the
  -- base's effect wakes (D203; numbers in `items` below). Weapons add damage to every damaging hit, armor adds max HP (D136).
  economy = {
    gold = {
      fight = { 8, 12 },    -- a path fight's gold, seeded per fight
      sideFight = 2,        -- a plain fight side room pays this many times a path fight
      elite = 25,
    },
    quality = {             -- by step: what it adds, its price, the name shown
      { damage = 0, hp = 0,  price = 15 },
      { damage = 1, hp = 6,  price = 30 },
      { damage = 2, hp = 12, price = 50 },
      { damage = 3, hp = 18, price = 80 },
      { damage = 3, hp = 18, price = 150 }, -- Legendary: Epic's numbers (D207), and only ever sold
    },
    maxQuality = 4,         -- where Temper and merging stop (D41, D208), and effects wake
    sellShare = 1 / 3,      -- selling at a vendor returns this share of the price (rounded down)
    rationPrice = 15,
    reveriePrice = 40,
    trinketPrice = { 45, 80 }, -- plain, + (D204)
    bag = 6,                -- bag slots (D23)
    -- A chest's one roll (D140): weights for gold / gear / a Reverie, and its gold.
    -- trinketShare: how much of the gear is a trinket
    -- piles: a gold find is split into this many piles on separate tiles (cosmetic; same total)
    chest = { gold = 50, gear = 35, reverie = 15, trinketShare = 0.25, goldAmount = { 20, 30 }, piles = { 3, 4 } },
    -- Gear quality found in chests and sold by vendors, by floor: weights for steps 1, 2, 3.
    findQuality = { { 50, 50, 0 }, { 25, 65, 10 }, { 0, 70, 30 } },
    shopQuality = { { 0, 100, 0 }, { 0, 100, 0 }, { 0, 70, 30 } }, -- no white in shops (D156)
    -- From this act on, these instead: the only Epics you can find (D213).
    lateAct = 3,
    findQualityLate = { 0, 60, 30, 10 },
    shopQualityLate = { 0, 60, 30, 10 },
    relicOffer = 3,         -- a Heart's relic pick: 1 of this many (D205)
    relicLeave = 40,        -- the gold for leaving them
    emberChance = 0.2,      -- how often a Heart Ember takes one relic's place (D207)
    reverieOffer = 3,       -- an elite's Reverie pick: 1 of this many (replaces D107's relic placeholder)
    rarity = { common = 50, uncommon = 33, rare = 17 }, -- Reverie weights (progression.md)
  },

  -- What each gear base does once it's Epic (D203).
  items = {
    staff     = { every = 3 },               -- every 3rd spell that costs Mana is free
    wand      = { mana = 3 },                -- a kill gives this much Mana back
    dagger    = { range = 2, damage = 3 },   -- hits on enemies this close deal this much more
    robe      = { shield = 6 },              -- each fight starts with this shield
    vestments = { move = 2 },                -- extra Move on a fight's first turn
    garb      = { below = 0.3, shield = 12 }, -- the first hit a fight that leaves you below this share of max HP
    axe       = { below = 0.5, damage = 3 },  -- hits on enemies below this share of their HP deal this much more
    mace      = { move = 2 },                 -- your first hit on each enemy takes this Move on its next turn
    sword     = { damage = 4 },               -- after you evade an attack (Turn's evade rule), your next hit deals this much more
    breastplate = { shield = 6 },             -- as the robe
    hauberk     = { move = 2 },               -- as the vestments
    brigandine  = { below = 0.3, shield = 12 }, -- as the garb
    atiesh    = { casts = 2 },               -- after Blink, your next spell that turn is free and cast this often
    shroud    = { hp = 1 },                  -- a killing blow leaves you at this, once an act
    gorehowl  = { rage = 1 },                -- Mortal Strike hits every enemy beside you; Rage back for each one hit
  },

  -- Boss relics (D205): what each gives, then what it takes.
  relics = {
    slippers = { move = 2, hp = -12 },        -- Move every turn; max HP
    signet   = { damage = 3, taken = 2 },     -- on your hits; on enemy hits
    watch    = { actions = 1, held = 2 },     -- extra Actions on a fight's first turn; turns with no Instants
    urn      = {},                            -- rest sites: Temper and Forage both; no Rest
    vial     = { regen = 2, start = 0.5 },    -- Mana back each turn; the share of max Mana a fight starts at
    crystal  = { resolve = 1, cooldown = 2 }, -- less Chill to freeze an elite or boss; Blink's cooldown longer
    boilingblood = { start = 5, hit = 1 },    -- Rage you start each fight with; Rage each enemy hit on you costs (instead of giving)
    creed    = { damage = 8, cost = 7 },      -- Mortal Strike's extra damage; its Rage cost instead of 5
  },

  -- Reveries' numbers (Data/Reveries.lua; D141: they read generic fields, never a spec's).
  reveries = {
    mantle    = { hp = 8 },
    purse     = { gold = 0.5 },  -- fight gold +50%
    appetite  = { heal = 0.5 },  -- rations heal +50%
    frayed    = { hp = 3 },      -- enemies start each fight with this much less HP (at least 1 left)
    quickened = {},              -- the first cast each fight with a Move cost costs no Move
    opening   = { damage = 5 },  -- your first damaging hit each fight deals this much more
    bloom     = { heal = 4 },    -- a flower where an enemy dies; stepping on it heals (D54's ceiling)
    sleeper    = { move = 1 },     -- extra Move on the turn after you evade an attack, however many
    dominoes   = { range = 2 },    -- a kill's leftover damage hits the nearest enemy this close to the fallen
    lucid      = { actions = 1 },  -- extra Actions from your first kill each fight, that turn only
    clearwater = { mana = 3 },     -- max Mana
    motes      = { mana = 4 },     -- a mote where an enemy falls; stepping on it gives this much
    moment     = {},               -- a Shatter takes the cooldown off ns.Reveries.moment.readies
    lingering  = { rage = 3 },     -- unspent Rage carried into the next fight, at most this
    harvest    = { rage = 2 },     -- Rage for each kill
    momentum   = {},               -- a kill that readies Overpower takes the cooldown off ns.Reveries.momentum.readies
  },

  -- Heroes, by spec id. mana: the pool, full at each fight's start; 0 or unset is no Mana at all,
  -- and abilities' costs then mean nothing. regen: Mana back each turn from round 2.
  -- Frost (D198): Frostbolt, Frostbolt, Ice Lance costs 9 and 3 turns give 9 back, so that rhythm
  -- lasts; Frostbolt every turn runs dry.
  heroes = {
    frost = { hp = 60, mana = 10, regen = 3 },
    -- Arms (D200, D201): no Mana. rage: the most it holds (every fight starts at 0); rageHit: Rage
    -- for each enemy hit that lands on you; killHeal: Victory Rush, HP back on a kill (D54).
    arms = { hp = 65, rage = 10, rageHit = 1, killHeal = 3, rushSummoned = 0 }, -- session 23 runsim: Frost's pace (D223)
  },

  -- Abilities, by id (structure lives in Data/Specs/). moveCost: Move spent to stand for a
  -- cast time, about the WoW cast in seconds; paid in full or not castable (D86). Unset = 0.
  -- cost: Mana, for a hero that has it (D198).
  abilities = {
    frostbolt = { cost = 4, moveCost = 2, range = 6, damage = 8, chill = 1 },
    icelance  = { cost = 1, range = 6, damage = 4, shatter = 4 },
    frostnova = { cost = 3, damage = 3, cooldown = 4 },
    blink     = { range = 4, cooldown = 3 },
    -- Arms (D201). rage: Rage it gives when used; cost: Rage it spends. minRange: Charge's nearest target.
    strike       = { range = 1, damage = 7, rage = 3 }, -- session 23 runsim (D223): 8 -> 7, MS 16 -> 14, OP 8 -> 6, Shout 2 -> 1
    mortalstrike = { range = 1, damage = 14, cost = 5 },
    overpower    = { range = 1, damage = 6 },
    charge       = { range = 5, minRange = 2, cooldown = 3, rage = 3, damage = 2 }, -- damage: flat, nothing adds to it (D245)
    battleshout  = { damage = 1 }, -- added to each of your hits for the fight (D210)
    hamstring    = { range = 1, damage = 5, cost = 1, slow = 2 }, -- slow: Move the enemy loses on its next turn
    sweepingstrikes = { cost = 3, cooldown = 5, turns = 2 },      -- turns: this one and the next
    -- The capstones, learned at T4 (session 25). First numbers. turns: this one and the next ones.
    -- chill: what Frostbolt adds while Icy Veins is on. strikes: Blizzard's, one a turn, 3x3.
    icyveins   = { once = true, turns = 3, chill = 2 },
    blizzard   = { cost = 6, moveCost = 2, range = 6, damage = 5, chill = 1, strikes = 2, cooldown = 5 },
    -- below: the share of its HP an enemy must be under; perRage: damage for each Rage, all of it spent.
    execute    = { range = 1, damage = 10, perRage = 3, below = 0.35 },
    recklessness = { once = true, turns = 3, deal = 0.5, taken = 0.25 }, -- shares added to your hits, and to hits on you
    -- Learned at T2 (session 12; D114 gave them cooldowns, kept when Mana came back, D198).
    coneofcold = { cost = 4, damage = 5, chill = 2, cooldown = 4 }, -- 7 tiles: 1, then 3, then 3 (Combat.SHAPES.cone)
    icebarrier = { cost = 3, shield = 10, cooldown = 7, lifetime = "round" }, -- lasts to your next turn (D156)
    -- Trinkets (D204), as abilities on the Instant. plus: what the + version changes.
    wardingcharm = { shield = 8, lifetime = "round", cooldown = 6, plus = { shield = 12 } },
    hourglass    = { turns = 2, cooldown = 6, plus = { turns = 3 } },
    mirror       = { range = 4, cooldown = 5, plus = { range = 6 } },
    tidalcharm   = { range = 3, once = true, plus = { range = 5 } }, -- once per fight
    manaruby     = { mana = 5, cooldown = 5, plus = { mana = 7 } },
    diamondflask = { rage = 4, cooldown = 5, plus = { rage = 6 } }, -- Arms (D212)
  },

  -- Talents that modify an ability (session 12; frost-mage.md). Learned ones are abilities above.
  talents = {
    iceshards   = { share = 0.5, chill = 1 },     -- Frostbolt's splash on one adjacent enemy
    arcticreach = { range = 1, rangeWeapon = 2 }, -- Frostbolt and Ice Lance; rangeWeapon: with a staff (Items longReach)
    rend        = { damage = 2, turns = 3 },      -- Strike's bleed: a tick as each enemy phase begins, no gear or shout bonus
    weaponmaster = { axe = 4, every = 4 },        -- axe: Mortal Strike +4; mace: hits ignore shields; sword: every 4th Strike twice
    -- T3 (session 25). every: Chill you add (Fingers of Frost), times you damage an enemy (Bloodthrill).
    fingersoffrost = { every = 3 },
    bloodthrill    = { every = 3 },
    -- The trinket talents: cooldown is taken off your trinket's (never below 1); using it then adds
    -- chill to enemies within range of you, or gives rage.
    coldcalculation = { cooldown = 1, chill = 1, range = 2 },
    tacticalmastery = { cooldown = 1, rage = 3 },
    -- T5. Each Reverie you hold: damage on every Shatter, or Rage as a fight starts, up to max.
    dreamrime       = { damage = 2, max = 8 },
    angermanagement = { rage = 1, max = 5 },
    deepwounds      = { share = 0.5, turns = 2 }, -- of Mortal Strike's own number, over that many enemy phases
    -- T6: two for each capstone, one for any build. share: added to the ability's own number, before gear.
    lastingveins = { turns = 5 },
    movingstorm  = { strikes = 3, drift = 2 }, -- strikes in all; tiles it moves before each later one
    arcticmastery = { damage = 1 }, -- on Ice Lance's own number, so a Shatter multiplies it
    suddendeath  = { below = 0.5 },
    headsman     = { refund = 0.5 },           -- of the Rage Execute spent, rounded down
    lastingrecklessness = { turns = 5 },
    recklessabandon = { cost = 2 },
    armsmastery  = { share = 0.25 },
  },

  -- Enemies, rank I (act 1), by type. Tuned with the sim in session 04 (D82, D83):
  -- hits are about 20% / 15% / 7% of the hero's HP. The Brute dies to 2 Frostbolts and a
  -- Shatter but takes 4 plain Frostbolts, so the combo pays off on it (D113).
  monsters = {
    brute   = { hp = 27, damage = 12, move = 3, reach = 1 }, -- Nova + Shatter + Frostbolt is exactly 27 (D117)
    caster  = { hp = 16, damage = 9,  move = 4, range = 6 }, -- Move 4: walks 2, then casts (D166)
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
    moroes      = { hp = 88, phaseAt = { [2] = 0.75, [3] = 0.5 }, damage = 11, move = 3, reach = 1, vanish = { damage = 12 },
                    chime = { damage = 10, lanes = 2, width = 3 }, guests = { "guest", "guestCaster" } },
    guest       = { hp = 8, damage = 4, move = 4, reach = 1 },
    guestCaster = { hp = 8, damage = 9, move = 3, range = 6 },
    -- The Unformed Heart, act 2's version (D186 on; every field is explained in Game/Heart.lua).
    -- damage and twin are its bolts. Tuned in session 19 on saved act 2 runs
    -- (D191): the pressure comes from the adds, whose 13 HP outlasts one spell, not from big hits.
    heartCaster = { hp = 106, phaseAt = { [2] = 0.85, [3] = 0.5 }, damage = 9, move = 4, range = 6, prefer = 5,
                    twin = { spread = 3, damage = 7, third = true }, burst = { radius = 2, damage = 17 },
                    adds = { kinds = { "swarmer", "archer" }, hp = 13, cap = 4 },
                    order = { { "attack" }, { "summon", "attack", "attack" },
                              { "burst", "summon", "attack" } } },
    -- Act 3's version, the brute (D233 on). damage is its hit. A rough pass on saved act 3 runs
    -- (Tools/heartsim.lua, D236), to be redone after T3-T6: its speed is what presses Frost. Tougher
    -- adds (17 HP) made the Caster's Ward stall the fight.
    heartBrute  = { hp = 130, phaseAt = { [2] = 0.75, [3] = 0.5 }, damage = 14, move = 4, reach = 1,
                    charge = { length = 7, damage = 18, cooldown = 0 }, wave = { damage = 16, sides = 3 },
                    adds = { kinds = { "caster", "archer" }, hp = 13, cap = 4 }, warded = true,
                    order = { { "attack", "charge" }, { "summon", "charge", "attack" },
                              { "wave", "summon", "charge" } } },
    -- The Archer (CP3b): two Frostbolts kill it. It never melees: `shot` at any distance.
    archer      = { hp = 10, damage = 5, move = 3, reach = 0, shot = { range = 4, damage = 5 }, prefer = 3 },
  },

  -- Ranks II and III (B1, D33, D158): each act's normal enemies fight at its rank, elites one
  -- above (capped at III, D62). A rank's table overrides the type's monsters entry, on top of
  -- the ranks below it, read through Combat.Stats. Starting numbers: damage +25% a rank, HP
  -- in step with the hero's damage (D110). CP7 tunes them.
  --   charge    Brute: rushes up to `length` tiles in a straight line at you, following you as you
  --             move (D177), hits for `damage`;
  --             walks its Move to line up first, the rush is free; every `cooldown` rounds
  --   pounce    Skirmisher: leaps up to `range` tiles to a marked tile beside you, hits for `damage`
  --   twin      Caster: marks a second tile `spread` from yours; each bolt hits for `damage`
  --   hamstring Swarmer: each hit costs you this much Move on your next turn (doesn't stack; replaced
  --             Pack Tactics after the CP2 check; first called Nip)
  --   shot      Warden: out of melee, shoots you within `range` (in sight) for `damage`
  --   copyMove  Echo: also copies your last Instant when it's a movement ability (Blink), using it
  --             when that helps, on the ability's cooldown (D165)
  -- Rank III (CP3; tables are whole, each rank's laid over the one below):
  --   sunder    Brute: its hit leaves you taking +this from every enemy hit until your next turn
  --             ends (replaced Cleave, which did nothing without a pet)
  --   hobble    Skirmisher: its hit roots you for your next turn, once every `cooldown` rounds
  --   ward      Caster (and the Necromancer): instead of a bolt, shields an ally below half HP in
  --             range and sight for `shield` (tops up, gone when it dies)
  --   rally     Swarmer: when one dies, the rest of its kind gain +this damage for the rest of the fight
  --   split     Echo: the first time a hit leaves it below half HP, a rank II Echo with half its max
  --             HP tears off it onto the nearest free tile (open question 13, settled in session 18)
  -- The Archer (CP3b):
  --   disengage rank II: beside you, it jumps up to this many tiles away first, then shoots
  --   aimed     rank III: every `cooldown` rounds it aims a turn without moving, then fires for
  --             `damage` (within its shot's range, in sight); an interrupt, stun or displacement spoils it
  --   roar      Warden: Taunting Roar, once every `cooldown` rounds: you within `range` and in sight
  --             are pulled up to `pull` tiles toward it (it tracks you, like its shot)
  ranks = {
    brute      = { [2] = { hp = 33, damage = 15, charge = { length = 3, damage = 20, cooldown = 4 } },
                   [3] = { hp = 40, damage = 19, charge = { length = 3, damage = 25, cooldown = 4 }, sunder = 2 } },
    caster     = { [2] = { hp = 19, damage = 11, twin = { spread = 3, damage = 8 } },
                   [3] = { hp = 24, damage = 14, twin = { spread = 3, damage = 10 }, ward = { shield = 8 } } },
    swarmer    = { [2] = { hp = 10, damage = 5, hamstring = 1 }, [3] = { hp = 13, damage = 6, rally = 1 } },
    skirmisher = { [2] = { hp = 19, damage = 6, pounce = { range = 3, damage = 9 } },
                   [3] = { hp = 24, damage = 8, pounce = { range = 3, damage = 11 }, hobble = { cooldown = 3 } } },
    warden     = { [2] = { hp = 29, damage = 8, shield = 7, shot = { range = 3, damage = 6 } },
                   [3] = { hp = 36, damage = 10, shield = 9, shot = { range = 3, damage = 8 },
                           roar = { range = 4, pull = 2, cooldown = 3 } } },
    archer     = { [2] = { hp = 13, damage = 6, shot = { range = 4, damage = 6 }, disengage = 2 },
                   [3] = { hp = 16, damage = 8, shot = { range = 4, damage = 8 }, disengage = 2,
                           aimed = { damage = 18, cooldown = 3 } } },
    echo       = { [2] = { hp = 19, copyMove = true }, [3] = { hp = 24, split = true } },
    -- The Bone Choir Necromancer bolts like a Caster of its rank (the user's call, CP2 check).
    necromancer = { [2] = { damage = 11, twin = { spread = 3, damage = 9 } },
                    [3] = { damage = 14, twin = { spread = 3, damage = 11 }, ward = { shield = 8 } } },
  },

  -- Enemy spells, by id: defaults any monster entry above can override with a table of the
  -- same name (e.g. caster = { ..., bolt = { track = 2 } }), read through AI.SpellStat (D85).
  enemySpells = {
    -- track: hits its target within this radius of the locked tile (3x3 at 1). moveCost: the Move
    -- a cast costs (D166, as D86 is for you); a caster out of range walks its Move less this first.
    bolt = { track = 1, moveCost = 2 },
  },
}
