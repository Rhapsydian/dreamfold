-- The act 1 boss in the window (session 11 CP5): the door, the 2x2 token, his marks, the strip,
-- texts, playback and the victory panel, against the stubbed client.

local wow = require("wow_stub")

local function boot(runDB)
  wow.install()
  DreamfoldRunDB = runDB
  local ns = wow.loadAddon()
  wow.fire("ADDON_LOADED", "Dreamfold")
  wow.loadDevAddon() -- for its jumps (Tools/DreamfoldDev)
  wow.slash("")
  ns.GridRenderer.viewport:SetSize(600, 440)
  ns.GridRenderer.Rebuild()
  return ns
end

local function logHas(ns, text)
  return (table.concat(ns.UI.logLines, "\n") or ""):find(text, 1, true) ~= nil
end

local function settle(ns)
  for _ = 1, 500 do
    if not ns.Fight.IsPlaying() then return end
    wow.tick()
  end
  error("playback never ended")
end

-- At the door, through it, and across the threshold of the hall.
local function intoBoss()
  local ns = boot()
  wow.slash("seed bossui")
  wow.slash("boss")
  ns.State.SkipTalents(ns.Explore.GetGame().run); ns.Act.Update() -- the dev jump leaves both picks due
  DreamfoldBossDoorEnter:Click()
  local game = ns.Explore.GetGame()
  for _ = 1, 20 do
    if game:Fight() then break end
    ns.Explore.Step(1, 0)
  end
  ns.GridRenderer.Advance(10)
  local f = game:Fight()
  return ns, game, f, ns.Boss.Find(f)
end

-- Puts units where a test wants them and re-plans, as the start of your phase would.
local function arrange(ns, f, e, at, hero, set)
  local h = ns.Combat.Hero(f)
  e.x, e.y, h.x, h.y = f.arena.x + at[1], f.arena.y + at[2], f.arena.x + hero[1], f.arena.y + hero[2]
  for k, v in pairs(set or {}) do e[k] = v end
  ns.AI.Announce(f, {})
  ns.Boss.OnPlayerPhase(f, {})
  ns.AI.Refresh(f, {})
  ns.FightHover.Invalidate()
  ns.GridRenderer.Refresh()
  ns.FightPanels.Update()
  return h
end

local function unitFrame(ns, id)
  for i = 1, ns.GridRenderer.unitsShown do
    if ns.GridRenderer.units[i].unitId == id then return ns.GridRenderer.units[i] end
  end
end

local function count(set) local n = 0 for _ in pairs(set) do n = n + 1 end return n end

