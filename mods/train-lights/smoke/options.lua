-- Smoke test: the mod's options on the fixture's two passenger trains (smoke/line.lua), the clock
-- set by hand while the game is paused, set as the options dialog sets them. One phase per run
-- (smoke/sequence.sh waits between them):
--   1  items     the option items match M.OPTIONS and the metadata's defaults: Brightness in steps
--                of 10, each hour list 25 entries 10 minutes apart, its default among them.
--      change    each lit unit's SI modulation, light colours and glow sizes follow Brightness.
--      copy      a property set on the copy of the options the dialog keeps refreshes nothing.
--      gamepad   a number typed past the slider's end is clamped to it.
--      apply     ApplyModOptions refreshes the trains.
--      hours     an hour option moves the lamps' edge.
--      cancel    the game's CancelModOptions, on a stand-in dialog, puts the options back.
--   2  the cancel's options on the trains; then the game's ResetModOptions.
--   3  the defaults on the trains; then a fade in progress, and the switch turned off: every unit
--      of every train stock, no light or glow of the mod left, no train followed, no fade loop, and
--      neither the clock nor a motion hook dresses one. Left off for a save and a load.
--   4  after the load while off: every train stock, nothing followed; on again at night, lit.
--      Then by day in a great storm, and underground, the reads stubbed as smoke/maps.lua does: lit
--      as at night, stock once switched off, lit again once switched on.
-- Each phase but the last leaves TrainLightsOptions.ready true once the game's threads have run.

local M = TrainLights
local line = TrainLightsLine
local state = rawget(_G, "TrainLightsOptions")
local phase = (state and state.phase or 0) + 1
local lines = {}

if not (line and line.ready) or line.error then
  return "FAIL options: no line: " .. tostring(line and line.error)
end

