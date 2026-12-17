-- An Arms run (D201, D221): the Gate's pick sets the spec before the run's defaults, and Battle
-- Shout is spent for the act.

local wow = require("wow_stub")

local function boot()
  wow.install()
  DreamfoldDB, DreamfoldRunDB, DreamfoldDevDB = nil, nil, nil
  local ns = wow.loadAddon()
  wow.fire("ADDON_LOADED", "Dreamfold")
  wow.slash("")
  ns.db.meta.spec = "arms"
  ns.Explore.StartRun("77")
  local game = ns.Explore.GetGame()
  local function enter()
    game.run.fight = nil
    local r = game.floor.rooms[2]
    game.run.player.x, game.run.player.y = r.x, r.y
    game:StartFight(2)
    return game:Fight(), ns.Combat.Hero(game:Fight())
  end
  return ns, game, enter
end

test("an Arms run starts with 70 HP, a white Axe and a white Breastplate", function()
  local ns, game = boot()
  local run = game.run
  eq(run.spec, "arms"); eq(run.hp, 70)
  eq(run.gear.weapon.base, "axe"); eq(run.gear.weapon.q, 1)
  eq(run.gear.armor.base, "breastplate")
end)

test("Battle Shout is the act's: spent in one fight, gone in the next, back in the next act", function()
  local ns, game, enter = boot()
  local f, h = enter()
  eq(h.rage, 0); ok(h.shoutReady)
  ok(ns.Combat.Use(f, nil, "battleshout"))
  for _, e in ipairs(ns.Combat.Living(f, "enemy")) do e.hp = 1 end
  for _, e in ipairs(ns.Combat.Living(f, "enemy")) do ns.Combat.Damage(f, e, 5, {}, { source = h.id }) end
  game:EndFight({})
  eq(game.run.shouted, true)
  local _, h2 = enter()
  eq(h2.shoutReady, nil)
  game.run.fight, game.run.stage = nil, "actDone"
  ok(game:NextAct())
  eq(game.run.shouted, nil)
end)
