-- Smoke test: the fixture's line, two StationSmall joined by 20 hexes of track on a strip of the
-- fixture's map clear of cliffs, and a passenger train placed at each station. The stations work
-- unpowered. A track line placed by code leaves its ends unwelded to the station connectors, which
-- the player's construction does: they are welded here. The network rebuild and the trains'
-- GameInit need time to run, so all is built in a thread; smoke/dress.lua reads the result.
-- Leaves TrainLightsLine = { objects, trains } in the bridge's env, as handles: they outlive a
-- load.

local Q, R, LENGTH = -67, 538, 20

local line = { objects = {}, trains = {} }
TrainLightsLine = line

-- A StationSmall at angle 0 has its connectors at (-3, -2) and (5, -2) hexes from its centre.
local function Build()
  for _, q in ipairs { Q - 5, Q + LENGTH + 3 } do
    local site = PlaceConstructionSite(UICity, "StationSmall", point(HexToWorld(q, R + 2)), 0)
    local station = site:Complete(true)

    station:SetBase("electricity_consumption", 0)
    line.objects[#line.objects + 1] = station.handle
  end

  -- The stations' connectors come once game time runs.
  SetGameSpeed(1)
  Sleep(300)

  local before = {}
  CurrentMap:MapForEach("map", "TrainTrackElement", function(el)
    before[el] = true
  end)

  local ok =
    PlaceTrainTrackLine(UICity, Q, R, 0, LENGTH, false, false, nil, nil, nil, nil, nil, nil, {})
  if not ok then
    return "the track was not placed"
  end

  local ends = {}
  CurrentMap:MapForEach("map", "TrainTrackElement", function(el)
    if not before[el] then
      line.objects[#line.objects + 1] = el.handle
    end

    if el.r == R then
      ends[el.q] = el
    end
  end)

  TrainTrackAddConnection(ends[Q], ends[Q + 1])
  TrainTrackAddConnection(ends[Q + LENGTH], ends[Q + LENGTH - 1])
  MarkTrainNetworkDirty()
  Sleep(500)

  for i = 1, 2 do
    local station = HandleToObject[line.objects[i]]
    local train = station:PlaceTrain("passenger", station:GetFreePlatform())

    if not train then
      return "no train placed at station " .. i
    end

    line.trains[i] = train.handle
  end

  Sleep(1000)
end

CreateRealTimeThread(function()
  local ok, err = sprocall(Build)

  SetGameSpeed("pause")
  line.error = not ok and tostring(err) or err
  line.ready = true
end)

return "PASS line"
