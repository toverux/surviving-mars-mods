-- Smoke test: the dress on the fixture's two trains (smoke/line.lua), the clock set by hand while
-- the game is paused. A train's look reads "Head:6 Lit:0 Lit:0 Lit:0 Tail:3": each unit's variant
-- (its stock entity as "-") and how many lights and glows the mod attached to it.
--   day, night   both trains, the palette and shadow flag right on each unit.
--   edges        each hour edge at the train's own offset, all its units on the same tick.
--   theme, skin  a colour theme and a skin changed while dressed, by day and at night, repaint it
--                as the game paints a stock train; both put back after.
--   failure      a failure placing the second train's tail light leaves it all stock, with no
--                light left over, and the first dressed; the next update dresses it again.
--   built        a train composed at night is dressed when OnTrainComposed returns.
--   unloaded     the removal hook drops the train's entries; the next update dresses it again.
--   stale hour   a NewMinute at 20:00, sent before the game's hour turns, dresses for 20:00.
--   unbracketed  without the save bracket, a train keeps its stock entities and gets lights alone.
-- The game's "mod-related problem" popup is off meanwhile (config.DisableErrorReporting).

local M = TrainLights
local line = TrainLightsLine

if not (line and line.ready) or line.error then
  return "FAIL dress: no line: " .. tostring(line and line.error)
end

local trains = { HandleToObject[line.trains[1]], HandleToObject[line.trains[2]] }
local lines = {}

