-- Scene 10: a surface-to-underground train tunnel. On the surface, a Train Station at the west end
-- of band r = 499 runs east to the tunnel's surface end, facing west; underground, its other end
-- faces east to a second station, its back in a block of rock it needs. Two Light Tripods, set
-- where the Elevator's revealed ground reaches, reveal the underground side.
SmrMap.Scenes[10] = function()
  local r = 499
  local W = SmrMap.RowEnds(r) + 5
  local A = W + 26
  local B, br = A + 10, r + 6
  local E = B + 24

  local west = SmrMap.Build("StationSmall", W, r + 2, 0)
  local eq, er = SmrMap.ElevatorAt(UndergroundMap)
  local east = SmrMap.OnMap(UndergroundMap, function()
    SmrMap.Build("LightTripod", eq, er - 35, 0)
    SmrMap.Build("LightTripod", eq + 23, er - 35, 0)
    SmrMap.Wall(UndergroundMap, { B, br, 0 })
    return SmrMap.Build("StationSmall", E, br + 2, 0)
  end)

  SmrMap.CrossTunnel("UndergroundTrainTunnel", { A, r, 180 }, { B, br, 0 })
  west:SetName("S10 Cross-map surface")
  east:SetName("S10 Cross-map underground")
  SmrMap.Track(W + 5, r, A - 6, r)
  SmrMap.OnMap(UndergroundMap, SmrMap.Track, E - 3, br, B + 6, br)
end
