-- Train Lights: the driver, which turns the game's events into each train's facts, asks the
-- decision for its targets (Decision.lua) and has the dresser apply them (Dresser.lua) when they
-- change.

local M = TrainLights

-- The face of a locomotive's lamps, in cm ahead of its origin: a lamp's hex is the hex there.
local NOSE = point(430, 0, 0)

-- Each train followed, to its facts (Decision.lua) as last read, in one table for good, with: pos
-- and moved, the lead's position and the real time at its last motion hook; lead, the unit dressed
-- at the head; path and nodes, the route's stations as Ahead read them; targets, those it wears.
M.trains = setmetatable({}, weak_keys_meta)

-- Each map to the game time its last dust storm ended, for the storm's stagger after the game
-- clears it; unknown after a load.
M.calm = setmetatable({}, weak_keys_meta)

-- Each map to the type of its dust storm, read while the storm runs and kept for its end's stagger,
-- which the game runs with the storm cleared; unknown after a load until read again.
M.storm_types = setmetatable({}, weak_keys_meta)

-- The options read (Decision.lua).
M.settings = M.Settings(CurrentModOptions)

-- The trains with a fade in progress, each to true, and the loop running them, with its ticks.
M.fading = setmetatable({}, weak_keys_meta)
M.fader = false
M.ticks = 0

-- The station or tunnel at hex (q, r) of map, nil for a junction or plain track.
local function NodeAt(map, q, r)
  local node = TrainNodeAt(map, q, r)

  return node and (IsKindOf(node, "Station") or IsKindOf(node, "TrackTunnelBase")) and node or nil
end

-- The hex of a locomotive's lamps.
function M.LampHex(unit)
  return WorldToHex(unit:GetPos() + Rotate(NOSE, unit:GetAngle()))
end

-- The station or tunnel a locomotive's lamps are in.
local function LampNode(unit)
  local q, r = M.LampHex(unit)

  return NodeAt(unit:GetMap(), q, r)
end

