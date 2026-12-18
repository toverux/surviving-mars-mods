-- Smoke test: the fixture's line, two StationSmall joined by 20 hexes of track on a strip of the
-- fixture's map clear of cliffs, and a passenger train placed at each station. The stations work
-- unpowered. A track line placed by code leaves its ends unwelded to the station connectors, which
-- the player's construction does: they are welded here. The network rebuild and the trains'
-- GameInit need time to run, so all is built in a thread; smoke/dress.lua reads the result.
-- Leaves TrainLightsLine = { objects, trains } in the bridge's env, as handles: they outlive a
-- load. TrainLightsBuildLine builds another such line, as the benchmark's scene and
-- smoke/models.lua do, TrainLightsClearLine deletes one, and TrainLightsLook reads a train's look.

local LENGTH = 20

-- Builds a line whose track runs east from hex (q, r) into line = { objects, trains }, its trains
-- of kind, passenger by default (any station takes freight trains); runs game time, so it is
-- called from a real-time thread, one line at a time. Returns an error or nil.
function TrainLightsBuildLine(q, r, line, kind)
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
    local train = station:PlaceTrain(kind or "passenger", station:GetFreePlatform())

    if not train then
      return "no train placed at station " .. i
    end

    line.trains[#line.trains + 1] = train.handle
  end

  Sleep(1000)
end

-- Deletes what TrainLightsBuildLine placed into line, a train already gone included.
function TrainLightsClearLine(line)
  for _, handle in ipairs(line.trains) do
    local obj = HandleToObject[handle]
    if obj then
      DoneObject(obj)
    end
  end

  for _, handle in ipairs(line.objects) do
    local obj = HandleToObject[handle]
    if obj then
      DoneObject(obj)
    end
  end
  MarkTrainNetworkDirty()
end

-- A train's look, as "Head:6 Lit:0 Lit:0 Lit:0 Tail:3": each unit's variant (its stock entity as
-- "-") and how many lights and glows the mod attached to it.
function TrainLightsLook(train)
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

local line = { objects = {}, trains = {} }

TrainLightsLine = line

CreateRealTimeThread(function()
  local ok, err = sprocall(TrainLightsBuildLine, -67, 538, line)

  SetGameSpeed("pause")
  line.error = not ok and tostring(err) or err
  line.ready = true
end)

return "PASS line"
