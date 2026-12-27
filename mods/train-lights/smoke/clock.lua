-- Smoke test: the fixture's trains (smoke/line.lua) followed by the clock as game time runs, one
-- phase per run (smoke/sequence.sh waits between them). The clock jumps to a whole hour as the
-- game sets it on a load, its day thread restarted, then runs at a speed to a minute it stops on:
--   1  jump to 18:00, run at fast speed across dusk to 20:15.
--   2  both trains are lit with their headlamp; jump to 04:00, run at medium speed to 05:05.
--   3  both have dropped their headlamp, all else lit; run at normal speed to 05:40.
--   4  both are dark. A night lightmodel set by day (SetLightmodel) leaves them dark. The clock
--      jumps to 22:00 for the save and load that follow, at Brightness 150, the first train fading
--      out over a minute, and each train's offset is kept for smoke/loaded.lua.
-- Each phase leaves TrainLightsLine.ran true once its game time has run.

local M = TrainLights
local line = TrainLightsLine

if not (line and line.ready) or line.error then
  return "FAIL clock: no line: " .. tostring(line and line.error)
end

local trains = { HandleToObject[line.trains[1]], HandleToObject[line.trains[2]] }
local lines = {}

local function Expect(ok, what)
  if not ok then
    lines[#lines + 1] = what
  end
end

local function Look(train)
  local looks = {}

  for _, entry in ipairs(train.train_units) do
    looks[#looks + 1] = entry.obj:GetEntity():match("^TrainLights_%a+_(%a+)$") or "-"
  end

  return table.concat(looks, " ")
end

-- The day thread starts from the Colony class's hour, as on a new game.
local function Jump(hour)
  line.colony = line.colony or { hour = Colony.hour, day = Colony.day }
  Colony.hour, Colony.day = hour, UIColony.day
  RestartGlobalGameTimeThread("DateTimeThread")
end

local function Run(minutes, speed)
  line.ran = false
  TrainLightsRun(minutes, speed, function()
    line.ran = true
  end)
end

local function Check(case, from, to, want)
  local now = UIColony.hour * 60 + UIColony.minute

  Expect(
    now >= from and now < to,
    string.format("%s: the clock is %02d:%02d", case, UIColony.hour, UIColony.minute)
  )

  for i, train in ipairs(trains) do
    Expect(Look(train) == want, case .. ": train " .. i .. " " .. Look(train))

    -- The bracket saves no SI modulation: the night-light pass must leave it at its stock 100.
    for j, entry in ipairs(train.train_units) do
      local si = entry.obj:GetSIModulation()
      Expect(si == 100, case .. ": train " .. i .. " unit " .. j .. " SI modulation " .. si)
    end
  end
end

local phase = (line.phase or 0) + 1
line.phase = phase
SetGameSpeed("pause")

if phase == 1 then
  Jump(18)
  Run(135, const.fastGameSpeed)
elseif phase == 2 then
  Check("dusk at fast speed", 19 * 60 + 45, 23 * 60, "Head Lit Lit Lit Tail")
  Jump(4)
  Run(65, const.mediumGameSpeed)
elseif phase == 3 then
  Check("headlamp off at medium speed", 4 * 60 + 55, 5 * 60 + 20, "HeadLow Lit Lit Lit Tail")
  Run(35, 1)
elseif phase == 4 then
  Check("dawn at normal speed", 5 * 60 + 35, 7 * 60, "Day - - - Day")

  local lightmodel = CurrentMap.CurrentLightmodel[1].id
  SetLightmodel(CurrentMap, 1, "TheMartian_Night", 0)
  Check("a night lightmodel by day", 5 * 60 + 35, 7 * 60, "Day - - - Day")
  SetLightmodel(CurrentMap, 1, lightmodel, 0)

  table.find_value(ModsLoaded, "id", "TrainLights").options:SetProperty("Brightness", 150)
  Jump(22)
  line.ran = false
  TrainLightsRun(2, 1, function()
    Colony.hour, Colony.day = line.colony.hour, line.colony.day
    line.ran = true
  end)

  line.offsets = {}
  for _, train in ipairs(trains) do
    line.offsets[train.handle] = M.trains[train].offset
  end

  line.fade_off = M.FADE.off
  M.FADE.off = 60000
  M.Moved(trains[1], false)
end

return #lines == 0 and "PASS clock " .. phase
  or "FAIL clock " .. phase .. "\n" .. table.concat(lines, "\n")
