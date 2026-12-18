-- Smoke test: dust storms by day on every train of the fixture's map (smoke/line.lua's and
-- smoke/motion.lua's, each held). One phase per run (smoke/sequence.sh waits between them):
--   1  at noon, three runs: a normal storm, a great storm, and a normal storm with a great one
--      started over it, which leaves two storm loops running; each run's last storm is stopped 16
--      game minutes after its start, and each train's look is recorded at each start and end and
--      at each game minute until 16 minutes past the end.
--   2  each record shows every train lit from its stagger offset's minute after the start until
--      its minute after the end, as at dusk in a normal storm and with its headlamp's hours in a
--      great one; the trains not all switching on the same minute; the overlapping run ending
--      twice, as the game's two loops do.
-- Phase 1 leaves TrainLightsStorm.ready true once its game time has run.

local M = TrainLights
local DARK = "Day:0 -:0 -:0 -:0 Day:0"
local DUSK = "HeadLow:4 Lit:0 Lit:0 Lit:0 Tail:3"
local RUNS = { { "normal" }, { "great" }, { "normal", "great" } }

-- Lit, its headlamp on or off as its motion has it.
local function Lit(look)
  return look:match("^Head%a*:%d Lit:0 Lit:0 Lit:0 Tail:3$") ~= nil
end

local storm = rawget(_G, "TrainLightsStorm")
local phase = (storm and storm.phase or 0) + 1

if phase == 1 then
  storm = { phase = 1, records = {}, trains = {}, ends = {} }
  TrainLightsStorm = storm

  for _, train in ipairs(UIColony.labels.Train) do
    if train:GetMap() == CurrentMap then
      storm.trains[#storm.trains + 1] = train
    end
  end

  -- The minutes since a game time, as the driver counts them.
  local function Since(time)
    return time and (GameTime() - time) // const.MinuteDuration
  end

  local run, kind, start, ended

  local function Record()
    local looks = {}

    for i, train in ipairs(storm.trains) do
      local targets = M.trains[train] and M.trains[train].targets

      looks[i] = { look = TrainLightsLook(train), to = targets and targets.to }
    end

    storm.records[#storm.records + 1] = {
      run = run,
      kind = kind,
      storm = Since(start),
      calm = Since(ended),
      looks = looks,
    }
  end

  -- The day thread starts from the Colony class's hour, as on a new game.
  local hour, day = Colony.hour, Colony.day
  Colony.hour, Colony.day = 12, UIColony.day
  RestartGlobalGameTimeThread("DateTimeThread")

  -- Each loop's end, counted as the game calls it: two in one tick wake a waiting thread once.
  -- Each moves the calm's start, as the driver's handler does.
  local End = EndDustStorm

  function EndDustStorm(...)
    ended = GameTime()
    storm.ends[run] = (storm.ends[run] or 0) + 1

    return End(...)
  end

  CreateGameTimeThread(function()
    for i, kinds in ipairs(RUNS) do
      run = i

      for _, next_kind in ipairs(kinds) do
        CheatDustStorm(next_kind, "DustStorm_VeryLow")
        WaitMsg("DustStorm")
        kind, start = next_kind, g_DustStorm.start_time
        Record()

        while Since(start) < 16 do
          WaitMsg("NewMinute")
          Record()
        end
      end

      StopDustStorm()
      WaitMsg("DustStormEnded")
      start = nil
      Record()

      while Since(ended) < 16 do
        WaitMsg("NewMinute")
        Record()
      end
    end

    SetGameSpeed("pause")
    EndDustStorm = End
    Colony.hour, Colony.day = hour, day
    storm.ready = true
  end)

  SetGameSpeed(const.fastGameSpeed)

  return "storm: running"
end

local lines = {}

local function Expect(ok, what)
  if not ok then
    lines[#lines + 1] = what
  end
end

Expect(#storm.records > 100, "the storm left " .. #storm.records .. " records")

local first = {}

for _, rec in ipairs(storm.records) do
  for i, train in ipairs(storm.trains) do
    local offset = M.trains[train] and M.trains[train].offset
    local lit = offset and (rec.storm and rec.storm >= offset or rec.calm and rec.calm < offset)
    local got = rec.looks[i]
    local ok

    if not lit then
      ok = got.look == DARK
    elseif rec.kind == "great" then
      ok = Lit(got.look) and got.to ~= nil
    else
      ok = got.look == DUSK and got.to == nil
    end

    Expect(
      ok,
      string.format(
        "run %d, %s storm, train %d, offset %s, storm %s, calm %s: %s, headlamp to %s",
        rec.run,
        rec.kind,
        i,
        tostring(offset),
        tostring(rec.storm),
        tostring(rec.calm),
        got.look,
        tostring(got.to)
      )
    )

    if rec.run == 1 and lit and not first[i] then
      first[i] = rec.storm
    end
  end
end

local minutes = {}

for _, minute in pairs(first) do
  minutes[minute] = true
end

Expect(#table.keys(minutes) > 1, "every train switched on the same minute")
Expect(
  storm.ends[3] == 2,
  "the overlapping storms ended "
    .. tostring(storm.ends[3])
    .. " times, not twice: the game no "
    .. "longer stacks a storm started over another, and run 3 checks nothing more than run 2"
)

TrainLightsStorm = nil

return #lines == 0 and "PASS storm"
  or "FAIL storm\n" .. table.concat(lines, "\n", 1, Min(#lines, 20))
