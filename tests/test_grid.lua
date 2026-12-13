-- The grid renderer (UI/GridRenderer.lua) against the stubbed client.

local wow = require("wow_stub")

-- Boots the add-on, opens the window, starts a run and gives the viewport a real size.
local function boot(seed, w, h, db)
  wow.install()
  DreamfoldDB = db
  local ns = wow.loadAddon()
  wow.fire("ADDON_LOADED", "Dreamfold")
  wow.slash("")
  ns.Explore.StartRun(seed or "77")
  local GR = ns.GridRenderer
  GR.viewport:SetSize(w or 600, h or 440)
  GR.Rebuild()
  return ns, GR, GR.GetGame()
end

local function cellFor(GR, x, y)
  local col, row = x - GR.camX, y - GR.camY
  if col < 0 or row < 0 or col >= GR.cols or row >= GR.rows then return nil end
  return GR.cells[row * GR.cols + col + 1]
end

test("the cell pool fits the pane: 15x11 whole tiles at 40 px", function()
  local ns, GR = boot()
  eq(GR.viewCols, 15); eq(GR.viewRows, 11)
  eq(GR.cols, 16); eq(GR.rows, 12)
end)

test("the camera starts on the player and stays inside the floor", function()
  local ns, GR, game = boot()
  local p, f = game.run.player, game.floor
  ok(p.x >= GR.camX and p.x < GR.camX + GR.viewCols, "player in view (x)")
  ok(p.y >= GR.camY and p.y < GR.camY + GR.viewRows, "player in view (y)")
  ok(GR.camX >= 1 and GR.camX <= f.w - GR.viewCols + 1, "x clamped")
  ok(GR.camY >= 1 and GR.camY <= f.h - GR.viewRows + 1, "y clamped")
end)

test("leaving the middle third glides the camera instead of jumping (D79)", function()
  local ns, GR, game = boot()
  local startX = GR.posX
  -- Put the player just past the right edge of the middle third.
  game.run.player.x = GR.posX + math.ceil(GR.viewCols * 2 / 3)
  GR.Follow()
  ok(GR.IsGliding(), "a glide started")
  eq(GR.posX, startX, "nothing moves until time passes")
  GR.Advance(GR.GLIDE / 4)
  ok(GR.posX > startX, "part way after a quarter of the time")
  ok(GR.IsGliding())
  GR.Advance(GR.GLIDE)
  eq(GR.IsGliding(), false, "done")
  eq(GR.posX, GR.camX, "lands on a whole tile")
  local relX = game.run.player.x - GR.posX
  ok(relX >= GR.viewCols / 3 and relX < GR.viewCols * 2 / 3, "player back in the middle third")
end)

test("steps during a glide don't restart it", function()
  local ns, GR, game = boot()
  game.run.player.x = GR.posX + math.ceil(GR.viewCols * 2 / 3)
  GR.Follow()
  ok(GR.IsGliding(), "a glide started")
  GR.Advance(GR.GLIDE / 2)
  local mid = GR.posX
  game.run.player.x = game.run.player.x + 1
  GR.Follow()
  GR.Advance(GR.GLIDE / 4)
  ok(GR.posX >= mid, "still heading the same way")
end)

test("a click mid-glide maps to the tile actually under the cursor", function()
  local ns, GR = boot()
  GR.posX, GR.posY = 10.5, 4 -- half a tile into a glide
  rawset(GR.viewport, "_GetLeft", 0)
  rawset(GR.viewport, "_GetTop", 500)
  wow.cursor = { 10, 500 - 10 } -- 10 px into the first visible column: still tile 10
  local x = GR.TileAtCursor()
  eq(x, 10)
  wow.cursor = { 25, 490 } -- 25 px in: past the tile edge at 20 px
  eq((GR.TileAtCursor()), 11)
end)

test("a floor smaller than the pane is centered", function()
  local ns, GR, game = boot("77", 4000, 3000)
  ok(GR.camX < 1 and GR.camY < 1, "camera starts left of and above the floor")
end)

test("unexplored tiles aren't drawn; the entry room is lit; nothing visible is fogged", function()
  local ns, GR, game = boot()
  local r = game.floor.rooms[1]
  local lit = cellFor(GR, r.x, r.y)
  eq(lit.ground:IsShown(), true)
  eq(lit.fog:IsShown(), false)
  -- Some tile in view that hasn't been explored.
  local found = false
  for y = GR.camY, GR.camY + GR.viewRows - 1 do
    for x = GR.camX, GR.camX + GR.viewCols - 1 do
      if game:tile(x, y) ~= ns.MapGen.T.VOID and not game:IsExplored(x, y) then
        eq(cellFor(GR, x, y).ground:IsShown(), false)
        found = true
      end
    end
  end
  ok(found, "an unexplored tile was in view")
end)

