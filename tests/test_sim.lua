-- The headless balance sim (Tools/sim.lua, D63) runs, and its bots finish fights.
-- A small smoke batch only; the full report is `Tools\lua\lua5.1.exe Tools\sim.lua 200`.

local Sim = loadfile("Tools/sim.lua")("lib")

test("the sim plays real fights to the end with both bots", function()
  for _, bot in ipairs({ "basic", "good" }) do
    local results = Sim.Batch(4, bot)
    eq(#results, 4)
    for i, r in ipairs(results) do
      ok(r.won ~= nil and r.rounds >= 1, bot .. " fight " .. i .. " finished")
    end
  end
end)

test("the full-run sim plays act 1 to the boss door or a death", function()
  local Run = loadfile("Tools/runsim.lua")("lib")
  for _, bot in ipairs({ "basic", "good" }) do
    for _, r in ipairs(Run.Batch(2, bot)) do
      ok(r.fights >= 1 and r.fights <= 6, bot .. " played " .. r.fights .. " fights")
      if r.door then
        eq(r.fights, 6); ok(r.rest == "rest" or r.rest == "forage")
      else
        ok(r.diedAt, bot .. " run ended without a death or the door")
      end
    end
  end
end)

test("the Good bot wins its smoke batch", function()
  for _, r in ipairs(Sim.Batch(4, "good")) do ok(r.won, "won in " .. r.rounds .. " rounds") end
end)
