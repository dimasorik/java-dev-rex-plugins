-- Runs every test file: `lua test/run.lua` from the repository root (Lua 5.4).
package.path = "test/?.lua;" .. package.path
local H = require("helper")

local failed, passed = 0, 0
for _, file in ipairs{ "maven_test", "gradle_test", "docker_test", "tabs_test", "tests_test" } do
  local tests, names = require(file), {}
  for name in pairs(tests) do names[#names + 1] = name end
  table.sort(names)
  for _, name in ipairs(names) do
    local ok, err = pcall(tests[name])
    H.cleanup()
    if ok then passed = passed + 1; print("ok    " .. name)
    else failed = failed + 1; print("FAIL  " .. name .. "\n      " .. tostring(err)) end
  end
end
print(("\n%d passed, %d failed"):format(passed, failed))
os.exit(failed == 0 and 0 or 1)
