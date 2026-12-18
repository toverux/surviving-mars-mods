-- Scene 12: ten parallel lines in one view, for each train switching its lamps on its own minute.
-- Band r = 199: track rows 3 apart, each line 110 hexes of track between two Train Stations.
-- A station's footprint reaches 4 rows past its track, so the ends stand in two staircases stepping
-- 6 hexes east per line: the west stations at angle 0, footprint south of the track, and the east
-- ones turned 180 degrees, footprint north of it. The lines overlap over some 40 hexes.
SmrMap.Scenes[12] = function()
  local t0, L, step = 185, 110, 6
  local W0 = SmrMap.RowEnds(t0) + 3
  for i = 0, 9 do
    local t = t0 + 3 * i
    local qw = W0 + step * i
    local west = SmrMap.Build("StationSmall", qw, t + 2, 0)
    local east = SmrMap.Build("StationSmall", qw + L + 11, t - 2, 180 * 60)
    local label = string.format("S12 Parallel %02d", i + 1)
    west:SetName(label .. " W")
    east:SetName(label .. " E")
    SmrMap.Link(west, east)
  end
end
