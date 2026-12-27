-- Smoke test: the fixture's line, three StationSmall joined by two runs of track on a strip of the
-- fixture's map clear of cliffs, a passenger train at each end station, each held halfway along its
-- run. The stations work unpowered. A track line placed by code leaves its ends unwelded to the
-- station connectors, which the player's construction does: they are welded here. The network
-- rebuild and the trains' GameInit need time to run, so all is built in a thread; smoke/dress.lua
-- reads the result. Leaves TrainLightsLine = { objects, trains } in the bridge's env, as handles:
-- they outlive a load. TrainLightsBuildLine builds another such line, as the benchmark's scene and
-- smoke/models.lua and motion.lua do, TrainLightsHold holds its trains, TrainLightsClearLine
-- deletes one, TrainLightsLook reads a train's look, and TrainLightsStockPalette the palette the
-- game paints its units with.

local LENGTH = 12

-- Builds a line whose first run starts east of hex (q, r) into line = { objects, trains, middles },
-- its trains of kind, passenger by default (StationSmall takes freight trains too, the Dome
-- Terminal does not). Each end station's train runs to the middle one and back on its own run, its
-- route turning it around at both, so the two never block each other. Runs game time, so it is
-- called from a real-time thread, one line at a time. Returns an error or nil.
function TrainLightsBuildLine(q, r, line, kind)
  local stations, runs = {}, { q, q + LENGTH + 8 }

  -- The hex q halfway along each train's run, by its handle.
  line.middles = line.middles or {}

  -- A StationSmall at angle 0 has its connectors at (-3, -2) and (5, -2) hexes from its centre.
  for _, at in ipairs { q - 5, q + LENGTH + 3, q + 2 * LENGTH + 11 } do
    local site = PlaceConstructionSite(UICity, "StationSmall", point(HexToWorld(at, r + 2)), 0)
    local station = site:Complete(true)

    station:SetBase("electricity_consumption", 0)
    stations[#stations + 1] = station
    line.objects[#line.objects + 1] = station.handle
  end

  -- The stations' connectors come once game time runs.
  SetGameSpeed(1)
  Sleep(300)

  for _, from in ipairs(runs) do
    local before = {}
    CurrentMap:MapForEach("map", "TrainTrackElement", function(el)
      before[el] = true
    end)

    local ok = PlaceTrainTrackLine(
      UICity,
      from,
      r,
      0,
      LENGTH,
      false,
      false,
      nil,
      nil,
      nil,
      nil,
      nil,
      nil,
      {}
    )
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

    TrainTrackAddConnection(ends[from], ends[from + 1])
    TrainTrackAddConnection(ends[from + LENGTH], ends[from + LENGTH - 1])
  end

  MarkTrainNetworkDirty()
  Sleep(500)

  for run, i in ipairs { 1, 3 } do
    local train = stations[i]:PlaceTrain(kind or "passenger", stations[i]:GetFreePlatform())

    if not train then
      return "no train placed at station " .. i
    end

    line.trains[#line.trains + 1] = train.handle
    line.middles[train.handle] = runs[run] + LENGTH / 2
  end

  Sleep(1000)
end

-- The command a held train waits in for good: a train's command is a method of its class.
function Train:TrainLightsHold()
  while true do
    WaitWakeup()
  end
end

-- Runs game time until each of line's trains is halfway along its run, then holds it there: it
-- stands on open track, which the mod reads as moving, its last motion a hex stepped. A held train
-- lets go of its locks, the middle station's among them, which the other train waits on. Runs game
-- time, so it is called from a real-time thread. Returns an error or nil.
function TrainLightsHold(line)
  local deadline = RealTime() + 30000

  SetGameSpeed(1)

  while true do
    local held = 0

    for _, handle in ipairs(line.trains) do
      local train = HandleToObject[handle]
      local q = WorldToHex(train.train_units[1].obj:GetPos())

      if train.command == "TrainLightsHold" then
        held = held + 1
      elseif q == line.middles[handle] then
        train:SetCommand("TrainLightsHold")
        train:ReleaseAllTrainLocks()
      end
    end

    if held == #line.trains then
      break
    elseif RealTime() > deadline then
      return "the trains never got halfway along their runs"
    end

    Sleep(10)
  end

  SetGameSpeed("pause")
end

-- Runs game time for minutes of the game's clock at speed, then calls done. Game time stops itself,
-- so the clock stops on its minute however slowly the game draws or answers.
function TrainLightsRun(minutes, speed, done)
  CreateGameTimeThread(function()
    Sleep(minutes * const.MinuteDuration)
    SetGameSpeed("pause")
    done()
  end)
  SetGameSpeed(speed)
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

-- The colorization materials the game paints a stock unit of train with.
function TrainLightsStockPalette(train)
  local stock = PlaceObjectIn("Shapeshifter", CurrentMap)
  local cm = {}

  stock:ChangeEntity("TrainEngine")
  Train.UpdatePalette { palette = train.palette, skin = train.skin, locomotives = { stock } }
  for k = 1, 4 do
    cm[k] = stock:GetColorizationMaterial(k)
  end
  DoneObject(stock)

  return cm
end

local line = { objects = {}, trains = {} }

TrainLightsLine = line

CreateRealTimeThread(function()
  local ok, err = sprocall(TrainLightsBuildLine, -67, 538, line)

  if ok and not err then
    ok, err = sprocall(TrainLightsHold, line)
  end

  SetGameSpeed("pause")
  line.error = not ok and tostring(err) or err
  line.ready = true
end)

return "PASS line"
