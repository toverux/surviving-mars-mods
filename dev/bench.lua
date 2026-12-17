-- The benchmark's game side, in the global SmrBench, which tools/bench.ts drives. A mod's
-- bench/scene.lua fills SmrBench.cases and SmrBench.states, and sets SmrBench.ready once its scene
-- is built, or SmrBench.error. A case puts the scene in place and returns the game speed it runs
-- at; a state puts the mod in that state; both run in a real-time thread, case first.
local B = rawget(_G, "SmrBench") or {}

rawset(_G, "SmrBench", B)
B.cases, B.states = {}, {}
B.ready, B.error = false, false

local function Now()
  return GetPreciseTicks(1000000)
end

-- Wraps fn so that its calls during a sample add up into it: their total and longest, in µs.
function B.Timed(fn)
  return function(...)
    local start = Now()
    local results = table.pack(fn(...))
    local sample = B.sample

    if sample then
      local took = Now() - start

      sample.lua = sample.lua + took
      sample.lua_max = Max(sample.lua_max, took)
    end

    return table.unpack(results, 1, results.n)
  end
end

local function Sample(case, state, ms, settle)
  local speed = B.cases[case]()

  B.states[state]()
  SetGameSpeed(speed)
  Sleep(settle)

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

  -- A popup or a pause reason left behind would leave a running case standing still.
  if speed ~= "pause" and ms > 0 and GameTime() == start then
    error("game time stood still")
  end

  return {
    frames = table.concat(frames, " "),
    lua = sample.lua,
    lua_max = sample.lua_max,
    clock = string.format("%s-%02d:%02d", from, GetTimeOfDay()),
  }
end

-- Puts case and state on the scene, waits settle ms, then records each frame's time in µs for ms
-- of real time into B.result: { frames, as one string, lua, lua_max, clock, the game's time
-- from start to end }, or { error }.
function B.Run(case, state, ms, settle)
  B.result = false
  CreateRealTimeThread(function()
    local ok, result = sprocall(Sample, case, state, ms, settle)

    B.sample = false
    B.result = ok and result or { error = tostring(result) }
  end)
end

return true
