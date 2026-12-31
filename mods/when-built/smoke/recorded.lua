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
--   the colony  what of a default a tech locks here is left out of a new site, slot by slot, and
--               given to one placed once it is unlocked, its button lit on both.
--   next games  a click is kept for them, building by building, and a new colony starts with a copy
--               of its own; none is under the option off or in a tutorial. What cannot be read or
--               kept costs one log line, and the colony's default stands.
-- It leaves no default behind, and the player's own kept ones as they were: the mod's storage is a
-- stand-in here, but for one round trip through the game's.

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

-- The storage the game gives the mod, in the mod's environment, where a stand-in takes its place:
-- kept, the code it holds, or nil.
local env = table.find_value(ModsLoaded, "id", "WhenBuilt").env
local Read, Write = env.ReadModPersistentData, env.WriteModPersistentData
local kept

local function StandIn(on)
  rawset(env, "ReadModPersistentData", on and function()
    return nil, kept
  end or Read)
  rawset(env, "WriteModPersistentData", on and function(data)
    kept = data
  end or Write)
end

-- The defaults kept for the next games.
local function Kept()
  local _, stored = LuaCodeToTuple(kept or "{}")

  return stored.defaults or empty_table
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
  UIColony.WhenBuiltDefaults = { DroneHub = { UIWorkRadius = 500 } }
  Is(CursorRange(), usual, "the cursor's range under a default over the colony's most")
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

