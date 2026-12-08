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

test("the Good bot wins its smoke batch", function()
  for _, r in ipairs(Sim.Batch(4, "good")) do ok(r.won, "won in " .. r.rounds .. " rounds") end
end)
