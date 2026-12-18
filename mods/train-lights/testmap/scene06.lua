-- Scene 6: a Medium Dome with an Arcology at its centre, three Smart Apartments around it, and a
-- Dome Terminal on its east airlock, joined by a straight track to a Train Station east of it:
-- trains drive into the dome head on. Band r = 249, west end. The Dome Terminal snaps onto the
-- airlock nearest the cursor, its track end 2 hexes east of its origin.
SmrMap.Scenes[6] = function()
  local r = 249
  local W = SmrMap.RowEnds(r) + 12
  SmrMap.Build("DomeMedium", W, r, 0)
  SmrMap.Build("Arcology", W, r, 0)

  -- Around the spire, as the user laid them out: offset from the dome's centre, and angle.
  for _, home in ipairs { { -3, -3, 300 }, { 6, -3, 60 }, { -3, 6, 180 } } do
    local dq, dr, degrees = table.unpack(home)
    SmrMap.Build("SmartApartmentsCCP1", W + dq, r + dr, degrees * 60)
  end

  local terminal = SmrMap.Build("PassengerStation", W + 8, r - 1, 0)
  local tq, tr = WorldToHex(terminal:GetPos())
  local Q = tq + 36
  local station = SmrMap.Build("StationSmall", Q, tr + 2, 0)
  terminal:SetName("S6 Dome straight (terminal)")
  station:SetName("S6 Dome straight E")
  SmrMap.Track(tq + 2, tr, Q - 4, tr)
end
