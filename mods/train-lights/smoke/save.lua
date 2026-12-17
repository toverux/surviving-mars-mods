-- Smoke test: the save bracket in a real in-memory save, on two stand-in units, read from inside
-- the serialisation through CanSaveGame. Each unit reads as "Entity+copies", the copies its lit
-- copies at 101%; the units cast no light shadow, which "s" would mark.
--   reload     a reload putting the game's PersistGame back gets it wrapped again.
--   missing    no PersistGame: the bracket is off, with one disabled entry.
--   bracketed  stock under one copy inside the save; dressed with none after, no copy left.
--   undress    one unit failing is one failure and one log line; the other saves stock.
--   cover      one copy failing is one failure and one log line; both save stock.
--   redress    one unit failing is one failure and one log line; the other ends dressed.
--   persist    an error in the serialisation comes back; both units end dressed, no copy left.
-- The game's "mod-related problem" popup is off meanwhile (config.DisableErrorReporting).

local M = TrainLights
local STOCK, LIT = "TrainEngine", "TrainCarPassenger"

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

-- missing
PersistGame, def.persist_wrapper, M.bracketed = nil, nil, false
local disabled = #M.disabled
M.BracketSaves()
Expect(not M.bracketed, "missing: bracketed")
Expect(
  #M.disabled == disabled + 1 and M.disabled[#M.disabled].what == "save bracket",
  "missing: not disabled once"
)
M.disabled[disabled + 1] = nil
PersistGame, def.persist_wrapper, M.bracketed = wrapper, wrapper, true

local units = {}
for i = 1, 2 do
  units[i] = PlaceObjectIn("Shapeshifter", CurrentMap)
  units[i]:ChangeEntity(LIT)
  units[i]:SetCastLightShadow(false)
  M.dressed[units[i]] = STOCK
end

local function Looks()
  local looks = {}
  for i, unit in ipairs(units) do
    local copies = 0
    for _, attach in ipairs(unit:GetAttaches("Shapeshifter") or empty_table) do
      if attach:GetEntity() == LIT and attach:GetScale() == 101 then
        copies = copies + 1
      end
    end

    looks[i] = unit:GetEntity() .. "+" .. copies .. (unit:GetCastLightShadow() and "s" or "")
  end

  return table.concat(looks, " ")
end

local DRESSED = LIT .. "+0 " .. LIT .. "+0"

-- Saves with fn run inside the serialisation; returns the save's error and the looks inside.
local can_save, inside = CanSaveGame, nil
local function Save(case, fn)
  inside = nil
  CanSaveGame = function(...)
    inside = Looks()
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

  return err, inside
end

local reporting = config.DisableErrorReporting
config.DisableErrorReporting = true

-- bracketed
local err, seen = Save("bracketed")
Expect(not err, "bracketed: the save failed: " .. tostring(err))
Expect(seen == STOCK .. "+1 " .. STOCK .. "+1", "bracketed: inside the save " .. tostring(seen))
Expect(Looks() == DRESSED, "bracketed: after the save " .. Looks())

-- undress
local context = "save undress"
rawset(units[1], "ChangeEntity", function(self)
  rawset(self, "ChangeEntity", nil)
  error("injected undress failure")
end)
err, seen = Save("undress")
Expect(not err, "undress: the save failed: " .. tostring(err))
Expect(seen == LIT .. "+1 " .. STOCK .. "+1", "undress: inside the save " .. tostring(seen))
Expect(Looks() == DRESSED, "undress: after the save " .. Looks())
Expect(M.failures[context] == 1, "undress: not recorded once")
Expect(Logged(context .. " failed"), "undress: no log line")
M.failures[context] = nil

-- cover
context = "save cover"
rawset(units[1], "Attach", function(self)
  rawset(self, "Attach", nil)
  error("injected cover failure")
end)
err, seen = Save("cover")
Expect(not err, "cover: the save failed: " .. tostring(err))
Expect(seen == STOCK .. "+0 " .. STOCK .. "+1", "cover: inside the save " .. tostring(seen))
Expect(Looks() == DRESSED, "cover: after the save " .. Looks())
Expect(M.failures[context] == 1, "cover: not recorded once")
Expect(Logged(context .. " failed"), "cover: no log line")
M.failures[context] = nil

-- redress
context = "save redress"
rawset(units[1], "ChangeEntity", function(self, entity)
  if entity == LIT then
    rawset(self, "ChangeEntity", nil)
    error("injected redress failure")
  end

  Shapeshifter.ChangeEntity(self, entity)
end)
err = Save("redress")
Expect(not err, "redress: the save failed: " .. tostring(err))
Expect(Looks() == STOCK .. "+0 " .. LIT .. "+0", "redress: after the save " .. Looks())
Expect(M.failures[context] == 1, "redress: not recorded once")
Expect(Logged(context .. " failed"), "redress: no log line")
M.failures[context] = nil
units[1]:ChangeEntity(LIT)
units[1]:SetCastLightShadow(false)

-- persist
err = Save("persist", function()
  error("injected persist failure")
end)
Expect(tostring(err):find("injected persist failure", 1, true), "persist: the save's error is lost")
Expect(Looks() == DRESSED, "persist: after the save " .. Looks())

config.DisableErrorReporting = reporting

for _, unit in ipairs(units) do
  M.dressed[unit] = nil
  DoneObject(unit)
end

return #lines == 0 and "PASS save" or "FAIL save\n" .. table.concat(lines, "\n")
