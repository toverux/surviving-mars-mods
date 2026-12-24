-- For every template a setting more specific than Building has: an untouched site's View must match
-- the building it completes into, after GameInit. Run twice (tools/game.sh smoke): the first run
-- places and completes, the second compares, setting by setting (WhenBuilt.SETTINGS, read on the
-- building as the mod reads it) plus the fields rows read. Each site completes with the table the
-- mod creates on a first click, with nothing set: untouched rows must change nothing, also through
-- the game's own ApplyCopyParams. Those that need a dome stand in the fixture's.
-- The site's Work Shifts title and the rollovers of its shifts and slots are compared with those of
-- the building's own infopanel, with Robots researched. The sites of placers are rocket.lua's: the
-- building they complete into deletes itself.
-- A setting's per-resource getters (answers) are compared on every resource the building has a
-- request for, which a station's desired amount, read from them, proves too.
-- The labels the View expects a building to join (WhenBuilt.Labels), whose modifiers it shows, are
-- those it is in once built, no more and no less.
-- Factories stand where only Robots work too: untouched, with a Robot slot closed, and copied from
-- where colonists work.

local M = WhenBuilt
local Panel = WhenBuiltPanel

-- Labels a building is in and the View leaves out, as no modifier of the game's is set on one:
-- what a building joins by its state, or by a thing in it.
local UNREAD_LABELS = {
  Crystals = true,
  ExplorableObject = true,
  Pasture = true,
  ResourceStockpile = true,
  SoilRemove = true,
  Suspended = true,
  UndergroundDome = true,
  UndergroundWaterExtractor = true,
}

-- The labels the View expects of every building in a dome, where using power, air, or water makes
-- one join: the game's modifier is on the use of water, which stays 0 without any.
local EXPECTED_LABELS = { SupplyGridBuildings = true }

-- The labels of the colony, the city, and its domes bld is in, but for those of a terraforming
-- parameter, which a building joins by what it changes.
local function LabelsOf(bld)
  local labels = {}
  local containers = { UIColony, bld.city, IsValid(bld.parent_dome) and bld.parent_dome or nil }

  for _, container in ipairs(containers) do
    for label, objs in pairs(container.labels) do
      if table.find(objs, bld) and not label:match("^TerraformingBuilding.") then
        labels[label] = true
      end
    end
  end

  return labels
end

-- By building of the mods beside When Built (smoke/mods.txt), the settings it changes by itself as
-- it starts with no row to show them: the difference reaches no one.
local UNSHOWN = {
  SMROptInTrainHub6 = {
    UIWorkRadius = true,
  },
}

