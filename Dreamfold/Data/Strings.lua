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
  -- The fight bar and tooltips (UI/FightPanels.lua, UI/Fight.lua)
  endTurn        = "End Turn",
  endTurnArmed   = "End Turn?",
  undoMove       = "Undo Move",
  endTurnTip     = "End your turn (Space). Enemies then act in the order on their badges.",
  undoTip        = "Take back the steps since your last Action or Instant (Backspace).",
  slotNames      = { action = "Action", instant = "Instant (off the GCD)" },
  abilityCost    = "%d Mana",
  abilityRange   = "Range %d",
  abilityCd      = "Cooldown %d turns",
  abilityCdLeft  = "Ready in %d turn(s)",
  abilityKey     = "Key %d. Click it, then a target; right-click cancels.",
  abilityDesc = {
    frostbolt = "Deals %d damage and adds %d Chill. Each Chill is -1 Move; 3 Chill freezes a normal enemy.",
    icelance  = "Deals %d damage. Against a Frozen target it Shatters for x%d and ends Frozen.",
    frostnova = "Freezes every adjacent enemy and deals %d damage. Elites and bosses gain %d Chill instead.",
    blink     = "Teleport to a free tile you can see, up to %d tiles away.",
  },
  targetPick     = "%s: pick a target. Right-click to cancel.",
  targetSelf     = "%s: press its key again, or click yourself, to cast.",
  intentAttack   = "Will hit you for %d.",
  intentAttackMove = "Will move %d and hit you for %d.",
  intentMove     = "Will move toward you; can't reach you this turn.",
  intentMoveCaster = "Will move to get a clear shot at you.",
  intentBolt     = "Will bolt the marked tile for %d. Step off it to dodge.",
  intentIdle     = "Can't reach you this turn.",
  intentSurprised = "Caught off guard: won't act this round.",
  intentOrder    = "Acts %s in the enemy phase.",
  ordinals       = { "1st", "2nd", "3rd", "4th", "5th", "6th", "7th", "8th" },
  unitHp         = "HP %d / %d",
  unitChill      = "Chill %d: Move %d",
  unitChillResolve = "Chill %d of %d to freeze",
  unitFrozen     = "Frozen: rooted until the end of its next turn. Ice Lance Shatters it.",
  unitEcho       = "An echo of the unraveling fold.",
  unitMana       = "Mana %d / %d",
  unitMoveLeft   = "Move left: %d",
  unitClickHint  = "Click to Frostbolt it (Ice Lance if Frozen).",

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
