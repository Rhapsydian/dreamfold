-- The authoritative exploring state (§11.2). Pure Lua, no WoW API: the UI reads it and
-- sends commands; it never changes it directly.
--
-- A run is plain data, saved as DreamfoldRunDB.run every move (D2, D70):
--   run = { seed, floorIndex, player = {x, y}, explored = { [tileIndex] = true },
--           cleared = { [roomId] = true }, rngState = {s1, s2},
--           spec ("frost"), hp (carries over between fights, D20), dead,
--           fight (the live fight, plain data: Game/Combat.lua; saved mid-fight too) }
-- The floor itself isn't saved: it's regenerated from seed + floorIndex (§11.3).
--
-- Fights (D52): stepping into an uncleared path fight room starts a fight there.
-- Until the fight UI exists (M3, session 05) the client keeps the M2 stub, which clears
-- the room at once; tests and the sim set game.realFights = true for real fights.
-- The exit opens when both path fights are cleared.

local ADDON, ns = ...

local State = {}
State.__index = State
ns.State = State

local T = ns.MapGen.T

State.realFights = false -- the client's default until the fight UI lands (see above)

-- The seed for one floor of a run.
function State.FloorSeed(seed, floorIndex)
  return tostring(seed) .. "/" .. tostring(floorIndex)
end

-- A fresh run on floor 1.
function State.NewRun(seed)
  local run = { seed = seed, floorIndex = 1, explored = {}, cleared = {}, spec = "frost" }
  run.hp = State.MaxHp(run)
  run.rngState = ns.RNG.new(seed):state()
  return run
end

-- The hero's max HP for this run (gear and talents add to it later).
function State.MaxHp(run)
  local stats = ns.Balance and ns.Balance.heroes[run.spec or "frost"]
  return stats and stats.hp or 60
end

-- Wraps saved run data in a live game object (regenerates the floor, recomputes sight).
function State.Load(run)
  local self = setmetatable({ run = run }, State)
  self:enterFloor(run.player == nil)
  return self
end

function State:enterFloor(placeAtEntry)
  local run = self.run
  self.floor = ns.MapGen.Generate(State.FloorSeed(run.seed, run.floorIndex))
  if placeAtEntry then
    run.player = { x = self.floor.entry.x, y = self.floor.entry.y }
  end
  self:updateSight()
end

function State:index(x, y)
  return self.floor.index(x, y)
end

function State:tile(x, y)
  local f = self.floor
  if x < 1 or y < 1 or x > f.w or y > f.h then return T.VOID end
  return f.tiles[f.index(x, y)]
end

function State:IsWalkable(x, y)
  return ns.MapGen.walkable(self:tile(x, y))
end

function State:IsExplored(x, y)
  return self.run.explored[self:index(x, y)] == true
end

function State:IsVisible(x, y)
  return self.visible[self:index(x, y)] == true
end

function State:ExitOpen()
  return self.run.cleared[2] == true and self.run.cleared[3] == true
end

function State:updateSight()
  local p = self.run.player
  self.visible = ns.FOV.Compute(self.floor, p.x, p.y)
  for i in pairs(self.visible) do self.run.explored[i] = true end
end

-- Click-to-move: a path over tiles the player already knows (no leaking unexplored layout).
function State:PathTo(x, y)
  local p = self.run.player
  local function passable(px, py)
    return self:IsWalkable(px, py) and self:IsExplored(px, py)
  end
  return ns.Pathfinding.Find(passable, self.floor.w, p.x, p.y, x, y)
end

-- One step by (dx, dy). Returns ok, events. Events are tables { type = ..., ... }:
--   "fightStub" (room)  an uncleared path fight was entered and cleared (M2 stub)
--   "exitLocked"        stood on the exit before both path fights were cleared
--   "floor" (index)     took the open exit; a new floor was entered
function State:Step(dx, dy)
  if self.run.fight or self.run.dead then return false, {} end
  local p = self.run.player
  local function passable(x, y) return self:IsWalkable(x, y) end
  if not ns.Pathfinding.CanStep(passable, p.x, p.y, dx, dy) then return false, {} end
  p.x, p.y = p.x + dx, p.y + dy
  self:updateSight()
  return true, self:onEnter()