-- Runs fn with each tech that techs names taken as researched or not, by its value there.
local function WithTechs(techs, fn)
  local tech = IsTechResearched

  IsTechResearched = function(id, ...)
    local known = techs[id]
    if known ~= nil then
      return known
    end
    return tech(id, ...)
  end

  local ok, err = pcall(fn)
  IsTechResearched = tech
  if not ok then
    error(err, 0)
  end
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

  WithTechs({ DronePrinting = true, ThePositronicBrain = true }, function()
    Is(Apart(farm), true, "a Farm's button apart from its strip")
    Is(#M.ResearchedOrders(M.View(bay)), 2, "orders a Vehicle Bay offers")
    Is(Apart(bay), false, "a full strip's button apart from it")

    local width = Width(farm)
    Expect(width > 0, "no button on the Farm's infopanel")
    Is(Width(bay), width, "the button's width on a full strip")
  end)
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

-- What TheColony's cases lock and unlock.
local CROPS = { "Wheat", "Corn", "Potatoes" }
local FACTORY = "MachinePartsFactory"
local AMPLIFY, FLOW, AUTOMATION =
  FACTORY .. "_Amplify", FACTORY .. "_MaterialFlowOptimization", FACTORY .. "_Automation"
local BREAKTHROUGH = "FactoryAutomation"
local CHEESE = ResourceProductionRecipes.Processor_Cheese -- DLC norman's.
local ROBOTS = M.SETTINGS_BY_KEY.robot_shifts -- DLC alan's.

local function ColonyCases()
  local x = 100000

  -- What a new site of the building starts with for the setting, its default naming value.
  local function Starts(id, key, value, extra)
    local default = table.copy(extra or empty_table)
    default[key] = value
    UIColony.WhenBuiltDefaults = { [id] = default }

    x = x + 45000
    local site = Site(id, x, 510000)
    Is(Lit(site), true, id .. " under its default, " .. key .. ", lit")
    Is(
      ValueToLuaCode(UIColony.WhenBuiltDefaults[id][key]),
      ValueToLuaCode(value),
      id .. ", its default's own " .. key
    )

    return (site.copy_params or empty_table)[key], site
  end

  local function Reads(got, want, text)
    Is(ValueToLuaCode(got), ValueToLuaCode(want), text)
  end

  -- Crops, one of three locked, then all.
  for _, crop in ipairs(CROPS) do
    CropTechLocks[crop] = nil
  end
  LockCrop("Corn", "WhenBuiltSmoke")
  local got, early = Starts("Farm", "selected_crop", CROPS, { priority = 3 })
  Reads(got, { "Wheat", false, "Potatoes" }, "crops, one locked")
  Is(M.View(early).priority, 3, "crops, one locked, the priority beside")

  LockCrop("Wheat", "WhenBuiltSmoke")
  LockCrop("Potatoes", "WhenBuiltSmoke")
  local bare
  got, bare = Starts("Farm", "selected_crop", CROPS)
  Reads(got, nil, "crops, all locked")
  local first = M.View(bare).selected_crop[1]
  Expect(first and IsCropAvailable(first), "crops, all locked: the site shows " .. tostring(first))
  for _, crop in ipairs(CROPS) do
    UnlockCrop(crop, "WhenBuiltSmoke")
  end
  Is(Lit(bare), false, "a site placed before the unlock, lit after it")
  Reads(Starts("Farm", "selected_crop", CROPS), CROPS, "crops, unlocked")

  -- Upgrades: one unlocked, one of a known tech, one of a hidden breakthrough.
  UIColony:UnlockUpgrade(AMPLIFY)
  UIColony:LockUpgrade(FLOW)
  UIColony:LockUpgrade(AUTOMATION)
  if GetTechState(BREAKTHROUGH) ~= "hidden" then
    AddPresetLockStateReason(Techs[BREAKTHROUGH], "hidden", "WhenBuiltSmoke", false, UIPlayer)
  end

  local all = { [AMPLIFY] = true, [FLOW] = true, [AUTOMATION] = true }
  local known = { [AMPLIFY] = true, [FLOW] = true }
  WithTechs({ [BREAKTHROUGH] = false, MaterialFlowOptimization = false }, function()
    for level, want in sorted_pairs {
      ["Known Techs"] = known,
      Hidden = { [AMPLIFY] = true },
      All = all,
    } do
      Panel.SetLevel(level)
      for _, key in ipairs { "queued_upgrades", "notify_upgrades" } do
        Reads(Starts(FACTORY, key, all), want, key .. " under " .. level)
      end
    end

    -- Recorded whole by the site that holds it, which then shows its default.
    Panel.SetLevel("Known Techs")
    UIColony.WhenBuiltDefaults = nil
    x = x + 45000
    local holder = Site(FACTORY, x, 510000)
    M.Edit(holder, function(own)
      own.queued_upgrades = table.copy(all)
    end)
    Click(holder)
    Is(Lit(holder), true, "a site holding a secret upgrade, recorded, lit")
    Reads(UIColony.WhenBuiltDefaults[FACTORY].queued_upgrades, all, "its default's upgrades")
  end)

  -- What a tech lets a Vehicle Bay build, and a School teach.
  local queue = { "Drone", "Android", "Drone" }
  local rover = "RCTransportBuilding"
  GetRoverConstructionOptions = function()
    return { BuildingTemplates[rover] }
  end
  WithTechs({ DronePrinting = true, ThePositronicBrain = false, RoverPrinting = false }, function()
    Reads(Starts("DroneFactory", "construction_queue", queue), { "Drone", "Drone" }, "orders")
    Reads(Starts("DroneFactory", "rover_construction_class", rover), nil, "a Rover locked")
  end)
  WithTechs({ DronePrinting = true, ThePositronicBrain = true, RoverPrinting = true }, function()
    Reads(Starts("DroneFactory", "construction_queue", queue), queue, "orders, unlocked")
    Reads(Starts("DroneFactory", "rover_construction_class", rover), rover, "a Rover unlocked")
  end)
  for _, known in ipairs { false, true } do
    WithTechs({ DreamSimulation = known, InterplanetaryLearning = known }, function()
      local extra = const.SchoolExtraTraits[1]
      local text = known and ", unlocked" or ", locked"

      Reads(Starts("School", "trait1", "Dreamer"), known and "Dreamer" or nil, "Dreamer" .. text)
      Reads(Starts("School", "trait2", extra), known and extra or nil, extra .. text)
      Reads(Starts("School", "trait3", "Nerd"), "Nerd", "Nerd" .. text)
    end)
  end
  WithTechs({ DreamSimulation = true }, function()
    LockTrait("Dreamer", "WhenBuiltSmoke")
    Reads(Starts("School", "trait1", "Dreamer"), nil, "Dreamer, a locked trait")
  end)

  -- A resource locked where the station copied stands is on Remove in the depots' key.
  local pending, station = Starts("StationSmall", "storage_modes", { Metals = "remove" })
  Reads(pending, { Metals = "remove" }, "a station's pending removal")
  Is(M.View(station):GetTransportState("Metals"), "disabled", "a station's pending removal, shown")

  -- More than the colony's hubs take.
  local _, wide = Starts("DroneHub", "UIWorkRadius", 500)
  Is(wide.copy_params.UIWorkRadius, M.View(wide).service_area_max, "a hub's range, its most")
  local _, full = Starts("ShuttleHub", "queued_shuttles_for_construction", 50)
  Is(
    M.View(full).queued_shuttles_for_construction,
    M.ShuttleRoom(M.View(full)),
    "Shuttles, its most"
  )

  -- Robots shifts, which go back to colonists, their slots open: where they are locked, under the
  -- law that closes them beside a colonist one too, and without their setting, as without the DLC.
  if ROBOTS then
    local robots, max = { true, false, false }, BuildingTemplates.MetalsExtractor.max_workers
    local shifts = { closed_shifts = { false, false, true }, closed_workplaces = { max, 1, max } }

    local function Shifts(want, slots, text)
      local shift, mine = Starts("MetalsExtractor", "robot_shifts", robots, shifts)

      Reads(shift, want, "Robots shifts, " .. text)
      Reads(mine.copy_params.closed_workplaces, slots, "their colonists' slots, " .. text)
    end

    WithTechs({ Robots = false }, function()
      Shifts(nil, { 0, 1, max }, "locked")
      ActiveLaws.Policy_RobotUse_FullAutomation = true
      Shifts(nil, { 0, 1, max }, "locked under Full Automation")
      ActiveLaws.Policy_RobotUse_FullAutomation = nil
    end)
    WithTechs({ Robots = true }, function()
      Shifts(robots, { max, 1, max }, "unlocked")
    end)
    ROBOTS.check = function()
      return "injected"
    end
    M.Validate()
    Shifts(nil, { 0, 1, max }, "with no setting")
  end

  -- Plants the ground is not ready for. Grass needs more of it than Lichen.
  ForestationPlant.CheckHarvestRequirements = function(_, plant)
    return plant.id == "Lichen"
  end
  Reads(
    Starts("ForestationPlant", "harvest_type", { "Grass", "Lichen", "None" }),
    { "None", "Lichen", "None" },
    "plants, one out of reach"
  )
  Reads(
    Starts("ForestationPlant", "harvest_type", { "Grass", "None", "None" }),
    nil,
    "plants, all out of reach"
  )

  if IsDlcAvailable("norman") then
    local id = CHEESE.id

    Reads(Starts(CHEESE.Building, "selected_recipes", { id }), { id }, "a recipe, unlocked")
    AddPresetLockStateReason(CHEESE, "locked", "WhenBuiltSmoke", false, UIPlayer)
    Reads(Starts(CHEESE.Building, "selected_recipes", { id }), nil, "a recipe, locked")
  end
end

-- Runs the cases, then puts back what they change, should one throw too.
local function TheColony()
  local locks, unlocked = {}, {}
  for _, crop in ipairs(CROPS) do
    locks[crop] = CropTechLocks[crop]
  end
  for _, id in ipairs { AMPLIFY, FLOW, AUTOMATION } do
    unlocked[id] = UIColony:IsUpgradeUnlocked(id)
  end
  local options, check = GetRoverConstructionOptions, ForestationPlant.CheckHarvestRequirements
  local law = ActiveLaws.Policy_RobotUse_FullAutomation

  local ok, err = pcall(ColonyCases)

  GetRoverConstructionOptions, ForestationPlant.CheckHarvestRequirements = options, check
  Panel.SetLevel("Known Techs")
  for _, crop in ipairs(CROPS) do
    CropTechLocks[crop] = locks[crop]
  end
  for id, was in pairs(unlocked) do
    UIColony[was and "UnlockUpgrade" or "LockUpgrade"](UIColony, id)
  end
  UnlockTrait("Dreamer", "WhenBuiltSmoke")
  ActiveLaws.Policy_RobotUse_FullAutomation = law
  if ROBOTS then
    ROBOTS.check = nil
    M.Validate()
  end
  RemovePresetLockStateReason(Techs[BREAKTHROUGH], "hidden", "WhenBuiltSmoke", UIPlayer)
  if CHEESE then
    RemovePresetLockStateReason(CHEESE, "locked", "WhenBuiltSmoke", UIPlayer)
  end

  if not ok then
    error(err, 0)
  end
end

local function TheNextGames()
  local site = Site("Farm", 520000, 650000)

  local function Text()
    return Button(site, function(button)
      return Panel.Plain(button:GetRolloverText(), site)
    end)
  end
  local LATER = "in this game and those you start later"

  local function Logged(text, fn)
    local first = #ModMessageLog
    fn()

    return SmrPlay.Logged(text, first)
  end

  kept = TupleToLuaCode { defaults = { NoSuchBuilding = { priority = 1 } } }
  M.Set(site, "priority", 3)
  Click(site)
  Is((Kept().Farm or empty_table).priority, 3, "recorded, kept for the next games")
  Is((Kept().NoSuchBuilding or empty_table).priority, 1, "another building's, kept")
  Expect(Text():find(LATER, 1, true), "the button does not name the next games: " .. Text())

  -- A new colony.
  Clear()
  M.StartColony()
  local own = UIColony.WhenBuiltDefaults or empty_table
  Is((own.Farm or empty_table).priority, 3, "a new colony's default")
  Is((own.NoSuchBuilding or empty_table).priority, 1, "its default of a building it lacks")
  Is(M.View(Site("Farm", 580000, 650000)).priority, 3, "a new colony's site, priority")

  -- One started already.
  UIColony.WhenBuiltDefaults = { Farm = { priority = 1 } }
  M.StartColony()
  Is(UIColony.WhenBuiltDefaults.Farm.priority, 1, "the default of a colony with its own")
  Is(UIColony.WhenBuiltDefaults.NoSuchBuilding, nil, "another given to it")

  -- With no default of its own to clear, one started already leaves the next games theirs.
  UIColony.WhenBuiltDefaults = nil
  Click(site, { right = true })
  Is((Kept().Farm or empty_table).priority, 3, "a right click with no default, what is kept")

  UIColony.WhenBuiltDefaults = { Farm = { priority = 1 } }
  Click(site, { right = true })
  Is(Kept().Farm, nil, "cleared, kept for the next games")
  Expect(Kept().NoSuchBuilding, "a clear took another building's")

  -- Under the option off, then in a tutorial: this game alone, both ways.
  local function Apart(text)
    local before = kept

    Clear()
    M.StartColony()
    Is(UIColony.WhenBuiltDefaults, nil, text .. ", a new colony's defaults")
    Click(site)
    Is(UIColony.WhenBuiltDefaults.Farm.priority, 3, text .. ", the colony's default")
    Click(site)
    Is(UIColony.WhenBuiltDefaults.Farm, nil, text .. ", the colony's default cleared")
    Is(kept, before, text .. ", what is kept")
    Expect(not Text():find(LATER, 1, true), text .. ", the button names the next games")
  end

  Panel.SetOption("KeepDefaults", false)
  local ok, err = pcall(Apart, "the option off")
  Panel.SetOption("KeepDefaults", true)
  Expect(ok, "the option off stopped: " .. tostring(err))

  g_Tutorial = { SuppressedPopups = {} }
  ok, err = pcall(Apart, "in a tutorial")
  g_Tutorial = false
  Expect(ok, "in a tutorial stopped: " .. tostring(err))

  -- What cannot be read, then what cannot be kept.
  for _, broken in ipairs { "{ defaults = ", "5", "{ defaults = 5 }" } do
    kept = broken
    Clear()
    Is(Logged("defaults kept for new games not read", M.StartColony), 1, broken .. ", log lines")
    Is(UIColony.WhenBuiltDefaults, nil, broken .. ", a new colony's defaults")
    Click(site)
    Is((Kept().Farm or empty_table).priority, 3, broken .. ", recorded over it")
  end

  Clear()
  rawset(env, "WriteModPersistentData", function()
    return "injected refusal"
  end)
  local lines = Logged("default of Farm not kept for new games", function()
    Click(site)
  end)
  StandIn(true)
  Is(lines, 1, "a refused default, log lines")
  Is(UIColony.WhenBuiltDefaults.Farm.priority, 3, "a refused default, the colony's")

  -- Through the game's own storage, what the player keeps there put back.
  Clear()
  StandIn(false)
  local _, players = Read()
  ok, err = pcall(function()
    Click(site)
    Clear()
    M.StartColony()
    Is(
      ((UIColony.WhenBuiltDefaults or empty_table).Farm or empty_table).priority,
      3,
      "a new colony's default, through the game's storage"
    )
  end)
  Write(players or TupleToLuaCode { defaults = {} })
  StandIn(true)
  Expect(ok, "the game's storage stopped: " .. tostring(err))
end

StandIn(true)

for name, run in sorted_pairs {
  colony = TheColony,
  next_games = TheNextGames,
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

StandIn(false)

return #failures == 0 and "PASS recorded: defaults start sites, and their button says so"
  or "FAIL recorded:\n  " .. table.concat(failures, "\n  ")
