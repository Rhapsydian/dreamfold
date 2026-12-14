-- Wires the exploring state (Game/State.lua) to the window: the run, walking, keys, the log.
--
--   * No run: the grid shows "Enter the fold", which starts one from a new seed.
--   * The run lives in DreamfoldRunDB.run (account-wide, D70). The game mutates that very
--     table, so every move is already "saved" for the next /reload or logout (D2).
--   * Click a known tile to walk there (A*, one tile per WALK_STEP seconds); a new click
--     changes course. Arrows and the numpad step one tile, repeating while held.
--   * Walking stops at anything worth seeing: a fight room's threshold, the exit.
--   * Crossing a fight room's threshold starts a real fight (M3); UI/Fight.lua takes the
--     clicks and keys until it ends.

local ADDON, ns = ...
local L = ns.L
local UI, GR = ns.UI, ns.GridRenderer

local Explore = {}
ns.Explore = Explore

Explore.WALK_STEP = 0.14 -- seconds per tile (animation speeds come in M4, D72)

local game
local walkTicker, walkPath

function Explore.GetGame() return game end

function Explore.UpdateLocation()
  local stage = game and game.run.stage
  if stage == "boss" then
    UI.SetLocation(L.locationBoss)
  elseif stage == "won" or stage == "actDone" then
    UI.SetLocation(L.locationWon:format(game.run.act or 1))
  elseif game then
    UI.SetLocation(L.locationRun:format(game.run.act or 1, game.run.floorIndex, L.biomeVault))
  else
    UI.SetLocation(L.locationNone)
  end
end

-- With no run, the Slumbering Gate fills the window (session 15, D152); its Enter button
-- hides while a run's summary is open over it.
local function updateEnterButton()
  if ns.Gate then ns.Gate.Update() end
end
Explore.UpdateEnterButton = function() updateEnterButton() end

---------------------------------------------------------------------------
-- Events from the game -> log lines (and whether to stop walking)
---------------------------------------------------------------------------

-- Merrow's hints (D150): the first time each comes up.
local function hint(id) if ns.Hints then ns.Hints.Fire(id) end end

local function handle(events)
  local stop = false
  for _, e in ipairs(events) do
    if e.type == "fightStart" then
      ns.Fight.Begin()
      hint("intents")
      stop = true
    elseif e.type == "fightStub" then
      UI.Log(L.logFightStub)
      stop = true
    elseif e.type == "exitLocked" then
      UI.Log(L.logExitLocked)
      stop = true
    elseif e.type == "floor" then
      UI.Log(L.logNewFloor:format(e.index))
      Explore.UpdateLocation()
      stop = true
    elseif e.type == "restSite" then
      UI.Log(L.logRestSite)
      hint("rest")
      stop = true
    elseif e.type == "talentDue" then
      UI.Log(L.logTalentDue)
      hint("talent")
      stop = true
    elseif ns.Gear and ns.Gear.LogOne(e) then -- chests, vendors (session 13)
      if e.type == "chest" or e.type == "gold" then hint("find") end
      if e.type == "vendor" then hint("vendor") end
      -- a find or the trader stops a walk; gold piles are picked up on the way
      if (e.type == "chest" and e.contents ~= "gold") or e.type == "vendor" then stop = true end
    end
  end
  if ns.Act then ns.Act.Update() end
  return stop
end

---------------------------------------------------------------------------
-- Walking
---------------------------------------------------------------------------

function Explore.StopWalking()
  if walkTicker then walkTicker:Cancel() end
  walkTicker, walkPath = nil, nil
end

local function walkStep()
  if not game or not walkPath or #walkPath == 0 then
    Explore.StopWalking()
    return
  end
  local nextTile = table.remove(walkPath, 1)
  local floorBefore = game.run.floorIndex
  local okStep, events = game:StepTo(nextTile.x, nextTile.y)
  local stop = handle(events)
  GR.Follow(game.run.floorIndex ~= floorBefore)
  if not okStep or stop or #walkPath == 0 then Explore.StopWalking() end
