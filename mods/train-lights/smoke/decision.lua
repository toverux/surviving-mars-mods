-- Smoke test: the decision (mod/Code/Decision.lua), a case per row: facts in, over a train moving
-- on open track at offset 0; out the head, tail and car variants, the headlamp, low, tail and spill
-- levels, and the headlamp's fade, its level before easing and the level it goes to.
--   hours     each hour edge at offset 0 and at the largest offset, 14; the headlamp kept inside
--             the lamps' hours when its own reach past them.
--   motion    standing, and running inside a station the train stops at or a tunnel, darkens the
--             headlamp alone; a tail lamp inside a Dome Terminal drops the spill alone.
--   kinds     per covered kind, the headlamp dark from its before hexes ahead of it until its after
--             hexes past it, a fast train fading as many hexes earlier as its fade takes; per
--             open-air kind, a running train lit; another mod's kind takes the default.
--   fade      a fade in progress shows its eased level, the roof lens lit from half; none outside
--             the headlamp's hours; none known jumps to the target, as after a reversal.
--   storm     from the train's minute after a storm's start until its minute after the storm's
--             end, a great storm lit as at night, any other type, or one unknown, as at dusk; the
--             hours' state where it is brighter.
--   maps      underground and eternal night always lit, eternal day never, a day/night asteroid
--             by the hours.
--   stagger   the same for a handle each time, ten handles spread.

local M = TrainLights

local function At(hh, mm)
  return hh * 60 + mm
end

local DAY = "Day Day - | 0 0 0 0 | -"
local DUSK = "HeadLow Tail Lit | 0 100 100 100 | -"
local NIGHT = "Head Tail Lit | 100 100 100 100 | 100>100"
local PARKED = "HeadLow Tail Lit | 0 100 100 100 | 0>0"

local function Format(t)
  local v, l = t.variants, t.levels

  return string.format(
    "%s %s %s | %d %d %d %d | %s",
    v.head,
    v.tail,
    v.car or "-",
    l.headlamp,
    l.low,
    l.tail,
    l.spill,
    t.fade and t.fade .. ">" .. t.to or "-"
  )
end

