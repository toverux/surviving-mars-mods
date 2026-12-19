-- Smoke test: the save bracket in a real in-memory save, on the fixture's two trains dressed at
-- night (smoke/line.lua) at 150% brightness, read from inside the serialisation through
-- CanSaveGame. A unit reads "<entity>+<copies><s> L<shadowed lights> G<glows> S<SI> C<copy's SI>":
-- its lit copies at 101%, s when it casts light shadows, the mod's lights casting shadows, the
-- mod's glows on it, its SI modulation and its copy's.
--   reload     a reload putting the game's PersistGame back gets it wrapped again.
--   bracketed  every unit stock, its shadow flag and SI modulation stock, under one copy that
--              carries its glows, its lights shadowless, and every object of the mod deleted on
--              load, inside the save; dressed as before after it, no copy left. Again at 50%.
--   undress    the lead failing is one failure and one log line; it saves lit, the rest stock.
--   cover      the lead's copy failing is one failure and one log line; all save stock, the lead
--              with its glows gone, which the next update puts back.
--   redress    the lead failing is one failure and one log line; it ends stock, the rest dressed,
--              and the next update dresses its train again.
--   persist    an error in the serialisation comes back; all end dressed, no copy left.
--   faded      the first train fading out, the second standing: saved as bracketed, each as it
--              was after, the fade still running.
-- The game's "mod-related problem" popup is off meanwhile (config.DisableErrorReporting).

local M = TrainLights
local line = TrainLightsLine

if not (line and line.ready) or line.error then
  return "FAIL save: no line: " .. tostring(line and line.error)
end

