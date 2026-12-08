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
