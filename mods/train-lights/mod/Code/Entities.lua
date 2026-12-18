-- Train Lights: each lit entity (art/payload.py) takes its stock entity's data, whose fade category
-- keeps a far train drawn.

local M = TrainLights

-- The stock entity a lit one copies, or entity itself when it is not the mod's.
function M.Stock(entity)
  return entity:match("^" .. CurrentModId .. "_(%a+)_%a+$") or entity
end

for _, lit in ipairs(CurrentModDef.entities or empty_table) do
  local stock = M.Stock(lit)

  if EntityData[stock] then
    EntityData[lit] = EntityData[stock]
  else
    M.Log("%s: no entity data for %s, it fades with distance", lit, stock)
  end
end