local function Checked(id, class)
  local settings, unshown = {}, UNSHOWN[id] or empty_table

  for _, setting in ipairs(M.SETTINGS) do
    if Panel.Compared(setting) and M.Has(class, setting) and not unshown[setting.key] then
      settings[#settings + 1] = setting
    end
  end

  return settings
end

local function Copy(value)
  return type(value) == "table" and table.copy(value) or value
end

-- What open's window says of the shifts and slots, with Robots researched, which the title's icons
-- need.
local function Crew(open)
  return Panel.Under("U", function()
    return Panel.CrewTexts(open)
  end)
end

-- Where the n-th building outside stands, on a grid around the map's middle. The middle cell is
-- kept for the Open City, whose parts fit on flat ground alone.
local function Cell(n)
  local width, height = MainMap:GetMapSize()

  return point(width / 2 + (n % 12 - 6) * 40000, height / 2 + (n // 12 - 6) * 40000)
end

local MIDDLE = 6 * 12 + 6

local pending = rawget(_G, "WhenBuiltDefaults")
if not pending then
  pending = {}

  local ids, sites, cell = {}, {}, 0
  for id, template in sorted_pairs(BuildingTemplates) do
    local class = Panel.TemplateClass(id)
    if class and not template.instant_build and IsKindOfClasses(class, Panel.CLASSES) then
      local pos

      if template.dome_required then
        pos = UICity.labels.Dome[1]:GetPos()
      elseif id == "OpenCity" then
        pos = Cell(MIDDLE)
      else
        cell = cell + (cell + 1 == MIDDLE and 2 or 1)
        pos = Cell(cell)
      end

      local site = PlaceConstructionSite(UICity, id, pos, 0)

      ids[#ids + 1], sites[#sites + 1] = id, site
      Panel.Params(site)
    end
  end
  Panel.WaitPlaced(sites)

  for i, id in ipairs(ids) do
    local site, class = sites[i], Panel.TemplateClass(id)
    local view = M.View(site)
    local expected = {}
    for _, setting in ipairs(Checked(id, class)) do
      expected[setting.key] = Copy(view[setting.key])
    end
    for _, field in ipairs(Panel.FIELDS) do
      expected[field] = Copy(view[field])
    end

    local answers = {}

    for _, setting in ipairs(Checked(id, class)) do
      if setting.answers and M.Matches(setting, view, class) then
        for _, res in ipairs(setting.resources(view, class)) do
          for getter in sorted_pairs(setting.answers) do
            answers[#answers + 1] = { getter, res, view[getter](view, res) }
          end
        end
      end
    end

    local crew = IsKindOfClasses(class, "ShiftsBuilding", "Residence")
      and Crew(function()
        return Panel.Open(site)
      end)

    local labels = M.Labels(view, class)

    local bld = site:Complete(true)
    pending[#pending + 1] = {
      id = id,
      handle = bld.handle,
      labels = labels,
      expected = expected,
      answers = answers,
      crew = crew,
    }
  end

  -- Sites where only Robots work. A case's copy(x) returns the copy to place its site from, its
  -- setup(site) readies the site placed; closed counts the closed Robot slots each shift then has.
  local function Factory(pos_x, params)
    return PlaceConstructionSite(UICity, "MachinePartsFactory", point(pos_x, 470000), 0, params)
  end

  -- Clicks the site's second shift until it is in state.
  local function ClickShift(site, state)
    for _ = 1, 3 do
      if M.View(site):GetWorkshiftState(2) == state then
        return
      end

      local window = Panel.Open(site)
      Panel.Click(Panel.Control(window, "closed_shifts", 2))
      window:delete()
    end
    error("clicks never made the shift " .. state, 0)
  end

  local function CloseRobotSlot(site)
    local window = Panel.Open(site)
    local slots = Panel.Control(window, "closed_shifts", 2).idWorkers

    slots[#slots]:OnAltPress()
    window:delete()
  end

  local robots_only = {
    { "untouched", closed = { 0, 0, 0 } },
    { "a slot closed", closed = { 0, 1, 0 }, setup = CloseRobotSlot },
    {
      "copied from a building's colonist shift, a Robot slot closed before",
      closed = { 0, 0, 0 },
      copy = function(x)
        local bld = Factory(x):Complete(true)

        bld:SetShiftRobots(2, true)
        bld.closed_robot_slots[2] = 1
        bld:SetShiftRobots(2, false)
        local params = bld:GetCopyParams()
        DoneObject(bld)
        return params
      end,
    },
    {
      "copied from a site's colonist shift, a Robot slot closed before",
      closed = { 0, 0 }, -- None for a shift never a Robots one.
      closed_shift = 3, -- Colonists' default, stored by the clicks.
      copy = function(x)
        local site = Factory(x)

        Panel.Under("U", function()
          ClickShift(site, "robots")
          CloseRobotSlot(site)
          ClickShift(site, "open")
        end)

        local params = site:GetCopyParams()
        DoneObject(site)
        return params
      end,
    },
  }

  -- The sponsor of these reaches every building whose GameInit runs meanwhile: the others' is done.
  Panel.WaitBuilt(table.map(pending, function(case)
    return HandleToObject[case.handle]
  end))

  for i, case in ipairs(M.SETTINGS_BY_KEY.robot_shifts and robots_only or empty_table) do
    local x = 100000 + i * 45000
    local copy = case.copy and case.copy(x)

    pending[#pending + 1] = Panel.Under("P", function()
      local site = Factory(x, copy and { copy_params = copy })
      if case.setup then
        case.setup(site)
      end

      local view = M.View(site)
      local expected = {
        robot_shifts = Copy(view.robot_shifts),
        closed_shifts = Copy(view.closed_shifts),
        closed_robot_slots = case.closed,
        ui_working = view.ui_working,
      }
      for shift = 1, 3 do
        if (expected.robot_shifts[shift] or false) ~= (shift ~= case.closed_shift) then
          error(case[1] .. ": a Robots-only site shows the wrong state on shift " .. shift, 0)
        end

        local closed = view.closed_robot_slots[shift] or 0
        if closed ~= (case.closed[shift] or 0) then
          error(case[1] .. ": shift " .. shift .. " shows " .. closed .. " Robot slots closed", 0)
        end
      end

      local crew = Panel.CrewTexts(function()
        return Panel.Open(site)
      end)

      local bld = site:Complete(true)
      Panel.WaitBuilt { bld }

      return {
        id = "MachinePartsFactory for Robots only, " .. case[1],
        handle = bld.handle,
        expected = expected,
        answers = {},
        crew = crew,
        robots_only = true,
      }
    end)
  end

  rawset(_G, "WhenBuiltDefaults", pending)

  return "placed " .. #pending
end

rawset(_G, "WhenBuiltDefaults", nil)

local function Same(a, b)
  if type(a) == "table" and type(b) == "table" then
    for k = 1, 3 do
      if (a[k] or 0) ~= (b[k] or 0) then -- A shift not closed, or with no slot closed.
        return false
      end
    end
    return true
  end
  return a == b
end

local function Show(value)
  return type(value) == "table" and TableToLuaCode(value, " ") or tostring(value)
end

local lines = {}
for _, case in ipairs(pending) do
  local bld = HandleToObject[case.handle]

  local bad = {}
  for key, want in sorted_pairs(case.expected) do
    local setting = M.SETTINGS_BY_KEY[key]
    local got = setting and M.Observed(bld, setting) or bld[key]
    if got ~= nil and not Same(want, got) then
      bad[#bad + 1] = string.format("%s=%s (view %s)", key, Show(got), Show(want))
    end
  end

  for _, answer in ipairs(case.answers) do
    local getter, res, want = table.unpack(answer)

    if (bld.demand or empty_table)[res] and res ~= Panel.REFUSED then
      local got = bld[getter](bld, res)

      if got ~= want then
        bad[#bad + 1] =
          string.format("%s(%s)=%s (view %s)", getter, res, tostring(got), tostring(want))
      end
    end
  end

  local joined = case.labels and LabelsOf(bld) or empty_table

  for label in sorted_pairs(joined) do
    if not UNREAD_LABELS[label] and not table.find(case.labels, label) then
      bad[#bad + 1] = "joins the label " .. label .. ", which the View leaves out (CLASS_LABELS)"
    end
  end
  for _, label in ipairs(case.labels or empty_table) do
    if not joined[label] and not EXPECTED_LABELS[label] then
      bad[#bad + 1] = "does not join the label " .. label .. ", which the View has it in"
    end
  end

  if case.crew then
    local other = Panel.OtherText(
      case.crew,
      Panel.Under(case.robots_only and "P" or "U", function()
        return Panel.CrewTexts(function()
          return Panel.OpenInfopanel(bld)
        end)
      end)
    )
    bad[#bad + 1] = other and "its site shows, " .. other
  end

  if #bad > 0 then
    lines[#lines + 1] = case.id .. ": " .. table.concat(bad, ", ")
  end
  DoneObject(bld)
end

Panel.DropOrphans(UICity)

return (#lines == 0 and "PASS" or "FAIL")
  .. " defaults of "
  .. #pending
  .. " buildings"
  .. (#lines > 0 and "\n" .. table.concat(lines, "\n") or "")
