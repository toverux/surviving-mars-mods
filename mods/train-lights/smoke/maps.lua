-- Smoke test: the driver reads the map kind of a fixture train (smoke/line.lua), held on open
-- track. The fixture's surface map is read as underground (GetEnvironment) or as an asteroid of
-- each kind (its normal lightmodel list), at noon and at midnight; the reads are put back after.
--   underground  lit at noon.
--   eternal night  lit at noon.
--   eternal day  dark at midnight.
--   day/night asteroid  dark at noon, lit at midnight.
-- The real underground and the cross-map tunnel are on the test map (testmap/checks/maps.lua).

local M = TrainLights
local line = TrainLightsLine

if not (line and line.ready) or line.error then
  return "FAIL maps: no line: " .. tostring(line and line.error)
end

local LIT = "Head:6 Lit:0 Lit:0 Lit:0 Tail:3"
local DARK = "Day:0 -:0 -:0 -:0 Day:0"
local train = HandleToObject[line.trains[1]]
local lists = CurrentMap.LightmodelListNames
local list, environment = lists.normal, GetEnvironment
local lines = {}

local function Expect(ok, what)
  if not ok then
    lines[#lines + 1] = what
  end
end

-- The train's look at clock (minutes of the day) with the map read as kind.
local function Case(case, clock, want, underground, normal)
  if underground then
    GetEnvironment = function()
      return "Underground"
    end
  end

  lists.normal = normal or list

  local ok, err = pcall(M.UpdateAll, clock)

  GetEnvironment, lists.normal = environment, list
  Expect(ok, case .. ": " .. tostring(err))
  Expect(TrainLightsLook(train) == want, case .. ": " .. TrainLightsLook(train))
end

Case("underground at noon", 12 * 60, LIT, true)
Case("eternal night at noon", 12 * 60, LIT, false, "Asteroid_NightEternal")
Case("eternal day at midnight", 0, DARK, false, "Asteroid_DayEternal")
Case("day/night asteroid at noon", 12 * 60, DARK, false, "Asteroid_DayNight")
Case("day/night asteroid at midnight", 0, LIT, false, "Asteroid_DayNight")
Case("surface at noon", 12 * 60, DARK)
M.UpdateAll()

return #lines == 0 and "PASS maps" or "FAIL maps\n" .. table.concat(lines, "\n")
