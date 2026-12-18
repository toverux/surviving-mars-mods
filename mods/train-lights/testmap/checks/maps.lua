-- Test map check: what smoke's fixture cannot hold, run against TrainLightsTestMap (AGENTS.md, Test
-- map). One train at a time is placed, driven and deleted. Only the map in view has its trains
-- updated, so each drive keeps the view on one side of the crossing:
--   arriving  scene 10, down and up at noon and at night, the view moved to the train's new map
--             once it sets off: the tunnel's hooks dress it there. It is never split across two
--             maps, arrives lit underground and dark on the surface at noon, lit both ways at
--             night, its headlamp dark in the portal it leaves at night, lit past it.
--   leaving   scene 10 at night, down and up, the view on the map the train leaves: its headlamp
--             dark in the portal it enters.
--   underground  scene 11 at noon: every lamp lit, the headlamp on while it runs.
-- Run it, then run it again once TrainLightsMapsCheck.done to read the result. It deletes its
-- trains, and leaves the view on the surface, the clock as it found it and the game paused.

local DARK = "Day:0 -:0 -:0 -:0 Day:0"

local check = rawget(_G, "TrainLightsMapsCheck")

if check then
  if not check.done then
    return "maps check: running " .. tostring(check.case)
  end

  TrainLightsMapsCheck = nil

  return #check.lines == 0 and "PASS maps check"
    or "FAIL maps check\n" .. table.concat(check.lines, "\n")
end

check = { lines = {}, case = "setup" }
TrainLightsMapsCheck = check

local function Expect(ok, what)
  if not ok then
    check.lines[#check.lines + 1] = check.case .. ": " .. what
  end
end

-- A train's look, as "Head:6 Lit:0 Lit:0 Lit:0 Tail:3": each unit's variant (its stock entity as
-- "-") and how many lights and glows the mod attached to it.
local function Look(train)
  local looks = {}

  for _, entry in ipairs(train.train_units) do
    local unit, attached = entry.obj, 0

    unit:ForEachAttach(function(obj)
      attached = attached + (TrainLights.Ours(obj) and 1 or 0)
    end)
    looks[#looks + 1] = (unit:GetEntity():match("^TrainLights_%a+_(%a+)$") or "-")
      .. ":"
      .. attached
  end

  return table.concat(looks, " ")
end

-- Every lamp lit, the headlamp on or off.
local function Lit(look)
  return look:match("^Head%a*:%d Lit:0 Lit:0 Lit:0 Tail:3$") ~= nil
end

local function Station(name)
  for _, map in ipairs { MainMap, UndergroundMap } do
    for _, station in ipairs(map.City.labels.StationSmall or empty_table) do
      if _InternalTranslate(station:GetDisplayName()) == name then
        return station
      end
    end
  end

  error("no station " .. name)
end

local function Show(map)
  if CurrentMap ~= map then
    ChangeCurrentMapSlot(map.slot)

    while CurrentMap ~= map do
      Sleep(100)
    end
  end
end

-- The day thread starts from the Colony class's hour, as on a new game.
local function Jump(hour)
  Colony.hour, Colony.day = hour, UIColony.day
  RestartGlobalGameTimeThread("DateTimeThread")
end

-- Drives a train from station from to station to, the view on from's map until the train sets off,
-- then on view's. Returns its records, { map, look, split } at each change, split when a unit is on
-- another map than the train, and its look once the view is on to's map at the end.
local function Drive(from, to, view)
  local train = from:PlaceTrain("passenger", from:GetFreePlatform())
  local records, last = {}, nil
  local deadline = RealTime() + 120000

  Show(from:GetMap())
  train.route, train.route_idx, train.route_dir = { from, to }, 2, 1
  train:SetCommand("GotoStation", to)
  SetGameSpeed(const.mediumGameSpeed)

  while train.station ~= to and RealTime() < deadline do
    local map, split = train:GetMap(), false

    for _, entry in ipairs(train.train_units) do
      split = split or entry.obj:GetMap() ~= map
    end

    local record = { map = map, look = Look(train), split = split }

    if not last or last.map ~= map or last.look ~= record.look or split then
      records[#records + 1] = record
      last = record
    end

    if not train.station and CurrentMap ~= view then
      Show(view)
    end

    Sleep(20)
  end

  SetGameSpeed("pause")
  Expect(train.station == to, "never reached " .. _InternalTranslate(to:GetDisplayName()))
  Show(to:GetMap())

  local look = Look(train)

  DoneObject(train)

  return records, look
end

-- The records on map, in order.
local function On(records, map)
  return table.ifilter(records, function(record)
    return record.map == map
  end)
end

local function Crossing(down, hour, arriving)
  local surface, underground =
    Station("S10 Cross-map surface"), Station("S10 Cross-map underground")
  local from, to = down and surface or underground, down and underground or surface
  local night = hour >= 19 or hour < 5

  check.case = string.format(
    "%s %s at %02d:00",
    arriving and "arriving" or "leaving",
    down and "down" or "up",
    hour
  )
  Jump(hour)

  local records, look = Drive(from, to, arriving and to:GetMap() or from:GetMap())
  local before, after = On(records, from:GetMap()), On(records, to:GetMap())

  for _, record in ipairs(records) do
    Expect(not record.split, "split across two maps")
  end

  Expect(#before > 0 and #after > 0, "never crossed")
  Expect(Lit(look) == (night or down), "at its platform " .. look)

  local left, arrived = before[#before], after[1]

  if not arriving then
    Expect(left and left.look:match("^HeadLow:"), "entered the portal " .. tostring(left.look))
  elseif arrived then
    Expect(Lit(arrived.look) == (night or down), "arrived " .. arrived.look)
    Expect(down or night or arrived.look == DARK, "arrived " .. arrived.look)

    local headlamp = false

    for _, record in ipairs(after) do
      headlamp = headlamp or record.look:match("^Head:") ~= nil
    end

    Expect(headlamp == (night or down), "headlamp " .. (headlamp and "on" or "never on"))

    if night then
      Expect(arrived.look:match("^HeadLow:"), "left the portal " .. arrived.look)
    end
  end
end

local hour, day = Colony.hour, Colony.day

CreateRealTimeThread(function()
  local ok, err = pcall(function()
    for _, at in ipairs { 12, 22 } do
      Crossing(true, at, true)
      Crossing(false, at, true)
    end

    Crossing(true, 22, false)
    Crossing(false, 22, false)

    check.case = "underground at 12:00"
    Jump(12)

    local w, e = Station("S11 Underground W"), Station("S11 Underground E")
    local records = Drive(w, e, w:GetMap())
    local headlamp = false

    for _, record in ipairs(records) do
      Expect(Lit(record.look), record.look)
      headlamp = headlamp or record.look:match("^Head:") ~= nil
    end

    Expect(headlamp, "headlamp never on")
  end)

  Expect(ok, tostring(err))
  Show(MainMap)
  SetGameSpeed("pause")
  Colony.hour, Colony.day = hour, day
  check.done = true
end)

return "maps check: started"
