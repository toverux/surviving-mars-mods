-- Freight station groups (run three times by tools/game.sh smoke): lines placed side by side merge
-- into one station. Phase 1 builds, phase 2 acts, phase 3 compares and deletes. Each station ends
-- up on priority 3, turned off and Metals on "stockpile" ("remove" is not in storage_modes, so
-- vanilla copies and rebuilds lose it):
--   preset   a new 3-line group placed by Copy (the station on), set off and priority 3 from its
--            last line's panel; its parts keep the defaults.
--   joined   a built station, configured, joined by a line with Notify on: it keeps its settings,
--            and a Ctrl+click Turn Off on another station's site skips the line.
--   rebuilt  a configured 3-line station destroyed and rebuilt, Notify set from its last line's
--            rebuild site: restored as without the mod.
-- Phase 3 also compares the resource lines of a new 3-line group's site with its station's, with no
-- bonus to capacity and with one: the station stores what its lines do together.

local WANT = { priority = 3, ui_working = false, metals = "stockpile" }

local function PlaceLines(x, from, count, copy_params)
  local q, r = WorldToHex(point(x, 300000))

  local site
  for line = from, from + count - 1 do
    site = FreightStation:PlaceConstructionSite(
      UICity,
      "FreightStation",
      point(HexToWorld(q, r + 2 * (line - 1))),
      0,
      { copy_params = copy_params }
    )
  end

  return site
end

local function Build(site)
  local leader = site.merge_leader
  leader:Complete(true)

  return leader.merge_parent
end

local function Configure(station)
  station:SetPriority(WANT.priority)
  station:SetUIWorking(WANT.ui_working)
  station:SetResStorageMode("Metals", WANT.metals)
end

local state = rawget(_G, "WhenBuiltFreight")
if not state then
  state = {}

  local site = PlaceLines(
    150000,
    1,
    3,
    { ui_working = true, closed_workplaces = {}, forbidden_resources = {} }
  )
  local params = WhenBuiltPanel.Params(site)
  params.priority, params.ui_working = WANT.priority, WANT.ui_working

  state.preset = Build(site)
  state.joined = Build(PlaceLines(300000, 1, 1))
  state.line = PlaceLines(300000, 2, 1) -- In its label by phase 2, which Ctrl+click reads.
  state.rebuilt = Build(PlaceLines(450000, 1, 3))
  rawset(_G, "WhenBuiltFreight", state)

  return "freight: built"
end

if not state.acted then
  state.acted = true
  state.preset:SetResStorageMode("Metals", WANT.metals)
  Configure(state.joined)

  WhenBuiltPanel.Params(state.line).notify = true

  local other = PlaceLines(600000, 1, 1)
  WhenBuilt.Broadcast(other, true, function(target)
    WhenBuiltPanel.Params(target).ui_working = false
  end)

  local leader = other.merge_leader
  leader:ReturnResources()
  DoneObject(other)
  DoneObject(leader)
  Build(state.line)

  Configure(state.rebuilt)
  state.rebuilt:Destroy()

  local site = state.rebuilt:Rebuild()
  local group = site.merge_leader.construction_group
  WhenBuiltPanel.Params(group[#group]).notify = true
  state.rebuilt = Build(site)

  return "freight: acted"
end

rawset(_G, "WhenBuiltFreight", nil)

local notification = FindNotification("WhenBuiltComplete")
local lines, failed = {}, false
for _, case in ipairs { "preset", "joined", "rebuilt" } do
  local station = state[case]
  local got = {
    priority = station.priority,
    ui_working = station.ui_working,
    metals = station:GetResStorageMode("Metals"),
  }

  local bad = {}
  for key, want in sorted_pairs(WANT) do
    if got[key] ~= want then
      bad[#bad + 1] = string.format("%s=%s (want %s)", key, tostring(got[key]), tostring(want))
    end
  end

  for i, part in ipairs(station.parts) do
    if not part.ui_working then
      bad[#bad + 1] = "part " .. i .. " turned off"
    end
  end

  if
    case ~= "preset"
    and not (notification and notification.objects and table.find(notification.objects, station))
  then
    bad[#bad + 1] = "not in notification"
  end

  failed = failed or #bad > 0
  lines[#lines + 1] = "freight " .. case .. ": " .. (#bad == 0 and "ok" or table.concat(bad, ", "))
  DoneObject(station)
end

for _, context in ipairs { "", "D" } do
  WhenBuiltPanel.Under(context, function()
    local site = PlaceLines(600000, 1, 3)
    local window = WhenBuiltPanel.Open(site)
    local shown = WhenBuiltPanel.StorageLines(window)
    window:delete()

    local station = Build(site)
    WhenBuiltPanel.WaitBuilt { station }

    local panel = WhenBuiltPanel.OpenInfopanel(station)
    local other = WhenBuiltPanel.OtherLine(shown, WhenBuiltPanel.StorageLines(panel))
    panel:delete()
    DoneObject(station)

    failed = failed or other ~= nil
    lines[#lines + 1] = 'freight lines under "' .. context .. '": ' .. (other or "ok")
  end)
end

return (failed and "FAIL\n" or "PASS\n") .. table.concat(lines, "\n")
