-- Smoke test: after a save taken at night (smoke/clock.lua) and its load, each fixture train
-- (smoke/line.lua) is dressed again: one set of lights and glows, its shadow flags right, every
-- unit entered once at the Brightness of 150 the save was taken at, and the same stagger offset as
-- before the save. Brightness goes back to its default after. The first, saved fading out while
-- held on its run, is lit in full with no fade in progress; smoke/motion.lua's train, saved
-- standing at a platform, has its headlamp dark.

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

M.FADE.off = line.fade_off or M.FADE.off
Expect(not next(M.fading), "a fade is in progress after the load")

local motion = TrainLightsMotion
local parked = motion and HandleToObject[motion.trains[1]]
Expect(
  parked and TrainLightsLook(parked):match("^HeadLow:4 Lit:0 Lit:0 Lit:0 Tail:3$"),
  "the train at its platform: " .. tostring(parked and TrainLightsLook(parked))
)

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
      unit:GetSIModulation() == 150,
      "train " .. i .. ": unit " .. k .. " SI modulation " .. unit:GetSIModulation()
    )
    Expect(
      unit:GetCastLightShadow() == not IsKindOf(unit, "TrainLocomotive"),
      "train " .. i .. ": unit " .. k .. " shadow flag"
    )
  end

  Expect(table.concat(looks, " ") == NIGHT, "train " .. i .. ": " .. table.concat(looks, " "))
end

table.find_value(ModsLoaded, "id", "TrainLights").options:SetProperty("Brightness", 100)

return #lines == 0 and "PASS loaded" or "FAIL loaded\n" .. table.concat(lines, "\n")