-- { label, facts over the base, expected }
local CASES = {
  { "before the lamps", { clock = At(18, 49) }, DAY },
  { "lamps on", { clock = At(18, 50) }, DUSK },
  { "before the headlamp", { clock = At(19, 29) }, DUSK },
  { "headlamp on", { clock = At(19, 30) }, NIGHT },
  { "midnight", { clock = At(0, 0), offset = 7 }, NIGHT },
  { "before the headlamp goes", { clock = At(4, 39) }, NIGHT },
  { "headlamp off", { clock = At(4, 40) }, DUSK },
  { "before the lamps go", { clock = At(5, 19) }, DUSK },
  { "lamps off", { clock = At(5, 20) }, DAY },
  { "late train, before the lamps", { clock = At(19, 3), offset = 14 }, DAY },
  { "late train, lamps on", { clock = At(19, 4), offset = 14 }, DUSK },
  { "late train, before the headlamp", { clock = At(19, 43), offset = 14 }, DUSK },
  { "late train, headlamp on", { clock = At(19, 44), offset = 14 }, NIGHT },
  { "late train, before the headlamp goes", { clock = At(4, 53), offset = 14 }, NIGHT },
  { "late train, headlamp off", { clock = At(4, 54), offset = 14 }, DUSK },
  { "late train, before the lamps go", { clock = At(5, 33), offset = 14 }, DUSK },
  { "late train, lamps off", { clock = At(5, 34), offset = 14 }, DAY },
  {
    "headlamp set before the lamps",
    {
      clock = At(18, 30),
      hours = { lamps = M.HOURS.lamps, headlamp = { on = At(18, 0), off = M.HOURS.headlamp.off } },
    },
    DAY,
  },
  {
    "headlamp set after the lamps",
    {
      clock = At(5, 40),
      hours = { lamps = M.HOURS.lamps, headlamp = { on = M.HOURS.headlamp.on, off = At(6, 0) } },
    },
    DAY,
  },
  { "standing", { moving = false, fade = 100 }, "Head Tail Lit | 100 100 100 100 | 100>0" },
  { "parked", { moving = false, fade = 0 }, PARKED },
  { "standing at dusk", { clock = At(19, 0), moving = false }, DUSK },
  { "standing by day", { clock = At(12, 0), moving = false }, DAY },
  { "departing", { inside = "PassengerStation", fade = 0 }, PARKED },
  { "inside a tunnel", { inside = "TrackTunnel", fade = 0 }, PARKED },
  {
    "inside another mod's kind",
    { inside = "TrainLightsUnknown", fade = 0 },
    PARKED,
  },
  {
    "nearing another mod's kind",
    { ahead = "TrainLightsUnknown", ahead_hexes = M.STATIONS.default.before, fade = 100 },
    "Head Tail Lit | 100 100 100 100 | 100>0",
  },
  { "tail in a Train Station", { tail_inside = "StationSmall" }, NIGHT },
  {
    "tail in a Dome Terminal",
    { tail_inside = "PassengerStation" },
    "Head Tail Lit | 100 100 100 0 | 100>100",
  },
  { "tail in a tunnel", { tail_inside = "TrackTunnel" }, NIGHT },
  {
    "tail in a Dome Terminal by day",
    { clock = At(12, 0), tail_inside = "PassengerStation" },
    DAY,
  },
  { "fading in", { fade = 40 }, "Head Tail Lit | 64 100 100 100 | 40>100" },
  { "fading in, roof lens dark", { fade = 20 }, "HeadLow Tail Lit | 36 100 100 100 | 20>100" },
  { "fading out of hours", { clock = At(19, 0), fade = 40 }, DUSK },
  { "after a reversal", { moving = false }, PARKED },
  {
    "normal storm by day, its start",
    { clock = At(12, 0), storm = 0, storm_type = "normal" },
    DUSK,
  },
  {
    "great storm by day, its start",
    { clock = At(12, 0), storm = 0, storm_type = "great" },
    NIGHT,
  },
  {
    "electrostatic storm by day",
    { clock = At(12, 0), storm = 60, storm_type = "electrostatic" },
    DUSK,
  },
  { "storm of unknown type by day", { clock = At(12, 0), storm = 60 }, DUSK },
  {
    "normal storm, late train before its minute",
    { clock = At(12, 0), storm = 13, storm_type = "normal", offset = 14 },
    DAY,
  },
  {
    "normal storm, late train on its minute",
    { clock = At(12, 0), storm = 14, storm_type = "normal", offset = 14 },
    DUSK,
  },
  {
    "great storm, late train before its minute",
    { clock = At(12, 0), storm = 13, storm_type = "great", offset = 14 },
    DAY,
  },
  {
    "great storm, late train on its minute",
    { clock = At(12, 0), storm = 14, storm_type = "great", offset = 14 },
    NIGHT,
  },
  {
    "great storm, standing",
    { clock = At(12, 0), storm = 60, storm_type = "great", moving = false, fade = 0 },
    PARKED,
  },
  {
    "great storm, inside a tunnel",
    { clock = At(12, 0), storm = 60, storm_type = "great", inside = "TrackTunnel", fade = 0 },
    PARKED,
  },
  {
    "normal storm, inside a tunnel",
    { clock = At(12, 0), storm = 60, storm_type = "normal", inside = "TrackTunnel" },
    DUSK,
  },
  { "normal storm at dusk", { clock = At(19, 0), storm = 60, storm_type = "normal" }, DUSK },
  { "great storm at dusk", { clock = At(19, 0), storm = 60, storm_type = "great" }, NIGHT },
  { "normal storm at night", { storm = 60, storm_type = "normal" }, NIGHT },
  {
    "great storm at night, before its minute",
    { storm = 0, storm_type = "great", offset = 14 },
    NIGHT,
  },
  { "normal storm ended by day", { clock = At(12, 0), calm = 0, storm_type = "normal" }, DAY },
  { "great storm ended by day", { clock = At(12, 0), calm = 0, storm_type = "great" }, DAY },
  {
    "normal storm ended, late train before its minute",
    { clock = At(12, 0), calm = 13, storm_type = "normal", offset = 14 },
    DUSK,
  },
  {
    "great storm ended, late train before its minute",
    { clock = At(12, 0), calm = 13, storm_type = "great", offset = 14 },
    NIGHT,
  },
  {
    "great storm ended, late train on its minute",
    { clock = At(12, 0), calm = 14, storm_type = "great", offset = 14 },
    DAY,
  },
  { "normal storm ended at dusk", { clock = At(19, 0), calm = 0, storm_type = "normal" }, DUSK },
  { "great storm ended at night", { calm = 0, storm_type = "great" }, NIGHT },
  { "underground at noon", { clock = At(12, 0), map = "underground" }, NIGHT },
  {
    "underground, standing",
    { clock = At(12, 0), map = "underground", moving = false, fade = 0 },
    PARKED,
  },
  {
    "underground, inside a tunnel",
    { clock = At(12, 0), map = "underground", inside = "UndergroundTrainTunnel", fade = 0 },
    PARKED,
  },
  { "eternal night at noon", { clock = At(12, 0), map = "night" }, NIGHT },
  { "eternal day at midnight", { clock = At(0, 0), map = "day" }, DAY },
  { "day/night asteroid at noon", { clock = At(12, 0), map = "daynight" }, DAY },
  { "day/night asteroid at night", { map = "daynight" }, NIGHT },
  { "surface at noon", { clock = At(12, 0), map = "surface" }, DAY },
}

