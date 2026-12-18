-- Scene 8: one track between two Train Stations with a passing loop halfway, for two trains to
-- meet. The loop leaves the line two rows north and comes back, each turn 60 degrees, and the track
-- tool puts a Junction where it meets the built line. Band r = 399, east end.
SmrMap.Scenes[8] = function()
  local r = 399
  local _, qmax = SmrMap.RowEnds(r)
  local E = qmax - 6
  local W = E - 60
  local west = SmrMap.Build("StationSmall", W, r, 0)
  local east = SmrMap.Build("StationSmall", E, r, 0)
  west:SetName("S8 Passing loop W")
  east:SetName("S8 Passing loop E")
  SmrMap.Link(west, east)
  SmrMap.Settle()

  -- On the line's row t: up north-east two hexes, east along row t - 2, then back down.
  local t = r - 2
  local a, b = W + 18, E - 22
  SmrMap.Track(a, t, a + 2, t - 2)
  SmrMap.Track(a + 2, t - 2, b - 2, t - 2)
  SmrMap.Track(b - 2, t - 2, b - 2, t)
end
