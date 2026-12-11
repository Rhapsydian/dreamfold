-- Runs a sim batch across worker processes (session 12). The batch's runs are seeded by their
-- index, so splitting them by index and merging in index order gives exactly the serial result.
--
-- The parent starts `jobs` copies of the same script with "__worker k jobs n ..." in front of
-- the batch's settings; worker k plays runs k, k + jobs, k + 2*jobs, ... and prints them as a
-- Lua table. On Windows the workers start at below-normal priority, so the game and the
-- desktop always come first. jobs is 1 (serial) for scripts loaded as libraries (the tests);
-- the command line uses Par.AUTO, the cores less 4, or jobs=<n>.
-- Lua 5.1, no libraries: io.popen starts each worker without waiting, so they run together.

local Par = {}

local cores = tonumber(os.getenv("NUMBER_OF_PROCESSORS") or "") or 1
Par.AUTO = math.max(1, cores - 4)
Par.jobs = 1
Par.MARK = "--dreamfold-par--"
Par.interp = arg and arg[-1] or "lua"
Par.windows = package.config:sub(1, 1) == "\\"

-- Plain data to Lua source: numbers, strings, booleans and tables of them.
local function ser(v, out)
  local t = type(v)
  if t == "number" then out[#out + 1] = ("%.17g"):format(v)
  elseif t == "string" then out[#out + 1] = ("%q"):format(v)
  elseif t == "boolean" or t == "nil" then out[#out + 1] = tostring(v)
  elseif t == "table" then
    out[#out + 1] = "{"
    for k, x in pairs(v) do
      out[#out + 1] = "["; ser(k, out); out[#out + 1] = "]="; ser(x, out); out[#out + 1] = ","
    end
    out[#out + 1] = "}"
  else error("can't serialize a " .. t) end
end
function Par.Serialize(v) local out = {} ser(v, out) return table.concat(out) end

-- The indexes worker k of jobs plays, out of 1..n.
function Par.Indexes(k, jobs, n)
  local list = {}
  for i = k, n, jobs do list[#list + 1] = i end
  return list
end

local function quote(s) return '"' .. tostring(s):gsub('"', '\\"') .. '"' end

-- Plays play(i) for i = 1..n and returns the results in order. script and settings: how to
-- start a worker that rebuilds the same batch (it calls Par.Worker).
function Par.Batch(n, play, script, settings)
  local jobs = math.min(Par.jobs, n)
  if jobs <= 1 then
    local out = {}
    for i = 1, n do out[i] = play(i) end
    return out
  end
  local pipes = {}
  for k = 1, jobs do
    local args = { quote(Par.interp), quote(script), "__worker", k, jobs, n }
    for _, s in ipairs(settings) do args[#args + 1] = quote(s) end
    local cmd = table.concat(args, " ")
    -- start /b /wait keeps the worker's output on this pipe; /belownormal yields to the desktop.
    if Par.windows then cmd = 'start "" /b /wait /belownormal ' .. cmd end
    pipes[k] = assert(io.popen(cmd, "r"))
  end
  local out = {}
  for k, p in ipairs(pipes) do
    local text = p:read("*a")
    p:close()
    local at = text:find(Par.MARK, 1, true)
    local chunk = at and loadstring(text:sub(at + #Par.MARK))
    local part = chunk and chunk()
    if type(part) ~= "table" then error(("worker %d of %d failed:\n%s"):format(k, jobs, text)) end
    for _, idx in ipairs(Par.Indexes(k, jobs, n)) do
      out[idx] = part[idx]
      assert(out[idx] ~= nil, ("worker %d returned no result for run %d"):format(k, idx))
    end
  end
  return out
end

-- A worker's side: plays its runs and prints them. args: k, jobs, n as strings.
function Par.Worker(k, jobs, n, play)
  local part = {}
  for _, i in ipairs(Par.Indexes(tonumber(k), tonumber(jobs), tonumber(n))) do part[i] = play(i) end
  io.write(Par.MARK, "\nreturn ", Par.Serialize(part), "\n")
  io.flush()
  os.exit(0)
end

-- Takes jobs=<n> off the command line (anywhere), as Run.build does with build=.
function Par.TakeArg(argv)
  Par.jobs = Par.AUTO
  for i = #(argv or {}), 1, -1 do
    local j = argv[i]:match("^jobs=(%d+)$")
    if j then Par.jobs = math.max(1, tonumber(j)); table.remove(argv, i) end
  end
end

return Par
