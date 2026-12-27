-- Train Lights' benchmark scene (tools/bench.ts), after smoke/line.lua: smoke's line and four more
-- beside it, ten passenger trains held halfway along their runs (TrainLightsHold), so that their
-- lamps are at full, all seen from one camera.
--   day, night: frozen at noon and at 01:00.
--   dusk: game time at fast speed from 17:00, across the lamps' and the headlamp's switch.
-- On is the mod at work, its updates timed. Off is the mod switched off in its options, the hooks
-- left in place; with the mod not loaded, off does nothing. The other states are on less one part,
-- so that each part's cost is measured apart: entities (no lamp), lights (no lit entity, so no
-- glow), shadowless (the lamps cast no shadow) and glowless.

local M = rawget(_G, "TrainLights")
local B = SmrBench
local ROWS = { 532, 544, 526, 520 }
local EYE, AT = point(207000, 429000, 52751), point(207000, 459000, 19751)

-- The mod's own, which the states replace, and its options.
local OWN = M
  and {
    Update = M.Update,
    UpdateAll = M.UpdateAll,
    Decide = M.Decide,
    Dress = M.Dress,
    bracketed = M.bracketed,
  }
local MOD = table.find_value(ModsLoaded, "id", "TrainLights")
local OPTIONS = MOD and MOD.options

local function View()
  cameraMax.Activate(1)
  cameraMax.SetCamera(EYE, AT, 0)
end

-- The clock jumps to hour as on a load (smoke/clock.lua), once game time runs.
local function Jump(hour)
  Colony.hour, Colony.day = hour, UIColony.day
  RestartGlobalGameTimeThread("DateTimeThread")
end

-- Game time runs until the day thread applied the jump, then stops: a frozen scene stays put.
local function Frozen(hour)
  if UIColony.hour ~= hour then
    Jump(hour)
    SetGameSpeed(1)

    while UIColony.hour ~= hour do
      Sleep(10)
    end

    SetGameSpeed("pause")
  end

  View()

  return "pause"
end

function B.cases.day()
  return Frozen(12)
end

function B.cases.night()
  return Frozen(1)
end

function B.cases.dusk()
  SetGameSpeed("pause")
  Jump(17)
  View()

  return const.fastGameSpeed
end

-- An error unless a lit case's trains end the sample with the headlamp at full: near a station or a
-- tunnel they would measure less than the mod costs.
function B.Check(case, state)
  if case == "day" or state == "off" then
    return
  end

  for _, handle in ipairs(TrainLightsLine.trains) do
    local train = HandleToObject[handle]
    local targets = (M.trains[train] or empty_table).targets

    if not (targets and targets.fade == 100 and targets.to == 100) then
      return string.format(
        "train %d at %s not lit in full: headlamp %s toward %s",
        handle,
        train and train:GetPos() or "nowhere",
        targets and targets.fade,
        targets and targets.to
      )
    end
  end
end

function B.states.off()
  if not M then
    return
  end

  for name, value in pairs(OWN) do
    M[name] = value
  end

  OPTIONS:SetProperty("Enabled", false)
end

-- Dresses every train afresh with the mod's own, less what over replaces.
local function On(over)
  B.states.off()

  for name, value in pairs(over or empty_table) do
    M[name] = value
  end

  M.Update, M.UpdateAll = B.Timed(OWN.Update), B.Timed(OWN.UpdateAll)
  OPTIONS:SetProperty("Enabled", true)
end

-- The mod's dress, then fn on each of the mod's attaches on the train's units.
local function After(fn)
  return function(train, targets, ...)
    local dressed = OWN.Dress(train, targets, ...)

    for _, entry in ipairs(train.train_units or empty_table) do
      local ours = {}

      entry.obj:ForEachAttach(function(obj)
        if M.Ours(obj) then
          ours[#ours + 1] = obj
        end
      end)

      for _, obj in ipairs(ours) do
        fn(obj)
      end
    end

    return dressed
  end
end

function B.states.on()
  On()
end

function B.states.entities()
  On {
    Decide = function(facts)
      local targets = table.copy(OWN.Decide(facts), "deep")

      for name in pairs(targets.levels) do
        targets.levels[name] = 0
      end

      return targets
    end,
  }
end

function B.states.lights()
  On { bracketed = false }
end

function B.states.shadowless()
  On {
    Dress = After(function(obj)
      if IsKindOf(obj, "SpotLight") then
        obj:SetCastShadows(false)
      end
    end),
  }
end

function B.states.glowless()
  On {
    Dress = After(function(obj)
      if IsKindOf(obj, "ParSystemBase") then
        DoneObject(obj)
      end
    end),
  }
end

CreateRealTimeThread(function()
  local line = TrainLightsLine

  while not line.ready do
    Sleep(100)
  end

  for _, r in ipairs(ROWS) do
    local ok, err = sprocall(TrainLightsBuildLine, -67, r, line)

    if ok and not err then
      ok, err = sprocall(TrainLightsHold, line)
    end

    line.error = line.error or not ok and tostring(err) or err
  end

  SetGameSpeed("pause")
  -- The camera shows the map once the game's own view has been on it.
  ViewObjectMars(HandleToObject[line.trains[1]])
  Sleep(500)
  B.error = line.error
  B.ready = not line.error
end)

return true
