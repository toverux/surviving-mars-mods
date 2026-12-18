-- Scene 4: a Train Station to a Large Train Station, 30 hexes of track into the large one's north
-- platform line. Band r = 299, east end. A StationBig at angle 0 has its connectors at (-2, -3) and
-- (6, -3) on its north line, (-4, 1) and (4, 1) on its south one.
SmrMap.Scenes[4] = function()
  local r = 299
  local _, qmax = SmrMap.RowEnds(r)
  local q = qmax - 20
  local big = SmrMap.Build("StationBig", q, r, 0)

  -- The small station's east connector, (5, -2) from it, on the big one's north line, r - 3.
  local qs = q - 38
  local small = SmrMap.Build("StationSmall", qs, r - 1, 0)
  big:SetName("S4 Large station")
  small:SetName("S4 Large station W")
  SmrMap.Track(qs + 5, r - 3, q - 3, r - 3)
end