end

-- Walks to a known tile along the shortest path; replaces any walk in progress.
function Explore.WalkTo(x, y)
  if not game then return end
  if ns.Hints then ns.Hints.OnAction() end
  local path = game:PathTo(x, y)
  if not path or #path == 0 then return end
  Explore.StopWalking()
  walkPath = path
  walkStep() -- the first step happens at once, so a click feels immediate
  if walkPath then
    walkTicker = C_Timer.NewTicker(Explore.WALK_STEP, function() ns.Input.Safe(walkStep) end)
  end
end

-- One step from the keyboard (cancels a click-walk).
function Explore.Step(dx, dy)
  if not game then return end
  if ns.Hints then ns.Hints.OnAction() end
  Explore.StopWalking()
  local floorBefore = game.run.floorIndex
  local okStep, events = game:Step(dx, dy)
  if okStep then
    handle(events)
    GR.Follow(game.run.floorIndex ~= floorBefore)
  end
end

---------------------------------------------------------------------------
-- The run
---------------------------------------------------------------------------

local function attach(g)
  game = g
  if g then g.realFights = true end -- M3: fight rooms hold real fights
  if ns.FightPanels then ns.FightPanels.Update() end
  GR.SetGame(g)
  Explore.UpdateLocation()
  updateEnterButton()
end

-- The account's first run (no seed given) starts on the teaching floor (D71); the flag is set
-- at once, so it happens once even if that run is lost.
function Explore.StartRun(seed)
  local meta = ns.db and ns.db.meta
  local teaching = seed == nil and meta ~= nil and not meta.tutorialDone
  if teaching then meta.tutorialDone = true end
  seed = seed or tostring(GetServerTime())
  if UI.blocks then UI.blocks.grid.empty:SetText(L.gridEmpty) end
  ns.runDB.run = ns.State.NewRun(seed, { teaching = teaching })
  if ns.Gate then ns.runDB.run.spec = ns.Gate.SelectedSpec() end -- the Gate's pick (G4)
  attach(ns.State.Load(ns.runDB.run))
  UI.Log(L.logEnterFold)
end

-- Picks up a saved run the first time the window opens (after login or /reload).
local function resume()
  if game or not ns.runDB.run then return end
  local okLoad, result = pcall(ns.State.Load, ns.runDB.run)
  if okLoad then
    attach(result)
    UI.Log(L.logResume:format(result.run.act or 1, result.run.floorIndex))
  else
    ns.Print(L.runUnreadable)
    ns.runDB.run = nil
  end
end

-- The hero died: the run is over, and you wake at the Gate with a jolt (D66).
function Explore.RunLost()
  Explore.StopWalking()
  local data = game and ns.Summary and ns.Summary.Build(game.run, "fell")
  ns.runDB.run = nil -- saved at once; the board goes behind a fade to black (session 16)
  UI.FadeThrough(function()
    attach(nil)
    if UI.blocks then UI.blocks.grid.empty:SetText(L.gridFell) end
    if data then ns.Gate.Wake("fell", data) end
  end)
end

-- The act is won (Act.lua sees the stage): once the last hit has played, the run ends behind a
-- fade to black and you come back through the Gate (D66). WIN_PAUSE can hold the board first.
Explore.WIN_PAUSE = 0 -- session 16: was 1.2; the last hit's own beat (0.35 s) holds the board, then the fade
function Explore.WinRun()
  if Explore.winning or not game then return end
  local data = ns.Summary.Build(game.run, "won")
  Explore.winning = true
  local function wake() -- through black back to the Gate (session 16)
    UI.FadeThrough(function()
      Explore.winning = nil
      Explore.EndWonRun()
      ns.Gate.Wake("won", data)
    end)
  end
  local factor = ns.Fight.SpeedFactor()
  if factor <= 0 or Explore.WIN_PAUSE <= 0 or not (C_Timer and C_Timer.NewTimer) then wake() return end
  C_Timer.NewTimer(Explore.WIN_PAUSE * factor, wake)
end

