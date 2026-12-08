-- Player-facing text (D70: all player text lives in Data/ string tables).
-- Code refers to ns.L.<key>; nothing else in the add-on hard-codes text shown to players.

local ADDON, ns = ...

ns.L = {
  title          = "Dreamfold of Karazhan",
  fanMade        = "fan-made",
  chatPrefix     = "|cff9f7fffDreamfold|r: ",

  -- Slash command
  help           = "/dreamfold — open or close the game. Also: mirror, tiles 32/40/48, assets, abandon.",
  notBuiltYet    = "That part of the fold isn't built yet.",

  -- Saved data
  saveFromFuture = "%s was saved by a newer version of Dreamfold. It won't be changed; update the add-on to use it.",
  saveReplaced   = "%s was unreadable and has been reset.",

  -- Main window (UI/MainFrame.lua, UI/Panels.lua)
  fanMadeLong    = "Fan-made · not affiliated with Blizzard",
  settings       = "Settings",
  mirrorLayout   = "Mirror layout",
  mirrorOn       = "Mirror layout on: the side column is on the left.",
  mirrorOff      = "Mirror layout off: the side column is on the right.",
  tileSize       = "Tile size",
  tileSizeOption = "%d px",
  tileSizeSet    = "Tile size set to %d px.",
  tileSizeUsage  = "Usage: /dreamfold tiles 32 | 40 | 48",
  locationNone   = "The Slumbering Gate",
  gridEmpty      = "The fold is quiet.",
  goldRationsNone = "Gold —  ·  Rations —",
  blockYou       = "YOU",
  blockTarget    = "TARGET",
  blockMap       = "FLOOR MAP",
  blockBar       = "ABILITIES  ·  TRINKET  ·  BELT  ·  LOG",

  -- Exploring (UI/Explore.lua)
  locationRun    = "Act %d  ·  Floor %d  ·  %s",
  biomeVault     = "Vault of Echoes",
  enterFold      = "Enter the fold",
  logEnterFold   = "You step into the Vault of Echoes.",
  logResume      = "The fold remembers you. Floor %d.",
  logFightStub   = "The echoes here fade before they take shape.",
  logExitLocked  = "The way on is sealed while echoes remain.",
  logNewFloor    = "You slip deeper into the fold. Floor %d.",
  logAbandoned   = "You let the dream go.",
  runUnreadable  = "The saved run couldn't be read and was cleared.",
  noRun          = "There's no run in progress.",
  runAbandoned   = "Run abandoned.",

  -- Fights (UI/Fight.lua)
  logFightStart  = "The echoes take shape. Your move.",
  logRound       = "Round %d.",
  logUse         = "You cast %s.",
  logHitYou      = "%s hits you for %d.",
  logHitEnemy    = "%s takes %d.",
  logShatter     = "Shatter! %s takes %d.",
  logChill       = "%s is Chilled (%d).",
  logFrozen      = "%s is Frozen.",
  logDies        = "%s fades.",
  logBoltMiss    = "%s's bolt strikes an empty tile.",
  logCollapse    = "The fold gives way beneath you.",
  logEcho        = "An echo tears loose from the fold.",
  logUnravel     = "The fold starts to unravel.",
  logSurprised   = "The echoes are caught off guard.",
  logWon         = "The echoes scatter. (%d rounds)",
  logFell        = "You fell. The dream lets you go.",
  logEndConfirm  = "Your Action is unused. End turn again to confirm.",
  gridFell       = "You fell. The fold is quiet again.",
  you            = "You",
  fightRefused = {
    phase = "Not now.", slot = "You've used that slot this turn.", cooldown = "That's still on cooldown.",
    mana = "Not enough mana.", range = "Out of range.", los = "You can't see that.",
    target = "Not a valid target.", far = "Too far for your Move.", blocked = "You can't get there.",
    nothing = "Nothing to undo.", here = "You're already there.",
  },
  abilityNames = { frostbolt = "Frostbolt", icelance = "Ice Lance", frostnova = "Frost Nova", blink = "Blink" },
  -- Creature names by portrait display ID (Data/Assets.lua ns.CreatureData)
  creatureNames = {
    [1061] = "Flesh Golem", [7533] = "Gargoyle", [1245] = "Skeletal Mage", [16279] = "Necromancer",
    [1141] = "Vault Rat", [7550] = "Rattling Bones",
  },
  monsterKinds = { brute = "Brute", caster = "Caster", swarmer = "Swarmer" },

  -- Auto-pause (UI/Pause.lua)
  pausedCombat     = "Dreamfold — in combat",
  pausedResume     = "Dreamfold — Resume",
  pausedTipCombat  = "Paused while you're in combat. Click to open it as soon as combat ends.",
  pausedTipResume  = "Combat is over. Click to return to the fold.",
  pausedTipDismiss = "Drag to move. Right-click to dismiss.",
  combatRefused    = "You're in combat. Dreamfold will open when combat ends.",

  -- Asset registry
  assetsNoMisses = "Every asset resolved; no fallbacks used.",
  assetsMisses   = "%d asset candidate(s) missing (a later candidate or a fallback was used):",
}
