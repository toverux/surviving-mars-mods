-- Test map builder helpers, sent by tools/game.sh testmap before a mod's scene files, each setting
-- SmrMap.Scenes[n] to the function that builds scene n. Every building goes through the game's own
-- construction controller, so vanilla placement rules apply, on a hex centre. A helper that cannot
-- place what it was asked raises an error naming what and why.
SmrMap = { Scenes = {} }

-- The trains each station adds to the colony's pool, which the station panel places from.
SmrMap.RESERVE = 5

-- The most hexes the track tool lays in one line: it cuts a longer drag short.
SmrMap.MAX_LINE = 49

-- The world point of hex (q, r).
function SmrMap.Hex(q, r)
  return point(HexToWorld(q, r))
end

-- Raises, naming what, while the player is placing something: the player's own build tools share
-- the controllers this script drives, so a player mid-placement would lose their preview to it.
local function Guard(what)
  local dialog = Dialogs.InGameInterface and Dialogs.InGameInterface.mode_dialog
  if IsKindOf(dialog, "ConstructionModeDialog") then
    error(what .. ": the player is placing something", 0)
  end
end

-- The first error status the controller shows for its cursor, as English text, or nil.
local function StatusError(c)
  for _, status in ipairs(c.construction_statuses or empty_table) do
    if status.type == "error" then
      return status.id or _InternalTranslate(status.text)
    end
  end
end

-- As StatusError, an obstruction under the cursor first.
local function ControllerError(c)
  return c:IsObstructed() and "obstructed" or StatusError(c)
end

-- Places a construction site of template on hex (q, r) at angle (minutes of arc, 60 per degree) as
-- the player would, then completes it. Returns the building.
function SmrMap.Build(template, q, r, angle)
  local what = template .. " at " .. q .. "," .. r
  Guard(what)

  local c = GetConstructionController("construction")
  c:Activate(template)
  c.cursor_obj:SetAngle(angle or 0)
  c:UpdateCursor(SmrMap.Hex(q, r), true)

  local err = ControllerError(c)
  local pos, map = c.cursor_obj:GetPos(), c:GetMap()
  if not err and not c:Place() then
    err = "not placed"
  end
  c:Deactivate()

  if err then
    error(what .. ": " .. err, 0)
  end

  local site = map:MapGetFirst(pos, 100, "ConstructionSite")
  if not site then
    error(what .. ": no site", 0)
  end

  -- A two-ended building (an Elevator) places its other end's site on the other map, linked.
  local other = site.linked_obj
  local bld = site:Complete(true)
  SmrMap.Supplied(bld)
  if IsKindOf(other, "ConstructionSite") and IsValid(other) then
    SmrMap.Supplied(other:Complete(true))
  end

  if IsKindOf(bld, "Station") then
    ColonyAddPrefabs("Train", SmrMap.RESERVE, nil, bld.city)
  end
  return bld
end

-- Takes a building off the grids, its staff, and its input: it needs no electricity, oxygen, water,
-- workers, or resource delivered, as the hubs have no drones to carry one.
function SmrMap.Supplied(bld)
  local needs = { "electricity_consumption", "air_consumption", "water_consumption", "max_workers" }
  for _, prop in ipairs(needs) do
    if (bld[prop] or 0) ~= 0 then
      bld:SetBase(prop, 0)
    end
  end

  -- A consumer with no stored input, the class default, counts as supplied, and a producer with no
  -- consumption type consumes nothing for what it makes.
  if bld.consumption_stored_resources then
    bld.consumption_stored_resources = false
    bld.consumption_resource_type = "no_consumption"
  end

  -- A dome reads its supply only when its working state updates.
  bld:UpdateWorking()
end