test("explored tiles out of sight are dimmed", function()
  local ns, GR, game = boot()
  local r2 = game.floor.rooms[2]
  -- Walk (instantly) into the first fight room, then look back at the entry room.
  local path = ns.Pathfinding.Find(function(x, y) return game:IsWalkable(x, y) end, game.floor.w,
    game.run.player.x, game.run.player.y, r2.x + r2.w - 1, r2.y)
  for _, s in ipairs(path) do game:StepTo(s.x, s.y) end
  local r1 = game.floor.rooms[1]
  GR.camX, GR.camY = r1.x, r1.y -- point the camera back at the entry room
  GR.Refresh()
  local c = cellFor(GR, r1.x + 1, r1.y)
  eq(game:IsExplored(r1.x + 1, r1.y), true)
  eq(game:IsVisible(r1.x + 1, r1.y), false)
  eq(c.ground:IsShown(), true, "still drawn")
  eq(c.fog:IsShown(), true, "but dimmed")
end)

test("the player is drawn with a green ring; enemies only when in sight", function()
  local ns, GR, game = boot()
  local u = GR.units[1]
  eq(u:IsShown(), true)
  -- The hero is a live model in the run's spec set, over a dark disc (session 15).
  local m = GR.HeroModelOf(u)
  ok(m and m:IsShown(), "the hero's live model")
  eq(m._unit, "player")
  eq(#m._tried, #ns.Specs.frost.outfit)
  eq(m.disc._texture, ns.Assets.Get("gate.circle"))
  eq(u.portrait._texture, nil, "the token's own portrait stays empty")
  -- Its corners are rounded off by masked copies of the hero's tile (floor and grid line).
  local c = GR.HeroCoversOf(u)
  ok(c and c.ground:IsShown(), "floor patch over the corners")
  eq(c.ground._masks[1], c.mask); eq(c.grid._masks[1], c.mask)
  eq(c.mask._texture, ns.Assets.Get("mask.circle.out"))
  local code = game:tile(game.run.player.x, game.run.player.y)
  eq(c.ground._texture, ns.Assets.Get(GR.GROUND_KEY[code]))
  -- A wash on the hero's tile (an area, a lock) reaches the patches; other tiles' don't.
  local px, py = game.run.player.x, game.run.player.y
  eq(c.tele:IsShown(), false)
  GR.HeroWash(px + 1, py, { 1, 0, 0, 0.4 })
  eq(c.tele:IsShown(), false)
  GR.HeroWash(px, py, { 1, 0, 0, 0.4 })
  eq(c.tele:IsShown(), true)
  GR.HeroWash(px, py, nil)
  eq(c.tele:IsShown(), false)
  eq(u.ring._color[2] > u.ring._color[1], true, "green ring")
  local visibleEnemies = 0
  for _, e in ipairs(game:Enemies()) do
    if game:IsVisible(e.x, e.y) then visibleEnemies = visibleEnemies + 1 end
  end
  eq(GR.unitsShown, 1 + visibleEnemies)
end)

test("enemy portraits use verified Vault displays", function()
  local ns, GR, game = boot()
  local r2 = game.floor.rooms[2]
  game.run.player.x, game.run.player.y = r2.x, r2.y -- stand in the fight room: all in sight
  game:updateSight()
  GR.Follow(true)
  ok(GR.unitsShown >= 3, "player plus 2-4 enemies")
  local allowed = {}
  for key, ids in pairs(ns.CreatureData) do
    if key:find("^creature%.vault%.") then for _, id in ipairs(ids) do allowed[id] = true end end
  end
  for i = 2, GR.unitsShown do
    ok(allowed[GR.units[i].portrait._portrait], "display from the registry")
    eq(GR.units[i].ring._color[1] > GR.units[i].ring._color[2], true, "red ring")
  end
end)

test("the exit icon is grey until both fights are cleared", function()
  local ns, GR, game = boot()
  local ex = game.floor.exit
  game.run.player.x, game.run.player.y = ex.x, ex.y
  game:updateSight()
  GR.Follow(true)
  eq(cellFor(GR, ex.x, ex.y).icon._desaturated, true)
  game.run.cleared[2], game.run.cleared[3] = true, true
  GR.Refresh()
  eq(cellFor(GR, ex.x, ex.y).icon._desaturated, false)
end)

test("a click maps to the floor tile under the cursor", function()
  local ns, GR, game = boot()
  rawset(GR.viewport, "_GetLeft", 100)
  rawset(GR.viewport, "_GetTop", 700)
  wow.cursor = { 100 + 2 * 40 + 5, 700 - 3 * 40 - 5 } -- column 3, row 4 of the view
  local x, y = GR.TileAtCursor()
  eq(x, GR.camX + 2); eq(y, GR.camY + 3)
end)

test("tile size 48 shrinks the view and grows the window minimum (D67, D75)", function()
  local ns, GR = boot()
  ns.UI.SetTileSize(48)
  eq(GR.viewCols, 12); eq(GR.viewRows, 9)
  eq(DreamfoldDB.settings.tileSize, 48)
  ok(DreamfoldMainFrame:GetWidth() >= ns.UI.MinSize(48), "window grew to the new minimum")
end)

test("/dreamfold tiles rejects sizes other than 32, 40 and 48", function()
  local ns = boot()
  wow.slash("tiles 50")
  eq(DreamfoldDB.settings.tileSize, 40)
  ok(wow.printed[#wow.printed]:find("32 | 40 | 48", 1, true))
end)

test("the grid's art all resolves through the registry", function()
  local ns = boot()
  eq(#ns.Assets.misses, 0)
end)

-- Session 09: pre-fight positions, Warden spawn, the fight camera --------------

test("the room shows its fight group where the fight starts them", function()
  local ns, GR, game = boot()
  for id, r in ipairs(game.floor.rooms) do
    if r.kind == "fight" then
      local shown = {}
      for _, e in ipairs(game:Enemies()) do
        if e.room == id then shown[#shown + 1] = e end
      end
      local f = ns.Combat.New({ arena = { x = r.x, y = r.y, w = r.w, h = r.h }, seed = 1,
        heroes = { { spec = "frost", x = r.x, y = r.y } }, enemies = game:FightGroup(id) })
      local living = ns.Combat.Living(f, "enemy")
      eq(#living, #shown, "room " .. id)
      for i, u in ipairs(living) do
        eq(u.kind, shown[i].kind); eq(u.x, shown[i].x); eq(u.y, shown[i].y)
      end
    end
  end
end)

test("a Warden starts next to the ally it will guard", function()
  local ns, GR, game = boot()
  local saved = ns.Encounters.normal
  ns.Encounters.normal = { { "swarmer", "warden", "caster" } }
  local checked = 0
  for id, r in ipairs(game.floor.rooms) do
    if r.kind == "fight" and #r.spots >= 3 then
      local g = game:FightGroup(id)
      eq(g[2].kind, "warden")
      eq(math.max(math.abs(g[2].x - g[3].x), math.abs(g[2].y - g[3].y)), 1, "beside the Caster")
      checked = checked + 1
    end
  end
  ns.Encounters.normal = saved
  ok(checked > 0, "some room has 3 spots")
end)

test("a fight that fits the view holds its room centered; right-drag pans", function()
  local ns, GR, game = boot(nil, 900, 700)
  local fight = { arena = { x = 10, y = 6, w = 9, h = 7 } }
  local cx, cy = GR.RoomCamera(fight)
  ok(cx, "fits")
  eq((10 - 1) - cx, math.floor((GR.viewCols - 11) / 2), "equal margins left and right")
  eq((6 - 1) - cy, math.floor((GR.viewRows - 9) / 2), "and top and bottom")
  eq(GR.RoomCamera({ arena = { x = 1, y = 1, w = 200, h = 7 } }), nil, "too wide: follow the hero")
  local x0 = GR.posX
  GR.StartPan()
  GR.UpdatePan(-80 * GR.viewport:GetEffectiveScale(), 0) -- the stub cursor starts at 0, 0
  ok(GR.posX > x0, "dragging left moves the view right")
  eq(GR.StopPan(), true, "a drag, not a click")
  GR.Follow(true)
  eq(GR.panning, nil)
  -- A right-click that barely moves stays a click (cancel), and doesn't pan.
  local x1 = GR.posX
  GR.StartPan()
  GR.UpdatePan(2 * GR.viewport:GetEffectiveScale(), 0)
  eq(GR.posX, x1)
  eq(GR.StopPan(), false)
end)
