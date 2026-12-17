-- Smoke test: the decision (mod/Code/Decision.lua), a case per row: the clock and the train's
-- stagger offset in, the head, tail and car variants and the headlamp, low and tail levels out.
-- Each hour edge is checked at offset 0 and at the largest offset, 14; the headlamp is kept inside
-- the lamps' hours when its own reach past them; the stagger is the same for a handle each time and
-- spreads ten handles.

local M = TrainLights

local function At(hh, mm)
  return hh * 60 + mm
end

local DAY = { "Day", "Day", nil, 0, 0, 0 }
local DUSK = { "HeadLow", "Tail", "Lit", 0, 100, 100 }
local NIGHT = { "Head", "Tail", "Lit", 100, 100, 100 }

-- { label, clock, offset, expected, hours }
local CASES = {
  { "before the lamps", At(18, 49), 0, DAY },
  { "lamps on", At(18, 50), 0, DUSK },
  { "before the headlamp", At(19, 29), 0, DUSK },
  { "headlamp on", At(19, 30), 0, NIGHT },
  { "midnight", At(0, 0), 7, NIGHT },
  { "before the headlamp goes", At(4, 39), 0, NIGHT },
  { "headlamp off", At(4, 40), 0, DUSK },
  { "before the lamps go", At(5, 19), 0, DUSK },
  { "lamps off", At(5, 20), 0, DAY },
  { "late train, before the lamps", At(19, 3), 14, DAY },
  { "late train, lamps on", At(19, 4), 14, DUSK },
  { "late train, before the headlamp", At(19, 43), 14, DUSK },
  { "late train, headlamp on", At(19, 44), 14, NIGHT },
  { "late train, before the headlamp goes", At(4, 53), 14, NIGHT },
  { "late train, headlamp off", At(4, 54), 14, DUSK },
  { "late train, before the lamps go", At(5, 33), 14, DUSK },
  { "late train, lamps off", At(5, 34), 14, DAY },
  {
    "headlamp set before the lamps",
    At(18, 30),
    0,
    DAY,
    { lamps = M.HOURS.lamps, headlamp = { on = At(18, 0), off = M.HOURS.headlamp.off } },
  },
  {
    "headlamp set after the lamps",
    At(5, 40),
    0,
    DAY,
    { lamps = M.HOURS.lamps, headlamp = { on = M.HOURS.headlamp.on, off = At(6, 0) } },
  },
}

local lines = {}

for _, case in ipairs(CASES) do
  local label, clock, offset, want, hours = table.unpack(case)
  local t = M.Decide { clock = clock, offset = offset, hours = hours or M.HOURS }
  local got = {
    t.variants.head,
    t.variants.tail,
    t.variants.car,
    t.levels.headlamp,
    t.levels.low,
    t.levels.tail,
  }

  for i = 1, 6 do
    if got[i] ~= want[i] then
      lines[#lines + 1] = string.format(
        "%s: got %s %s %s %d %d %d",
        label,
        tostring(got[1]),
        tostring(got[2]),
        tostring(got[3]),
        got[4],
        got[5],
        got[6]
      )
      break
    end
  end
end

-- The stagger: within 15 minutes, stable, and spread.
local seen, distinct = {}, 0
for i = 1, 10 do
  local handle = 2000000000 + 37 * i
  local offset = M.Stagger(handle)

  if offset < 0 or offset >= 15 or offset ~= M.Stagger(handle) then
    lines[#lines + 1] = "stagger: " .. offset .. " for handle " .. handle
  end

  if not seen[offset] then
    seen[offset], distinct = true, distinct + 1
  end
end

if distinct < 5 then
  lines[#lines + 1] = "stagger: ten handles share " .. distinct .. " offsets"
end

return #lines == 0 and "PASS decision" or "FAIL decision\n" .. table.concat(lines, "\n")
