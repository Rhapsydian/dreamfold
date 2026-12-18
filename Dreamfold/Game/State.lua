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

-- The run's between-fight numbers (Data/Balance.lua run). Like MaxHp, State still works
-- without Balance loaded (the M2 explore tests): the fallback is the same numbers.
local FALLBACK_RUN = { acts = 3, floorsPerAct = 3, ration = { heal = 0.33, start = 2, cap = 3, conjuredHeal = 0.5 },
                       rationDrop = 0, warmGlow = 0.10, rest = 0.40, talentPicks = {} }
local function R() return ns.Balance and ns.Balance.run or FALLBACK_RUN end

-- A fresh run on floor 1.
-- opts.teaching: the account's first run starts on the teaching floor (D71, session 14).
function State.NewRun(seed, opts)
  -- opts.spec: the Gate's pick (G4), set before the defaults so gear and HP are that spec's.
  local spec = opts and opts.spec and ns.Specs and ns.Specs[opts.spec] and opts.spec or "frost"
  local run = { seed = seed, act = 1, floorIndex = 1, explored = {}, cleared = {}, spec = spec }
  if opts and opts.teaching then run.teaching = true end
  run.rngState = ns.RNG.new(seed):state()
  State.FillRunDefaults(run)
  run.hp = State.MaxHp(run)
  return run
end