end

-- Steps to an adjacent tile (used by the UI while walking a path).
function State:StepTo(x, y)
  local p = self.run.player
  return self:Step(x - p.x, y - p.y)
end

function State:onEnter()
  local events = {}
  local p = self.run.player
  local i = self:index(p.x, p.y)
  local code = self.floor.tiles[i]
  local roomId = self.floor.roomAt[i]
  local room = roomId and self.floor.rooms[roomId]

  -- D52: crossing the threshold (onto the room's floor) starts the fight.
  if room and room.kind == "fight" and code == T.FLOOR and not self.run.cleared[roomId] then
    if self.realFights then
      self:StartFight(roomId)
      events[#events + 1] = { type = "fightStart", room = roomId }
      return events
    end
    self.run.cleared[roomId] = true
    events[#events + 1] = { type = "fightStub", room = roomId }
  end

  if code == T.EXIT then
    if self:ExitOpen() then
      self.run.floorIndex = self.run.floorIndex + 1
      self.run.explored, self.run.cleared = {}, {}
      self:enterFloor(true)
      events[#events + 1] = { type = "floor", index = self.run.floorIndex }
    else
      events[#events + 1] = { type = "exitLocked" }
    end
  end
  return events
end

-- Enemies still waiting in uncleared fight rooms: { {x, y, room}, ... }.
function State:Enemies()
  local list = {}
  for id, r in ipairs(self.floor.rooms) do
    if r.kind == "fight" and not self.run.cleared[id] then
      for _, s in ipairs(r.spots) do list[#list + 1] = { x = s.x, y = s.y, room = id } end
    end
  end
  return list
end

---------------------------------------------------------------------------
-- Fights (M3)
---------------------------------------------------------------------------

-- Builds the fight for a path fight room: its group comes from the fight's own seed, and
-- stands on the room's enemy spots (MapGen). The hero starts where they crossed in.
function State:StartFight(roomId)
  local run = self.run
  local room = self.floor.rooms[roomId]
  local seed = ns.Combat.FightSeed(run.seed, run.floorIndex, roomId)
  local group = ns.RNG.new(seed .. "/group"):pick(ns.Encounters.normal)
  local enemies = {}
  for i = 1, math.min(#group, #room.spots) do
    enemies[i] = { kind = group[i], x = room.spots[i].x, y = room.spots[i].y }
  end
  local fight = ns.Combat.New({
    kind = "normal", seed = seed,
    arena = { x = room.x, y = room.y, w = room.w, h = room.h },
    heroes = { { spec = run.spec or "frost", x = run.player.x, y = run.player.y, hp = run.hp,
                 maxHp = State.MaxHp(run) } },
    enemies = enemies,
  })
  fight.room = roomId
  run.fight = fight
  return fight
end

function State:Fight()
  return self.run.fight
end

-- Sends one fight command (Combat.Do). When the fight ends, the run takes over again.
-- Returns ok, events; the events include "fightWon" or "runLost" at the end.
function State:FightCommand(cmd)
  local fight = self.run.fight
  if not fight then return false, "noFight" end
  local okDo, events = ns.Combat.Do(fight, cmd)
  if okDo and (fight.phase == "won" or fight.phase == "lost") then self:EndFight(events) end
  return okDo, events
end

-- HP carries over (D20); the hero stays where the fight left them.
function State:EndFight(events)
  local run, fight = self.run, self.run.fight
  local hero = ns.Combat.Hero(fight)
  run.hp = hero.hp
  run.fight = nil
  if fight.phase == "won" then
    run.cleared[fight.room] = true
    run.player = { x = hero.x, y = hero.y }
    self:updateSight()
    events[#events + 1] = { type = "fightWon", room = fight.room, rounds = fight.round }
  else
    run.dead = true
    events[#events + 1] = { type = "runLost" }
  end
end
