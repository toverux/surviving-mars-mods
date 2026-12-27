-- Train Lights: the decision, a pure function from one train's facts to its lamp targets. It keeps
-- nothing of a train between calls, so a missed event heals at the next.

local M = TrainLights

local DAY = const.HoursPerDay * const.MinutesPerHour

-- The mod's options (items.lua, and metadata.lua's default_options), by id: each one's default, and
-- a number's range. The hours are "HH:MM", when a lamp group comes on and goes off before a train's
-- stagger: the lamps light up before the game's night (19:30 to 05:00) as the scene darkens, the
-- headlamp keeps to full night.
M.OPTIONS = {
  Enabled = { default = true },
  Brightness = { default = 100, min = 50, max = 150 },
  LampsOn = { default = "18:50", group = "lamps", edge = "on" },
  LampsOff = { default = "05:20", group = "lamps", edge = "off" },
  HeadlampOn = { default = "19:30", group = "headlamp", edge = "on" },
  HeadlampOff = { default = "04:40", group = "headlamp", edge = "off" },
}

-- Minutes of the day of an "HH:MM" value, nil for another.
local function Clock(value)
  local hour, minute = tostring(value):match("^(%d%d):(%d%d)$")
  hour, minute = tonumber(hour), tonumber(minute)

  return hour and hour < 24 and minute < 60 and hour * 60 + minute or nil
end

-- The options' values, by id, read into settings: enabled; brightness, a whole percent, since the
-- game's SetSIModulation and SetOpacity ignore a float (tried in game: 75.0 leaves the value as it
-- was); and hours, { lamps = { on, off }, headlamp = { on, off } } in minutes of the day. A value
-- out of reach, a number typed on the gamepad past the slider's ends or a text that is no hour, is
-- clamped or set to its default.
function M.Settings(values)
  local range = M.OPTIONS.Brightness
  local brightness = values.Brightness
  local settings = {
    enabled = values.Enabled ~= false,
    brightness = type(brightness) == "number" and math.floor(
      Clamp(brightness, range.min, range.max)
    ) or range.default,
    hours = { lamps = {}, headlamp = {} },
  }

  for id, option in pairs(M.OPTIONS) do
    if option.group then
      settings.hours[option.group][option.edge] = Clock(values[id]) or Clock(option.default)
    end
  end

  return settings
end

-- A train switches this many minutes after each set time, and a storm's start and end, at most.
M.STAGGER = 15

-- The lamps a dust storm lights, by the game's storm type, default for any other or one unknown:
-- lamps, the low lamps, lit windows and tail lamps, as at dusk; headlamp, the headlamp too, as at
-- night. The hours' lamps win where they light more.
M.STORMS = {
  default = { lamps = true, headlamp = false },
  great = { lamps = true, headlamp = true },
}

-- A map kind (Driver.lua) whose lamps are on, true, or off, false, whatever the clock and the
-- weather; a kind not listed, the surface's or a day/night asteroid's, follows them.
M.MAPS = { underground = true, night = true, day = false }

-- The headlamp's fades in real ms, from off to full and back.
M.FADE = { on = 350, off = 250 }

-- What a station or tunnel does to the lamps, by class; default for another mod's: the hexes
-- before it where the headlamp is dark, and after it where it is back at full; shell, a tail lamp
-- inside it drops its red spill, which the shell would let through. A kind without distances leaves
-- a running train lit, as the open-air stations do.
local OPEN = {}
local TUNNEL = { before = 2, after = 3 }

M.STATIONS = {
  default = { before = 3, after = 3 },
  StationSmall = OPEN,
  StationBig = OPEN,
  FreightStation = OPEN,
  PassengerStation = { before = 3, after = 3, shell = true },
  TrackTunnel = TUNNEL,
  UniversalTunnel = TUNNEL,
  UndergroundTrainTunnel = TUNNEL,
}

-- A train's offset in minutes, from its handle, which the game saves with it.
function M.Stagger(handle)
  return xxhash(handle) % M.STAGGER
end

-- Whether the clock, in minutes of the day, falls in the window moved later by offset minutes.
local function Within(clock, window, offset)
  return (clock - offset - window.on) % DAY < (window.off - window.on) % DAY
end

-- What the station or tunnel class does to the lamps, nil for none.
local function Kind(class)
  return class and (M.STATIONS[class] or M.STATIONS.default)
end

-- The hexes a fade of ms takes at hex_ms a hex, rounded up.
local function Hexes(ms, hex_ms)
  return (ms + hex_ms - 1) // hex_ms
end

