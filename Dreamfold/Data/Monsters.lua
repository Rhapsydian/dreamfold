-- Monster types (docs/design/enemies.md). Numbers live in Data/Balance.lua (monsters.<id>).
--   archetype  drives Game/AI.lua: "melee" closes and hits; "caster" marks a tile and bolts it

local ADDON, ns = ...

ns.Monsters = {
  brute   = { id = "brute",   archetype = "melee" },
  caster  = { id = "caster",  archetype = "caster" },
  swarmer = { id = "swarmer", archetype = "melee" },
  skirmisher = { id = "skirmisher", archetype = "melee" }, -- melee with a retreat leg (Balance)
  warden  = { id = "warden",  archetype = "melee", guard = true }, -- guards (Game/AI.lua planWarden)
  -- The Archer (B1 CP3b, open question 11): fragile, shoots from range and holds its tile
  -- (Game/AI.lua planArcher). Counts as ranged for a Warden's ward and group costs.
  archer  = { id = "archer",  archetype = "ranged", archer = true },
  echo    = { id = "echo",    archetype = "caster", mimic = true }, -- copies your last Action (planEcho)
  -- The Vault elite (session 10, D107+): a Caster that alternates raising a skeleton from a
  -- marked corpse tile and bolting (Game/AI.lua planNecromancer).
  necromancer = { id = "necromancer", archetype = "caster", raise = true, tier = "elite" },
  -- The act 1 boss, Echo of Moroes (session 11; Game/Boss.lua), and his two dinner guests.
  moroes      = { id = "moroes", archetype = "melee", boss = true, tier = "boss", size = 2 },
  guest       = { id = "guest", archetype = "melee", guest = true },
  guestCaster = { id = "guestCaster", archetype = "caster", guest = true },
  -- The Unformed Heart (D159, D186; Game/Heart.lua): ends any act whose own Heart isn't built yet.
  heartCaster = { id = "heartCaster", archetype = "caster", boss = true, heart = true, tier = "boss", size = 2 },
  heartBrute  = { id = "heartBrute", archetype = "melee", boss = true, heart = true, tier = "boss", size = 2 }, -- act 3's
}

-- Which kinds of control stop each enemy ability, by intent kind (D125). Rules and tooltips both
-- read this, so a new ability only needs its line here and a new spec only its own `control`.
--   slow       less Move; stops nothing by itself
--   root       can't move, still acts (Frozen is a root that can also be Shattered)
--   interrupt  stops a cast
--   stun       loses its turn (a Stagger on elites and bosses, D53)
--   displace   pushed, pulled or knocked off its tile (D178). Nothing you have does it yet: the
--              first ability that moves an enemy reads this list as it lands, since being moved
--              is a moment, not a state a unit stays in (Combat.ControlOn)
-- Only slow and root exist in play so far. Frost brings both.
ns.EnemyAbilities = {
  attack = { stoppedBy = { stun = true } }, -- a root only helps if you're out of its reach
  charge = { stoppedBy = { root = true, stun = true } }, -- rank II Brute (B1)
  pounce = { stoppedBy = { root = true, stun = true } }, -- rank II Skirmisher (B1)
  ward   = { stoppedBy = { interrupt = true, stun = true } }, -- rank III Caster (B1): a spell
  roar   = { stoppedBy = { interrupt = true, stun = true } }, -- rank III Warden: Taunting Roar
  aim    = { stoppedBy = { interrupt = true, stun = true, displace = true } }, -- rank III Archer: Aimed Shot (it stands still anyway, so a root does nothing, D178)
  bolt   = { stoppedBy = { interrupt = true, stun = true } },
  raise  = { stoppedBy = { interrupt = true, stun = true } },
  area   = { stoppedBy = { interrupt = true, stun = true } }, -- an Echo's copied area spell (session 12):
                                                              -- a root only stops its walk, not the cast
  vanish = { stoppedBy = { root = true, stun = true } },
  summon = { stoppedBy = { interrupt = true, stun = true } }, -- the Unformed Heart's add
  burst  = { stoppedBy = { interrupt = true, stun = true } }, -- its area attack: it stands still, so a root does nothing
  wave   = { stoppedBy = { interrupt = true, stun = true } }, -- the act 3 Heart's shockwave: as the burst
  phase  = { stoppedBy = {} }, -- a boss's phase change: nothing
}

-- Group compositions for path fights: handpicked, 3 enemies as the norm (D106) with a few
-- strong pairs. Each floor draws from the groups whose cost in Actions fits its budget
-- (State:Groups, Balance.encounters). tests/test_encounters.lua fails if one fits no floor.
ns.Encounters = {
  normal = {
    -- 3-4 Actions
    { "swarmer", "swarmer", "swarmer" },
    { "caster", "swarmer", "swarmer" },
    { "skirmisher", "swarmer", "swarmer" },
    { "echo", "swarmer", "swarmer" },
    { "brute", "swarmer" },
    { "skirmisher", "caster" },
    -- 5 Actions
    { "brute", "swarmer", "swarmer" },
    { "caster", "skirmisher", "swarmer" },
    { "skirmisher", "skirmisher", "swarmer" },
    { "echo", "skirmisher", "swarmer" },
    { "brute", "caster" },
    { "brute", "echo" },
    { "brute", "skirmisher" },
    { "warden", "caster" },
    { "skirmisher", "swarmer", "swarmer", "swarmer" }, -- a pack for the later floors, so Rally comes up (session 18)
    -- The Archer (CP3b): at most one a group, always with someone in front of it
    { "archer", "swarmer", "swarmer" },
    { "archer", "skirmisher", "swarmer" },
    { "archer", "warden" },
    { "archer", "skirmisher" },
    { "archer", "echo", "swarmer" },
    { "archer", "brute" },
    { "archer", "swarmer", "swarmer", "swarmer" }, -- a pack in front of it (session 18)
  },
  -- Elite fights (D107): side-room elites on floors 1-2, the gatekeeper on floor 3.
  elite = {
    { "necromancer", "skirmisher" }, -- the Skirmisher keeps the pressure on (D116)
  },
  boss = { { "moroes" } }, -- his guests arrive mid-fight (Game/Boss.lua)
  bossOf = { [2] = { { "heartCaster" } }, [3] = { { "heartBrute" } } }, -- by act; an act not here ends with `boss` (State.BossGroups)
  -- The teaching floor's two path fights (D71), in order: a lone Brute, then a Brute with two
  -- Swarmers.
  teaching = { { "brute" }, { "brute", "swarmer", "swarmer" } },
}
