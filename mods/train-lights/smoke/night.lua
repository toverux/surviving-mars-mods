-- Smoke test: the game's night pass leaves a dressed unit's SI modulation alone. The pass gathers
-- its objects at the night lightmodel change (19:30 on, 05:00 off) by their entity and works
-- through them over a quarter game hour without looking again. With every lamp set to switch at
-- those times, each train of the fixture's map is dressed, or undressed, inside that quarter hour,
-- its passenger cars in the game's entity when the pass gathered. One phase per run
-- (smoke/sequence.sh waits between them):
--   1  from 19:00, game time runs through the night-on pass to 19:50.
--   2  every unit is lit at SI modulation 100; then from 04:00 through the night-off pass to 05:20.
--   3  every unit is in the game's entity at SI modulation 100.
-- Each phase but the last leaves TrainLightsNight.ready true once its game time has run.

local M = TrainLights

local night = rawget(_G, "TrainLightsNight")
local phase = (night and night.phase or 0) + 1
local lines = {}

local function Expect(ok, what)
  if not ok then
    lines[#lines + 1] = what
  end
end

-- Jumps to hour, then runs game time to clock (minutes of the day).
local function Run(hour, clock)
  night.ready = false
  Colony.hour, Colony.day = hour, UIColony.day
  RestartGlobalGameTimeThread("DateTimeThread")

  local stop = GameTime() + (clock - hour * 60) * const.MinuteDuration

  CreateRealTimeThread(function()
    SetGameSpeed(const.fastGameSpeed)

    while GameTime() < stop do
      Sleep(10)
    end

    SetGameSpeed("pause")
    night.ready = true
  end)
end

-- Every unit of every train on the map at SI modulation 100, its look matching pattern.
local function Check(case, pattern, state)
  Expect(CurrentMap.NightLightsState == state, case .. ": the night pass is not " .. case)

  for i, train in ipairs(UIColony.labels.Train) do
    if train:GetMap() == CurrentMap then
      local look = TrainLightsLook(train)

      Expect(look:match(pattern), case .. ": train " .. i .. " " .. look)

      for j, entry in ipairs(train.train_units) do
        local si = entry.obj:GetSIModulation()

        Expect(si == 100, case .. ": train " .. i .. " unit " .. j .. " SI modulation " .. si)
      end
    end
  end
end

if phase == 1 then
  night = { phase = 1, settings = M.settings, colony = { hour = Colony.hour, day = Colony.day } }
  TrainLightsNight = night
  M.settings = M.Settings {
    LampsOn = "19:30",
    LampsOff = "05:00",
    HeadlampOn = "19:30",
    HeadlampOff = "05:00",
  }
  Run(19, 19 * 60 + 50)

  return "night: running to 19:50"
elseif phase == 2 then
  night.phase = 2
  Check("on", "^Head%a*:%d Lit:0 Lit:0 Lit:0 Tail:3$", true)
  Run(4, 5 * 60 + 20)

  return #lines == 0 and "night: running to 05:20" or "FAIL night on\n" .. table.concat(lines, "\n")
end

Check("off", "^Day:0 %-:0 %-:0 %-:0 Day:0$", false)
M.settings = night.settings
Colony.hour, Colony.day = night.colony.hour, night.colony.day
TrainLightsNight = nil

return #lines == 0 and "PASS night" or "FAIL night\n" .. table.concat(lines, "\n")