-- Whether the lamps are on for facts (M.Decide), and whether the headlamp's hours run.
function M.Lit(facts)
  local offset = facts.offset
  local lamps = M.MAPS[facts.map]

  if lamps ~= nil then
    return lamps, lamps
  end

  -- A storm lights its lamps from the train's minute after its start to its minute after its end.
  local storm = (facts.storm and facts.storm >= offset or facts.calm and facts.calm < offset)
    and (M.STORMS[facts.storm_type] or M.STORMS.default)

  lamps = storm and storm.lamps or Within(facts.clock, facts.hours.lamps, offset)

  -- The headlamp never shines on a train with dark windows.
  return lamps,
    lamps and (storm and storm.headlamp or Within(facts.clock, facts.hours.headlamp, offset))
end

-- The targets with the lamps off.
local DARK = {
  levels = { headlamp = 0, low = 0, tail = 0, spill = 0 },
  variants = { head = "Day", tail = "Day" },
  brightness = 100,
}

-- The targets with the lamps on, fade and to nil outside the headlamp's hours.
local function Lamps(fade, to, spill, brightness)
  -- A light scaled linearly seems to drop at once.
  local headlamp = fade and fade * (200 - fade) / 100 or 0

  return {
    levels = { headlamp = headlamp, low = 100, tail = 100, spill = spill },
    variants = { head = headlamp >= 50 and "Head" or "HeadLow", tail = "Tail", car = "Lit" },
    fade = fade,
    to = to,
    brightness = brightness,
  }
end

-- The targets with no fade in progress, one table a look: a train keeping its look costs none.
local steady = {}

-- facts:
--   lamps and headlamp, what M.Lit returns for the facts down to storm_type;
--   clock, minutes of the day; offset, the train's stagger; hours and brightness, as M.Settings;
--   map, the kind of map the train is on, as M.MAPS;
--   storm, the minutes since the dust storm on the train's map began, nil with none; calm, the
--   minutes since the last one ended, nil when unknown; storm_type, the game's type of that storm,
--   as M.STORMS, nil when unknown;
--   moving, whether the train runs;
--   inside, the class of the tunnel, or the station the train stops at, the lead's lamps are in,
--   nil on open track: a station it runs through counts as open track;
--   tail_inside, the class of the station or tunnel the tail's lamps are in, a stop or not;
--   ahead and ahead_hexes, the class of the next tunnel or stop on the route and how far;
--   behind and behind_hexes, the class of the last tunnel or stop on the route the lamps are in or
--   have left, and how many hexes past its last hex they are, 0 or less inside it;
--   hex_ms, the real ms the train's last hex took, nil when unknown;
--   fade, the headlamp's level before easing, as the last targets left it, nil to jump.
-- Returns levels, each lamp group's in percent (headlamp, low, tail, spill); variants, the lit
-- entity variant each unit wears by its place in the train (head, tail, car), nil for the game's
-- own; fade, the headlamp's level before easing, and to, the level it fades toward, a fade in
-- progress while they differ, both nil outside the headlamp's hours; brightness, in percent, what
-- the lit look is scaled by, 100 while unlit. The table is shared: never write to it.
function M.Decide(facts)
  if not facts.lamps then
    return DARK
  end

  local inside = Kind(facts.inside)
  local ahead, behind = Kind(facts.ahead), Kind(facts.behind)
  local tail = Kind(facts.tail_inside)

  -- A running train passes a kind without distances as open track.
  if facts.moving then
    inside = inside and inside.before and inside
    ahead = ahead and ahead.before and ahead
    behind = behind and behind.after and behind
  end

  local before, after = ahead and ahead.before, behind and behind.after

  -- A fast train starts each fade as many hexes earlier as it takes, a fade-in no earlier than the
  -- lamps' last hex inside.
  if facts.hex_ms then
    before = before and before + Hexes(M.FADE.off, facts.hex_ms)
    after = after and Max(0, after - Hexes(M.FADE.on, facts.hex_ms))
  end

  local dark = before and facts.ahead_hexes <= before
    or after and facts.behind_hexes < after
    or inside and not behind
  local spill = tail and tail.shell and 0 or 100
  local to = facts.headlamp and (facts.moving and not dark and 100 or 0) or nil
  local fade = facts.headlamp and (facts.fade or to) or nil

  if fade ~= to then
    return Lamps(fade, to, spill, facts.brightness)
  end

  -- Steady, to is nil, 0, or 100, and spill 0 or 100.
  local look = facts.brightness * 1000 + (to or 200) + spill // 100

  steady[look] = steady[look] or Lamps(fade, to, spill, facts.brightness)

  return steady[look]
end