local lines = {}
local function Expect(ok, what)
  if not ok then
    lines[#lines + 1] = what
  end
end

Expect(M.bracketed, "bracketed: PersistGame is not wrapped")

-- reload
local def = table.find_value(ModsLoaded, "id", "TrainLights")
local wrapper = PersistGame
local function StandIn()
  return "stand-in"
end

PersistGame = StandIn
M.BracketSaves()
Expect(PersistGame ~= StandIn and PersistGame() == "stand-in", "reload: not wrapped again")
PersistGame, def.persist_wrapper = wrapper, wrapper

local hour, minute, settings = UIColony.hour, UIColony.minute, M.settings
UIColony.hour, UIColony.minute = 22, 0
M.settings = M.Settings { Brightness = 150 }
M.UpdateAll()

local trains = { HandleToObject[line.trains[1]], HandleToObject[line.trains[2]] }
local units = {}
for _, train in ipairs(trains) do
  for _, entry in ipairs(train.train_units) do
    units[#units + 1] = entry.obj
  end
end

local lead = units[1]

local function Looks()
  local looks = {}
  for i, unit in ipairs(units) do
    local copies, shadowed, glows, copy_si = 0, 0, 0, 0
    unit:ForEachAttach(function(attach)
      if IsKindOf(attach, "Shapeshifter") and attach:GetScale() == 101 then
        copies, copy_si = copies + 1, attach:GetSIModulation()
      elseif M.Ours(attach) and IsKindOf(attach, "Light") then
        shadowed = shadowed + (attach:GetCastShadows() and 1 or 0)
      elseif M.Ours(attach) then
        glows = glows + 1
      end
    end)

    looks[i] = string.format(
      "%s+%d%s L%d G%d S%d C%d",
      unit:GetEntity(),
      copies,
      unit:GetCastLightShadow() and "s" or "",
      shadowed,
      glows,
      unit:GetSIModulation(),
      copy_si
    )
  end

  return looks
end

local DRESSED = Looks()

-- Each unit stock inside a save, its copy at brightness.
local function Stocked(brightness)
  local stock = {}

  for i, unit in ipairs(units) do
    stock[i] = M.Stock(unit:GetEntity()) .. "+1s L0 G0 S100 C" .. brightness
  end

  return stock
end

local STOCK = Stocked(150)

-- The looks against want, but where other gives unit i's.
local function Match(case, looks, want, other)
  for i, look in ipairs(looks or empty_table) do
    local expected = other and other[i] or want[i]
    Expect(look == expected, case .. ": unit " .. i .. " " .. look .. ", not " .. expected)
  end
end

-- Whether every object of the mod on the units is deleted on load: a light and a copy are, and a
-- glow goes with its copy.
local function Deleted()
  for _, unit in ipairs(units) do
    for _, attach in ipairs(unit:GetAttaches() or empty_table) do
      local glow = IsKindOf(attach, "ParSystemBase")
      if
        M.Ours(attach)
        and (glow and attach:GetParent() == unit or not glow and not ObjsToDeleteOnLoadGame[attach])
      then
        return false
      end

      if IsKindOf(attach, "Shapeshifter") and not ObjsToDeleteOnLoadGame[attach] then
        return false
      end
    end
  end

  return true
end

-- Saves with fn run inside the serialisation; returns the save's error, and the looks and whether
-- every object of the mod is deleted on load inside.
local can_save, inside, deleted = CanSaveGame, nil, nil
local function Save(case, fn)
  inside, deleted = nil, nil
  CanSaveGame = function(...)
    inside, deleted = Looks(), Deleted()
    if fn then
      fn()
    end

    return can_save(...)
  end

  -- Every object the save places: an unattached copy counts on no map.
  local place, placed = PlaceObjectIn, {}
  PlaceObjectIn = function(...)
    local obj = place(...)
    placed[#placed + 1] = obj

    return obj
  end

  local _, err = pcall(InMemSaveGame)
  CanSaveGame, PlaceObjectIn = can_save, place
  for _, obj in ipairs(placed) do
    Expect(not IsValid(obj), case .. ": a copy is left")
  end

  return err, inside, deleted
end

local reporting = config.DisableErrorReporting
config.DisableErrorReporting = true

-- bracketed
local err, seen, gone = Save("bracketed")
Expect(not err, "bracketed: the save failed: " .. tostring(err))
Match("bracketed inside", seen, STOCK)
Expect(gone, "bracketed: an object of the mod is kept on load")
Match("bracketed after", Looks(), DRESSED)

M.settings = M.Settings { Brightness = 50 }
M.UpdateAll()
local HALF = Looks()
err, seen, gone = Save("bracketed 50")
Expect(not err, "bracketed 50: the save failed: " .. tostring(err))
Match("bracketed 50 inside", seen, Stocked(50))
Expect(gone, "bracketed 50: an object of the mod is kept on load")
Match("bracketed 50 after", Looks(), HALF)
M.settings = M.Settings { Brightness = 150 }
M.UpdateAll()

-- undress
local context = "save undress"
rawset(lead, "ChangeEntity", function(self)
  rawset(self, "ChangeEntity", nil)
  error("injected undress failure")
end)
err, seen = Save("undress")
Expect(not err, "undress: the save failed: " .. tostring(err))
Match("undress inside", seen, STOCK, { lead:GetEntity() .. "+1 L0 G0 S150 C150" })
Match("undress after", Looks(), DRESSED)
Expect(M.failures[context] == 1, "undress: not recorded once")
Expect(SmrPlay.Logged(context .. " failed") > 0, "undress: no log line")
M.failures[context] = nil

-- cover
context = "save cover"
rawset(lead, "Attach", function(self)
  rawset(self, "Attach", nil)
  error("injected cover failure")
end)
err, seen = Save("cover")
Expect(not err, "cover: the save failed: " .. tostring(err))
Match("cover inside", seen, STOCK, { "TrainEngine+0s L0 G0 S100 C0" })
Match("cover after", Looks(), DRESSED, { (DRESSED[1]:gsub("G%d+", "G0")) })
M.UpdateAll()
Match("cover next update", Looks(), DRESSED)
Expect(M.failures[context] == 1, "cover: not recorded once")
Expect(SmrPlay.Logged(context .. " failed") > 0, "cover: no log line")
M.failures[context] = nil

-- redress
context = "save redress"
local lit = lead:GetEntity()
rawset(lead, "ChangeEntity", function(self, entity)
  if entity == lit then
    rawset(self, "ChangeEntity", nil)
    error("injected redress failure")
  end

  Shapeshifter.ChangeEntity(self, entity)
end)
err = Save("redress")
Expect(not err, "redress: the save failed: " .. tostring(err))
Match("redress after", Looks(), DRESSED, { "TrainEngine+0s L0 G0 S100 C0" })
Expect(M.failures[context] == 1, "redress: not recorded once")
Expect(SmrPlay.Logged(context .. " failed") > 0, "redress: no log line")
M.failures[context] = nil
M.UpdateAll()
Match("redress next update", Looks(), DRESSED)

-- persist
err = Save("persist", function()
  error("injected persist failure")
end)
Expect(tostring(err):find("injected persist failure", 1, true), "persist: the save's error is lost")
Match("persist after", Looks(), DRESSED)

-- faded
local slow = M.FADE.off
M.FADE.off = 60000
for _, train in ipairs(trains) do
  M.Moved(train, false)
end
M.trains[trains[2]].fade = 0
M.Update(trains[2])
M.trains[trains[1]].fade = 50
M.Update(trains[1])

local FADED = Looks()
err, seen, gone = Save("faded")
Expect(not err, "faded: the save failed: " .. tostring(err))
Match("faded inside", seen, STOCK)
Expect(gone, "faded: an object of the mod is kept on load")
Match("faded after", Looks(), FADED)
Expect(
  M.fading[trains[1]] and M.trains[trains[1]].fade == 50 and not M.fading[trains[2]],
  "faded: the fade stopped"
)
M.FADE.off = slow
for _, train in ipairs(trains) do
  M.Moved(train, true)
end

config.DisableErrorReporting = reporting

UIColony.hour, UIColony.minute, M.settings = hour, minute, settings
M.UpdateAll()

return #lines == 0 and "PASS save" or "FAIL save\n" .. table.concat(lines, "\n")
