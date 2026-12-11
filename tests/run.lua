-- Offline test runner (D12). Run from the repository root:
--   Tools\luajit\luajit.exe tests\run.lua [filter]   (faster; also checks Lua 5.1 parses the add-on)
--   Tools\lua\lua5.1.exe tests\run.lua [filter]     (WoW's own Lua: run before committing)
-- Loads every tests/test_*.lua (or only those whose name contains `filter`).
-- Each file calls test(name, fn); fn fails by raising an error (the helpers below do that).

package.path = "tests/?.lua;" .. package.path
local print = print -- the WoW stub replaces the global print; keep the real one

local results = { pass = 0, fail = 0, failures = {} }
local currentFile

function test(name, fn)
  local ok, err = pcall(fn)
  if ok then
    results.pass = results.pass + 1
  else
    results.fail = results.fail + 1
    table.insert(results.failures, ("%s :: %s\n    %s"):format(currentFile, name, tostring(err)))
  end
end

-- Assertion helpers -------------------------------------------------------
local function fmt(v)
  if type(v) == "string" then return ("%q"):format(v) end
  return tostring(v)
end

function eq(actual, expected, msg)
  if actual ~= expected then
    error(("%sexpected %s, got %s"):format(msg and (msg .. ": ") or "", fmt(expected), fmt(actual)), 2)
  end
end

function ok(cond, msg)
  if not cond then error(msg or "expected a true value", 2) end
end

-- Deep equality for plain tables; returns true or false plus the first differing path.
local function deep(a, b, path)
  if type(a) ~= type(b) then return false, path end
  if type(a) ~= "table" then return a == b, path end
  for k, v in pairs(a) do
    local same, where = deep(v, b[k], path .. "." .. tostring(k))
    if not same then return false, where end
  end
  for k in pairs(b) do
    if a[k] == nil then return false, path .. "." .. tostring(k) end
  end
  return true
end

function deepEq(actual, expected, msg)
  local same, where = deep(actual, expected, "value")
  if not same then error(("%stables differ at %s"):format(msg and (msg .. ": ") or "", where), 2) end
end

-- Discovery ----------------------------------------------------------------
local function listTests()
  local files = {}
  local p = io.popen('dir /b "tests\\test_*.lua" 2>nul') or io.popen("ls tests/test_*.lua 2>/dev/null")
  for line in p:lines() do
    local name = line:match("([^/\\]+)$")
    if name and name ~= "" then table.insert(files, name) end
  end
  p:close()
  table.sort(files)
  return files
end

local filter = arg and arg[1]
for _, name in ipairs(listTests()) do
  if not filter or name:find(filter, 1, true) then
    currentFile = name
    local chunk, err = loadfile("tests/" .. name)
    if not chunk then
      test("(load)", function() error(err) end)
    else
      local fileOk, fileErr = pcall(chunk)
      if not fileOk then test("(top level)", function() error(fileErr) end) end
    end
  end
end

-- Under LuaJIT (faster), the add-on still has to load in WoW's Lua 5.1, and LuaJIT accepts some
-- syntax 5.1 rejects (goto, for one). So Lua 5.1 parses every add-on file too (session 12).
if jit and not filter then
  currentFile = "run.lua"
  test("Lua 5.1 parses every add-on file", function()
    local lua51 = "Tools\\lua\\lua5.1.exe"
    local probe = io.open(lua51, "rb")
    if not probe then error("no " .. lua51 .. " to check the add-on's syntax against") end
    probe:close()
    local p = io.popen('dir /s /b "Dreamfold\\*.lua" | ' .. lua51 ..
      [[ -e "local n = 0 for f in io.lines() do n = n + 1 local ok, e = loadfile(f) if not ok then print(e) end end print('checked ' .. n)"]])
    local out = p:read("*a")
    p:close()
    local n = tonumber(out:match("checked (%d+)"))
    ok(n and n > 0, "the check didn't run: " .. out)
    ok(not out:gsub("checked %d+%s*$", ""):find("%S"), "Lua 5.1 can't load:\n" .. out)
  end)
end

for _, f in ipairs(results.failures) do print("FAIL " .. f) end
print(("%d passed, %d failed"):format(results.pass, results.fail))
os.exit(results.fail == 0 and 0 or 1)
