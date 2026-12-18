-- The Unformed Heart in the window (B1 CP4): act 2's hall, marks, texts, playback and the lab.

local wow = require("wow_stub")

local function boot(runDB)
  wow.install()
  DreamfoldRunDB = runDB
  local ns = wow.loadAddon()
  wow.fire("ADDON_LOADED", "Dreamfold")
  local dev = wow.loadDevAddon() -- for its jumps and the lab (Tools/DreamfoldDev)
  wow.slash("")
  ns.GridRenderer.viewport:SetSize(600, 440)
  ns.GridRenderer.Rebuild()
  return ns, dev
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

-- In act 2's hall (or another act's), the fight begun.
local function intoHeart(act)
  local ns, dev = boot()
  wow.slash("seed heartui"); wow.slash("act " .. (act or 2)); wow.slash("boss")
  ns.State.SkipTalents(ns.Explore.GetGame().run); ns.Act.Update()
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

local function count(set) local n = 0 for _ in pairs(set) do n = n + 1 end return n end

test("act 2's hall holds the Unformed Heart, and says so", function()
  local ns, game, f, e = intoHeart()
  local L, t = ns.L, ns.UI.blocks.target
  eq(game.run.act, 2); eq(e.kind, "heartCaster")
  eq(ns.UI.blocks.strip.location:GetText(), L.heart.locationBoss); ok(logHas(ns, L.heart.logBossStart))
  ns.FightPanels.selectedId = e.id; ns.FightPanels.UpdatePanels()
  eq(t.name:GetText(), "The Unformed Heart"); ok(t.kind:GetText():find("^Boss  ·  Phase 1 of 3"), t.kind:GetText())
  ok(t.marks[1]:IsShown() and t.marks[2]:IsShown())
  ns.FightPanels.UnitTooltip(UIParent, e.id, true) -- every line of it formats
  eq(#ns.FightPanels.TrickLines(e), 3, "bolts, burst, adds")
end)

test("its bolts, summon and burst are marked and worded, each phase", function()
  local ns, _, f, e = intoHeart()
  local FP, GR, L, C = ns.FightPanels, ns.GridRenderer, ns.L, ns.Combat
  arrange(ns, f, e, { 8, 3 }, { 3, 4 })
  eq(e.intent.kind, "bolt"); ok(FP.IntentText(f, e):find("all three marked tiles"), FP.IntentText(f, e))
  eq(count(GR.marks.bolt), 3)
  ok(next(ns.FightHover.Threat(e)) ~= nil, "its own body doesn't block its threat zone")
  arrange(ns, f, e, { 8, 3 }, { 3, 4 }, { hp = ns.Boss.PhaseHp(e, 2) })
  ok(FP.IntentText(f, e):find(L.heart.intentPhase[2], 1, true))
  arrange(ns, f, e, { 8, 3 }, { 3, 4 }, { phase = 2, turn = 1 })
  eq(e.intent.kind, "summon"); eq(FP.IntentText(f, e), "Summons on the marked tiles: Swarmer, Archer."); eq(count(GR.marks.called), 2)
  eq(count(ns.FightHover.Threat(e)), 0, "a summon hits no one")
  arrange(ns, f, e, { 8, 3 }, { 4, 4 }, { phase = 3, turn = 1, hp = 20 })
  eq(e.intent.kind, "burst"); eq(FP.IntentText(f, e), L.intentBurst:format(1, e.intent.damage, L.burstOut[1]))
  eq(count(GR.marks.burst), 1); eq(count(GR.marks.burstZone), 25); eq(count(ns.FightHover.Threat(e)), 25)
  local h = C.Hero(f)
  local _, kind = GR.WashAt(h.x, h.y)
  eq(kind, "burst")
  FP.UnitTooltip(UIParent, e.id, true)
end)

test("a summon and a burst play back and reach the log; its add is named and solid", function()
  local ns, _, f, e = intoHeart()
  local C = ns.Combat
  C.Hero(f).hp, C.Hero(f).maxHp = 500, 500
  arrange(ns, f, e, { 8, 3 }, { 3, 4 }, { phase = 2, turn = 1 })
  ns.Fight.Send({ op = "end" }); settle(ns)
  ok(logHas(ns, "The Unformed Heart summons: Swarmer."), table.concat(ns.UI.logLines, "\n"))
  local add = C.Living(f, "enemy")[2]
  eq(add.calledBy, e.id); ns.FightPanels.UnitTooltip(UIParent, add.id, true)
  arrange(ns, f, e, { 8, 3 }, { 3, 4 }, { phase = 3, turn = 1, hp = 20 })
  local hp = C.Hero(f).hp
  ns.Fight.Send({ op = "end" }); settle(ns)
  ok(logHas(ns, "The Unformed Heart bursts.")); ok(C.Hero(f).hp < hp)
end)

local function walkIn(ns)
  local game = ns.Explore.GetGame()
  local r = game.floor.rooms[game.run.lab.room]
  local path = ns.Pathfinding.Find(function(x, y) return game:IsWalkable(x, y) end, game.floor.w,
    game.run.player.x, game.run.player.y, r.x + math.floor(r.w / 2), r.y + math.floor(r.h / 2))
  for i, t in ipairs(path) do
    ns.Explore.Step(t.x - game.run.player.x, t.y - game.run.player.y)
    if game:Fight() then return game:Fight(), i end
  end
  error("no fight started")
end

test("the lab sets the Heart up and walks it through its phases", function()
  local ns, dev = boot()
  eq(dev.FightLab.Start({ act = 2, enemies = { "heartCaster" }, quick = true, me = true, them = true }), true)
  walkIn(ns)
  local f = ns.Fight.Get()
  local e = ns.Boss.Find(f)
  eq(e.kind, "heartCaster")
  for phase = 2, 3 do
    eq(dev.FightLab.NextPhase(), true); eq(e.intent.kind, "phase")
    ns.Fight.Send({ op = "end" }); settle(ns)
    eq(e.phase, phase); eq(e.intent.kind, phase == 2 and "summon" or "burst")
  end
end)

test("act 3's hall holds the brute: named, worded, and every phase line its own", function()
  local ns, game, f, e = intoHeart(3)
  local L, FP = ns.L, ns.FightPanels
  eq(game.run.act, 3); eq(e.kind, "heartBrute")
  eq(ns.UI.blocks.strip.location:GetText(), L.heart.locationBoss); ok(logHas(ns, L.heart.logBossStart))
  eq(#FP.TrickLines(e), 3, "charge, shockwave, adds")
  for phase = 1, 3 do e.phase = phase; FP.UnitTooltip(UIParent, e.id, true) end
  e.phase = 2
  arrange(ns, f, e, { 8, 3 }, { 3, 4 }, { hp = ns.Boss.PhaseHp(e, 3) })
  ok(FP.IntentText(f, e):find(L.heartBrute.intentPhase[3], 1, true))
  eq(ns.UI.BossText("heartCaster", "intentPhase"), L.heart.intentPhase, "act 2's are as they were")
end)

test("the brute's Charge shows what it sweeps, one icon on you, and how far it can reach", function()
  local ns, _, f, e = intoHeart(3)
  local GR, H, C = ns.GridRenderer, ns.FightHover, ns.Combat
  local h = arrange(ns, f, e, { 8, 3 }, { 2, 4 }, { turn = 2 })
  eq(e.intent.kind, "charge"); eq(ns.FightPanels.IntentText(f, e):find("Charges down", 1, true), 1)
  eq(count(GR.marks.charge), 1); ok(GR.marks.charge[C.Key(h.x, h.y)]); ok(count(GR.marks.chargeZone) >= 8)
  local far = H.Threat(e)
  ok(far[C.Key(h.x, h.y)], "you're in its threat zone")
  arrange(ns, f, e, { 8, 3 }, { 2, 4 }, { turn = 1 })
  eq(H.Threat(e)[C.Key(h.x, h.y)], nil, "on a hit turn you're out of it")
end)

test("shockwaves are marked, worded by their sides, played back and logged", function()
  local ns, _, f, e = intoHeart(3)
  local FP, GR, L, C = ns.FightPanels, ns.GridRenderer, ns.L, ns.Combat
  C.Hero(f).hp, C.Hero(f).maxHp = 500, 500
  for n = 1, 3 do
    arrange(ns, f, e, { 5, 3 }, { 8, 3 }, { phase = 3, turn = 1, hp = 20, waves = n - 1 })
    eq(e.intent.kind, "wave"); eq(count(GR.marks.wave), n); eq(count(GR.marks.burstZone), #e.intent.tiles)
    eq(FP.IntentText(f, e), L.intentWave:format(n, e.intent.damage, L.waveOut[n == 1 and 1 or 2]) .. (FP.StopText(f, "wave") and " " .. FP.StopText(f, "wave") or ""))
    eq(count(ns.FightHover.Threat(e)), #e.intent.tiles)
  end
  local hp = C.Hero(f).hp
  ns.Fight.Send({ op = "end" }); settle(ns)
  ok(logHas(ns, "The Unformed Heart sends out a shockwave.")); ok(C.Hero(f).hp < hp)
end)

test("the lab walks the brute through its phases", function()
  local ns, dev = boot()
  eq(dev.FightLab.Start({ act = 3, enemies = { "heartBrute" }, quick = true, me = true, them = true }), true)
  walkIn(ns)
  local e = ns.Boss.Find(ns.Fight.Get())
  for phase = 2, 3 do
    eq(dev.FightLab.NextPhase(), true)
    ns.Fight.Send({ op = "end" }); settle(ns)
    eq(e.phase, phase); eq(e.intent.kind, phase == 2 and "summon" or "wave")
  end
end)
