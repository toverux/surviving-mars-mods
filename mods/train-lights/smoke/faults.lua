-- Smoke test: each hook target removed, as a game update could, then M.Validate run again: only its
-- feature is in disabled, with one banner line, a train is still lit, and a stop told by a hook
-- still in place darkens its headlamp unless the station facts are off; the target is put back and
-- validated again after, leaving disabled empty for the health step.
--   compose  Train.OnTrainComposed.
--   remove   Train.Done, hidden from the class's parents too, which hold another.
--   persist  PersistGame: the bracket off, trains lit with lights alone.
--   reverse  TrainEngine.ReverseInPlace: the station facts kept.
--   tunnel, transfer  Train.TraverseTunnel and Train.OnTransferToMapDone.
--   step, stop, depart, arrive, node  each motion hook, and TrainNodeAt: the station facts off.
--   storms, maps  HasDustStorm and GetEnvironment: the storm and the map kind facts off.
--   route, weather, kind  TrainNodeAt, HasDustStorm or GetEnvironment throwing, as a changed route
--     layout, storm or map would: nothing disabled, the failure recorded, and the train still lit.

local M = TrainLights
local line = TrainLightsLine

if not (line and line.ready) or line.error then
  return "FAIL faults: no line: " .. tostring(line and line.error)
end

local lines = {}

local function Expect(ok, what)
  if not ok then
    lines[#lines + 1] = what
  end
end

for _, entry in ipairs(M.disabled) do
  Expect(false, "disabled at startup: " .. entry.what .. ": " .. entry.why)
end

local train = HandleToObject[line.trains[1]]
local hour, minute = UIColony.hour, UIColony.minute
UIColony.hour, UIColony.minute = 22, 0

-- Runs M.Validate with the target gone, by remove() which returns its restore, and checks that
-- want alone is disabled. The target is put back even when the case throws: smoke runs on in the
-- same game.
local function Case(case, want, remove, stations)
  local first = #ModMessageLog
  local restore = remove()
  local disabled, logged, look, bracketed, kept, to = {}, 0, "", nil, nil, nil

  local ok, err = pcall(function()
    M.Validate()

    for _, entry in ipairs(M.disabled) do
      disabled[#disabled + 1] = entry.what .. ": " .. entry.why
    end

    logged = SmrPlay.Logged("Train Lights: disabled ", first)

    M.Dress(train)
    M.trains[train] = nil
    M.UpdateAll()

    look = TrainLightsLook(train)
    M.Moved(train, false)
    to = M.trains[train].targets.to
    bracketed = M.bracketed
    kept = M.stations
  end)

  restore()
  Expect(ok, case .. ": " .. tostring(err))
  M.Validate()
  M.Dress(train)
  M.trains[train] = nil
  M.UpdateAll()

  Expect(
    table.concat(disabled, ", ") == want,
    case .. ": disabled " .. table.concat(disabled, ", ")
  )
  Expect(logged == (want == "" and 0 or 1), case .. ": " .. logged .. " log lines")
  Expect(M.lamps and look:match("^%S+:[1-9] .* %S+:[1-9]$"), case .. ": unlit " .. look)
  Expect(
    to == (stations == false and 100 or 0),
    case .. ": a stop leaves the headlamp at " .. tostring(to)
  )
  Expect(bracketed == (case ~= "persist"), case .. ": bracketed " .. tostring(bracketed))
  Expect(kept == (stations ~= false), case .. ": station facts " .. tostring(kept))
  Expect(#M.disabled == 0, case .. ": still disabled after restoring")
  Expect(TrainLightsLook(train) == "Head:6 Lit:0 Lit:0 Lit:0 Tail:3", case .. ": not lit again")
end

-- A class method removed: its own, and the one its parents give it.
local function Without(class, method)
  return function()
    local own, meta = rawget(class, method), getmetatable(class)
    local hidden = table.copy(meta)

    hidden.__index = function(_, key)
      if key ~= method then
        return meta.__index[key]
      end
    end
    rawset(class, method, nil)
    setmetatable(class, hidden)

    return function()
      setmetatable(class, meta)
      rawset(class, method, own)
    end
  end
end

-- A global replaced by value, nil to remove it, put back by the restore it returns.
local function Set(name, value)
  return function()
    local was = _G[name]
    _G[name] = value

    return function()
      _G[name] = was
    end
  end
end

-- A global removed.
local function Unset(name)
  return Set(name, nil)
end

-- A global throwing, as a changed layout of what it reads would.
local function Throwing(name, what)
  return Set(name, function()
    error("injected " .. what .. " failure")
  end)
end

Case("compose", "hook Train.OnTrainComposed: not in this game", Without(Train, "OnTrainComposed"))
Case("remove", "hook Train.Done: not in this game", Without(Train, "Done"))
Case("persist", "save bracket: PersistGame not in this game", Unset("PersistGame"))
Case(
  "reverse",
  "hook TrainEngine.ReverseInPlace: not in this game",
  Without(TrainEngine, "ReverseInPlace")
)
Case("tunnel", "hook Train.TraverseTunnel: not in this game", Without(Train, "TraverseTunnel"))
Case(
  "transfer",
  "hook Train.OnTransferToMapDone: not in this game",
  Without(Train, "OnTransferToMapDone")
)
Case("step", "hook Train.Step: not in this game", Without(Train, "Step"), false)
Case("stop", "hook TrainEngine.Flush: not in this game", Without(TrainEngine, "Flush"), false)
Case(
  "depart",
  "hook Train.DepartPlatform: not in this game",
  Without(Train, "DepartPlatform"),
  false
)
Case("arrive", "hook Train.GotoStation: not in this game", Without(Train, "GotoStation"), false)
Case("node", "stations: no TrainNodeAt", Unset("TrainNodeAt"), false)
Case("storms", "storms: no HasDustStorm", Unset("HasDustStorm"))
Case("maps", "maps: no GetEnvironment", Unset("GetEnvironment"))
Expect(not M.failures.stations, "route: a stations failure before it")
Case("route", "", Throwing("TrainNodeAt", "route"))
Expect(M.failures.stations, "route: no failure recorded")
M.failures.stations = nil
Expect(not M.failures.storms, "weather: a storms failure before it")
Case("weather", "", Throwing("HasDustStorm", "weather"))
Expect(M.failures.storms, "weather: no failure recorded")
M.failures.storms = nil
Expect(not M.failures.maps, "kind: a maps failure before it")
Case("kind", "", Throwing("GetEnvironment", "map kind"))
Expect(M.failures.maps, "kind: no failure recorded")
M.failures.maps = nil

UIColony.hour, UIColony.minute = hour, minute
M.UpdateAll()

return #lines == 0 and "PASS faults" or "FAIL faults\n" .. table.concat(lines, "\n")
