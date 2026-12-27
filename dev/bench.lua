-- The benchmark's game side, in the global SmrBench, which tools/bench.ts drives. A mod's
-- bench/scene.lua fills SmrBench.cases and SmrBench.states, and sets SmrBench.ready once its scene
-- is built, or SmrBench.error. A case puts the scene in place and returns the game speed it runs
-- at; a state puts the mod in that state; both run in a real-time thread, case first. The scene may
-- set SmrBench.Check(case, state), which returns an error when a sample ended on another scene than
-- its case's. The engine holds SmrBench.CAP from the load on, but for a sample's lease.
local B = rawget(_G, "SmrBench") or {}

rawset(_G, "SmrBench", B)
B.cases, B.states = {}, {}
B.ready, B.error = false, false

-- No sleep while another window has the focus (docs/agents/game.md).
hr.BackgroundSleepTime = 0

local function Now()
  return GetPreciseTicks(1000000)
end

-- The cap, in fps; how long a lift lasts unless renewed, and at most, which the tool sets, in ms.
B.CAP = 15
B.LEASE = 3000
B.longest = B.longest or B.LEASE
B.lease = false

local function Ms()
  return GetPreciseTicks(1000)
end

function B.Renew()
  if B.lease then
    B.lease = Min(Ms() + B.LEASE, B.lifted + B.longest)
  end
end

-- Lifts the cap until B.Cap or the end of the lease.
function B.Lift()
  B.lifted = Ms()
  B.lease = B.lifted + Min(B.LEASE, B.longest)
  hr.MaxFps = 0
end

function B.Cap()
  B.lease = false
  hr.MaxFps = B.CAP
end

-- Puts the cap back once the lease ran out, whatever became of the tool, or anything else set it.
DeleteThread(B.keeper)

B.keeper = CreateRealTimeThread(function()
  while true do
    if B.lease and Ms() >= B.lease or not B.lease and hr.MaxFps ~= B.CAP then
      B.Cap()
    end

    Sleep(100)
  end
end)

-- Wraps fn to add its calls to the sample, their total and longest, in µs: one made inside another
-- counts once.
function B.Timed(fn)
  return function(...)
    local sample = B.sample

    if not sample or sample.busy then
      return fn(...)
    end

    sample.busy = true

    local start = Now()
    local results = table.pack(pcall(fn, ...))
    local took = Now() - start

    sample.busy = false
    sample.lua = sample.lua + took
    sample.lua_max = Max(sample.lua_max, took)

    if not results[1] then
      error(results[2], 0)
    end

    return table.unpack(results, 2, results.n)
  end
end

local function Sample(case, state, ms, settle, warm)
  local speed = B.cases[case]()

  B.states[state]()
  SetGameSpeed(speed)
  Sleep(settle - warm)

  if ms > 0 then
    B.Lift()
  end

  Sleep(warm)

  local sample = { lua = 0, lua_max = 0 }
  local frames = {}

  WaitMsg("OnRender")
  B.sample = sample

  local from, start = string.format("%02d:%02d", GetTimeOfDay()), GameTime()
  local last = Now()
  local stop = last + ms * 1000

  while last < stop do
    WaitMsg("OnRender")

    local now = Now()

    frames[#frames + 1] = now - last
    last = now
  end

  B.sample = false

  if ms > 0 and not B.lease then
    error("the lease on the frame rate ran out")
  end

  -- A popup or a pause reason left behind would leave a running case standing still.
  if speed ~= "pause" and ms > 0 and GameTime() == start then
    error("game time stood still")
  end

  local wrong = ms > 0 and B.Check and B.Check(case, state)

  if wrong then
    error(wrong)
  end

  local clock = string.format("%s-%02d:%02d", from, GetTimeOfDay())

  -- A running game would slow the cooling the tool waits for next.
  if ms > 0 then
    SetGameSpeed("pause")
  end

  return {
    frames = table.concat(frames, " "),
    lua = sample.lua,
    lua_max = sample.lua_max,
    clock = clock,
  }
end

-- Puts case and state on the scene, waits settle ms, the last warm of them uncapped, then records
-- ms of real time into B.result: { frames, each one's µs in one string, lua, lua_max, clock, the
-- game's time from start to end }, or { error }. With ms 0, the cap stays.
function B.Run(case, state, ms, settle, warm)
  B.result = false
  CreateRealTimeThread(function()
    local ok, result = sprocall(Sample, case, state, ms, settle, warm)

    B.Cap()
    B.sample = false
    B.result = ok and result or { error = tostring(result) }
  end)
end

return true
