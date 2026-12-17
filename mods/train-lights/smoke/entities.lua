-- Smoke test: the lit entities (art/payload.py) as the game loaded them, with no loader call.
--   loaded  each entity metadata.lua lists is valid, and is named with the mod's id.
--   data    each takes its stock entity's data: it fades with distance as the stock one does.
--   skin    a unit keeps its colorization through a change to each lit entity.

local def = table.find_value(ModsLoaded, "id", "TrainLights")
local lines = {}
local function Expect(ok, what)
  if not ok then
    lines[#lines + 1] = what
  end
end

local entities = def.entities or empty_table
Expect(#entities > 0, "loaded: metadata.lua lists no entity")

for _, lit in ipairs(entities) do
  local stock = lit:match("^TrainLights_(%a+)_%a+$")

  Expect(IsValidEntity(lit), "loaded: " .. lit .. " is not loaded")
  Expect(stock and IsValidEntity(stock), "loaded: " .. lit .. " names no stock entity")
  Expect(
    stock and EntityData[lit] == EntityData[stock],
    "data: " .. lit .. " lacks " .. tostring(stock) .. "'s data"
  )
  Expect(
    stock and GetEntityFadeDistances(lit) == GetEntityFadeDistances(stock),
    "data: " .. lit .. " fades unlike " .. tostring(stock)
  )
end

-- skin
local unit = PlaceObject("Shapeshifter")
unit:ChangeEntity("TrainEngine")
unit:SetColorizationMaterial(1, RGB(0, 153, 51), 10, 20)
local before = table.pack(unit:GetColorizationMaterial(1))

for _, lit in ipairs(entities) do
  unit:ChangeEntity(lit)
  Expect(
    table.iequal(before, table.pack(unit:GetColorizationMaterial(1))),
    "skin: " .. lit .. " drops the unit's colorization"
  )
end

DoneObject(unit)

return #lines == 0 and "PASS entities" or "FAIL entities\n" .. table.concat(lines, "\n")
