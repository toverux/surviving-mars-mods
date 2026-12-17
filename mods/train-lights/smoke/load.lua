-- Smoke test, Train Lights' one step: the mod loaded beside the repo's other mods.
--   namespace  TrainLights is its own table, holding its copy of the shared library, apart from
--              When Built's.
--   banner     its load banner is in the mod log, under its title.

local M = rawget(_G, "TrainLights")
local WB = rawget(_G, "WhenBuilt")
if type(M) ~= "table" or type(WB) ~= "table" then
  return "FAIL load: TrainLights or WhenBuilt is not loaded"
end

local lines = {}
local function Expect(ok, what)
  if not ok then
    lines[#lines + 1] = what
  end
end

-- namespace
for _, name in ipairs { "Log", "Guard", "Guarded", "Banner", "Hook", "AddMethod" } do
  Expect(type(M[name]) == "function", "namespace: no " .. name)
  Expect(M[name] ~= WB[name], "namespace: " .. name .. " is When Built's function")
end

-- banner
Expect(type(M.banner) == "string", "banner: never logged")
local first = "Train Lights: " .. tostring(M.banner):match("^[^\n]*")
local logged = false
for _, line in ipairs(ModMessageLog) do
  if line:find(first, 1, true) then
    logged = true
  end
end
Expect(logged, "banner: not in the mod log under the mod's title")

return #lines == 0 and "PASS load" or "FAIL load\n" .. table.concat(lines, "\n")
