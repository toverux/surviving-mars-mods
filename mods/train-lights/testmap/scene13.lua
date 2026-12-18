-- Scene 13: lamps against other light, and a beam hitting a wall. Band r = 449, east of scene 9:
-- a line runs east along a lit Medium Dome on its north side and lit buildings on its south, then
-- heads straight at a Polymer Plant and turns 60 degrees south-east a few hexes before it, the
-- headlamp sweeping the factory's face, then runs east again to its second station.
SmrMap.Scenes[13] = function()
  local t, qW, qT, qE = 453, 40, 100, 130
  local d = t + 6

  SmrMap.Build("DomeMedium", 70, t - 12, 0)
  SmrMap.Build("MOXIE", 62, t + 4, 0)
  SmrMap.Build("MoistureVaporator", 76, t + 4, 0)
  SmrMap.Build("PolymerPlant", qT + 5, t, 0)

  local west = SmrMap.Build("StationSmall", qW, t + 2, 0)
  local east = SmrMap.Build("StationSmall", qE, d + 2, 0)
  west:SetName("S13 Lit surroundings W")
  east:SetName("S13 Lit surroundings E")
  local legs =
    { { qW + 5, t, qT - 25, t }, { qT - 25, t, qT, t }, { qT, t, qT, d }, { qT, d, qE - 4, d } }
  for _, leg in ipairs(legs) do
    SmrMap.Track(table.unpack(leg))
    SmrMap.Settle()
  end
end