-- An act's Heart fell and the run goes on (Act.lua sees the stage "actDone"; B1, D158): once the
-- last hit has played, a fade through black to the next act's floor 1, at full HP (D160).
function Explore.NextAct()
  if Explore.advancing or not game then return end
  Explore.advancing = true
  Explore.StopWalking()
  UI.FadeThrough(function()
    Explore.advancing = nil
    if not game then return end
    local okNext, events = game:NextAct()
    if not okNext then return end
    attach(game)
    UI.Log(L.logActStart:format(game.run.act))
    handle(events)
    GR.Follow(true)
  end)
end

-- Through the boss door (Act.lua's Enter button), into the antechamber.
function Explore.EnterBoss()
  if not game then return end
  local okEnter, events = game:EnterBoss()
  if not okEnter then return end
  handle(events)
  Explore.UpdateLocation()
  GR.Follow(true)
end

-- The act is cleared and its panel dismissed: the run ends here until act 2 exists.
function Explore.EndWonRun()
  Explore.StopWalking()
  ns.runDB.run = nil
  attach(nil)
  if UI.blocks then UI.blocks.grid.empty:SetText(L.gridEmpty) end -- not an earlier death's line
  UI.ClearLog()
  UI.Log(L.logActEnded)
end

function Explore.Abandon()
  Explore.StopWalking()
  ns.runDB.run = nil
  attach(nil)
  if UI.blocks then UI.blocks.grid.empty:SetText(L.gridEmpty) end
  UI.ClearLog()
  UI.Log(L.logAbandoned)
end

---------------------------------------------------------------------------
-- Hooks into the window, the grid and the keys
---------------------------------------------------------------------------

table.insert(UI.showHooks, function()
  ns.FightPanels.Build()
  resume()
  updateEnterButton()
  ns.FightPanels.Update()
  Explore.UpdateLocation()
  ns.Input.Acquire()
end)

table.insert(UI.hideHooks, function() Explore.StopWalking() end)

GR.onClick = function(x, y, button)
  if ns.Fight.Active() then ns.Fight.Click(x, y, button) return end
  if button ~= "LeftButton" then return end
  local T = ns.MapGen.T
  local code = game and game:tile(x, y)
  if code == T.COUNTER or code == T.KEEPER then Explore.ToCounter(game.floor.roomAt[game:index(x, y)]) return end
  Explore.WalkTo(x, y)
end

-- A click on a vendor's goblin or counter: walk up to the counter, or reopen the trade if
-- you're already there.
function Explore.ToCounter(roomId)
  if not game or not roomId then return end
  if game:VendorRoom() == roomId then
    if ns.Gear then ns.Gear.vendorClosed = nil; ns.Gear.Update() end
    return
  end
  local x, y = game:CounterFront(roomId)
  Explore.WalkTo(x, y)
end

ns.Input.onMove = function(dx, dy)
  if ns.Fight.Active() then ns.Fight.Step(dx, dy) else Explore.Step(dx, dy) end
end

-- Dev only (session 10): start a run from a chosen seed, e.g. "elite4" has an elite side
-- room on floor 1.
ns.commands.seed = function(arg)
  if not arg or arg == "" then ns.Print(L.help) return end
  Explore.StopWalking()
  Explore.StartRun(arg)
  ns.Print(L.devSeed:format(arg))
end

-- Dev only (session 10): jump the current run to floor n (floor 3 holds the gatekeeper).
ns.commands.floor = function(arg)
  local n = tonumber(arg)
  local max = ns.Balance.run.floorsPerAct
  if not game or game:Fight() or not n or n < 1 or n > max then ns.Print(L.devBadFloor:format(max)) return end
  Explore.StopWalking()
  local run = game.run
  run.floorIndex, run.explored, run.cleared, run.camped, run.player = n, {}, {}, false, nil
  run.stage = "floor"
  attach(ns.State.Load(run))
  ns.Print(L.devFloor:format(n))
end

-- Dev only (B1): jump to act n's floor 1, rest site or boss door, starting a run if there's
-- none. Earlier tiers' picks stay due, so the pick screens show up as they would in play.
-- Each jump rolls a fresh seed (the time plus a count, so two in the same second differ);
-- "keep" stays on the current run's seed instead.
local actJumps = 0
ns.commands.act = function(arg)
  local words = {}
  for w in (arg or ""):gmatch("%S+") do words[#words + 1] = w end
  local n, where, keep = tonumber(words[1]), "", false
  local bad = #words > 3
  for i = 2, #words do
    if words[i] == "keep" then keep = true
    elseif (words[i] == "rest" or words[i] == "boss") and where == "" then where = words[i]
    else bad = true end
  end
  local max = ns.Balance.run.acts
  if (game and game:Fight()) or bad or not n or n < 1 or n > max then
    ns.Print(L.devBadAct:format(max))
    return
  end
  Explore.StopWalking()
  local run = ns.runDB.run or ns.State.NewRun(tostring(GetServerTime()))
  ns.runDB.run = run
  if not keep then
    actJumps = actJumps + 1
    run.seed = tostring(GetServerTime()) .. "-" .. actJumps
  end
  run.act, run.teaching = n, nil
  run.floorIndex = where == "" and 1 or ns.Balance.run.floorsPerAct
  run.stage = where == "rest" and "rest" or where == "boss" and "bossDoor" or "floor"
  run.explored, run.cleared, run.camped, run.conjured, run.player = {}, {}, false, false, nil
  run.shops, run.loot, run.offer, run.pending = {}, {}, nil, nil
  run.hp = ns.State.MaxHp(run)
  attach(ns.State.Load(run))
  ns.Print(L.devAct:format(n, where == "" and "floor 1" or where, tostring(run.seed)))
end

-- Dev only (session 11): jump to the boss door, starting a run if there's none. A number
-- shows Moroes with that creature display until the next /reload, to compare portraits (D89).
ns.commands.boss = function(arg)
  local id = tonumber(arg)
  if (game and game:Fight()) or (arg and arg ~= "" and not (id and id > 0)) then
    ns.Print(L.devBadBoss)
    return
  end
  if id then ns.CreatureData["creature.vault.moroes"] = { id } end
  Explore.StopWalking()
  local run = ns.runDB.run or ns.State.NewRun(tostring(GetServerTime()))
  ns.runDB.run = run
  run.floorIndex, run.stage = ns.Balance.run.floorsPerAct, "bossDoor"
  run.explored, run.cleared, run.camped, run.player = {}, {}, false, nil
  attach(ns.State.Load(run))
  ns.Print(id and L.devBossPortrait:format(id) or L.devBoss)
end

-- Dev only (session 13): the goblin trader's portrait. No argument steps through the
-- candidates (Data/Assets.lua ns.NpcData); a number tries any display. Until /reload.
ns.commands.goblin = function(arg)
  local list = ns.NpcData["npc.goblin"]
  local id = tonumber(arg)
  if not id then
    local cur = GR.GoblinDisplay()
    local i = 1
    for j, v in ipairs(list) do if v == cur then i = j end end
    id = list[i % #list + 1]
  end
  GR.goblinOverride = id
  GR.Refresh()
  ns.Print(L.devGoblin:format(id))
end

-- Dev only (session 13): swaps the counter between mine planks and Shadowfang's planks, to
-- compare. Until /reload.
ns.commands.planks = function()
  local T, keys = ns.MapGen.T, GR.GROUND_KEY
  local alt = keys[T.COUNTER] ~= "ground.vault.counter.alt"
  keys[T.COUNTER] = alt and "ground.vault.counter.alt" or "ground.vault.counter"
  GR.Refresh()
  ns.Print(L.devPlanks:format(alt and "Shadowfang's planks" or "mine planks"))
end

-- Provisional until the Gate exists (M4): drop the current run.
ns.commands.abandon = function()
  if not ns.runDB.run then ns.Print(L.noRun) return end
  Explore.Abandon()
  ns.Print(L.runAbandoned)
end
