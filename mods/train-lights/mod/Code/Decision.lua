-- Train Lights: the decision, a pure function from one train's facts to its lamp targets. It holds
-- no state: every caller recomputes from the current facts, so a missed event heals at the next.

local M = TrainLights

local DAY = const.HoursPerDay * const.MinutesPerHour

-- Minutes of the day each lamp group comes on and goes off, before a train's stagger: the lamps
-- light up before the game's night (19:30 to 05:00) as the scene darkens, the headlamp keeps to
-- full night.
M.HOURS = {
  lamps = { on = 18 * 60 + 50, off = 5 * 60 + 20 },
  headlamp = { on = 19 * 60 + 30, off = 4 * 60 + 40 },
}

-- A train switches this many minutes after each set time at most.
M.STAGGER = 15

-- A train's offset in minutes, from its handle, which the game saves with it.
function M.Stagger(handle)
  return xxhash(handle) % M.STAGGER
end

-- Whether the clock, in minutes of the day, falls in the window moved later by offset minutes.
local function Within(clock, window, offset)
  return (clock - offset - window.on) % DAY < (window.off - window.on) % DAY
end

-- facts: clock (minutes of the day), offset (the train's stagger), hours (as M.HOURS).
-- Returns levels, each lamp group's in percent (headlamp, low, tail), and variants, the lit entity
-- variant each unit wears by its place in the train (head, tail, car), nil for the game's own.
function M.Decide(facts)
  local lamps = Within(facts.clock, facts.hours.lamps, facts.offset)
  -- The headlamp never shines on a train with dark windows.
  local headlamp = lamps and Within(facts.clock, facts.hours.headlamp, facts.offset)
  local lamp = lamps and 100 or 0

  return {
    levels = { headlamp = headlamp and 100 or 0, low = lamp, tail = lamp },
    variants = {
      head = headlamp and "Head" or lamps and "HeadLow" or "Day",
      tail = lamps and "Tail" or "Day",
      car = lamps and "Lit" or nil,
    },
  }
end
