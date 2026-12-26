-- The resource lines of every depot, dump, and station, a row for each resource and a title for
-- each group: a site shows those its building's panel does, with the capacity the building shows
-- after the amount it stores, in the same style, with no bonus to capacity and with one.
-- smoke/elevator.lua compares an elevator's.

local Panel = WhenBuiltPanel
local M = WhenBuilt

local failures, compared = {}, 0

-- Whether the building's panel has resource lines: a rocket, for one, is a depot that has none.
-- Until its resource is in the game, no player builds a depot of it alone, and it has none either.
local function Listed(id, class)
  local stores = table.findfirst(M.SETTINGS, function(_, setting)
    return setting.resources and M.Has(class, setting)
  end)
  local resources = BuildingTemplates[id].storable_resources
  local locked = next(resources or empty_table) and #GroupResourcesForIP(resources) == 0

  return stores
    and not IsKindOf(class, "ElevatorBase")
    and class.show_depot_details ~= false
    and not locked
end

local ids = {}
for id in sorted_pairs(BuildingTemplates) do
  local class = Panel.TemplateClass(id)
  if class and Listed(id, class) then
    ids[#ids + 1] = id
  end
end

local function Compare(context, id)
  -- A depot standing as soon as it is placed has a site only over rocks. With none there, that site
  -- completes by itself as soon as game time runs, so nothing waits before it is completed here.
  local params = { waste_rocks_underneath = {} }
  local site = PlaceConstructionSite(UICity, id, point(300000, 470000), 0, params)
  local window = Panel.Open(site)
  local shown = Panel.StorageLines(window)
  window:delete()

  local bld = site:Complete(true)
  Panel.WaitBuilt { bld }

  local panel = Panel.OpenInfopanel(bld)
  local want = Panel.StorageLines(panel)
  panel:delete()
  DoneObject(bld)

  local other = Panel.OtherLine(shown, want) or not next(want) and "its building has no line"
  if other then
    failures[#failures + 1] = id .. ' under "' .. context .. '": ' .. other
  end
  compared = compared + #table.keys(want)
end

for _, context in ipairs { "", "D" } do
  Panel.Under(context, function()
    for _, id in ipairs(ids) do
      Compare(context, id)
    end
  end)
end

return (#failures == 0 and #ids > 0 and "PASS" or "FAIL")
  .. " storage: "
  .. compared
  .. " lines of "
  .. #ids
  .. " buildings"
  .. (#failures > 0 and "\n" .. table.concat(failures, "\n") or "")