local function types(beats, kind)
  local list = {}
  for _, b in ipairs(beats) do for _, fx in ipairs(b.fx) do if fx.kind == kind then list[#list + 1] = fx end end end
  return list
end

test("/dreamfold boss opens the door, Enter leads to the antechamber, his hall starts the fight", function()
  local ns = boot()
  wow.slash("boss") -- with no run in progress
  ns.State.SkipTalents(ns.Explore.GetGame().run); ns.Act.Update() -- the dev jump leaves both picks due
  eq(ns.Act.doorPanel:IsShown(), true)
  DreamfoldBossDoorEnter:Click()
  local game = ns.Explore.GetGame()
  eq(game.run.stage, "boss"); eq(ns.Act.doorPanel:IsShown(), false)
  eq(ns.UI.blocks.strip.location:GetText(), ns.L.locationBoss)
  eq(ns.UI.blocks.you.status:GetText(), ns.L.goldPrefix:format(0) .. ns.L.actStatus:format(2, 3))
  eq(DreamfoldCamp:IsShown(), true); eq(DreamfoldEat:IsShown(), true)
  eq(rawget(ns.UI.blocks.strip, "boss"), nil, "no boss bar on the strip (session 16)")
  local ns2, _, f = intoBoss()
  ok(f and f.kind == "boss"); ok(logHas(ns2, ns2.L.logBossStart))
end)

test("/dreamfold boss takes a portrait to try, refuses nonsense, and leaves a fight", function()
  local ns = boot()
  wow.slash("boss 227")
  eq(ns.CreatureData["creature.vault.moroes"][1], 227)
  wow.slash("boss nonsense")
  eq(ns.CreatureData["creature.vault.moroes"][1], 227)
  local ns2, game, f = intoBoss()
  wow.slash("boss")
  local after = ns2.Explore.GetGame()
  eq(after.run.stage, "bossDoor"); eq(after:Fight(), nil)
end)

test("he's drawn over 2x2 tiles with a gold ring, waiting in the hall and in the fight", function()
  local ns, _, _, e = intoBoss()
  local size = ns.db.settings.tileSize
  local u = unitFrame(ns, e.id)
  eq(u:GetWidth(), 2 * size); eq(u:GetHeight(), 2 * size)
  eq(unitFrame(ns, 1):GetWidth(), size, "you stay one tile")
end)

test("as TARGET he shows his phase and HP, with a mark where each phase begins; no calm bar (session 16)", function()
  local ns, _, f, e = intoBoss()
  local t = ns.UI.blocks.target
  eq(ns.UI.blocks.strip.unravel:IsShown(), false)
  ns.FightPanels.selectedId = e.id
  ns.FightPanels.UpdatePanels()
  ok(t.kind:GetText():find("Phase 1 of 3", 1, true)); eq(t.hp.text:GetText(), e.hp .. " / " .. e.maxHp)
  for _, m in ipairs(t.marks) do ok(m:IsShown(), "phase mark") end
  e.hp, e.phase = 41, 2
  ns.FightPanels.UpdatePanels()
  ok(t.kind:GetText():find("Phase 2 of 3", 1, true)); eq(t.hp.text:GetText(), "41 / " .. e.maxHp)
end)

test("a Vanish marks its 2x2 landing and the ring it strikes; text and threat zone agree", function()
  local ns, _, f, e = intoBoss()
  arrange(ns, f, e, { 1, 3 }, { 7, 4 }, { vanishNext = true })
  eq(e.intent.kind, "vanish")
  local m = ns.GridRenderer.FightMarks(f)
  eq(count(m.vanish), 4); eq(count(m.vanishZone), 16)
  eq(ns.FightPanels.IntentText(f, e), ns.L.intentVanish:format(ns.Balance.monsters.moroes.vanish.damage) .. " " .. ns.FightPanels.StopText(f, "vanish"))
  local zone = ns.FightHover.Threat(e)
  eq(count(zone), 16)
  for k in pairs(m.vanishZone) do ok(zone[k]) end
end)

test("a Frozen boss's lost Vanish says so and leaves no marks", function()
  local ns, _, f, e = intoBoss()
  arrange(ns, f, e, { 1, 3 }, { 7, 4 }, { vanishNext = true })
  e.frozen, e.frozenRound = true, f.round
  ns.AI.Refresh(f, {})
  eq(e.intent.cancelled, true)
  ok(ns.FightPanels.IntentText(f, e):find(ns.L.intentVanishCancelled, 1, true))
  eq(count(ns.GridRenderer.FightMarks(f).vanish), 0)
end)

test("his cane's threat zone reaches round his whole body", function()
  local ns, _, f, e = intoBoss()
  arrange(ns, f, e, { 4, 3 }, { 11, 4 }, { frozen = true, frozenRound = f.round })
  local zone = ns.FightHover.Threat(e)
  eq(count(zone), 16, "rooted: his 4 tiles and the 12 round them")
  ok(zone[ns.Combat.Key(e.x + 2, e.y + 2)], "the far corner")
end)

test("phase 2 marks the guests' tiles; then they arrive, at full strength on the board", function()
  local ns, _, f, e = intoBoss()
  arrange(ns, f, e, { 1, 3 }, { 9, 4 }, { hp = 48 })
  eq(e.intent.kind, "phase"); eq(count(ns.GridRenderer.FightMarks(f).guest), 2)
  eq(ns.FightPanels.IntentText(f, e), ns.L.intentPhase[2] .. " " .. ns.L.controlNothing)
  eq(count(ns.FightHover.Threat(e)), 0)
  ns.Combat.Hero(f).action = true
  ns.FightPanels.selectedId = e.id -- him in TARGET
  ns.Fight.EndTurn()
  ok(ns.UI.blocks.target.kind:GetText():find("Phase 1 of 3", 1, true), "not before it's shown")
  settle(ns)
  ok(ns.UI.blocks.target.kind:GetText():find("Phase 2 of 3", 1, true))
  local guests = 0
  for _, u in ipairs(f.units) do
    if u.side == "enemy" and ns.Monsters[u.kind].guest then
      guests = guests + 1
      eq(ns.Fight.Name(f, u), "Dinner Guest"); ok(unitFrame(ns, u.id))
    end
  end
  eq(guests, 2)
end)

test("phase 3's lanes are marked, and hovering one names the chimes", function()
  local ns, _, f, e = intoBoss()
  local h = arrange(ns, f, e, { 0, 0 }, { 11, 7 }, { hp = 20, phase = 3 })
  f.chimes = { { axis = "row", at = h.y }, { axis = "col", at = f.arena.x + 5 } }
  ns.AI.Refresh(f, {}); ns.FightHover.Invalidate(); ns.GridRenderer.Refresh()
  eq(count(ns.GridRenderer.FightMarks(f).chime), 13 + 9 - 1)
  for _, l in ipairs(f.chimes) do l.half = 1 end -- 3 wide: bells down the middle, the band washed
  local m = ns.GridRenderer.FightMarks(f)
  eq(count(m.chime), 13 + 9 - 1); eq(count(m.chimeZone), 3 * 13 + 3 * 9 - 9)
  for _, l in ipairs(f.chimes) do l.half = nil end
  local d = ns.FightHover.Danger({ op = "move", x = h.x - 1, y = h.y })
  eq(d.chimes, ns.Balance.monsters.moroes.chime.damage); eq(d.other, 0)
end)

test("playback: Vanish fades him, moves him and flashes its zone; chimes flash their lanes", function()
  local ns, _, f, e = intoBoss()
  arrange(ns, f, e, { 1, 3 }, { 7, 4 }, { vanishNext = true, hp = 20, phase = 3 })
  local before = ns.Fight.Snapshot(f)
  local okDo, events = ns.Combat.Do(f, { op = "end" })
  ok(okDo)
  local beats = ns.Fight.Beats(f, events, before, false)
  local alpha, flash = types(beats, "alpha"), types(beats, "flash")
  eq(alpha[1].a, 0.15); eq(alpha[2].a, 1); eq(types(beats, "pos")[1].unit, e.id)
  eq(#flash[1].tiles, 16)
  ok(#flash[2].tiles >= 9, "the lanes")
  ns.Fight.Report(f, events)
  local all = {}
  for _, ev in ipairs(events) do all[ev.type] = true end
  ok(all.vanish and all.chime)
end)

test("your spells fly to the middle of him", function()
  local ns, _, f, e = intoBoss()
  arrange(ns, f, e, { 3, 3 }, { 7, 4 })
  local before = ns.Fight.Snapshot(f)
  local okDo, events = ns.Combat.Do(f, { op = "use", ability = "frostbolt", target = e.id })
  ok(okDo)
  local m = types(ns.Fight.Beats(f, events, before, true), "missile")[1]
  eq(m.to.x, before[e.id].x + 0.5); eq(m.to.y, before[e.id].y + 0.5)
end)

test("act 1's Heart falls: a fade through black to act 2's floor 1 at full HP (B1)", function()
  local ns, game, f, e = intoBoss()
  arrange(ns, f, e, { 3, 3 }, { 7, 4 }, { hp = 1, phase = 3 })
  ns.Fight.Click(e.x + 1, e.y + 1, "LeftButton")
  eq(game.run.stage, "actDone")
  settle(ns)
  ok(logHas(ns, ns.L.logActWon))
  -- The Heart's relics come first (D205): three cards and a button to leave them.
  eq(DreamfoldTalentPanel:IsShown(), true); eq(DreamfoldRelicLeave:IsShown(), true); eq(game.run.act, 1)
  ok(logHas(ns, ns.L.logRelicOffer))
  for i = 1, 3 do ok(DreamfoldTalentPanel and ns.TalentsUI.cards[i]:IsShown()) end
  local id = ns.TalentsUI.cards[1].relicId
  DreamfoldTalentCard1:Click()
  if id == "ember" then eq(game.run.ember, true) else eq(game.run.relics[1], id) end
  ok(logHas(ns, ns.L.relicNames[id]))
  wow.tick(); ns.UI.EndFade()
  eq(ns.Explore.GetGame(), game, "the same run goes on")
  eq(game.run.act, 2); eq(game.run.floorIndex, 1); eq(game.run.stage, "floor")
  eq(game.run.hp, ns.State.MaxHp(game.run))
  ok(logHas(ns, ns.L.logActStart:format(2)))
  eq(ns.Summary.IsShown(), false); eq(ns.Gate.IsShown(), false)
end)

test("the last blow plays out, then the summary; Close goes back to the start", function()
  local ns, game, f, e = intoBoss()
  game.run.act = 3 -- the last act's Heart wins the run (B1)
  arrange(ns, f, e, { 3, 3 }, { 7, 4 }, { hp = 1, phase = 3 })
  ns.Fight.Click(e.x + 1, e.y + 1, "LeftButton") -- any of his tiles
  eq(game.run.stage, "won")
  eq(ns.Summary.IsShown(), false, "not while it plays")
  settle(ns)
  -- A moment on the cleared board, then the run ends and you wake calmly at the Gate.
  eq(ns.Summary.IsShown(), false); eq(game.run.stage, "won")
  ok(logHas(ns, ns.L.logActWon))
  wow.tick(); ns.UI.EndFade() -- then the fade through black (session 16)
  eq(ns.Explore.GetGame(), nil); eq(ns.Gate.IsWaking(), true)
  eq(DreamfoldGateYou._anim, 40, "falling back through the portal")
  wow.tick(); eq(DreamfoldGateYou._anim, 39, "landing")
  wow.tick(); eq(DreamfoldGateYou._anim, 68, "cheering")
  wow.tick(); wow.tick()
  eq(ns.Summary.IsShown(), true)
  eq(ns.Summary.panel.title:GetText(), ns.L.summaryTitleWon)
  ok(ns.Summary.panel.body:GetText():find(ns.L.summaryWon:format(3, game.run.bossRounds, game.run.hp, 60), 1, true))
  ok(ns.db.lastSummary.copy:find("won A3 R" .. game.run.bossRounds, 1, true))
  eq(DreamfoldEat:IsShown(), false); eq(DreamfoldConjure:IsShown(), false)
  eq(ns.UI.blocks.grid.empty:GetText(), ns.L.gridEmpty, "a win doesn't say you fell (session 14 bug)")
  DreamfoldSummaryClose:Click()
  eq(DreamfoldRunDB.run, nil); eq(DreamfoldEnterButton:IsShown(), true); eq(ns.Summary.IsShown(), false)
  eq(ns.Gate.IsShown(), true)
end)

test("what stops an ability is named only for the control your spec has", function()
  local ns, _, f, e = intoBoss()
  local FP, L = ns.FightPanels, ns.L
  local row = ns.UI.blocks.target.debuffs
  arrange(ns, f, e, { 1, 3 }, { 7, 4 }, { vanishNext = true })
  ok(FP.IntentText(f, e):find("Stopped by: root (Frozen).", 1, true))
  eq(FP.StopText(f, "bolt"), nil, "Frost has no interrupt")
  eq(#row.icons, 0, "no Chill icon before you Chill him (D184)")
  ns.Specs.frost.control = { interrupt = true, stun = true }
  eq(FP.StopText(f, "bolt"), "Stopped by: interrupt, stun."); eq(FP.StopText(f, "vanish"), "Stopped by: stun.")
  eq(FP.StopText(f, "phase"), L.controlNothing)
  ns.Specs.frost.freezes, ns.Specs.frost.control = nil, {}
  FP.UpdatePanels()
  eq(FP.IntentText(f, e), L.intentVanish:format(e.intent.damage)); eq(#row.icons, 0)
  arrange(ns, f, e, { 1, 3 }, { 7, 4 }, { hp = 48 })
  eq(FP.IntentText(f, e), L.intentPhase[2])
end)

test("Frost Nova's preview on him shows the Chill it adds, not a freeze", function()
  local ns, _, f, e = intoBoss()
  arrange(ns, f, e, { 5, 3 }, { 4, 4 }, { hp = 48 })
  ns.Fight.Select("frostnova")
  ns.FightHover.Set(e.x, e.y + 1, false)
  local text = ns.FightPanels.PreviewText(f, e)
  ok(text:find(ns.L.previewChill:format(2, 4), 1, true), text)
  ok(not text:find("freezes", 1, true))
end)
