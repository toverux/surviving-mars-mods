-- Half of the contexts of smoke/sweep.lua, each over its share of the templates. Run twice, the
-- second run taking the other half: a step must reply in time.

local Panel = WhenBuiltPanel

local half = #Panel.CONTEXTS // 2
local second = rawget(Panel, "swept")

Panel.swept = not second or nil

if second then
  return Panel.SweepShares(half + 1, #Panel.CONTEXTS)
end

return Panel.SweepShares(1, half)
