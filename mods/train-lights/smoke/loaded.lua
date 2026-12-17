-- Smoke test: after a save taken at night (smoke/clock.lua) and its load, each fixture train
-- (smoke/line.lua) is dressed again: one set of lights and glows, its shadow flags right, every
-- unit entered once, and the same stagger offset as before the save.

local M = TrainLights
local line = TrainLightsLine

if not (line and line.offsets) then
  return "FAIL loaded: no line"
end

local NIGHT = "Head:6 Lit:0 Lit:0 Lit:0 Tail:3"
local lines = {}

local function Expect(ok, what)
  if not ok then
    lines[#lines + 1] = what
  end
end

for i, handle in ipairs(line.trains) do
  local train = HandleToObject[handle]
  local state = train and M.trains[train]

  Expect(state and state.offset == line.offsets[handle], "train " .. i .. ": another offset")

  local looks = {}
  for k, entry in ipairs(train and train.train_units or empty_table) do
    local unit, attached = entry.obj, 0

    unit:ForEachAttach(function(obj)
      attached = attached + (M.Ours(obj) and 1 or 0)
    end)
    looks[k] = (unit:GetEntity():match("^TrainLights_%a+_(%a+)$") or "-") .. ":" .. attached

    Expect(M.dressed[unit], "train " .. i .. ": unit " .. k .. " is not entered")
    Expect(
      unit:GetCastLightShadow() == not IsKindOf(unit, "TrainLocomotive"),
      "train " .. i .. ": unit " .. k .. " shadow flag"
    )
  end

  Expect(table.concat(looks, " ") == NIGHT, "train " .. i .. ": " .. table.concat(looks, " "))
end

return #lines == 0 and "PASS loaded" or "FAIL loaded\n" .. table.concat(lines, "\n")
