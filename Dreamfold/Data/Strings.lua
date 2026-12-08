-- Player-facing text (D70: all player text lives in Data/ string tables).
-- Code refers to ns.L.<key>; nothing else in the add-on hard-codes text shown to players.

local ADDON, ns = ...

ns.L = {
  title          = "Dreamfold of Karazhan",
  fanMade        = "fan-made",
  chatPrefix     = "|cff9f7fffDreamfold|r: ",

  -- Slash command
  help           = "/dreamfold — open or close the game. Also: /dreamfold mirror, /dreamfold assets.",
  notBuiltYet    = "That part of the fold isn't built yet.",

  -- Saved data
  saveFromFuture = "%s was saved by a newer version of Dreamfold. It won't be changed; update the add-on to use it.",
  saveReplaced   = "%s was unreadable and has been reset.",

  -- Asset registry
  assetsNoMisses = "Every asset resolved; no fallbacks used.",
  assetsMisses   = "%d asset candidate(s) missing (a later candidate or a fallback was used):",
}
