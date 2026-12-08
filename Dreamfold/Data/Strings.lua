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
}