local function Expect(ok, what)
  if not ok then
    lines[#lines + 1] = what
  end
end

local function Logged(text)
  for i = #ModMessageLog, math.max(1, #ModMessageLog - 30), -1 do
    if ModMessageLog[i]:find(text, 1, true) then
      return true
    end
  end
end

local function SetClock(minutes)
  UIColony.hour, UIColony.minute = minutes / 60 % 24, minutes % 60
  M.UpdateAll()
end

local function Look(train)
  local looks = {}

  for _, entry in ipairs(train.train_units) do
    local unit, attached = entry.obj, 0

    unit:ForEachAttach(function(obj)
      attached = attached + (M.Ours(obj) and 1 or 0)
    end)
    looks[#looks + 1] = (unit:GetEntity():match("^TrainLights_%a+_(%a+)$") or "-")
      .. ":"
      .. attached
  end

  return table.concat(looks, " ")
end

local DAY = "Day:0 -:0 -:0 -:0 Day:0"
local DUSK = "HeadLow:4 Lit:0 Lit:0 Lit:0 Tail:3"
local NIGHT = "Head:6 Lit:0 Lit:0 Lit:0 Tail:3"

-- Each unit wears the train's palette, and a dressed locomotive casts no shadow from lights.
local function Units(case, train)
  -- The palette the game puts on a stock unit of this train.
  local stock = PlaceObjectIn("Shapeshifter", CurrentMap)
  local cm = {}

  stock:ChangeEntity("TrainEngine")
  Train.UpdatePalette { palette = train.palette, skin = train.skin, locomotives = { stock } }
  for k = 1, 4 do
    cm[k] = stock:GetColorizationMaterial(k)
  end
  DoneObject(stock)

  for i, entry in ipairs(train.train_units) do
    local unit = entry.obj
    local dressed = M.dressed[unit] ~= nil

    for k = 1, 4 do
      Expect(unit:GetColorizationMaterial(k) == cm[k], case .. ": unit " .. i .. " palette " .. k)
    end

    Expect(
      unit:GetCastLightShadow() == not (dressed and IsKindOf(unit, "TrainLocomotive")),
      case .. ": unit " .. i .. " shadow flag"
    )
  end
end

local function Both(case, minutes, want)
  SetClock(minutes)

  for i, train in ipairs(trains) do
    Expect(Look(train) == want, case .. ": train " .. i .. " " .. Look(train))
    Units(case .. " train " .. i, train)
  end
end

local hour, minute = UIColony.hour, UIColony.minute
local reporting = config.DisableErrorReporting
config.DisableErrorReporting = true

-- day, night
Both("day", 12 * 60, DAY)
Both("night", 22 * 60, NIGHT)

-- edges
for i, train in ipairs(trains) do
  local offset = M.trains[train].offset

  for _, edge in ipairs {
    { 18 * 60 + 50, DAY, DUSK },
    { 19 * 60 + 30, DUSK, NIGHT },
    { 4 * 60 + 40, NIGHT, DUSK },
    { 5 * 60 + 20, DUSK, DAY },
  } do
    local at, before, after = table.unpack(edge)
    local case = string.format("train %d edge %02d:%02d+%d", i, at / 60, at % 60, offset)

    SetClock(at + offset - 1)
    Expect(Look(train) == before, case .. " before: " .. Look(train))
    SetClock(at + offset)
    Expect(Look(train) == after, case .. ": " .. Look(train))
  end
end

-- theme, skin
local override = g_OverrideCCS
local theme = GetCurrentColonyColorScheme()
local other
for _, ccs in pairs(ColonyColorSchemes) do
  other = other or ccs ~= theme and ccs
end
local skin = trains[1].skin
local skins = trains[1]:GetSkins()
local next_skin = skins[(table.find(skins, skin) or 0) % #skins + 1]

for _, time in ipairs { { "day", 12 * 60 }, { "night", 22 * 60 } } do
  SetClock(time[2])
  OverrideColonyColorScheme(other.id)
  Units("theme " .. time[1], trains[1])
  g_OverrideCCS = override
  ReapplyPalettes()

  trains[1]:ChangeSkin(next_skin)
  Units("skin " .. time[1], trains[1])
  trains[1]:ChangeSkin(skin)
end

Expect(next_skin ~= skin, "skin: one skin only")

-- failure
local context = "dress"
SetClock(12 * 60)
local tail = trains[2].train_units[#trains[2].train_units].obj
local lights = CurrentMap:MapCount("map", "SpotLight")
rawset(tail, "Attach", function()
  error("injected dress failure")
end)
SetClock(22 * 60)
rawset(tail, "Attach", nil)
Expect(Look(trains[1]) == NIGHT, "failure: the other train " .. Look(trains[1]))
Expect(Look(trains[2]) == "-:0 -:0 -:0 -:0 -:0", "failure: " .. Look(trains[2]))
Units("failure", trains[2])
-- The count holds attached lights: the first train's four, and none of the second's.
Expect(CurrentMap:MapCount("map", "SpotLight") == lights + 4, "failure: a light is left over")
Expect(M.failures[context] == 1, "failure: not recorded once")
Expect(Logged(context .. " failed"), "failure: no log line")
M.failures[context] = nil
SetClock(22 * 60 + 1)
Expect(Look(trains[2]) == NIGHT, "failure: not dressed again " .. Look(trains[2]))

-- built
M.Dress(trains[1])
M.trains[trains[1]] = nil
trains[1]:OnTrainComposed()
Expect(Look(trains[1]) == NIGHT, "built: " .. Look(trains[1]))

-- unloaded
Train.TrainLightsRemove(trains[1], CurrentMap)
Expect(not M.trains[trains[1]], "unloaded: the train is still followed")
for i, entry in ipairs(trains[1].train_units) do
  Expect(not M.dressed[entry.obj], "unloaded: unit " .. i .. " is still entered")
end
M.UpdateAll()
Expect(Look(trains[1]) == NIGHT, "unloaded: not dressed again " .. Look(trains[1]))

-- stale hour: at hh:00 the game sends NewMinute before NewHour sets UIColony.hour.
SetClock(12 * 60)
Msg("NewMinute", 20, 0)
Expect(Look(trains[1]) == NIGHT, "stale hour: " .. Look(trains[1]))

-- unbracketed: with no save bracket, stock entities and lights alone, no glow.
local bracketed = M.bracketed
local glows = 0
SetClock(22 * 60)
M.bracketed = false
M.Dress(trains[1])
M.trains[trains[1]] = nil
M.UpdateAll()
for _, entry in ipairs(trains[1].train_units) do
  entry.obj:ForEachAttach(function(obj)
    glows = glows + (IsKindOf(obj, "ParSystemBase") and 1 or 0)
  end)
end
Expect(
  Look(trains[1]):match("^%-:[1-9] %-:0 %-:0 %-:0 %-:[1-9]$") and glows == 0,
  "unbracketed: " .. Look(trains[1]) .. ", glows " .. glows
)
M.bracketed = bracketed
M.Dress(trains[1])
M.trains[trains[1]] = nil
M.UpdateAll()
Expect(Look(trains[1]) == NIGHT, "unbracketed: not dressed again " .. Look(trains[1]))

config.DisableErrorReporting = reporting
UIColony.hour, UIColony.minute = hour, minute
M.UpdateAll()

return #lines == 0 and "PASS dress" or "FAIL dress\n" .. table.concat(lines, "\n")
