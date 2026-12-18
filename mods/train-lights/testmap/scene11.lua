-- Scene 11: an underground line, two Train Stations 38 hexes apart joined by straight track, north
-- of the Elevator's underground end. Light Tripods reveal the ground the line needs beyond what the
-- Elevator reveals.
SmrMap.Scenes[11] = function()
  local eq, er = SmrMap.ElevatorAt(UndergroundMap)
  if not eq then
    error("no Elevator underground", 0)
  end

  SmrMap.OnMap(UndergroundMap, function()
    local r = er - 18
    SmrMap.Build("LightTripod", eq - 15, er - 10, 0)
    SmrMap.Build("LightTripod", eq + 15, er - 10, 0)
    local west = SmrMap.Build("StationSmall", eq - 30, r, 0)
    local east = SmrMap.Build("StationSmall", eq + 8, r, 0)
    west:SetName("S11 Underground W")
    east:SetName("S11 Underground E")
    SmrMap.Link(west, east)
  end)
end
