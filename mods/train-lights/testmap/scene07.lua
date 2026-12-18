-- Scene 7: a Medium Dome with Cloning Vats at its centre and a Dome Terminal on its west airlock,
-- reached through two hairpins, the hardest approach the track tool allows: from a Train Station
-- north-west of the dome, the track runs east, turns 120 degrees down a south-west diagonal, and
-- turns 120 degrees again just before the terminal's track end. A hairpin is two 60-degree turns
-- one hex apart, the sharpest the tool allows: it refuses 120 degrees at one hex, a check it runs
-- only against finished track, so each leg waits for the last to be built. Band r = 249, east end.
SmrMap.Scenes[7] = function()
  local r = 249
  local _, qmax = SmrMap.RowEnds(r)
  local E = qmax - 12
  SmrMap.Build("DomeMedium", E, r, 0)
  SmrMap.Build("CloningVats", E, r, 0)
  local terminal = SmrMap.Build("PassengerStation", E - 7, r - 1, 0)

  -- The terminal's track end sticks out 2 hexes west of its origin. The station's east connector is
  -- (5, -2) from it, so the line along row tr - 7 ends on the hex before it.
  local tq, tr = WorldToHex(terminal:GetPos())
  local Q = tq - 20
  local station = SmrMap.Build("StationSmall", Q, tr - 5, 0)
  terminal:SetName("S7 Dome hairpin (terminal)")
  station:SetName("S7 Dome hairpin W")

  -- West, north-west, north-east up the diagonal, north-west, then west to the station.
  local legs = {
    { tq - 2, tr, tq - 3, tr },
    { tq - 3, tr, tq - 3, tr - 1 },
    { tq - 3, tr - 1, tq + 2, tr - 6 },
    { tq + 2, tr - 6, tq + 2, tr - 7 },
    { tq + 2, tr - 7, Q + 6, tr - 7 },
  }
  for _, leg in ipairs(legs) do
    SmrMap.Track(table.unpack(leg))
    SmrMap.Settle()
  end
end
