-- Jumping a test run around, and the game's old dev commands (D176).

local ADDON, ns = ...
local D, Session = ns.game, ns.Session

-- Where a jump can land. floor = nil means the act's last one.
ns.PLACES = {
  { id = "floor1",   label = "Floor 1",   stage = "floor", floor = 1 },
  { id = "floor2",   label = "Floor 2",   stage = "floor", floor = 2 },
  { id = "floor3",   label = "Floor 3",   stage = "floor", floor = 3 },
  { id = "rest",     label = "Rest site", stage = "rest" },
  { id = "bossDoor", label = "Boss door", stage = "bossDoor" },
  { id = "boss",     label = "Boss hall", stage = "boss" },
}
local function placeOf(id)
  for _, p in ipairs(ns.PLACES) do if p.id == id then return p end end
end

-- The time plus a count, so two jumps in the same second still differ.
local jumps = 0
function ns.FreshSeed()
  jumps = jumps + 1
  return tostring(GetServerTime()) .. "-" .. jumps
end

-- Jumps to { act, place, seed, keep }: act defaults to the run's own, place to floor 1. The seed
-- is the one given, the run's own with keep, or a fresh one. The run keeps its talents, gear,
-- Reveries, gold and rations, and starts at full HP; talent picks it has reached stay due, so
-- the pick screens show up as they would in play. Works from inside a fight too, dropping it.
-- spec: a run of another spec is replaced by a fresh one of this spec.
function ns.GoTo(o)
  local place = placeOf(o.place or "floor1")
  local run = D.runDB.run
  local act = o.act or (run and run.act) or 1
  if not place or act < 1 or act > D.Balance.run.acts or act % 1 ~= 0 then return false end
  if not Session.Ready() then return false end
  Session.Begin()
  run = D.runDB.run
  if run and o.spec and (run.spec or "frost") ~= o.spec then run = nil end
  local seed = o.seed ~= "" and o.seed or nil
  if not seed and o.keep and run then seed = run.seed end
  seed = seed or ns.FreshSeed()
  run = run or D.State.NewRun(seed, { spec = o.spec or (D.Gate and D.Gate.SelectedSpec()) or nil }) -- the Gate's pick
  if run.seed ~= seed then run.seed, run.rngState = seed, D.RNG.new(seed):state() end
  run.act, run.teaching, run.lab = act, nil, nil
  run.floorIndex, run.stage = place.floor or D.Balance.run.floorsPerAct, place.stage
  run.fight, run.dead, run.endedAt, run.bossRounds = nil, nil, nil, nil
  run.explored, run.cleared, run.camped, run.conjured, run.player = {}, {}, false, false, nil
  run.shops, run.loot, run.offer, run.pending, run.shield = {}, {}, nil, nil, 0
  run.graceUsed, run.urnDone, run.shouted = nil, nil, nil
  run.hp = D.State.MaxHp(run)
  D.Fight.targeting = nil
  if D.Summary.IsShown() then D.Summary.Dismiss(false) end
  D.Explore.SwitchRun(run)
  D.GridRenderer.Follow(true)
  ns.Say(("Act %d, %s, seed %s."):format(act, place.label:lower(), tostring(seed)))
  return true
end

---------------------------------------------------------------------------
-- The commands
---------------------------------------------------------------------------

-- act <n> [rest|boss] [keep]: a fresh seed each time unless "keep".
D.commands.act = function(arg)
  local words = {}
  for w in (arg or ""):gmatch("%S+") do words[#words + 1] = w end
  local n, place, keep, bad = tonumber(words[1]), nil, false, #words > 3
  for i = 2, #words do
    if words[i] == "keep" then keep = true
    elseif words[i] == "rest" and not place then place = "rest"
    elseif words[i] == "boss" and not place then place = "bossDoor"
    else bad = true end
  end
  local max = D.Balance.run.acts
  if bad or not n or n < 1 or n > max or n % 1 ~= 0 then
    ns.Say(("Usage: act <1-%d> [rest|boss] [keep]. Each jump rolls a new seed; keep stays on this one."):format(max))
    return
  end
  ns.GoTo({ act = n, place = place, keep = keep })
end

-- floor <n>: this act and seed.
D.commands.floor = function(arg)
  local n = tonumber(arg)
  if not n or not placeOf("floor" .. n) then ns.Say("Usage: floor <1-3>, in the current act.") return end
  ns.GoTo({ place = "floor" .. n, keep = true })
end

-- boss [display]: the boss door, on this act and seed. A number shows this act's boss with that creature
-- display until the next /reload, to compare portraits (D89).
D.commands.boss = function(arg)
  local id = tonumber(arg)
  if arg and arg ~= "" and not (id and id > 0) then
    ns.Say("Usage: boss, or boss <display ID> to try a portrait.")
    return
  end
  if ns.GoTo({ place = "bossDoor", keep = true }) and id then
    local kind = D.State.BossGroups(D.Explore.GetGame().run.act)[1][1]
    D.CreatureData["creature.vault." .. kind] = { id }
    ns.Say(("%s wears portrait %d until you reload."):format(D.L.eliteNames[kind], id))
  end
end

-- seed <text>: a new run from that seed. "elite4" has an elite on floor 1, "shop1" a vendor, a
-- chest and a side fight.
D.commands.seed = function(arg)
  if not arg or arg == "" then ns.Say("Usage: seed <text>") return end
  if not Session.Ready() then return end
  Session.Begin()
  D.Explore.StartRun(arg)
  ns.Say(("New run from seed \"%s\"."):format(arg))
end

-- goblin [display]: the trader's portrait. No number steps through the candidates
-- (Data/Assets.lua NpcData). Until /reload.
D.commands.goblin = function(arg)
  local GR, list = D.GridRenderer, D.NpcData["npc.goblin"]
  local id = tonumber(arg)
  if not id then
    local i = 1
    for j, v in ipairs(list) do if v == GR.goblinOverride then i = j end end
    id = list[i % #list + 1]
  end
  GR.goblinOverride = id
  GR.Refresh()
  ns.Say(("The goblin trader wears portrait %d until you reload."):format(id))
end

-- planks: the vendor's counter in mine planks or Shadowfang's. Until /reload.
D.commands.planks = function()
  local T, keys = D.MapGen.T, D.GridRenderer.GROUND_KEY
  local alt = keys[T.COUNTER] ~= "ground.vault.counter.alt"
  keys[T.COUNTER] = alt and "ground.vault.counter.alt" or "ground.vault.counter"
  D.GridRenderer.Refresh()
  ns.Say(("The counter shows %s until you reload."):format(alt and "Shadowfang's planks" or "mine planks"))
end

-- anim <id>: one animation on the Gate's figure (e.g. 100, then 8, then 0).
D.commands.anim = function(arg)
  local id = tonumber(arg)
  if not id or not D.Gate.IsShown() then ns.Say("Usage: anim <id>, with the Gate showing.") return end
  D.Gate.PlayAnim(id)
  ns.Say(("Gate figure: animation %d."):format(id))
end

-- wake fell | won: replays a wake at the Gate with the last summary.
D.commands.wake = function(arg)
  if D.Explore.GetGame() then ns.Say("A wake plays at the Gate: end or abandon the run first.") return end
  if not D.UI.IsShown() then D.UI.Show() end
  if D.Summary.IsShown() then D.Summary.Dismiss(false) end
  D.Gate.Wake(arg == "won" and "won" or "fell", D.db.lastSummary)
end
