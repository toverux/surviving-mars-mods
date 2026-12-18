-- Train Lights: the driver, which turns the game's events into each train's facts, asks the
-- decision for its targets (Decision.lua) and has the dresser apply them (Dresser.lua) when they
-- change.

local M = TrainLights

-- Each train followed, to its facts: offset, its stagger, and targets, the targets it wears.
M.trains = setmetatable({}, weak_keys_meta)

-- Brings one train up to its targets at clock (minutes since midnight), the game's time when
-- none is given. A train on another map keeps its facts only.
function M.Update(train, clock)
  if not M.lamps then
    return
  end

  local state = M.trains[train]

  if not state then
    state = { offset = M.Stagger(train.handle) }
    M.trains[train] = state
  end

  if train:GetMap() ~= CurrentMap or #(train.train_units or empty_table) == 0 then
    return
  end

  if not clock then
    local hour, minute = GetTimeOfDay()
    clock = hour * 60 + minute
  end

  local targets = M.Decide { clock = clock, offset = state.offset, hours = M.HOURS }

  if not state.targets or not table.equal_values(targets, state.targets, -1) then
    state.targets = M.Dress(train, targets) and targets or nil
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
  for _, train in ipairs(UIColony and UIColony.labels.Train or empty_table) do
    M.Guard("update", M.Update, train, clock)
  end
end

-- A removed train leaves nothing: its units take the mod's attaches with them, or its map does.
function M.Forget(train)
  M.trains[train] = nil

  for _, entry in ipairs(train.train_units or empty_table) do
    M.dressed[entry.obj] = nil
  end
end

-- On load the lights are gone (DeleteOnLoadGame) and the units are stock (the bracket): every
-- train is dressed again from scratch.
function M.Restart()
  table.clear(M.trains)
  table.clear(M.dressed)
  M.UpdateAll()
end

-- Checks the game's names the lamps read, one missing turning them off, and hooks the train
-- events, a missing target leaving its hook out; each a disabled entry.
function M.HookTrains()
  M.lamps = false

  for _, name in ipairs {
    "GetTimeOfDay",
    "DeleteOnLoadGame",
    "PlaceParticles",
    "TrainLocomotive",
    "TrainEngine",
  } do
    if rawget(_G, name) == nil then
      M.disabled[#M.disabled + 1] = { what = "lamps", why = "no " .. name }

      return
    end
  end

  -- On a cold start the class is still its definition here, which already holds the field.
  if TrainEngine.train_units == nil then
    M.disabled[#M.disabled + 1] = { what = "lamps", why = "no TrainEngine.train_units" }

    return
  end

  M.lamps = true
  M.Hook("Train", "OnTrainComposed", "Compose", M.Guarded("compose", M.Update), M.After)
  M.Hook("Train", "Done", "Remove", M.Guarded("remove", M.Forget), M.After)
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

function OnMsg.LoadGame()
  M.Restart()
end