-- The M4 act fields (session 08), for new runs and for saves from before them:
--   rations   list of "normal", at most R().ration.cap ("conjured" ones were dropped, D168)
--   conjured  Conjure used this act;  camped  Camped on this floor
--   shouted   Battle Shout used this act (Arms, D221)
--   shield    a pending Warm Glow for the next fight (D59), in HP
--   act       1-3 (B1, D158); floorIndex counts floors within the act
--   stage     "floor" (exploring), "rest" (the rest site), "bossDoor", "boss" (his antechamber
--             and hall, MapGen.BossFloor), "actDone" (an act's Heart fell; State:NextAct goes on),
--             "won" (the last act's Heart fell: the run is won)
--   bossRounds  how many rounds the boss took, once he's beaten
--   talents   { [tier] = talent id } (session 12); a pick that's due blocks the run (DueTier)
function State.FillRunDefaults(run)
  run.act = run.act or 1 -- saves from before B1 are in act 1
  run.talents = run.talents or {}
  if run.rations == nil then
    run.rations = {}
    for i = 1, R().ration.start do run.rations[i] = "normal" end
  end
  run.conjured = run.conjured or false
  -- Conjure once added a "conjured" ration (D57); since D168 it heals on the spot. A save
  -- still holding one gets Conjure back instead.
  for i = #run.rations, 1, -1 do
    if run.rations[i] == "conjured" then table.remove(run.rations, i); run.conjured = false end
  end
  run.camped = run.camped or false
  run.shield = run.shield or 0
  run.stage = run.stage or "floor"
  -- The economy (session 13, Game/Economy.lua): gold, gear, the bag and Reveries.
  run.gold = run.gold or 0
  run.bag = run.bag or {}
  run.reveries = run.reveries or {}
  run.relics = run.relics or {} -- boss relics (D205)
  if run.gear == nil and ns.Items then
    run.gear = {}
    local start = ns.Specs[run.spec or "frost"].startGear
    for _, slot in ipairs(ns.Items.slots) do run.gear[slot] = { base = start[slot], q = 1 } end
  end
end

-- A floor's seed key (B1, D158). Act 1 keeps its plain floor number, so its runs replay as
-- they did before acts 2 and 3 existed; later acts use "a2f1" and so on.
function State.FloorKey(run, floorIndex)
  floorIndex = floorIndex or run.floorIndex
  local act = run.act or 1
  if act == 1 then return floorIndex end
  return "a" .. act .. "f" .. floorIndex
end

-- The floor counted across the whole run (act 2's floor 1 is 4). Per-floor tables (encounter
-- budgets, shop and chest quality) use it, so later acts take their last row.
function State.RunFloor(run)
  return ((run.act or 1) - 1) * R().floorsPerAct + (run.floorIndex or 1)
end

-- The hero's max HP for this run: the spec's, plus armor and Reveries (Game/Economy.lua).
function State.MaxHp(run)
  local stats = ns.Balance and ns.Balance.heroes[run.spec or "frost"]
  local hp = stats and stats.hp or 60
  if ns.Economy and ns.Balance.economy then hp = hp + ns.Economy.BonusHp(run) end
  return hp
end

-- Wraps saved run data in a live game object (regenerates the floor, recomputes sight).
function State.Load(run)
  State.FillRunDefaults(run)
  local self = setmetatable({ run = run }, State)
  self:enterFloor(run.player == nil)
  return self
end

function State:enterFloor(placeAtEntry)
  local run = self.run
  if run.stage == "boss" or run.stage == "actDone" or run.stage == "won" then
    self.floor = ns.MapGen.BossFloor()
  elseif self:IsTeachingFloor() then -- one side room, a chest (D71)
    self.floor = ns.MapGen.Generate(State.FloorSeed(run.seed, State.FloorKey(run)), { sides = 1, sideIcons = { "chest" } })
  else
    self.floor = ns.MapGen.Generate(State.FloorSeed(run.seed, State.FloorKey(run)))
  end
  if placeAtEntry then
    run.player = { x = self.floor.entry.x, y = self.floor.entry.y }
  end
  self:updateSight()
end

-- The teaching run's first floor (D71): fixed path fights and one chest room.
function State:IsTeachingFloor()
  local run = self.run
  return run.teaching == true and (run.act or 1) == 1 and run.floorIndex == 1 and (run.stage == "floor" or run.stage == nil)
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
  local stage = self.run.stage
  if self.run.fight or self.run.dead or (stage ~= "floor" and stage ~= "boss") then return false, {} end
  if self:DueTier() then return false, {} end -- a talent to pick first
  if self.run.pending or self.run.offer then return false, {} end -- an item or Reverie to settle first
  local p = self.run.player
  -- At a vendor's counter before the step, so stepping up to it opens the trade once.
  local wasAtCounter = self.VendorRoom and self:VendorRoom() ~= nil
  local function passable(x, y) return self:IsWalkable(x, y) end
  if not ns.Pathfinding.CanStep(passable, p.x, p.y, dx, dy) then return false, {} end
  p.x, p.y = p.x + dx, p.y + dy
  self:updateSight()
  return true, self:onEnter(wasAtCounter)
end

-- Steps to an adjacent tile (used by the UI while walking a path).
function State:StepTo(x, y)
  local p = self.run.player
  return self:Step(x - p.x, y - p.y)
end

function State:onEnter(wasAtCounter)
  local events = {}
  local p = self.run.player
  local i = self:index(p.x, p.y)
  local code = self.floor.tiles[i]
  local roomId = self.floor.roomAt[i]
  local room = roomId and self.floor.rooms[roomId]

  -- D52: crossing the threshold (onto the room's floor) starts the fight.
  if room and self:IsFightRoom(roomId) and code == T.FLOOR and not self.run.cleared[roomId] then
    if self.realFights then
      self:StartFight(roomId)
      events[#events + 1] = { type = "fightStart", room = roomId }
      return events
    end
    self.run.cleared[roomId] = true
    events[#events + 1] = { type = "fightStub", room = roomId }
  end

  -- Chests and vendors (session 13, D140): a chest room's find lies on its floor and is picked
  -- up by stepping on it; a vendor's trade opens when you step up to the counter.
  if room and room.kind == "side" and code == T.FLOOR and self.TakeLoot then
    if room.icon == "chest" then
      if not self.run.cleared[roomId] then self:TakeLoot(roomId, events, p.x, p.y) end
    elseif room.icon == "vendor" and not wasAtCounter and self:VendorRoom() == roomId then
      self:Shop(roomId)
      events[#events + 1] = { type = "vendor", room = roomId }
    end
  end

  if code == T.EXIT then
    if self:ExitOpen() then
      if self.run.floorIndex >= R().floorsPerAct then
        -- The act's last floor: the rest site comes before the boss door (D40).
        self.run.stage = "rest"
        events[#events + 1] = { type = "restSite" }
        local due = self:DueTier()
        if due then events[#events + 1] = { type = "talentDue", tier = due } end
        return events
      end
      self.run.floorIndex = self.run.floorIndex + 1
      self.run.explored, self.run.cleared = {}, {}
      self.run.camped = false
      self.run.shops, self.run.loot = {}, {}
      self:enterFloor(true)
      events[#events + 1] = { type = "floor", index = self.run.floorIndex }
      local due = self:DueTier()
      if due then events[#events + 1] = { type = "talentDue", tier = due } end
    else
      events[#events + 1] = { type = "exitLocked" }
    end
  end
  return events
end

-- Elite fights (session 10, D107): a side room with the elite icon (optional, floors 1-2
-- and any floor), and the act's gatekeeper, the last floor's second path fight (room 3).
function State:IsElite(roomId)
  local r = self.floor.rooms[roomId]
  if not r then return false end
  if r.kind == "side" then return r.icon == "elite" end
  return r.kind == "fight" and roomId == 3 and self.run.floorIndex >= R().floorsPerAct
end

function State:IsBoss(roomId)
  local r = self.floor.rooms[roomId]
  return r ~= nil and r.kind == "boss"
end

-- A room whose threshold starts a fight: the path fights, fight and elite side rooms (a plain
-- fight side room is a real optional fight from session 13, D140) and the boss's hall.
function State:IsFightRoom(roomId)
  local r = self.floor.rooms[roomId]
  return r ~= nil and (r.kind == "fight" or r.kind == "boss"
    or (r.kind == "side" and (r.icon == "elite" or r.icon == "fight")))
end

-- A room's fight seed. The boss floor shares its floorIndex and room ids with the act's last
-- floor, so it gets a seed of its own ("boss" in act 1, "a2boss" after it; B1).
function State:FightSeed(roomId)
  local run = self.run
  local act = run.act or 1
  local key = State.FloorKey(run)
  if self:IsBoss(roomId) then key = act == 1 and "boss" or ("a" .. act .. "boss") end
  return ns.Combat.FightSeed(run.seed, key, roomId)
end

-- Enemies still waiting in uncleared fight rooms: { {x, y, room, kind, index}, ... }.
-- They are the fight's own group, where the fight will start them (State:FightGroup), so
-- nothing shifts or changes face when you cross the threshold.
function State:Enemies()
  local list = {}
  for id, r in ipairs(self.floor.rooms) do
    if self:IsFightRoom(id) and not self.run.cleared[id] then
      if ns.Combat and ns.Encounters then
        for i, e in ipairs(self:FightGroup(id)) do
          list[#list + 1] = { x = e.x, y = e.y, room = id, kind = e.kind, index = i }
        end
      else -- exploration-only loads (no fight engine): the bare spots
        for _, sp in ipairs(r.spots) do list[#list + 1] = { x = sp.x, y = sp.y, room = id } end
      end
    end
  end
  return list
end

-- A Warden starts beside the ally it will guard (AI.lua's rule: a Caster first, else the
-- nearest), on the first free tile in DIRS order that's inside the room and not next to a
-- doorway. Stays on its spot if there's no ally or no such tile.
local function placeWardens(floor, room, enemies)
  local taken = {}
  for _, e in ipairs(enemies) do taken[e.y * 1000 + e.x] = true end
  local function nearDoor(x, y)
    for ny = y - 2, y + 2 do
      for nx = x - 2, x + 2 do
        if nx >= 1 and ny >= 1 and nx <= floor.w and ny <= floor.h
          and floor.tiles[floor.index(nx, ny)] == ns.MapGen.T.DOOR then return true end
      end
    end
    return false
  end
  for _, w in ipairs(enemies) do
    if ns.Monsters[w.kind].guard then
      local ward, bestScore
      for _, u in ipairs(enemies) do
        if u ~= w and not ns.Monsters[u.kind].guard then
          local d = math.max(math.abs(u.x - w.x), math.abs(u.y - w.y))
          local a = ns.Monsters[u.kind].archetype
          local score = ((a == "caster" or a == "ranged") and 0 or 1000) + d
          if not bestScore or score < bestScore then ward, bestScore = u, score end
        end
      end
      if ward and math.max(math.abs(ward.x - w.x), math.abs(ward.y - w.y)) > 1 then
        for _, dir in ipairs(ns.Pathfinding.DIRS) do
          local x, y = ward.x + dir[1], ward.y + dir[2]
          if x >= room.x and y >= room.y and x < room.x + room.w and y < room.y + room.h
            and not taken[y * 1000 + x] and not nearDoor(x, y) then
            taken[w.y * 1000 + w.x] = nil
            w.x, w.y = x, y
            taken[y * 1000 + x] = true
            break
          end
        end
      end
    end
  end
end

-- The normal groups whose cost fits this floor's budget (session 10). If a retune leaves none,
-- every group: a fight that's off budget beats a room with no enemies.
function State.Groups(floorIndex)
  local budget = ns.Balance.encounters.budget
  local band = budget[math.min(floorIndex, #budget)]
  local fits = {}
  for _, g in ipairs(ns.Encounters.normal) do
    local cost = ns.Combat.GroupCost(g)
    if cost >= band[1] and cost <= band[2] then fits[#fits + 1] = g end
  end
  return #fits > 0 and fits or ns.Encounters.normal
end

-- The bosses that can end act n: its own, or act 1's.
function State.BossGroups(act)
  return ns.Encounters.bossOf and ns.Encounters.bossOf[act or 1] or ns.Encounters.boss
end

-- The group a path fight room holds and where each starts: { {kind, x, y}, ... }. Drawn
-- from the fight's own seed, on the room's spots (MapGen).
function State:FightGroup(roomId)
  local run = self.run
  local room = self.floor.rooms[roomId]
  local seed = self:FightSeed(roomId)
  local pool = self:IsBoss(roomId) and State.BossGroups(run.act) or self:IsElite(roomId) and ns.Encounters.elite
    or State.Groups(State.RunFloor(run))
  local group = ns.RNG.new(seed .. "/group"):pick(pool)
  if self:IsTeachingFloor() and room.kind == "fight" then -- rooms 2 and 3: fixed groups (D71)
    group = ns.Encounters.teaching[roomId - 1] or group
  end
  local enemies = {}
  for i = 1, math.min(#group, #room.spots) do
    enemies[i] = { kind = group[i], x = room.spots[i].x, y = room.spots[i].y }
  end
  placeWardens(self.floor, room, enemies)
  return enemies
end

---------------------------------------------------------------------------
-- Fights (M3)
---------------------------------------------------------------------------

-- Builds the fight for a path fight room: its group comes from the fight's own seed, and
-- stands on the room's enemy spots (MapGen). The hero starts where they crossed in. The run
-- isn't touched. preview: a look from outside (D195), with no round begun and so no intents.
function State:BuildFight(roomId, preview)
  local run = self.run
  local room = self.floor.rooms[roomId]
  local seed = self:FightSeed(roomId)
  local enemies = self:FightGroup(roomId)
  local elite = self:IsElite(roomId)
  local E = ns.Economy
  local fight = ns.Combat.New({
    rules = E and E.FightRules(run) or nil,
    preview = preview,
    kind = self:IsBoss(roomId) and "boss" or elite and "elite" or "normal", seed = seed,
    corpses = elite and (room.corpses or {}) or nil,
    rank = math.min(run.act or 1, 3), -- act n's enemies are rank n (B1, D33)
    arena = { x = room.x, y = room.y, w = room.w, h = room.h },
    heroes = { { spec = run.spec or "frost", x = run.player.x, y = run.player.y, hp = run.hp,
                 maxHp = State.MaxHp(run), shield = run.shield, talents = State.TalentList(run),
                 shout = not run.shouted, -- Battle Shout, once per act (D221)
                 rage = run.carryRage, -- Lingering Rage (D212)
                 mods = E and E.HeroMods(run) or nil } },
    enemies = enemies,
  })
  fight.room = roomId
  return fight
end

-- Starts that fight: it becomes the run's.
function State:StartFight(roomId)
  local run = self.run
  local fight = self:BuildFight(roomId)
  run.fight = fight
  run.shield = 0 -- Warm Glow is spent on this fight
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

---------------------------------------------------------------------------
-- Between fights (M4, session 08): rations, Conjure, Camp, the rest site
---------------------------------------------------------------------------

-- Class perks (D57): Mages Conjure once per act, a free half-strength Eat (D168).
State.CONJURE = { frost = true }

local function share(run, part) return math.floor(State.MaxHp(run) * part + 0.5) end

-- What one ration of this kind heals, in HP ("conjured": what Conjure heals, half).
function State.RationHeal(run, kind)
  local r = R().ration
  local heal = share(run, r.heal)
  if kind == "conjured" then heal = math.floor(heal * r.conjuredHeal + 0.5) end
  if State.HasReverie and State.HasReverie(run, "appetite") then -- Dreamer's Appetite (D142)
    heal = math.floor(heal * (1 + ns.Balance.reveries.appetite.heal) + 0.5)
  end
  return heal
end

-- The shield Camp's Warm Glow gives (D59), and what Rest heals (D40).
function State.WarmGlow(run) return share(run, R().warmGlow) end
function State.RestHeal(run) return share(run, R().rest) end

-- Out of combat and alive: the only time between-fight commands work.
function State:idle()
  return not self.run.fight and not self.run.dead
end

-- Which ration Eat would use: the last one.
function State:NextRation()
  local list = self.run.rations
  if #list > 0 then return #list, list[#list] end
end

-- Each command returns ok, events; a refusal returns false, reason.
function State:CanEat()
  local run = self.run
  if not self:idle() then return false, "busy" end
  if not self:NextRation() then return false, "none" end
  if run.hp >= State.MaxHp(run) then return false, "full" end
  return true
end

function State:Eat()
  local okEat, why = self:CanEat()
  if not okEat then return false, why end
  local run = self.run
  local i, kind = self:NextRation()
  table.remove(run.rations, i)
  local before = run.hp
  run.hp = math.min(State.MaxHp(run), run.hp + State.RationHeal(run, kind))
  return true, { { type = "ate", kind = kind, amount = run.hp - before } }
end

function State:CanConjure()
  local run = self.run
  if not State.CONJURE[run.spec or "frost"] then return false, "class" end
  if not self:idle() then return false, "busy" end
  if run.conjured then return false, "used" end
  if run.hp >= State.MaxHp(run) then return false, "full" end
  return true
end

-- The HP "Eat" or "Conjure" would give right now, up to full; 0 when it can't be used.
function State:HealPreview(name)
  if not self["Can" .. name](self) then return 0 end
  local run, kind = self.run, "conjured"
  if name == "Eat" then kind = select(2, self:NextRation()) end
  return math.min(State.MaxHp(run) - run.hp, State.RationHeal(run, kind))
end

function State:Conjure()
  local okC, why = self:CanConjure()
  if not okC then return false, why end
  local run = self.run
  run.conjured = true -- a free Eat at half strength, no ration used (D168)
  local before = run.hp
  run.hp = math.min(State.MaxHp(run), run.hp + State.RationHeal(run, "conjured"))
  return true, { { type = "conjured", amount = run.hp - before } }
end

-- Camp: once per floor (the boss floor counts, session 18), out of combat, where the room you
-- stand in is clear.
function State:CanCamp()
  local run = self.run
  if not self:idle() then return false, "busy" end
  if run.stage ~= "floor" and run.stage ~= "boss" then return false, "stage" end
  if run.camped then return false, "used" end
  local roomId = self.floor.roomAt[self:index(run.player.x, run.player.y)]
  local room = roomId and self.floor.rooms[roomId]
  if room and room.kind == "fight" and not run.cleared[roomId] then return false, "notClear" end
  return true
end

function State:Camp()
  local okC, why = self:CanCamp()
  if not okC then return false, why end
  local run = self.run
  run.camped = true
  run.shield = State.WarmGlow(run)
  return true, { { type = "camped", shield = run.shield } }
end

-- The rest site (D40): "rest" heals, "forage" adds a ration (nothing at the cap), "temper"
-- raises a worn piece one quality step (slot: "weapon", "armor" or "trinket"; session 13, D143). Then the
-- boss door (State:EnterBoss). The Blackened Urn (D205, D219): no Rest, but Temper and Forage both,
-- in either order. run.urnDone is the one you've had; the site closes once nothing is left.
function State:RestChoice(choice, slot)
  local run = self.run
  if not self:idle() or run.stage ~= "rest" then return false, "stage" end
  if self:DueTier() then return false, "talent" end
  if run.pending or run.offer then return false, "pending" end
  local events = {}
  local urn = ns.Economy and ns.Economy.HasRelic(run, "urn")
  if choice == "rest" and urn then return false, "noRest"
  elseif urn and run.urnDone == choice and State.UrnLeft(run) then return false, "urnDone"
  elseif choice == "rest" then
    local before = run.hp
    run.hp = math.min(State.MaxHp(run), run.hp + State.RestHeal(run))
    events[#events + 1] = { type = "rested", amount = run.hp - before }
  elseif choice == "forage" then
    local full = #run.rations >= R().ration.cap
    if run.urnDone ~= "forage" then -- again only to move on
      if not full then run.rations[#run.rations + 1] = "normal" end
      events[#events + 1] = { type = "foraged", full = full }
    end
  elseif choice == "temper" and self.temper then
    local okT, why = self:temper(slot, events)
    if not okT then return false, why end
  else
    return false, "choice"
  end
  if urn and not run.urnDone then
    run.urnDone = choice
    if State.UrnLeft(run) then return true, events end
  end
  run.urnDone = nil
  run.stage = "bossDoor"
  events[#events + 1] = { type = "bossDoor" }
  return true, events
end

-- With the Blackened Urn, what there's still to do here: "temper", "forage" (with room for a ration),
-- or nil, when Forage only moves you on.
function State.UrnLeft(run)
  if run.urnDone ~= "temper" and ns.Economy.AnyTemper(run) then return "temper" end
  if run.urnDone ~= "forage" and #run.rations < R().ration.cap then return "forage" end
end

-- After an act's Heart falls (stage "actDone"; B1, D158, D160): the next act's floor 1, at full
-- HP. Rations carry over, and Conjure is ready again.
-- A boss relic pick (run.offer) is settled first.
function State:NextAct()
  local run = self.run
  if not self:idle() or run.stage ~= "actDone" then return false, "stage" end
  if run.pending or run.offer then return false, "pending" end
  run.act = (run.act or 1) + 1
  run.floorIndex, run.stage = 1, "floor"
  run.explored, run.cleared = {}, {}
  run.camped, run.conjured, run.shield = false, false, 0
  run.shouted = nil
  run.shops, run.loot = {}, {}
  run.bossRounds, run.graceUsed, run.urnDone = nil, nil, nil
  run.hp = State.MaxHp(run)
  self:enterFloor(true)
  local events = { { type = "actStart", act = run.act } }
  local due = self:DueTier()
  if due then events[#events + 1] = { type = "talentDue", tier = due } end
  return true, events
end

-- Through the boss door, into his antechamber: a floor of its own, so you can eat and Camp there.
function State:EnterBoss()
  local run = self.run
  if not self:idle() or run.stage ~= "bossDoor" then return false, "stage" end
  if self:DueTier() then return false, "talent" end
  run.stage = "boss"
  run.explored, run.cleared = {}, {}
  run.camped = false
  self:enterFloor(true)
  return true, { { type = "bossFloor" } }
end

---------------------------------------------------------------------------
-- Talents (session 12, D30): picked between fights at the points in Balance.run.talentPicks.
-- Worked out from where the run is, not stored, so a save from before talents existed gets
-- its picks too.
---------------------------------------------------------------------------

local STAGE_ORDER = { floor = 1, rest = 2, bossDoor = 3, boss = 4, actDone = 5, won = 6 }

-- Has the run reached this pick point? A pick names its act (default 1) and either a floor or
-- a stage of that act; with neither, the act's start. Compared as (act, stage, floor).
local function reached(run, pick)
  local act, pact = run.act or 1, pick.act or 1
  if act ~= pact then return act > pact end
  local at = STAGE_ORDER[run.stage or "floor"] or 1
  local pat = pick.stage and (STAGE_ORDER[pick.stage] or 99) or 1
  if at ~= pat then return at > pat end
  if at > 1 then return true end
  return (run.floorIndex or 1) >= (pick.floor or 1)
end

-- The lowest tier whose pick point the run has reached and that isn't picked, or nil.
function State:DueTier()
  local run = self.run
  if run.dead then return nil end
  local spec = ns.Specs and ns.Specs[run.spec or "frost"]
  if not spec or not spec.talents then return nil end
  for _, pick in ipairs(R().talentPicks or {}) do
    if spec.talents[pick.tier] and not run.talents[pick.tier] and reached(run, pick) then return pick.tier end
  end
  return nil
end

-- A tier's cards in order: { { id, available } }. Only ★ talents are offered until the
-- mastery track exists (M6). A capstone's upgrade (needs, T6) shows only with its capstone.
function State.TalentOptions(run, tier)
  local spec = ns.Specs[run.spec or "frost"]
  local list = {}
  for _, id in ipairs(spec.talents[tier] and spec.talents[tier].options or {}) do
    local t = ns.Talents[id]
    if not (t and t.needs) or State.HasTalent(run, t.needs) then
      list[#list + 1] = { id = id, available = t ~= nil and t.star == true }
    end
  end
  return list
end

function State.HasTalent(run, id)
  for _, picked in pairs(run.talents or {}) do if picked == id then return true end end
  return false
end

-- The run's picks as the fight wants them: a list in tier order.
function State.TalentList(run)
  local list = {}
  for tier = 1, #(ns.Specs and ns.Specs[run.spec or "frost"] and ns.Specs[run.spec or "frost"].talents or {}) do
    local id = run.talents and run.talents[tier]
    if id and id ~= State.NO_TALENT then list[#list + 1] = id end
  end
  return list
end

-- A tier passed over: never offered in play. Tests, dev jumps that don't care about talents
-- and the sim's talentless baseline (runsim build=none) mark every tier with it.
State.NO_TALENT = "none"

function State.SkipTalents(run)
  run.talents = run.talents or {}
  local spec = ns.Specs and ns.Specs[run.spec or "frost"]
  for tier = 1, #(spec and spec.talents or {}) do run.talents[tier] = run.talents[tier] or State.NO_TALENT end
end

-- Picks talent id for the tier that's due. Returns ok, events or false, reason.
function State:PickTalent(id)
  if not self:idle() then return false, "busy" end
  local tier = self:DueTier()
  if not tier then return false, "none" end
  local ok
  for _, o in ipairs(State.TalentOptions(self.run, tier)) do
    if o.id == id then ok = o.available end
  end
  if not ok then return false, "option" end
  self.run.talents[tier] = id
  return true, { { type = "talentPicked", tier = tier, id = id } }
end

-- HP carries over (D20); the hero stays where the fight left them.
function State:EndFight(events)
  local run, fight = self.run, self.run.fight
  local hero = ns.Combat.Hero(fight)
  run.hp = hero.hp
  run.fight = nil
  if hero.lastStandUsed then run.graceUsed = true end -- the Shroud, once an act (D207)
  if hero.shouted then run.shouted = true end -- Battle Shout, once an act (D221)
  local carry = hero.mods and hero.mods.carryRage -- Lingering Rage (D212): what's left, up to its cap
  run.carryRage = carry and hero.rage and hero.rage > 0 and math.min(carry, hero.rage) or nil
  if fight.phase == "won" then
    run.cleared[fight.room] = true
    run.player = { x = hero.x, y = hero.y }
    self:updateSight()
    events[#events + 1] = { type = "fightWon", room = fight.room, rounds = fight.round }
    if fight.kind == "boss" then -- the act's Heart fell (B1): the next act, or the run is won
      run.bossRounds = fight.round
      local final = (run.act or 1) >= R().acts
      run.stage = final and "won" or "actDone"
      events[#events + 1] = { type = "actWon", act = run.act, final = final, rounds = fight.round, hp = run.hp }
      if not final and ns.Economy then -- its relics (D205), settled before the next act
        local ids = ns.Economy.RollRelics(run, ns.RNG.new(self:FightSeed(fight.room) .. "/relic"), ns.Balance.economy.relicOffer)
        if #ids > 0 then
          run.offer = { ids = ids, source = "heart", relics = true }
          events[#events + 1] = { type = "relicOffer", ids = ids }
        end
      end
      return
    end
    if self.FightGold then
      local gold = self:FightGold(fight)
      if gold > 0 then self:AddGold(gold, events, "fight") end
    end
    -- An elite always pays out (D107): +1 ration, and a pick of Reveries (session 13, D142;
    -- this replaces the relic placeholder).
    if fight.kind == "elite" then
      if #run.rations < R().ration.cap then
        run.rations[#run.rations + 1] = "normal"
        events[#events + 1] = { type = "rationFound", elite = true }
      else
        events[#events + 1] = { type = "rationFound", elite = true, full = true }
      end
      local ids = ns.Economy and ns.Economy.RollReveries(run,
        ns.RNG.new(self:FightSeed(fight.room) .. "/reverie"),
        ns.Balance.economy.reverieOffer) or {}
      if #ids > 0 then
        run.offer = { ids = ids, source = "elite" }
        events[#events + 1] = { type = "reverieOffer", ids = ids }
      else
        events[#events + 1] = { type = "relicPlaceholder" }
      end
    end
    -- A ration drop, rolled from the fight's own seed so a reload can't reroll it.
    local drop = R().rationDrop or 0
    if drop > 0 and ns.RNG.new(self:FightSeed(fight.room) .. "/loot"):chance(drop) then
      if #run.rations < R().ration.cap then
        run.rations[#run.rations + 1] = "normal"
        events[#events + 1] = { type = "rationFound" }
      else
        events[#events + 1] = { type = "rationFound", full = true }
      end
    end
  else
    run.dead = true
    -- Where the run ended, for the summary (session 14): the floor, the fight and its round.
    local room = self.floor.rooms[fight.room]
    local boss
    for _, u in ipairs(fight.units) do if u.side == "enemy" and ns.Boss and ns.Boss.Is(u) then boss = u end end
    run.endedAt = {
      act = run.act or 1, floor = run.floorIndex, round = fight.round, kind = fight.kind,
      where = fight.kind == "boss" and "boss" or (room and room.kind == "side") and "side" or "path",
      path = fight.room - 1, -- path fights are rooms 2 and 3: fight 1 and 2
      phase = boss and (boss.phase or 1) or nil,
    }
    events[#events + 1] = { type = "runLost" }
  end
end
