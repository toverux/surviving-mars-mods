-- Smoke test, run twice: the first run builds a freight line beside the fixture's (smoke/line.lua),
-- the second checks the models the mod knows and those it does not, then removes the freight line.
-- Unknown models are game entities standing in for another mod's: RoverTransport on a locomotive,
-- TrainCargoTankCCP3 on a car. Looks as TrainLightsLook reads them.
--   freight  a freight train's locomotives lit as a passenger train's, its cars as drawn, by day
--            and at night, with no log line.
--   swapped  a dressed lead given an unknown entity, as another mod's skin: a save holds that
--            entity and the rest stock; at its next targets the train steps aside, drawn as saved.
--   aside    an unknown lead, rear or whole train steps aside: no entity, light, glow, shadow flag
--            or entry of the mod on it, and no dress tried again until its targets change.
--   car      an unknown car between known ones stays as drawn, the train lit around it.
--   reskin   a car lit at 150% that another mod re-skins takes the stock SI modulation back.
--   logged   one log line per unknown entity name across the cases, saying what the player loses.

local M = TrainLights
local line = TrainLightsLine
local LOCO, CAR = "RoverTransport", "TrainCargoTankCCP3"

if not (line and line.ready) or line.error then
  return "FAIL models: no line: " .. tostring(line and line.error)
end

local freight = rawget(_G, "TrainLightsFreight")

if not freight then
  freight = { objects = {}, trains = {} }
  TrainLightsFreight = freight

  CreateRealTimeThread(function()
    local ok, err = sprocall(TrainLightsBuildLine, -67, 532, freight, "freight")

    if ok and not err then
      ok, err = sprocall(TrainLightsHold, freight)
    end

    SetGameSpeed("pause")
    freight.error = not ok and tostring(err) or err
    freight.ready = true
  end)

  return "models: building the freight line"
end

TrainLightsFreight = nil

local lines = {}