local function Expect(ok, what)
  if not ok then
    lines[#lines + 1] = what
  end
end

local def = table.find_value(ModsLoaded, "id", "TrainLights")
local options = def.options
local trains = { HandleToObject[line.trains[1]], HandleToObject[line.trains[2]] }

local function SetClock(minutes)
  UIColony.hour, UIColony.minute = minutes / 60 % 24, minutes % 60
  M.UpdateAll()
end

-- The SI modulation of every unit of the two trains, as "a b c d e".
local function SI()
  local list = {}

  for _, train in ipairs(trains) do
    for _, entry in ipairs(train.train_units) do
      list[#list + 1] = entry.obj:GetSIModulation()
    end
  end

  return table.concat(list, " ")
end

local function All(si)
  return string.rep(si .. " ", 10):sub(1, -2)
end

-- The first train's lights' red channels and glows' scales, in attach order.
local function Lamps()
  local reds, scales = {}, {}

  for _, entry in ipairs(trains[1].train_units) do
    entry.obj:ForEachAttach(function(obj)
      if not M.Ours(obj) then
        return
      elseif IsKindOf(obj, "ParSystemBase") then
        scales[#scales + 1] = obj:GetScale()
      else
        reds[#reds + 1] = GetRGB(obj:GetColor())
      end
    end)
  end

  return reds, scales
end

-- The game's mod options dialog, standing in for the one the game opens, keeping original.
local function Dialog(original)
  local host = XDialog:new({}, terminal.desktop)
  local copy = XWindow:new({ Id = "idOriginalModOptions" }, host)

  host.mode_param, copy.context = def, original

  return host
end

-- Runs the game's fn on a stand-in dialog in a thread, as the dialog's action does.
local function Run(fn, original)
  state.ready = false

  local host = Dialog(original)

  CreateRealTimeThread(function()
    fn(host)
    Sleep(100)
    host:delete()
    state.ready = true
  end)
end

-- Every unit of every train as the game draws it, nothing of the mod on the map, no train followed
-- and no fade loop.
local function Stock(case)
  for i, train in ipairs(UIColony.labels.Train) do
    local cm = TrainLightsStockPalette(train)

    for j, entry in ipairs(train.train_units) do
      local unit, what = entry.obj, case .. ": train " .. i .. " unit " .. j

      Expect(not unit:GetEntity():find("^TrainLights_"), what .. " wears " .. unit:GetEntity())
      Expect(unit:GetSIModulation() == 100, what .. " SI modulation " .. unit:GetSIModulation())
      Expect(unit:GetCastLightShadow(), what .. " casts no light shadow")
      Expect(not M.dressed[unit], what .. " is entered")

      for k = 1, 4 do
        Expect(unit:GetColorizationMaterial(k) == cm[k], what .. " palette " .. k)
      end
    end
  end

  local ours = CurrentMap:MapCount("map", "Light", function(obj)
    return M.Ours(obj)
  end) + CurrentMap:MapCount("map", "ParSystemBase", function(obj)
    return M.Ours(obj)
  end)

  Expect(ours == 0, case .. ": " .. ours .. " lights and glows of the mod left")
  Expect(not next(M.trains), case .. ": a train is followed")
  Expect(not (M.fader or next(M.fading)), case .. ": the fade loop runs")
end

if phase == 1 then
  state = { phase = 1, clock = UIColony.hour * 60 + UIColony.minute }
  TrainLightsOptions = state

  -- items
  local items = def:GetOptionItems()

  Expect(#items == #table.keys(M.OPTIONS), "items: " .. #items .. " options")

  for _, item in ipairs(items) do
    local id, option = item.name, M.OPTIONS[item.name] or empty_table
    local list = item.ChoiceList

    Expect(item.DefaultValue == option.default, "items: " .. id .. " default")
    Expect(def.default_options[id] == option.default, "items: " .. id .. " metadata default")

    if IsKindOf(item, "ModItemOptionNumber") then
      Expect(
        item.MinValue == option.min and item.MaxValue == option.max and item.StepSize == 10,
        "items: " .. id .. " range"
      )
    elseif list then
      local edges = M.Settings({ [id] = list[1] }).hours[option.group]

      Expect(#list == 25 and table.find(list, option.default), "items: " .. id .. " list")

      for i, value in ipairs(list) do
        local at = M.Settings({ [id] = value }).hours[option.group][option.edge]

        Expect(
          at == (edges[option.edge] + 10 * (i - 1)) % (24 * 60),
          "items: " .. id .. " " .. value
        )
      end
    end
  end

  -- change
  SetClock(22 * 60)
  Expect(SI() == All(100), "night: SI modulation " .. SI())

  local reds, scales = Lamps()

  options:SetProperty("Brightness", 150)
  Expect(SI() == All(150), "change: SI modulation " .. SI())

  local brighter, bigger = Lamps()

  for i, red in ipairs(reds) do
    -- The colour's channels are whole numbers.
    Expect(abs(brighter[i] - red * 3 / 2) <= 1, "change: light " .. i .. " red " .. brighter[i])
  end

  for i, scale in ipairs(scales) do
    Expect(bigger[i] == scale * 150 // 100, "change: glow " .. i .. " scale " .. bigger[i])
  end

  Expect(#reds > 0 and #scales > 0, "change: no light or glow on the first train")

  -- copy
  options:Clone():SetProperty("Brightness", 50)
  Expect(SI() == All(150), "copy: SI modulation " .. SI())

  -- gamepad
  options:SetProperty("Brightness", 999)
  Expect(M.settings.brightness == 150 and SI() == All(150), "gamepad: SI modulation " .. SI())

  -- apply
  rawset(options, "Brightness", 50)
  Expect(SI() == All(150), "apply: refreshed before ApplyModOptions")
  Msg("ApplyModOptions", "TrainLights")
  Expect(SI() == All(50), "apply: SI modulation " .. SI())

  -- hours
  SetClock(18 * 60)
  Expect(SI() == All(100), "hours: lit by day " .. SI())
  options:SetProperty("LampsOn", "17:00")
  Expect(SI() == All(50), "hours: not lit from 17:00 " .. SI())
  options:SetProperty("LampsOn", "18:50")
  Expect(SI() == All(100), "hours: still lit " .. SI())

  -- cancel
  SetClock(22 * 60)

  local original = options:Clone()

  options:SetProperty("Brightness", 120)
  Expect(SI() == All(120), "cancel: SI modulation before " .. SI())
  Run(CancelModOptions, original)

  return #lines == 0 and "options: cancelling" or "FAIL options\n" .. table.concat(lines, "\n")
elseif phase == 2 then
  state.phase = 2
  Expect(options.Brightness == 50 and SI() == All(50), "cancel: SI modulation " .. SI())
  Run(ResetModOptions)

  return #lines == 0 and "options: resetting" or "FAIL options\n" .. table.concat(lines, "\n")
elseif phase == 3 then
  state.phase = 3

  for id, value in pairs(def.default_options) do
    Expect(options[id] == value, "reset: " .. id .. " " .. tostring(options[id]))
  end

  Expect(SI() == All(100), "reset: SI modulation " .. SI())

  -- off, from a fade in progress
  local slow = M.FADE.off
  M.FADE.off = 60000
  M.Moved(trains[1], false)
  Expect(M.fader and M.fading[trains[1]], "off: no fade in progress before")
  options:SetProperty("Enabled", false)
  M.FADE.off = slow
  Stock("off")
  Msg("NewMinute", 22, 1)
  M.Moved(trains[1], true, true)
  Stock("off, a minute and a hex later")

  return #lines == 0 and "options: off" or "FAIL options\n" .. table.concat(lines, "\n")
end

-- After the save and the load.
Stock("loaded off")
SetClock(22 * 60)
Stock("loaded off at night")
options:SetProperty("Enabled", true)

local function Lit(case)
  for i, train in ipairs(trains) do
    local look = TrainLightsLook(train)

    Expect(look:match("^Head"), case .. ": train " .. i .. " " .. look)
  end
end

Lit("on")

local storm, environment, types = HasDustStorm, GetEnvironment, table.copy(M.storm_types)
local stubs = {
  storm = function()
    HasDustStorm = function()
      return { type = "great", start_time = GameTime() - 60 * const.MinuteDuration }
    end
  end,
  underground = function()
    GetEnvironment = function()
      return "Underground"
    end
  end,
}

for _, case in ipairs { "storm", "underground" } do
  local ok, err = pcall(function()
    stubs[case]()
    SetClock(12 * 60)
    Lit(case)
    options:SetProperty("Enabled", false)
    Stock(case .. ", off")
    options:SetProperty("Enabled", true)
    Lit(case .. ", on again")
  end)

  HasDustStorm, GetEnvironment = storm, environment
  Expect(ok, case .. ": " .. tostring(err))
end

for map in pairs(M.storm_types) do
  M.storm_types[map] = types[map]
end

SetClock(state.clock)
TrainLightsOptions = nil

return #lines == 0 and "PASS options" or "FAIL options\n" .. table.concat(lines, "\n")
