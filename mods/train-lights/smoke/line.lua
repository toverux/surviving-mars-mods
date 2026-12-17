-- Smoke test: the fixture's line, two StationSmall joined by 20 hexes of track on a strip of the
-- fixture's map clear of cliffs, and a passenger train placed at each station. The stations work
-- unpowered. A track line placed by code leaves its ends unwelded to the station connectors, which
-- the player's construction does: they are welded here. The network rebuild and the trains'
-- GameInit need time to run, so all is built in a thread; smoke/dress.lua reads the result.
-- Leaves TrainLightsLine = { objects, trains } in the bridge's env, as handles: they outlive a
-- load. TrainLightsBuildLine builds another such line, as the benchmark's scene does.

local LENGTH = 20

-- Builds a line whose track runs east from hex (q, r) into line = { objects, trains }; runs game
-- time, so it is called from a real-time thread, one line at a time. Returns an error or nil.
function TrainLightsBuildLine(q, r, line)
  local stations = {}

  -- A StationSmall at angle 0 has its connectors at (-3, -2) and (5, -2) hexes from its centre.
  for _, at in ipairs { q - 5, q + LENGTH + 3 } do
    local site = PlaceConstructionSite(UICity, "StationSmall", point(HexToWorld(at, r + 2)), 0)
    local station = site:Complete(true)

    station:SetBase("electricity_consumption", 0)
    stations[#stations + 1] = station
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
    PlaceTrainTrackLine(UICity, q, r, 0, LENGTH, false, false, nil, nil, nil, nil, nil, nil, {})
  if not ok then
    return "the track was not placed"
  end

  local ends = {}
  CurrentMap:MapForEach("map", "TrainTrackElement", function(el)
    if not before[el] then
      line.objects[#line.objects + 1] = el.handle
    end

    if el.r == r then
      ends[el.q] = el
    end
  end)

  TrainTrackAddConnection(ends[q], ends[q + 1])
  TrainTrackAddConnection(ends[q + LENGTH], ends[q + LENGTH - 1])
  MarkTrainNetworkDirty()
  Sleep(500)

  for i, station in ipairs(stations) do
    local train = station:PlaceTrain("passenger", station:GetFreePlatform())

    if not train then
      return "no train placed at station " .. i
    end

    line.trains[#line.trains + 1] = train.handle
  end

  Sleep(1000)
end

local line = { objects = {}, trains = {} }

TrainLightsLine = line

CreateRealTimeThread(function()
  local ok, err = sprocall(TrainLightsBuildLine, -67, 538, line)

  SetGameSpeed("pause")
  line.error = not ok and tostring(err) or err
  line.ready = true
end)

return "PASS line"
