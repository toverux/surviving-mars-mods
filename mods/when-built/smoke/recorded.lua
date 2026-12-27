-- The default of a building, recorded by the Set as Default button of a site: what a new site of
-- that building starts with.
--   the start   a site recorded, a new one shows the same and its building completes so, for a
--               building of each kind of setting, an elevator's both ends, and a depot that stands
--               as soon as it is placed. Two sites share no table. An uplink is left out.
--   the others  a copy, a rebuild, a line joining a station, and a building the game's scripts
--               place keep what they have, and a site already placed keeps its own.
--   the button  lit on a site that shows the default, a setting put back included, and not on one
--               that does not; its clicks and its hints in each state; none on a project or a line
--               joining a station; apart from the strip until the strip is full.
--   the cursor  previews the range a default sets.
--   the save    a default naming what the game does not have starts a site without it, and shows as
--               its default.
-- It leaves no default behind.

local Panel = WhenBuiltPanel
local M = WhenBuilt

local failures, made = {}, {}
local function Expect(ok, text)
  if not ok then
    failures[#failures + 1] = text
  end
end

local function Is(got, want, text)
  Expect(got == want, text .. ": " .. tostring(got) .. ", want " .. tostring(want))
end

local function Site(id, x, y, params)
  local site = PlaceConstructionSite(UICity, id, point(x, y), 0, params)

  made[#made + 1] = site
  Panel.WaitPlaced { site }

  return site
end

local function Complete(site)
  local bld = site:Complete(true)

  made[#made + 1] = bld
  Panel.WaitBuilt { bld }

  return bld
end

-- What use(button) answers on the site's Set as Default button, or nil where it has none.
local function Button(site, use)
  local window = Panel.Open(site)
  local button = Panel.DefaultButton(window)
  local result = button and use(button)

  window:delete()
  return result
end

local function Click(site, how)
  Button(site, function(button)
    Panel.Click(button, how)
  end)
end

local function Lit(site)
  return Button(site, function(button)
    return button:GetIcon():match("default_on") ~= nil
  end)
end

local function Clear()
  UIColony.WhenBuiltDefaults = nil
end

-- Records the settings of a site of the building, holding params, as its default.
local function Record(id, x, y, params)
  local site = Site(id, x, y)

  M.Edit(site, function(own)
    table.overwrite(own, table.copy(params, true))
  end)
  Expect(not Lit(site), id .. " is lit with no default")
  Click(site)
  Is(Lit(site), true, id .. " recorded, lit")

  return site
end

local KINDS = {
  Farm = { priority = 3, closed_shifts = { true, false, true }, notify = true },
  MachinePartsFactory = { priority = 1, overtime = true, specialist_enforce_mode = true },
  DroneHub = { UIWorkRadius = 20, ui_working = false },
  MechanizedDepotMetals = { storage_mode = "stockpile", user_include_in_lrt = false },
  StationSmall = { transport_states = { Metals = "stockpile" }, trains_in_construction = 2 },
  ShuttleHub = { transport_mode = "cargo", queued_shuttles_for_construction = 1 },
  Apartments = { closed_residence_slots = 4, counted_slots = 24 },
}

local function TheStart()
  local i = 0

  for id, params in sorted_pairs(KINDS) do
    i = i + 1

    local x = 60000 + i * 60000
    local first = Record(id, x, 300000, params)
    local site = Site(id, x, 370000)

    for key, value in sorted_pairs(params) do
      Expect(
        ValueToLuaCode(M.View(site)[key]) == ValueToLuaCode(M.View(first)[key]),
        id .. ": a new site's " .. key .. " is " .. ValueToLuaCode(M.View(site)[key])
      )
      Expect(value == false or M.View(site)[key], id .. ": " .. key .. " is not on the new site")
    end
    Is(Lit(site), true, id .. ", a new site, lit")

    M.Edit(site, function(own)
      own.priority = own.priority == 2 and 1 or 2
    end)
    Is(Lit(Site(id, x, 440000)), true, id .. ", placed after another changed, lit")

    M.Edit(site, function(own)
      own.priority = params.priority
    end)
    Is(Lit(site), true, id .. ", put back, lit")

    if params.transport_states then
      M.Edit(site, function(own)
        own.transport_states = { Metals = "disabled" }
      end)
      Is(Lit(site), false, id .. ", a resource changed, lit")

      -- As the row leaves it once cycled back.
      M.Edit(site, function(own)
        own.transport_states = table.copy(params.transport_states)
      end)
    end

    local shown = M.View(site)
    local radius, priority, working = shown.UIWorkRadius, shown.priority, shown.ui_working

    local bld = Complete(site)
    Is(bld.priority, priority, id .. " built, its priority")
    Is(bld.ui_working, working, id .. " built, turned on")
    if params.UIWorkRadius then
      Is(bld.UIWorkRadius, radius, id .. " built, its radius")
    end
    if params.storage_mode then
      Is(bld:GetStorageMode(), params.storage_mode, id .. " built, its storage mode")
    end
    if params.transport_states then
      Is(bld:GetTransportState("Metals"), "stockpile", id .. " built, its Metals")
    end
    Clear()
  end
end

local function TheElevator()
  local passages = MainMap:MapGet("map", "UndergroundPassageBase") or empty_table
  local passage = table.findfirst(passages, function(_, passage)
    return not IsValid(passage.elevator)
  end)
  if not passage then
    Expect(false, "no free passage for an elevator")
    return
  end
  passage = passages[passage]

  UIColony.WhenBuiltDefaults = {
    Elevator = { priority = 3, resource_storage_states = { Metals = "disabled" } },
  }

  local site = Elevator:PlaceConstructionSite(MainCity, "Elevator", passage:GetPos(), 0, {})
  local group, ends = site.construction_group, {}
  for _, member in ipairs(group) do
    if not IsKindOf(member, "ConstructionGroupLeader") then
      ends[#ends + 1] = member
    end
  end
  Panel.WaitPlaced(ends)

  Is(#ends, 2, "ends of an elevator")
  for i, member in ipairs(ends) do
    Is(M.View(member).priority, 3, "elevator end " .. i .. ", priority")
    Is(Lit(member), true, "elevator end " .. i .. ", lit")
  end
  Expect(
    ends[1].copy_params.resource_storage_states ~= ends[2].copy_params.resource_storage_states,
    "an elevator's ends share a table"
  )

  local leader = group[1]
  for _, member in ipairs(ends) do
    DoneObject(member)
  end
  if IsValid(leader) then
    DoneObject(leader)
  end
  Clear()
end

-- Places the building through the construction controller, as a click of the player does, on the
-- first ground that takes it, or as a script of the game does, by its name. Returns what stands
-- there, or nil where no ground takes it.
local function Placed(controller, id, scripted)
  for y = 100000, 520000, 40000 do
    for x = 100000, 520000, 40000 do
      local pos = HexGetNearestCenter(point(x, y))

      controller:Activate(id, { pos = pos })

      local status = controller.construction_statuses[1]
      local free = not controller:IsObstructed() and not (status and status.type == "error")

      if free and scripted then
        controller:Deactivate()
        controller:Place(id, pos, 0, {})
      elseif free then
        controller:Place()
      end
      controller:Deactivate()

      if free then
        local bld = CurrentMap:MapGet(pos, 10 * guim, "BaseBuilding")[1]
        made[#made + 1] = bld

        return bld
      end
    end
  end
end

local function TheDepots()
  local controller = GetConstructionController("construction")
  local modes = { storage_modes = { Metals = "stockpile" }, forbidden_resources = { "Concrete" } }

  UIColony.WhenBuiltDefaults = {
    UniversalStorageDepot = table.copy(modes, true),
    DroneHub = { priority = 3 },
  }

  for i = 1, 2 do
    local depot = Placed(controller, "UniversalStorageDepot")
    if not depot or IsKindOf(depot, "ConstructionSite") then
      Expect(false, "no depot stands where one was placed")
    else
      Panel.WaitBuilt { depot }
      Is(depot:GetResStorageMode("Metals"), "stockpile", "depot " .. i .. ", Metals")
      Is(depot:GetResStorageMode("Concrete"), "remove", "depot " .. i .. ", Concrete")
      Is(controller.copy_params, false, "the controller's copy, once it placed a depot")
    end
  end

  local scripted = Placed(controller, "UniversalStorageDepot", true)
  if scripted then
    Panel.WaitBuilt { scripted }
    Is(scripted:GetResStorageMode("Metals"), "auto", "a depot a script places, Metals")
  else
    Expect(false, "no depot stands where a script placed one")
  end

  for _, by_script in ipairs { true, false } do
    local site = Placed(controller, "DroneHub", by_script)
    local who = by_script and "a script" or "the player"

    if site then
      Is(M.View(site).priority, by_script and 2 or 3, "a site " .. who .. " places, priority")
    else
      Expect(false, "no site stands where " .. who .. " placed one")
    end
  end
  Clear()

  -- A hub's cursor draws the radius the default sets.
  local function CursorRange()
    controller:Activate("DroneHub")
    local range = controller.cursor_obj.GetSelectionRadiusScale
    controller:Deactivate()

    return range
  end

  local usual = CursorRange()
  UIColony.WhenBuiltDefaults = { DroneHub = { UIWorkRadius = 20 } }
  Is(CursorRange(), 20, "the cursor's range under a default")
  Clear()
  Is(CursorRange(), usual, "the cursor's range with no default")
end

local function TheOthers()
  local early = Site("Farm", 100000, 580000)
  UIColony.WhenBuiltDefaults = { Farm = { priority = 3 }, FreightStation = { priority = 3 } }
  Is(M.View(early).priority, 2, "a site placed before the default, priority")
  Is(Lit(early), false, "a site placed before the default, lit")

  local copy = early:GetCopyParams()
  copy.is_copy = true
  Is(M.View(Site("Farm", 160000, 580000, { copy_params = copy })).priority, 2, "a copy, priority")

  local bld = Complete(early)
  bld:Destroy()
  local rebuilt = bld:Rebuild()
  made[#made + 1] = rebuilt
  Panel.WaitPlaced { rebuilt }
  Is(M.View(rebuilt).priority, 2, "a rebuild, priority")

  -- A ruin that kept no settings is a rebuild too.
  local bare = Site("Farm", 220000, 580000, { rebuild = bld })
  Is(bare.copy_params, false, "a rebuild with no copy, its settings")
  bare.rebuild = false

  if IsDlcAvailable("alan") then
    local q, r = WorldToHex(point(400000, 580000))
    local function Line(line)
      local pos = point(HexToWorld(q, r + 2 * (line - 1)))
      return FreightStation:PlaceConstructionSite(UICity, "FreightStation", pos, 0, {})
    end

    local first, second = Line(1), Line(2)
    Panel.WaitPlaced { first, second }
    Is(M.View(first).priority, 3, "a station's first line, priority")
    Is(second.copy_params, false, "its second line's own settings")
    Is(Lit(second), true, "its second line, lit")

    local leader = first.merge_leader
    leader:Complete(true)
    local station = leader.merge_parent
    made[#made + 1] = station
    Panel.WaitBuilt { station }
    station:SetPriority(1)

    local joining = Line(3)
    Panel.WaitPlaced { joining }
    Is(joining.copy_params, false, "a joining line's settings")
    Is(Lit(joining), nil, "a joining line's button")

    leader = joining.merge_leader
    leader:Complete(true)
    Panel.WaitBuilt { station }
    Is(station.priority, 1, "the joined station's priority")
  end

  Clear()
end

local function TheButton()
  local site, other = Site("Farm", 100000, 650000), Site("Farm", 160000, 650000)

  local function Reads(when, lit, status, hint, hint_gamepad)
    Is(Lit(site), lit, when .. ", lit")
    Button(site, function(button)
      local text = Panel.Plain(button:GetRolloverText(), site)

      Expect(text:find("Start new Farm sites", 1, true), when .. ", its text: " .. text)
      Expect(text:find(status, 1, true), when .. ", its status: " .. text)
      Is(Panel.Plain(button:GetRolloverHint(), site), hint, when .. ", its hint")
      Is(Panel.Plain(button:GetRolloverHintGamepad(), site), hint_gamepad, when .. ", gamepad's")
    end)
  end

  local SET, CLEAR = " Set as default", " Clear default"
  local REPLACE = " Replace default" .. " Clear default"

  Reads("with no default", false, "the game's settings", SET, SET)
  Click(site, { right = true })
  Reads("cleared with none", false, "the game's settings", SET, SET)

  Click(site)
  Reads("recorded untouched", true, "these settings", CLEAR, CLEAR)
  Is(Lit(other), true, "another untouched site, lit")
  Is(Site("Farm", 220000, 650000).copy_params, false, "a site started from an untouched default")

  M.Set(site, "priority", 3)
  Reads("changed", false, "other settings", REPLACE, REPLACE)
  Click(site)
  Reads("replaced", true, "these settings", CLEAR, CLEAR)
  Is(Lit(other), false, "another site, once replaced, lit")
  M.Set(site, "priority", 1)
  Click(site, { button = "A" })
  Reads("replaced with A", true, "these settings", CLEAR, CLEAR)
  Click(site)
  Reads("cleared by a click", false, "the game's settings", SET, SET)

  Click(site)
  Click(other, { right = true })
  Reads("cleared from another site", false, "the game's settings", SET, SET)
  Click(site)
  Click(other, { button = "Y" })
  Reads("cleared with Y", false, "the game's settings", SET, SET)

  -- The settings toggled on and off again are stored, and read as before.
  Click(other)
  M.Edit(other, function(params)
    params.notify, params.overtime, params.queued_upgrades = false, false, {}
  end)
  Is(Lit(other), true, "settings toggled back, lit")
  Clear()
end

-- Where the button is: apart on the strip's line, or in a full strip as its next one.
local function ThePlace()
  local farm = Site("Farm", 280000, 650000)
  local bay = Site("DroneFactory", 340000, 650000)

  local function Apart(site)
    return Button(site, function(button)
      return button.parent.Id ~= "idStrip"
    end)
  end

  -- How wide the site's infopanel draws the button: the game scales down a panel a row of which is
  -- wider than its room.
  local function Width(site)
    GetInGameInterface():SetMode("selection")
    SelectObj(site)

    -- The panel is laid out some frames after the selection.
    local width = 0
    for _ = 1, 50 do
      Sleep(100)

      local panel = GetDialog("Infopanel")
      local button = panel and panel.context == site and Panel.DefaultButton(panel)

      width = button and button.box:sizex() or 0
      if width > 0 then
        break
      end
    end

    SelectObj(false)
    return width
  end

  local tech = IsTechResearched
  IsTechResearched = function(id, ...)
    return id == "DronePrinting" or id == "ThePositronicBrain" or tech(id, ...)
  end

  local ok, err = pcall(function()
    Is(Apart(farm), true, "a Farm's button apart from its strip")
    Is(#M.ResearchedOrders(M.View(bay)), 2, "orders a Vehicle Bay offers")
    Is(Apart(bay), false, "a full strip's button apart from it")

    local width = Width(farm)
    Expect(width > 0, "no button on the Farm's infopanel")
    Is(Width(bay), width, "the button's width on a full strip")
  end)

  IsTechResearched = tech
  if not ok then
    error(err, 0)
  end
end

local function TheSave()
  UIColony.WhenBuiltDefaults = {
    Farm = {
      priority = 3,
      selected_crop = { "NoSuchCrop" },
      closed_shifts = "broken",
      no_such_setting = 1,
      uplink_handle = 5,
    },
    School = "broken",
  }

  local site = Site("Farm", 400000, 650000)
  Is(M.View(site).priority, 3, "a default partly unknown, priority")
  Is(site.copy_params.no_such_setting, nil, "a setting the mod has not")
  Is(site.copy_params.uplink_handle, nil, "an uplink in a default")
  Is(Lit(site), true, "a default partly unknown, lit")
  Is(Site("School", 460000, 650000).copy_params, false, "a default that is no table")
  Clear()

  local hub = Site("DroneHub", 100000, 230000)
  local extender = Site("DroneHubExtender", 130000, 230000)
  M.Set(extender, "uplink_handle", hub.handle)
  M.Set(extender, "priority", 3)
  Click(extender)
  Is(UIColony.WhenBuiltDefaults.DroneHubExtender.uplink_handle, nil, "an uplink recorded")
  local next_one = Site("DroneHubExtender", 160000, 230000)
  Is(M.View(next_one).priority, 3, "a new extender's priority")
  Is(M.Get(next_one, "uplink_handle"), nil, "a new extender's uplink")
  Is(Lit(next_one), true, "an extender with another uplink, lit")
end

for name, run in sorted_pairs {
  start = TheStart,
  elevator = TheElevator,
  depots = TheDepots,
  others = TheOthers,
  button = TheButton,
  place = ThePlace,
  save = TheSave,
} do
  local ok, err = pcall(run)
  Expect(ok, name .. " stopped: " .. tostring(err))
  Clear()

  for i = #made, 1, -1 do
    if IsValid(made[i]) then
      DoneObject(made[i])
    end
    made[i] = nil
  end
end

return #failures == 0 and "PASS recorded: defaults start sites, and their button says so"
  or "FAIL recorded:\n  " .. table.concat(failures, "\n  ")