local LIGHTING = "HeadLow Tail Lit | 0 100 100 100 | 0>100"

for kind, rule in sorted_pairs(M.STATIONS) do
  local before, after = rule.before, rule.after
  -- At 250 ms a hex, a fade-in takes 2 hexes.
  local slow = after and Max(0, after - 2)

  table.iappend(CASES, before and {
    {
      "nearing " .. kind,
      { ahead = kind, ahead_hexes = before, fade = 100 },
      "Head Tail Lit | 100 100 100 100 | 100>0",
    },
    { "clear of " .. kind, { ahead = kind, ahead_hexes = before + 1, fade = 100 }, NIGHT },
    {
      "nearing " .. kind .. " fast",
      { ahead = kind, ahead_hexes = before + 5, hex_ms = 50, fade = 100 },
      "Head Tail Lit | 100 100 100 100 | 100>0",
    },
    {
      "clear of " .. kind .. " fast",
      { ahead = kind, ahead_hexes = before + 6, hex_ms = 50, fade = 100 },
      NIGHT,
    },
    {
      "inside " .. kind,
      { inside = kind, behind = kind, behind_hexes = -1, fade = 0 },
      PARKED,
    },
    { "leaving " .. kind, { behind = kind, behind_hexes = after - 1, fade = 0 }, PARKED },
    { "left " .. kind, { behind = kind, behind_hexes = after, fade = 0 }, LIGHTING },
    {
      "leaving " .. kind .. " at speed",
      { behind = kind, behind_hexes = slow - 1, hex_ms = 250, fade = 0 },
      PARKED,
    },
    {
      "left " .. kind .. " at speed",
      { behind = kind, behind_hexes = slow, hex_ms = 250, fade = 0 },
      LIGHTING,
    },
  } or {
    { "running into " .. kind, { ahead = kind, ahead_hexes = 1, fade = 100 }, NIGHT },
    {
      "departing " .. kind,
      { inside = kind, behind = kind, behind_hexes = -1, fade = 0 },
      LIGHTING,
    },
  })
end

local lines = {}

for _, case in ipairs(CASES) do
  local label, over, want = table.unpack(case)
  local facts = { clock = At(22, 0), offset = 0, hours = M.HOURS, moving = true }

  for k, v in pairs(over) do
    facts[k] = v
  end

  local got = Format(M.Decide(facts))

  if got ~= want then
    lines[#lines + 1] = string.format("%s: got %s, not %s", label, got, want)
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