-- The stations and tunnels on the train's route, each with its first and last hex's index, read
-- once per route, and the station it ends at.
local function Route(train, state)
  local path = train.drive_path

  if state.path ~= path then
    local nodes, last = {}, nil

    for i, hex in ipairs(path or empty_table) do
      local q, r, slot = point_unpack(hex)
      local node = NodeAt(Maps[slot], q, r)

      if node and node ~= last then
        nodes[#nodes + 1] = { i = i, last = i, node = node }
      elseif node then
        nodes[#nodes].last = i
      end

      last = node
    end

    state.path, state.nodes, state.dest = path, nodes, IsKindOf(last, "Station") and last or nil
  end

  return state.nodes
end

-- Whether the train stops at a station: the one it stands at, departs from, or its route ends at.
-- One mid-route is run through.
local function Stops(train, state, node)
  local first = state.nodes[1]

  return node == train.station
    or node == state.dest
    or first and first.i == 1 and first.node == node and node == train.current_station
end

-- Whether a station or tunnel the lamps are in or near counts: a tunnel always, a station where the
-- train stops.
local function Counts(train, state, node)
  return node and (not IsKindOf(node, "Station") or Stops(train, state, node))
end

-- The route's entry for the next tunnel or stop past inside, the one its lead's lamps are in.
local function Ahead(train, state, inside)
  for _, entry in ipairs(state.nodes) do
    if entry.i >= train.drive_idx and entry.node ~= inside and Counts(train, state, entry.node) then
      return entry
    end
  end
end

-- The index on the train's route of its lead's lamps, at hex q, r: found about the lead's own.
local function LampIndex(train, q, r)
  local path, at = train.drive_path, train.drive_idx

  for i = Max(1, at - 1), Min(#(path or empty_table), at + 2) do
    local hq, hr = point_unpack(path[i])

    if hq == q and hr == r then
      at = i
    end
  end

  return at
end

-- The last tunnel or stop on the train's route its lead's lamps, at index at, are in or have left,
-- and how many hexes of the route they are past its last hex, 0 or less inside it.
local function Behind(train, state, at)
  for k = #state.nodes, 1, -1 do
    local entry = state.nodes[k]

    if entry.i <= at and Counts(train, state, entry.node) then
      return entry.node.class, at - entry.last
    end
  end
end

-- Reads a train's station facts (Decision.lua), its lead's lamps on head and its tail's on tail:
-- those the headlamp follows only in its hours.
local function StationFacts(train, state, head, tail)
  local tail_node = LampNode(tail)

  state.tail_inside = tail_node and tail_node.class

  if not state.headlamp then
    return
  end

  local q, r = M.LampHex(head)
  local inside = NodeAt(head:GetMap(), q, r)

  Route(train, state)

  local at = LampIndex(train, q, r)
  local ahead = Ahead(train, state, inside)

  state.inside = Counts(train, state, inside) and inside.class or nil

  -- Measured along the route, as Behind is: a track doubling back near a stop, or a stop on another
  -- map, is no nearer for it.
  if ahead then
    state.ahead, state.ahead_hexes = ahead.node.class, ahead.i - at
  end

  state.behind, state.behind_hexes = Behind(train, state, at)
end

-- The facts of the weather on map (Decision.lua): the minutes since its dust storm began, since the
-- last one ended, and that storm's type.
local function Weather(map)
  local storm = HasDustStorm(map)
  local calm = M.calm[map]

  if storm then
    M.storm_types[map] = storm.type
  end

  return storm and (GameTime() - storm.start_time) // const.MinuteDuration,
    calm and (GameTime() - calm) // const.MinuteDuration,
    M.storm_types[map]
end

-- The kinds of asteroid, by their normal lightmodel list: GetMapSunlight reads one with no light
-- trait as always lit, though its lightmodel follows the time of day.
local ASTEROIDS = {
  Asteroid_DayEternal = "day",
  Asteroid_NightEternal = "night",
  Asteroid_DayNight = "daynight",
}

-- The kind of map, as M.MAPS.
local function MapKind(map)
  if GetEnvironment(map) == "Underground" then
    return "underground"
  end

  return ASTEROIDS[map.LightmodelListNames.normal] or "surface"
end

-- The facts the trains of the map in view share (Decision.lua): its weather and its kind, left out
-- when reading them fails.
local function Sky()
  local sky = {}

  if M.storms then
    local ok, storm, calm, storm_type = M.Guard("storms", Weather, CurrentMap)

    if ok then
      sky.storm, sky.calm, sky.storm_type = storm, calm, storm_type
    end
  end

  if M.maps then
    local ok, kind = M.Guard("maps", MapKind, CurrentMap)

    sky.map = ok and kind or nil
  end

  return sky
end

-- A train's facts, new on first sight: a train at a platform or held at a signal stands.
local function State(train)
  local state = M.trains[train]

  if not state then
    state = {
      offset = M.Stagger(train.handle),
      moving = not (M.stations and (train.station or train.wait_start)),
    }
    M.trains[train] = state
  end

  return state
end

local Fade

-- Brings one train up to its targets at clock (minutes since midnight), the game's time when
-- none is given, under sky, read past the checks when none is given: between maps there is none. A
-- train on another map keeps its facts only, and jumps to its targets when back.
function M.Update(train, clock, sky)
  if not (M.lamps and M.settings.enabled) then
    return
  end

  local state = State(train)
  local units = train.train_units or empty_table

  if train:GetMap() ~= CurrentMap or #units == 0 then
    state.fade = nil
    M.fading[train] = nil
    return
  end

  if not clock then
    local hour, minute = GetTimeOfDay()
    clock = hour * 60 + minute
  end

  local head = units[1].obj

  -- A reversal puts the lamps on the other ends at once.
  if state.lead ~= head then
    state.lead, state.targets, state.fade = head, nil, nil
  end

  sky = sky or Sky()
  state.storm, state.calm, state.storm_type, state.map =
    sky.storm, sky.calm, sky.storm_type, sky.map
  state.clock = clock
  state.hours, state.brightness = M.settings.hours, M.settings.brightness
  state.inside, state.tail_inside = nil, nil
  state.ahead, state.ahead_hexes, state.behind, state.behind_hexes = nil, nil, nil, nil

  state.lamps, state.headlamp = M.Lit(state)

  -- A route the game reshaped costs the train the station facts not yet read, at that update alone.
  if M.stations and state.lamps then
    M.Guard("stations", StationFacts, train, state, head, units[#units].obj)
  end

  local targets = M.Decide(state)

  state.fade = targets.fade

  if
    targets ~= state.targets
    and not (state.targets and table.equal_values(targets, state.targets, -1))
  then
    state.targets = M.Dress(train, targets, state.targets) and targets or nil
  end

  if targets.fade ~= targets.to then
    M.fading[train] = true

    if not M.fader then
      M.fader = CreateRealTimeThread(Fade)
    end
  else
    M.fading[train] = nil
  end
end

-- The loop running the fades, each frame while one is in progress: it moves each train's headlamp
-- level toward its target at the fade's pace. A code reload leaves the loop of the code it replaces
-- to end.
function Fade()
  local last = RealTime()

  while M.fader == CurrentThread() and next(M.fading) do
    WaitNextFrame()

    local now = RealTime()
    local trains = table.keys(M.fading)

    M.ticks = M.ticks + 1

    for _, train in ipairs(trains) do
      local state = M.trains[train]
      local fade, to = state and state.fade, state and state.targets and state.targets.to

      M.fading[train] = nil

      if fade and to and IsValid(train) then
        local step = (now - last) * 100 / (fade < to and M.FADE.on or M.FADE.off)

        state.fade = fade < to and Min(fade + step, to) or Max(fade - step, to)
        M.Guard("update", M.Update, train)
      end
    end

    last = now
  end

  if M.fader == CurrentThread() then
    M.fader = false
  end
end

-- Has the unit's train dressed again at the next update, after the save bracket left it short.
function M.Redo(unit)
  local state = M.trains[unit.train]

  if state then
    state.targets = nil
  end
end

-- Every train on the current map, each on its own.
function M.UpdateAll(clock)
  local trains = UIColony and UIColony.labels.Train or empty_table

  if #trains == 0 or not (M.lamps and M.settings.enabled) then
    return
  end

  local sky = Sky()

  for _, train in ipairs(trains) do
    M.Guard("update", M.Update, train, clock, sky)
  end
end

-- A train's motion, from the hook that saw it, as the lead's position confirms: a hex stepped is
-- moving only if the lead moved. hex_ms is the real time the lead's last hex took.
function M.Moved(train, moving, stepped)
  -- The arrival hook runs after the game's own early return on a train gone.
  if not (IsValid(train) and M.settings.enabled) then
    return
  end

  local state = State(train)
  local units = train.train_units or empty_table
  local pos = units[1] and units[1].obj:GetPos()
  local now = RealTime()

  if stepped then
    moving = pos ~= state.pos
    state.hex_ms = moving and state.moving and state.moved and Max(1, now - state.moved) or nil
  end

  -- With the station facts off, a hook or name missing at load, the hooks' motion is not trusted:
  -- trains always move, on open track.
  state.moving, state.pos, state.moved = not M.stations or moving, pos, now
  M.Update(train)
end

-- A removed train leaves nothing: its units take the mod's attaches with them, or its map does.
function M.Forget(train)
  M.trains[train] = nil
  M.fading[train] = nil

  for _, entry in ipairs(train.train_units or empty_table) do
    M.dressed[entry.obj] = nil
  end
end

-- On load the lights are gone (DeleteOnLoadGame) and the units are stock (the bracket): every
-- train is dressed again from scratch.
function M.Restart()
  table.clear(M.calm)
  table.clear(M.storm_types)
  table.clear(M.trains)
  table.clear(M.dressed)
  table.clear(M.fading)
  M.UpdateAll()
end

-- Reads the options again and brings every train to them. Switched off, every train goes back to
-- the game's own look, on every map, and the mod follows none until it is on again.
function M.Refresh()
  local settings = M.Settings(CurrentModOptions)

  if table.equal_values(settings, M.settings, -1) then
    return
  end

  M.settings = settings

  if settings.enabled then
    M.UpdateAll()
    return
  end

  for _, train in ipairs(UIColony and UIColony.labels.Train or empty_table) do
    M.Dress(train)
  end

  table.clear(M.trains)
  table.clear(M.fading)
  M.fader = false
end

-- Each motion hook: the class defining the method, the method, its hook's name, and the motion it
-- tells once the method returns. The arrival's motion is the stop its walk ends with; Flush walks
-- out its steps before it returns.
local MOTION = {
  { "Train", "Step", "Step", "stepped" },
  { "TrainEngine", "Flush", "Stop", false },
  { "Train", "DepartPlatform", "Depart", true },
  { "Train", "GotoStation", "Arrive", false },
}

-- Whether every global of names is in this game, the first missing one disabling what.
local function Present(what, names)
  for _, name in ipairs(names) do
    if rawget(_G, name) == nil then
      M.disabled[#M.disabled + 1] = { what = what, why = "no " .. name }

      return false
    end
  end

  return true
end

-- Checks the game's names the lamps read, one missing turning them off, and hooks the train events,
-- a missing target leaving its hook out; each a disabled entry. A motion hook or station name
-- missing turns the station facts off: the trains run as if always moving on open track. A storm or
-- map kind name missing turns that fact off: the trains follow the hours there.
function M.HookTrains()
  M.lamps, M.stations, M.storms, M.maps = false, false, false, false

  if
    not Present(
      "lamps",
      { "GetTimeOfDay", "DeleteOnLoadGame", "PlaceParticles", "TrainLocomotive", "TrainEngine" }
    )
  then
    return
  end

  -- On a cold start the class is still its definition here, which already holds the field.
  if TrainEngine.train_units == nil then
    M.disabled[#M.disabled + 1] = { what = "lamps", why = "no TrainEngine.train_units" }

    return
  end

  M.lamps = true
  M.Hook("Train", "OnTrainComposed", "Compose", M.Guarded("compose", M.Update), M.After)
  M.Hook("Train", "Done", "Remove", M.Guarded("remove", M.Forget), M.After)
  -- The next hex re-dresses a reversed train without it, and a train out of a tunnel or onto
  -- another map without them.
  M.Hook("TrainEngine", "ReverseInPlace", "Reverse", M.Guarded("reverse", M.Update), M.After)
  -- Their methods' arguments are no clock.
  local function Refresh(train)
    M.Update(train)
  end

  M.Hook("Train", "TraverseTunnel", "Tunnel", M.Guarded("tunnel", Refresh), M.After)
  M.Hook("Train", "OnTransferToMapDone", "Transfer", M.Guarded("transfer", Refresh), M.After)

  M.storms = Present("storms", { "HasDustStorm", "GameTime" })
  M.maps = Present("maps", { "GetEnvironment" })

  local stations = true

  for _, hook in ipairs(MOTION) do
    local class, method, name, motion = table.unpack(hook)
    local fn = function(train)
      M.Moved(train, motion == true, motion == "stepped")
    end

    if not M.Hook(class, method, name, M.Guarded(name:lower(), fn), M.After) then
      stations = false
    end
  end

  stations = stations and Present("stations", { "TrainNodeAt", "point_unpack" })

  if stations and TrainEngine.drive_path == nil then
    M.disabled[#M.disabled + 1] = { what = "stations", why = "no TrainEngine.drive_path" }
    stations = false
  end

  M.stations = stations
end

-- At hh:00 the game sends NewMinute before NewHour turns UIColony.hour (DayTime.lua, Colony.lua).
function OnMsg.NewMinute(hour, minute)
  M.UpdateAll(hour * 60 + minute)
end

function OnMsg.LightmodelChange(map)
  if map == CurrentMap then
    M.UpdateAll()
  end
end

-- The trains of the map now in view were left as they were while it was out of view.
function OnMsg.CurrentMapChangeDone()
  M.UpdateAll()
end

-- A storm's start and end switch each train on its minute, the clock check bringing the later ones.
function OnMsg.DustStorm()
  M.UpdateAll()
end

function OnMsg.DustStormEnded(map)
  if M.storms then
    M.calm[map] = GameTime()
  end

  M.UpdateAll()
end

-- The dialog edits the options in place, and applies them only on its Apply: a change, a cancel and
-- a reset each set the options object's properties.
function M.HookOptions()
  M.Hook(
    "ModOptionsObject",
    "SetProperty",
    "Option",
    M.Guarded("options", function(options)
      if options == CurrentModDef.options then
        M.Refresh()
      end
    end),
    M.After
  )
end

-- Also sent once the options load from storage, which sets no property.
function OnMsg.ApplyModOptions(id)
  if id == CurrentModId then
    M.Guard("options", M.Refresh)
  end
end

function OnMsg.LoadGame()
  M.Restart()
end
