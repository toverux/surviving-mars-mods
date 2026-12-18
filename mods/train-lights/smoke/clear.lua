-- Smoke test: a fixture train (smoke/line.lua) put into storage at night, as the player's order
-- does, leaves no light, glow or entry behind; then the line goes, the other train with it, and
-- smoke/motion.lua's.

local M = TrainLights
local line = TrainLightsLine

if not (line and line.ready) then
  return "FAIL clear: no line"
end

local lines = {}

local function Expect(ok, what)
  if not ok then
    lines[#lines + 1] = what
  end
end

local hour, minute = UIColony.hour, UIColony.minute
UIColony.hour, UIColony.minute = 22, 0
M.UpdateAll()

local train = HandleToObject[line.trains[2]]
local units, attached = {}, {}

for _, entry in ipairs(train and train.train_units or empty_table) do
  units[#units + 1] = entry.obj
  entry.obj:ForEachAttach(function(obj)
    if M.Ours(obj) then
      attached[#attached + 1] = obj
    end
  end)
end

Expect(#attached == 9, "stored: the train is not dressed: " .. #attached .. " attaches")
train:DestroySilent()
Expect(not IsValid(train), "stored: the train is still there")
-- The arrival hook runs on after the game's own early return on a train gone.
Expect(pcall(M.Moved, train, false), "stored: a hook on the train gone failed")
Expect(not M.trains[train], "stored: the train is still followed")

for i, obj in ipairs(attached) do
  Expect(not IsValid(obj), "stored: attach " .. i .. " is left")
end

for i, unit in ipairs(units) do
  Expect(not M.dressed[unit], "stored: unit " .. i .. " is still entered")
end

TrainLightsClearLine(line)
TrainLightsClearLine(TrainLightsMotion.pass)
TrainLightsClearLine(TrainLightsMotion)
UIColony.hour, UIColony.minute = hour, minute
TrainLightsLine, TrainLightsMotion = nil, nil

return #lines == 0 and "PASS clear" or "FAIL clear\n" .. table.concat(lines, "\n")