-- Lays a track from hex (q1, r1) to hex (q2, r2) as the player would, two clicks of the track tool.
-- Its sites complete only after a game tick: SmrMap.CompleteAll in a later call.
function SmrMap.Track(q1, r1, q2, r2)
  local what = "track " .. q1 .. "," .. r1 .. " to " .. q2 .. "," .. r2
  Guard(what)

  -- As the track tool opens and closes: a fresh controller set to its mode each time.
  DeleteTrainTracksConstructionController(UICity)
  local c = GetTrainTracksConstructionController()
  c:SetMode("train_tracks")
  -- Holding Ctrl lays track without Junctions, and the game reads the desktop's keys: a key left
  -- held after a window switch would refuse every line meeting another.
  c.IsJunctionPlacementDisabled = function()
    return false
  end

  local err
  if not c:Activate(SmrMap.Hex(q1, r1)) then
    err = "cannot start (" .. tostring(StatusError(c)) .. ")"
  else
    c:UpdateCursor(SmrMap.Hex(q2, r2))
    err = StatusError(c)

    -- The tool cuts a line past its length cap short of the cursor, with no error.
    local points = c.current_line_points or {}
    local eq, er = WorldToHex(points[#points] or point20)
    if not err and (eq ~= q2 or er ~= r2) then
      err = "cut short at " .. eq .. "," .. er .. " (too long?)"
    end
    if not err and not c:Activate(SmrMap.Hex(q2, r2)) then
      err = "not placed"
    end
    -- Right-click: ends the chain a placed line leaves open.
    c:Deactivate()
  end

  DeleteTrainTracksConstructionController(UICity)
  if err then
    error(what .. ": " .. err, 0)
  end
end

-- Completes every construction site on every map, a track's once a game tick has run since it was
-- laid, as the game's cheat does for the map in view; twice, for a dome's second stage.
function SmrMap.CompleteAll()
  for _, map in ipairs(LoadedMaps) do
    map:SuspendTerrainInvalidations("SmrMap")
    for _ = 1, 2 do
      map:MapForEach("map", "ConstructionSite", CompleteBuildConstructionSite)
    end

    map:ResumeTerrainInvalidations("SmrMap")
  end
end

-- The hex q on row r nearest world x.
function SmrMap.QAt(x, r)
  local _, y = HexToWorld(0, r)
  return (WorldToHex(x, y))
end

-- The westmost and eastmost hex q of row r, 300 m inside the playable border.
function SmrMap.RowEnds(r)
  local w = terrain.GetMapSize(MainMap)
  local B = MainMap.mapdata.PassBorder + 30000
  return SmrMap.QAt(B, r), SmrMap.QAt(w - B, r)
end

-- A Train Station's two track connectors, west then east, on its track row, as { q, r }: (-3, -2)
-- and (5, -2) from its hex at angle 0, turned with it.
function SmrMap.Connectors(st)
  local q, r = WorldToHex(st:GetPos())
  local turns = st:GetAngle() // (60 * 60)
  local ends = {}
  for i, at in ipairs { { -3, -2 }, { 5, -2 } } do
    local dq, dr = HexRotate(at[1], at[2], turns)
    ends[i] = { q + dq, r + dr }
  end

  table.sort(ends, function(x, y)
    return x[1] < y[1]
  end)
  return ends[1], ends[2]
end

-- Straight track from station a's east connector to the hex beyond station b's west one, where it
-- welds, on their shared track row, in pieces the track tool lays whole.
function SmrMap.Link(a, b)
  local _, start = SmrMap.Connectors(a)
  local stop = SmrMap.Connectors(b)
  local from, to, r = start[1], stop[1] - 1, start[2]
  while from < to do
    local last = Min(from + SmrMap.MAX_LINE, to)
    SmrMap.Track(from, r, last, r)
    from = last
  end
end

-- Three Train Stations named prefix W, middle and E, the first at hex (q, r), each joined to the
-- next by 20 hexes of track. Returns the stations.
function SmrMap.Row3(prefix, q, r)
  local stations = {}
  for i, dq in ipairs { 0, 28, 56 } do
    local st = SmrMap.Build("StationSmall", q + dq, r, 0)
    st:SetName(prefix .. " " .. ({ "W", "middle", "E" })[i])
    stations[i] = st
  end

  for i = 1, 2 do
    SmrMap.Link(stations[i], stations[i + 1])
  end

  return stations
end

-- Runs a moment of game time and completes every site, the tracks' included, then pauses: a track
-- branching off another needs it built. Sleeps, so it runs in a real-time thread.
function SmrMap.Settle()
  SetGameSpeed(1)
  Sleep(1000)
  SmrMap.CompleteAll()
  Sleep(1000)
  SetGameSpeed("pause")
end

-- One click of the tunnel tool: a tunnel end at { q, r, degrees }. Returns the error, or nil.
local function TunnelClick(c, template, at)
  local q, r, degrees = table.unpack(at)
  c.cursor_obj:SetAngle(degrees * 60)
  c:UpdateCursor(SmrMap.Hex(q, r))
  local err = ControllerError(c)
  if not err and not c:Activate(SmrMap.Hex(q, r)) then
    err = "not placed"
  end

  return err and template .. " end at " .. q .. "," .. r .. ": " .. err
end

-- Places a tunnel's two ends with the tunnel tool, entrance then exit, each { q, r, degrees }, as
-- the player's two clicks do; their sites complete after a game tick. A tunnel end's track
-- connector is (5, 0) from its origin, rotated by its angle.
function SmrMap.Tunnel(template, entrance, exit)
  Guard(template)
  local c = GetConstructionController("tunnel_construction")
  c:Initialize(template)
  local err = TunnelClick(c, template, entrance) or TunnelClick(c, template, exit)
  c:Deactivate()
  if err then
    error(err, 0)
  end
end

-- Runs fn with the view on map, as a player switches maps to build there, then back on the surface,
-- even when fn raises. Sleeps, so it runs in a real-time thread. Returns what fn returns.
function SmrMap.OnMap(map, fn, ...)
  local function Show(target)
    if CurrentMap ~= target then
      ChangeCurrentMapSlot(target.slot)
      local deadline = RealTime() + 10000
      while CurrentMap ~= target and RealTime() < deadline do
        Sleep(100)
      end

      Sleep(500)
    end
  end

  Show(map)
  local results = table.pack(pcall(fn, ...))
  Show(MainMap)
  if not results[1] then
    error(results[2], 0)
  end

  return table.unpack(results, 2, results.n)
end

-- The hex of the Elevator's end on map.
function SmrMap.ElevatorAt(map)
  local elevator = map.City.labels.Elevator and map.City.labels.Elevator[1]
  if elevator then
    return WorldToHex(elevator:GetPos())
  end
end

-- Places a surface-to-underground tunnel with the tunnel tool: the entrance on the surface, then,
-- once the tool has switched the view underground as it does for the player, the exit there. Each
-- end is { q, r, degrees }. Sleeps, so it runs in a real-time thread.
function SmrMap.CrossTunnel(template, entrance, exit)
  Guard(template)
  local c = GetConstructionController("tunnel_construction")
  c:Initialize(template)
  local err = TunnelClick(c, template, entrance)
  if err then
    c:Deactivate()
    error(err, 0)
  end

  local deadline = RealTime() + 10000
  local igi = GetInGameInterface()
  while
    (CurrentMap ~= UndergroundMap or not IsKindOf(igi.mode_dialog, "ConstructionModeDialog"))
    and RealTime() < deadline
  do
    Sleep(100)
  end

  Sleep(500)
  local below = GetTunnelConstructionController()
  err = TunnelClick(below, template, exit)
  below:Deactivate()
  igi:SetMode("selection")
  SmrMap.OnMap(MainMap, empty_func)
  if err then
    error(err, 0)
  end
end

-- Raises a block of rock behind a cross-map tunnel's underground end at { q, r, degrees }, as the
-- underground's cave walls stand: the end's model must have its back spots buried in rock. The
-- block runs 4.5 to 8.5 hexes behind the end, 9 hexes wide, 30 m above the floor.
function SmrMap.Wall(map, at)
  local q, r, degrees = table.unpack(at)
  local center = SmrMap.Hex(q, r)
  local top = terrain.GetHeight(map, center) + 3000
  for side = -4000, 4000, 1000 do
    local spot = center + Rotate(point(-6500, side), degrees * 60)
    terrain.SetHeightCircle(map, spot, 2000, 2500, top)
  end

  terrain.InvalidateHeight(map)
  terrain.RebuildPassability(map)
  RebuildBuildableGrid(map)
end
