-- Scene 1: Train Station to Train Station, 30 hexes of straight track. Band r = 349, west end.
SmrMap.Scenes[1] = function()
  local r, W = 349, -42
  local west = SmrMap.Build("StationSmall", W, r, 0)
  local east = SmrMap.Build("StationSmall", W + 38, r, 0)
  west:SetName("S1 Open line W")
  east:SetName("S1 Open line E")
  SmrMap.Link(west, east)
end
