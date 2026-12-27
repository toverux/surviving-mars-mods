-- Smoke test: the first train of a line of its own (smoke/line.lua's, at another row), run by the
-- game at night through its stop at the middle station: out on its run, into the station, the stop,
-- the reversal and out again. Each update the driver makes of it is recorded, with the hook it came
-- from and whether its lead's lamps are inside a station by the game's own TrainNodeAt. A second
-- line's first train, its other train removed, is sent from end to end through its middle station.
-- One phase per run (smoke/sequence.sh sleeps between them):
--   1  builds the lines.
--   2  jumps the clock to 22:00 and runs game time, at a quarter of normal speed while it fades out.
--      The lines' stations, StationSmall, take the Dome Terminal's rule until phase 3: the open-air
--      one leaves a running train lit.
--   3  the records, over the train's first stop at night:
--        cruise    on open track, lit in full.
--        approach  the headlamp fades out over M.FADE.off, and is dark before the lamps are inside.
--        inside    running inside, the headlamp dark and the low lamps lit.
--        stop      standing at the platform, the headlamp dark.
--        reversal  the lamps swap ends in the reversal hook's own update, the train still standing.
--        leave     once the lamps are out of the station the headlamp fades in over M.FADE.on.
--        passing   the second line's train runs through its middle station lit in full, no fade
--                  before it.
--      Then each train is held at the next platform it stands at, for the save that follows.
--   4  idle      no fade in progress, the real-time loop gone and its ticks unchanged since the
--                trains were held.
--      fade      a fade sets the headlamp's colour on the light in place.
--      map       a train out of view keeps its look and its fade stops; the map switch's message
--                brings it up to date.

local M = TrainLights
local ROW = 544
local PASS_ROW = 526
local NIGHT = "Head:6 Lit:0 Lit:0 Lit:0 Tail:3"

local motion = rawget(_G, "TrainLightsMotion")
local phase = (motion and motion.phase or 0) + 1

if phase == 1 then
  motion = { objects = {}, trains = {}, phase = 1, records = {} }
  motion.pass = { objects = {}, trains = {}, records = {} }
  TrainLightsMotion = motion

  CreateRealTimeThread(function()
    local ok, err = sprocall(TrainLightsBuildLine, -67, ROW, motion)

    if ok and not err then
      ok, err = sprocall(TrainLightsBuildLine, -67, PASS_ROW, motion.pass)
    end

    SetGameSpeed("pause")
    motion.error = not ok and tostring(err) or err
    motion.ready = true
  end)

  return "motion: building its line"
end

motion.phase = phase

if not motion.ready or motion.error then
  return "FAIL motion " .. phase .. ": no line: " .. tostring(motion.error)
end

local train = HandleToObject[motion.trains[1]]
local pass = motion.pass
local passer = HandleToObject[pass.trains[1]]
-- The line's stations come first in its objects, west to east.
local middle = HandleToObject[pass.objects[2]]
local lines = {}

local function Expect(ok, what)
  if not ok then
    lines[#lines + 1] = what
  end
end

-- Each hook's key on its class (Driver.lua), wrapped to tag the updates it makes.
local HOOKS = {
  { Train, "TrainLightsStep" },
  { TrainEngine, "TrainLightsStop" },
  { Train, "TrainLightsDepart" },
  { Train, "TrainLightsArrive" },
  { TrainEngine, "TrainLightsReverse" },
}

if phase == 2 then
  local update, via = M.Update, nil

  local function Record(t)
    local state = M.trains[t]
    local targets = state and state.targets
    local head = t.train_units[1].obj

    if not targets or UIColony.hour < 22 then
      return
    end

    local q, r = M.LampHex(head)

    if t == passer then
      pass.records[#pass.records + 1] = {
        look = TrainLightsLook(t),
        moving = state.moving,
        middle = TrainNodeAt(t:GetMap(), q, r) == middle,
        headlamp = targets.levels.headlamp,
        to = targets.to,
      }
    end

    if t ~= train then
      return
    end

    motion.records[#motion.records + 1] = {
      at = RealTime(),
      ticks = M.ticks,
      via = via or "other",
      lead = head,
      look = TrainLightsLook(t),
      moving = state.moving,
      inside = IsKindOf(TrainNodeAt(t:GetMap(), q, r), "Station"),
      headlamp = targets.levels.headlamp,
      low = targets.levels.low,
      fade = targets.fade,
      to = targets.to,
    }

    -- The game in the background draws a frame or two a second: a quarter of normal speed while the
    -- headlamp fades out has it dark before the station. Not while it fades in: that starts early
    -- by the hexes it takes at the train's speed, and a train slowed meanwhile goes dark again.
    if motion.phase == 2 then
      local factor = const.DefaultTimeFactor / (targets.to and targets.fade > targets.to and 4 or 1)

      if GetTimeFactor() ~= factor then
        SetTimeFactor(factor)
      end
    end
  end

  motion.own = { update = update }

  for i, hook in ipairs(HOOKS) do
    local class, key = table.unpack(hook)
    local own = class[key]

    motion.own[i] = own
    class[key] = function(t, ...)
      via = key:sub(#"TrainLights" + 1)
      own(t, ...)
      Record(t)
      via = nil
    end
  end

  -- The updates no hook made: the fade loop's, the clock's.
  M.Update = function(t, ...)
    update(t, ...)

    if not via then
      Record(t)
    end
  end

  motion.rule = M.STATIONS.StationSmall
  M.STATIONS.StationSmall = M.STATIONS.PassengerStation
  motion.colony = { hour = Colony.hour, day = Colony.day }
  Colony.hour, Colony.day = 22, UIColony.day
  RestartGlobalGameTimeThread("DateTimeThread")

  -- The other train would hold the far platform. The passer's route ends at both end stations, or
  -- the game sends it back to the middle one it served.
  local far = HandleToObject[pass.objects[3]]

  DoneObject(HandleToObject[pass.trains[2]])
  passer.route, passer.route_idx, passer.route_dir = { HandleToObject[pass.objects[1]], far }, 2, 1
  passer:SetCommand("GotoStation", far)
  SetGameSpeed(1)

  return "motion 2: running"
end

if phase == 3 then
  SetGameSpeed("pause")
  M.Update = motion.own.update

  for i, hook in ipairs(HOOKS) do
    hook[1][hook[2]] = motion.own[i]
  end

  Colony.hour, Colony.day = motion.colony.hour, motion.colony.day
  M.STATIONS.StationSmall = motion.rule

  local records = motion.records
  -- Whether a fade from record a to record b took its time, give or take the longest frame between
  -- them, by the fade loop's ticks: the hooks record between frames too.
  local function Took(a, b, fade)
    local frame, last = 0, records[a]

    for i = a + 1, b do
      if records[i].ticks ~= last.ticks then
        frame, last = Max(frame, records[i].at - last.at), records[i]
      end
    end

    local took = records[b].at - records[a].at

    return took >= fade - 50 and took <= fade + frame + 50, took
  end

  local function Find(from, test)
    for i = from or 1, #records do
      if test(records[i]) then
        return i, records[i]
      end
    end
  end

  -- cruise
  local cruise = Find(1, function(rec)
    return rec.moving and not rec.inside and rec.look == NIGHT and rec.headlamp == 100
  end)

  Expect(cruise, "cruise: never lit in full on open track")

  -- approach
  local enter, entered = Find(cruise, function(rec)
    return rec.inside
  end)
  local start, started = Find(cruise, function(rec)
    return rec.to == 0
  end)
  local dark, darkened = Find(start, function(rec)
    return rec.fade == 0
  end)

  Expect(enter and start and start < enter, "approach: no fade-out before the station")
  Expect(dark and dark <= (enter or 0), "approach: the headlamp is lit inside")

  if started and darkened then
    local ok, took = Took(start, dark, M.FADE.off)
    Expect(ok, "approach: faded out in " .. took)
  end

  -- inside
  Expect(
    entered and entered.low == 100 and entered.look:match("^HeadLow:"),
    "inside: " .. tostring(entered and entered.look)
  )

  -- stop
  local stop, stopped = Find(enter, function(rec)
    return rec.via == "Arrive"
  end)
  Expect(
    stopped and not stopped.moving and stopped.look:match("^HeadLow:4 "),
    "stop: " .. tostring(stopped and stopped.look)
  )

  -- reversal
  local turn, turned = Find(stop, function(rec)
    return rec.lead ~= (stopped and stopped.lead)
  end)
  Expect(
    turned
      and turned.via == "Reverse"
      and not turned.moving
      and turned.look:match("^HeadLow:4 .* Tail:%d$"),
    "reversal: " .. (turned and turned.via .. " " .. turned.look or "none")
  )

  -- leave
  local out, left = Find(turn, function(rec)
    return rec.moving and not rec.inside and rec.to == 100
  end)
  local full, filled = Find(out, function(rec)
    return rec.fade == 100
  end)
  Expect(left, "leave: no fade-in out of the station")
  Expect(filled, "leave: never lit in full again")

  if left and filled then
    local ok, took = Took(out, full, M.FADE.on)
    Expect(ok, "leave: faded in in " .. took)
  end

  -- passing: from lit in full on open track until its lamps leave the middle station.
  local passing = pass.records
  local first, last

  -- Its first pass only: it may run back through before the hold.
  for i, rec in ipairs(passing) do
    if not first and rec.moving and rec.headlamp == 100 then
      first = i
    end

    if rec.middle then
      last = i
    elseif last then
      break
    end
  end

  Expect(first and last and first < last, "passing: never lit through the middle station")

  for i = first or 1, last or 0 do
    local rec = passing[i]

    -- The line's stations wear the Dome Terminal's rule, shell included: the tail drops its spill
    -- in any of them.
    if rec.to ~= 100 or not rec.look:match("^Head:6 ") then
      Expect(
        false,
        string.format(
          "passing: %s >%s, %s%s, record %d of %s to %d",
          rec.look,
          tostring(rec.to),
          rec.moving and "moving" or "standing",
          rec.middle and " in the middle" or "",
          i,
          tostring(first),
          last
        )
      )
      break
    end
  end

  -- Each train is held at the next platform it stands at.
  local trains = { motion.trains[1], motion.trains[2], pass.trains[1] }

  CreateRealTimeThread(function()
    local held, deadline = 0, RealTime() + 30000

    SetGameSpeed(1)
    while held < #trains and RealTime() < deadline do
      Sleep(10)
      held = 0
      for _, handle in ipairs(trains) do
        local t = HandleToObject[handle]

        if t.command == "TrainLightsHold" then
          held = held + 1
        elseif t.station and t.command ~= "GotoStation" then
          t:SetCommand("TrainLightsHold")
        end
      end
    end
    SetGameSpeed("pause")
    motion.held = held == #trains
    motion.ticks = M.ticks
  end)

  motion.records, pass.records = nil, nil

  return #lines == 0 and "PASS motion 3" or "FAIL motion 3\n" .. table.concat(lines, "\n")
end

-- idle
Expect(motion.held, "held: the trains never stood at a platform")
Expect(not next(M.fading) and not M.fader, "idle: a fade is in progress")
Expect(
  M.ticks == motion.ticks,
  "idle: the loop ticked " .. M.ticks - (motion.ticks or M.ticks) .. " times"
)

-- map: a fixture train, lit in full, set fading out, then out of view.
local fixture = HandleToObject[TrainLightsLine.trains[1]]
local hour = UIColony.hour
local slow = M.FADE.off
local away = {}

-- The headlamp's light on a train.
local function Headlamp(t)
  local found

  t.train_units[1].obj:ForEachAttach(function(obj)
    local spec = rawget(obj, "TrainLights")

    if spec and spec.lamp == "headlamp" and IsKindOf(obj, "SpotLight") then
      found = obj
    end
  end)

  return found
end

-- What it changes is put back even when a check throws: smoke runs on in the same game.
local ok, err = pcall(function()
  M.FADE.off = 60000
  M.Moved(fixture, false)
  Expect(M.fading[fixture], "map: no fade-out")

  local light = Headlamp(fixture)
  local color = light and light:GetColor()

  M.trains[fixture].fade = 50
  M.Update(fixture)
  Expect(
    light and Headlamp(fixture) == light and light:GetColor() ~= color,
    "fade: the headlamp is not dimmed in place"
  )
  rawset(fixture, "GetMap", function()
    return away
  end)
  WaitNextFrame(2)
  Expect(not M.fading[fixture] and not M.fader, "map: the fade runs out of view")

  UIColony.hour = 12
  M.UpdateAll()
  Expect(
    TrainLightsLook(fixture):match("^Head:6 "),
    "map: out of view, " .. TrainLightsLook(fixture)
  )

  rawset(fixture, "GetMap", nil)
  Msg("CurrentMapChangeDone", GetCurrentMapSlot(), CurrentMap)
  Expect(
    TrainLightsLook(fixture) == "Day:0 -:0 -:0 -:0 Day:0",
    "map: not up to date, " .. TrainLightsLook(fixture)
  )
end)

M.FADE.off = slow
UIColony.hour = hour

if fixture then
  rawset(fixture, "GetMap", nil)
  M.Moved(fixture, true)
end

M.UpdateAll()
Expect(ok, tostring(err))

return #lines == 0 and "PASS motion 4" or "FAIL motion 4\n" .. table.concat(lines, "\n")
