-- Scene 5: Freight Station to Freight Station, 30 hexes of straight track, the west one full of
-- every resource, so a freight train placed there runs loaded.
-- Band r = 399, west end. A FreightStation at angle 0 has its connectors at (-4, 0) and (4, 0).
SmrMap.Scenes[5] = function()
  local r = 399
  local W = SmrMap.RowEnds(r) + 5
  local E = W + 39
  local west = SmrMap.Build("FreightStation", W, r, 0)
  local east = SmrMap.Build("FreightStation", E, r, 0)
  west:SetName("S5 Freight W")
  east:SetName("S5 Freight E")
  SmrMap.Track(W + 4, r, E - 5, r)

  -- The depot fill cheat, as the map has no drones to stock it. A station's depots attach only once
  -- a game tick has run.
  SmrMap.Settle()
  west:CheatFill()
end
