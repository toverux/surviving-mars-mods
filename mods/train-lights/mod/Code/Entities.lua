-- Train Lights: each lit entity (art/payload.py) takes its stock entity's data, whose fade category
-- keeps a far train drawn.

local M = TrainLights

for _, lit in ipairs(CurrentModDef.entities or empty_table) do
  local stock = lit:match("^" .. CurrentModId .. "_(%a+)_%a+$")

  if EntityData[stock] then
    EntityData[lit] = EntityData[stock]
  else
    M.Log("%s: no entity data for %s, it fades with distance", lit, tostring(stock))
  end
end
