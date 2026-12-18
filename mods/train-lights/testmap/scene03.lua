-- Scene 3: scene 2's three Train Stations with the middle one switched off, the known limit: a
-- train dims on approaching it, then relights as it drives through. Band r = 299, west end.
SmrMap.Scenes[3] = function()
  local r = 299
  local stations = SmrMap.Row3("S3 Switched-off", SmrMap.RowEnds(r) + 3, r)
  stations[2]:SetUIWorking(false)
  stations[2]:SetName("S3 Switched-off middle (off)")
end