local function Expect(ok, what)
  if not ok then
    lines[#lines + 1] = what
  end
end

local function SetClock(minutes)
  UIColony.hour, UIColony.minute = minutes / 60 % 24, minutes % 60
  M.UpdateAll()
end

local Look = TrainLightsLook
local STOCK = "-:0 -:0 -:0 -:0 -:0"
local hour, minute = UIColony.hour, UIColony.minute
local first = #ModMessageLog
M.unknown[LOCO], M.unknown[CAR] = nil, nil

-- freight
Expect(
  freight.ready and not freight.error and #freight.trains == 2,
  "freight: no line: " .. tostring(freight.error)
)

for i, handle in ipairs(freight.trains) do
  local train = HandleToObject[handle]

  for _, time in ipairs {
    { "day", 12 * 60, "Day:0 -:0 -:0 -:0 Day:0" },
    { "night", 22 * 60, "Head:6 -:0 -:0 -:0 Tail:3" },
  } do
    SetClock(time[2])
    Expect(Look(train) == time[3], "freight " .. i .. " " .. time[1] .. ": " .. Look(train))
  end

  for k, entry in ipairs(train.train_units) do
    local car = not IsKindOf(entry.obj, "TrainLocomotive")

    Expect(not car or entry.obj:GetEntity() == "TrainCar", "freight " .. i .. ": car " .. k)
    Expect(not car or not M.dressed[entry.obj], "freight " .. i .. ": car " .. k .. " entered")
    Expect(entry.obj:GetCastLightShadow() == car, "freight " .. i .. ": unit " .. k .. " shadow")
  end
end

Expect(SmrPlay.Logged("unknown train", first) == 0, "freight: a known model logged as unknown")

local train = HandleToObject[line.trains[1]]
local units = {}
for i, entry in ipairs(train.train_units) do
  units[i] = entry.obj
end

-- Each unit's entity and shadow flag, as "Entity/s".
local function Drawn()
  local drawn = {}

  for i, unit in ipairs(units) do
    drawn[i] = unit:GetEntity() .. (unit:GetCastLightShadow() and "/s" or "")
  end

  return table.concat(drawn, " ")
end

-- The train stepped aside: drawn as before, nothing of the mod on it, and its next minutes try no
-- dress.
local function Aside(case, drawn)
  local dress, tries = M.Dress, 0

  Expect(Look(train) == STOCK, case .. ": " .. Look(train))
  Expect(Drawn() == drawn, case .. ": drawn " .. Drawn() .. ", not " .. drawn)
  for i, unit in ipairs(units) do
    Expect(not M.dressed[unit], case .. ": unit " .. i .. " entered")
  end

  M.Dress = function(dressed, ...)
    tries = tries + (dressed == train and 1 or 0)

    return dress(dressed, ...)
  end
  SetClock(22 * 60 + 1)
  SetClock(22 * 60 + 2)
  M.Dress = dress

  Expect(tries == 0, case .. ": tried again " .. tries .. " times")
end

-- Puts the stock entities back, then the train as the game composes it, undressed, at 22:00.
local function Reset(entities)
  SetClock(22 * 60)
  M.Dress(train)

  for i, unit in ipairs(units) do
    unit:ChangeEntity(entities and entities[i] or unit.entity)
  end

  train:UpdatePalette()
  M.trains[train] = nil
end

-- swapped
SetClock(22 * 60)
units[1]:ChangeEntity(LOCO)

local saved
M.Persist(function()
  saved = Drawn()
end)

Expect(
  saved == LOCO .. "/s TrainCarPassenger/s TrainCarPassenger/s TrainCarPassenger/s TrainEngine/s",
  "swapped: saved " .. tostring(saved)
)
Expect(
  Look(train):match("^%-:6 Lit:0 Lit:0 Lit:0 Tail:3$"),
  "swapped: after the save " .. Look(train)
)

M.Redo(units[1])
M.UpdateAll()
Aside("swapped", saved)

-- aside
for _, case in ipairs { { "lead", 1 }, { "rear", #units }, { "whole" } } do
  local entities = {}

  for i, unit in ipairs(units) do
    local loco = IsKindOf(unit, "TrainLocomotive")
    entities[i] = (not case[2] or i == case[2]) and (loco and LOCO or CAR) or nil
  end

  Reset(entities)
  local drawn = Drawn()
  M.UpdateAll()
  Aside(case[1], drawn)
end

-- car
Reset { nil, nil, CAR }
local car = units[3]:GetCastLightShadow()
M.UpdateAll()
Expect(Look(train) == "Head:6 Lit:0 -:0 Lit:0 Tail:3", "car: " .. Look(train))
Expect(units[3]:GetEntity() == CAR, "car: wears " .. units[3]:GetEntity())
Expect(units[3]:GetCastLightShadow() == car, "car: its shadow flag changed")
Expect(not M.dressed[units[3]], "car: entered")

-- reskin
Reset()
local settings = M.settings
M.settings = M.Settings { Brightness = 150 }
M.UpdateAll()
units[3]:ChangeEntity(CAR)
M.settings = M.Settings { Brightness = 120 }
M.UpdateAll()
Expect(units[3]:GetSIModulation() == M.STOCK_SI, "reskin: SI " .. units[3]:GetSIModulation())
M.settings = settings

-- logged
for _, unknown in ipairs {
  { LOCO, "unknown train model " .. LOCO .. ", likely another mod's: trains with it stay unlit" },
  { CAR, "unknown train car model " .. CAR .. ", likely another mod's: these cars stay unlit" },
} do
  local count = SmrPlay.Logged(unknown[2], first)
  Expect(count == 1, "logged: " .. count .. " lines for " .. unknown[1])
end

Reset()
UIColony.hour, UIColony.minute = hour, minute
M.UpdateAll()

TrainLightsClearLine(freight)

return #lines == 0 and "PASS models" or "FAIL models\n" .. table.concat(lines, "\n")
