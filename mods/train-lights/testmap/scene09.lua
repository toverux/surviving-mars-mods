-- Scene 9: a surface tunnel pair, a Universal Tunnel whose ends face away from each other 30 hexes
-- apart, each joined by 15 hexes of track to a Train Station: trains drive into one end and out of
-- the other. Band r = 449, west end. The track runs along row r, the stations' connector row.
SmrMap.Scenes[9] = function()
  local r = 449
  local W = SmrMap.RowEnds(r) + 5
  local A = W + 26
  local B = A + 30
  local E = B + 24
  local west = SmrMap.Build("StationSmall", W, r + 2, 0)
  local east = SmrMap.Build("StationSmall", E, r + 2, 0)
  SmrMap.Tunnel("UniversalTunnel", { A, r, 180 }, { B, r, 0 })
  west:SetName("S9 Tunnel W")
  east:SetName("S9 Tunnel E")

  -- Each line starts on a station's connector and ends on the hex a tunnel end's connector faces.
  SmrMap.Track(W + 5, r, A - 6, r)
  SmrMap.Track(E - 3, r, B + 6, r)
end
