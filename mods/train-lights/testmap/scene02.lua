-- Scene 2: three Train Stations in a row, 20 hexes of track between each; a train serving the two
-- ends drives through the middle one. Band r = 349, east end.
SmrMap.Scenes[2] = function()
  local r = 349
  local _, qmax = SmrMap.RowEnds(r)
  SmrMap.Row3("S2 Drive-through", qmax - 61, r)
end
