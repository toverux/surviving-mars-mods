-- Builds the When Built rows for a site of every building template, off screen, and lists the
-- templates whose rows recorded a failure (tools/game.sh smoke runs it after check.lua). It also
-- fails on a construction site class with a Complete of its own that is not classified: in
-- CALLS_THROUGH below if it runs ConstructionSite.Complete, else in WhenBuilt.OWN_COMPLETE, whose
-- sites get no When Built section. Group leaders complete their member sites.

local CALLS_THROUGH = {
  TunnelConstructionSite = true,
  ConstructionGroupLeader = true,
  FreightStationConstructionGroup = true,
  TrainTrackConstructionGroupLeader = true,
}

local failures, count = {}, 0
ClassDescendantsList("ConstructionSite", function(name, class)
  if
    class.Complete ~= ConstructionSite.Complete
    and not CALLS_THROUGH[name]
    and not IsKindOfClasses(class, WhenBuilt.OWN_COMPLETE)
  then
    failures[#failures + 1] = name .. ": a Complete of its own, not classified"
  end
end)

-- Tags that format a translated text; any other bare <tag> left in it is one nothing filled.
local FORMAT_TAGS = { newline = true, left = true, right = true, center = true, hide = true }

-- The texts a window shows, as the game translates them, with the window's context.
local TEXTS = {
  "GetTitle",
  "GetTitleRight",
  "GetRolloverTitle",
  "GetRolloverText",
  "GetRolloverHint",
  "GetRolloverHintGamepad",
}

local function UnfilledTags(id, win)
  local found = {}
  for _, getter in ipairs(TEXTS) do
    local text = win[getter] and win[getter](win)
    if text and text ~= "" then
      for tag in TTranslate(text, win.context):gmatch("<([%a_][%w_]*)>") do
        if not FORMAT_TAGS[tag] then
          found[#found + 1] = id .. ": " .. getter .. " leaves <" .. tag .. "> unfilled"
        end
      end
    end
  end
  return found
end

for id in sorted_pairs(BuildingTemplates) do
  local ok, site = pcall(PlaceConstructionSite, UICity, id, point(150000, 470000), 0)
  if ok and IsValid(site) then
    count = count + 1

    local _, class = WhenBuilt.View(site)
    local before = table.copy(WhenBuilt.failures)
    local window = XWindow:new({}, terminal.desktop)
    sectionConstructionSite.WhenBuiltAddSections(window, site)

    -- A range slider sits where its title says (a range outside its bounds gets no slider), and
    -- every text fills its tags. The traits filter row is on the sites with the dome policy rows,
    -- above them.
    local rows, filter_at, immigration_at = 0, nil, nil
    local function walk(win, section)
      if IsKindOf(win, "InfopanelSection") then
        section = win
      end
      if IsKindOf(win, "InfopanelActiveSection") then
        rows = rows + 1
        filter_at = TGetID(win:GetTitle()) == 362 and rows or filter_at -- Filter by Traits
        immigration_at = TGetID(win:GetRolloverTitle()) == 364 and rows or immigration_at
      end
      if win.GetRolloverText then -- Sections, rows, slot icons.
        table.iappend(failures, UnfilledTags(id, win))
      end

      if
        IsKindOf(win, "InfopanelSlider")
        and section
        and tostring(win.Scroll) ~= TTranslate(section:GetTitleRight())
      then
        failures[#failures + 1] = id
          .. ": a range slider at "
          .. win.Scroll
          .. ", titled "
          .. TTranslate(section:GetTitleRight())
      end
      for _, child in ipairs(win) do
        walk(child, section)
      end
    end
    walk(window)
    window:delete()
    DoneObject(site)

    if
      (filter_at ~= nil) ~= (immigration_at ~= nil)
      or filter_at and (filter_at > immigration_at or not IsKindOf(class, "Dome"))
    then
      failures[#failures + 1] = id
        .. ": the Filter by Traits row is at "
        .. tostring(filter_at)
        .. ", Immigration at "
        .. tostring(immigration_at)
    end

    for context, n in pairs(WhenBuilt.failures) do
      if n ~= before[context] then
        failures[#failures + 1] = id .. ": " .. context
      end
    end
  end
end

-- The range slider: a controller's shoulder buttons step it (the game's own handler needs BindTo),
-- the site's range preview follows it, and so does its rollover: the range the mod passes wins over
-- the View's, which a drone hub reads from work_radius, a field the site does not store.
for _, id in ipairs { "TriboelectricScrubber", "DroneHub" } do
  local site = PlaceConstructionSite(UICity, id, point(150000, 470000), 0)
  local window, slider, section = XWindow:new({}, terminal.desktop)
  sectionConstructionSite.WhenBuiltAddSections(window, site)

  local function walk(win, parent)
    if IsKindOf(win, "InfopanelSection") then
      parent = win
    end
    if IsKindOf(win, "InfopanelSlider") then
      slider, section = win, parent
    end
    for _, child in ipairs(win) do
      walk(child, parent)
    end
  end
  walk(window)
  ShowObjHexRange(site)

  local before = slider and slider.Scroll
  if slider then
    slider:OnShortcut(before < slider.Max and "RightShoulder" or "LeftShoulder", "gamepad")
  end

  local scroll = slider and slider.Scroll
  local range = GetHexRange(site, "GetSelectionRadiusScale")
  local discs = range and range:CalcDiscs()
  if not slider or scroll == before then
    failures[#failures + 1] = id .. ": a shoulder button did not step the range"
  elseif not (discs and discs[1] and discs[1]:z() == scroll) then
    failures[#failures + 1] = id .. ": the range preview does not follow the range"
  elseif not TTranslate(section:GetRolloverText(), site):find("%f[%d]" .. scroll .. "%f[%D]") then
    failures[#failures + 1] = id .. ": the range rollover does not say " .. scroll
  end

  HideObjHexRanges(site)
  window:delete()
  DoneObject(site)
end

-- A site stands in for its building: the recipe picker's rollover reads its output and stock, and
-- the Copy button copies the settings set on it, its construction priority going to the sites
-- placed from the copy (ConstructionController:Place passes the copy as copy_params).
local bakery = PlaceConstructionSite(UICity, "Bakery", point(150000, 470000), 0)
local ok, amount, stored = pcall(function()
  return bakery:GetRecipeOutputAmount(1000), bakery:GetStoredResourceAmount("Food")
end)

if not ok or type(amount) ~= "number" or stored ~= 0 then
  failures[#failures + 1] = "Bakery: the recipe rollover's calls on a site give "
    .. tostring(amount)
    .. ", "
    .. tostring(stored)
end

bakery:SetPriority(3) -- Construction priority: not the building's.
if bakery:GetCopyParams().priority ~= nil then
  failures[#failures + 1] = "Bakery: a copied site carries its construction priority"
end

WhenBuilt.Params(bakery).priority = 1
if bakery:GetCopyParams().priority ~= 1 then
  failures[#failures + 1] = "Bakery: a copied site drops its settings"
end

-- A site placed from a copied site, then one placed from a copied building.
local built = PlaceBuildingIn("Bakery", MainMap, { city = UICity })

built:SetPos(point(240000, 470000))
built:SetPriority(3) -- The building's priority: not a construction one.

for _, case in ipairs { { bakery, 3 }, { built, 2 } } do
  local copy = PlaceConstructionSite(
    UICity,
    "Bakery",
    point(195000, 470000),
    0,
    { copy_params = case[1]:GetCopyParams() }
  )

  if copy.priority ~= case[2] then
    failures[#failures + 1] = "Bakery: a site placed from a copied "
      .. case[1].class
      .. " has construction priority "
      .. tostring(copy.priority)
      .. ", not "
      .. case[2]
  end

  DoneObject(copy)
end

DoneObject(built)
DoneObject(bakery)

-- A site placed from a copied elevator site: the game places both its ends from params of its own,
-- the copy going to their group's leader (ElevatorBase:PlaceConstructionSite).
local elevator = Elevator:PlaceConstructionSite(UICity, "Elevator", point(100000, 470000), 0, {})

elevator:SetPriority(3)

local copy = Elevator:PlaceConstructionSite(
  UICity,
  "Elevator",
  point(100000, 470000),
  0,
  { copy_params = elevator:GetCopyParams() }
)

for _, site in ipairs(copy.construction_group) do
  if site.priority ~= 3 then
    failures[#failures + 1] = "Elevator: a site placed from a copied site has construction priority "
      .. tostring(site.priority)
      .. ", not 3"
  end
end

for _, group in ipairs { elevator.construction_group, copy.construction_group } do
  for _, site in ipairs(table.icopy(group)) do
    DoneObject(site)
  end
end

-- The On/Off rollover reports the value set, not the site's own status (a dome's updater replaces
-- the text), and its gamepad hint is the A line and one Y line, counted by line: a PlayStation
-- pad's Y is Triangle.
for _, id in ipairs { "MachinePartsFactory", "DomeMicro" } do
  local site = PlaceConstructionSite(UICity, id, point(150000, 470000), 0)
  WhenBuilt.Params(site).ui_working = false

  local window, text, gamepad = XWindow:new({}, terminal.desktop)
  sectionConstructionSite.WhenBuiltAddSections(window, site)

  local function walk(win)
    if
      IsKindOf(win, "InfopanelActiveSection") and TGetID(win:GetRolloverTitle()) == 627191661712
    then
      text = TTranslate(win:GetRolloverText(), site)
      gamepad = TTranslate(win:GetRolloverHintGamepad(), site)
    end
    for _, child in ipairs(win) do
      walk(child)
    end
  end
  walk(window)

  local status = TTranslate(WhenBuilt.View(site):GetUIWorkingStatus(), site)
  if not (text and text:find(status, 1, true)) then
    failures[#failures + 1] = id .. ": the On/Off rollover does not say " .. status
  end
  if not gamepad or select(2, gamepad:gsub("<newline>", "")) ~= 1 then
    failures[#failures + 1] = id
      .. ": the On/Off gamepad hint is not two lines: "
      .. tostring(gamepad)
  end

  window:delete()
  DoneObject(site)
end

-- The resource rows of a When Built section, by resource.
local function ResourceRowsOf(window)
  local rows = {}

  for _, win in ipairs(window) do
    local title = IsKindOf(win, "InfopanelActiveSection") and TGetID(win:GetRolloverTitle())

    for res, def in pairs(Resources) do
      if title and title == TGetID(def.display_name) then
        rows[res] = win
      end
    end
  end

  return rows
end

-- A depot site has a row per resource the depot stores, with the game's storage mode icon, and a
-- Space Elevator site, whose built panel has no storage section, none.
local DEPOT_RESOURCES = {
  SmrDevDepot = { "Metals", "Concrete", "Polymers", "Fuel" },
  SmrDevDump = { "WasteRock" },
  SmrDevFoodDepot = { "Herbs", "Meat" },
}
for _, id in ipairs { "SmrDevDepot", "SmrDevDump", "SmrDevFoodDepot", "SpaceElevator" } do
  if not BuildingTemplates[id] then
    goto next
  end -- SmrDevFoodDepot without its DLC.

  local site = PlaceConstructionSite(UICity, id, point(150000, 470000), 0)
  local window = XWindow:new({}, terminal.desktop)

  sectionConstructionSite.WhenBuiltAddSections(window, site)

  local rows = ResourceRowsOf(window)

  if id == "SpaceElevator" and next(rows) then
    failures[#failures + 1] = "SpaceElevator: a site has resource rows"
  end
  for _, res in ipairs(DEPOT_RESOURCES[id] or empty_table) do
    local image = rows[res] and rows[res].idIcon:GetImage()

    if image ~= "UI/IconsRemaster/Sections/auto_store.tga" then
      failures[#failures + 1] = id .. ": the " .. res .. " row is " .. tostring(image)
    end
  end

  window:delete()
  DoneObject(site)
  ::next::
end

-- A train station site has a row per resource with the station's icons and hints, which offer no
-- Shift+click nor the gamepad's X, its groups opening one at a time.
do
  local site = PlaceConstructionSite(UICity, "StationSmall", point(150000, 470000), 0)

  WhenBuilt.Params(site).transport_states = { Metals = "stockpile", Polymers = "disabled" }

  SetLastExpandedResourceGroup(false) -- The first group opens.

  local window = XWindow:new({}, terminal.desktop)

  sectionConstructionSite.WhenBuiltAddSections(window, site)

  local rows = ResourceRowsOf(window)

  local ICONS = {
    Metals = "UI/IconsRemaster/Sections/stockpile.png",
    Concrete = "UI/IconsRemaster/Sections/resource_accept.png",
    Polymers = "UI/IconsRemaster/Sections/resource_no_accept.png",
  }

  for res, icon in sorted_pairs(ICONS) do
    local image = rows[res] and rows[res].idIcon:GetImage()

    if image ~= icon then
      failures[#failures + 1] = "StationSmall: the " .. res .. " row is " .. tostring(image)
    end
  end

  local metals = rows.Metals
  local hint = metals and TTranslate(metals:GetRolloverHint(), site) or ""
  local gamepad = metals and TTranslate(metals:GetRolloverHintGamepad(), site) or ""

  if hint:find("Shift", 1, true) or gamepad:find("ButtonX", 1, true) or not hint:find("Ctrl") then
    failures[#failures + 1] = "StationSmall: the Metals row's hints are "
      .. hint
      .. " / "
      .. gamepad
  end

  -- Metals is a Basic Resource, Polymers an Advanced one.
  local function Open()
    return rows.Metals:GetVisible(), rows.Polymers:GetVisible()
  end

  local header

  for _, win in ipairs(window) do
    local title = IsKindOf(win, "InfopanelActiveSection") and win:GetTitle()

    if title and TGetID(title) == TGetID(Resources.AdvancedResources.display_name) then
      header = win
    end
  end

  local basic_first, advanced_first = Open()
  local basic_opened, advanced_opened, advanced_closed

  if header then
    header:OnActivate(site)
    basic_opened, advanced_opened = Open()
    header:OnActivate(site)
    _, advanced_closed = Open()
  end

  if
    not (basic_first and not advanced_first)
    or basic_opened
    or not advanced_opened
    or advanced_closed
  then
    failures[#failures + 1] = "StationSmall: the resource groups do not open one at a time"
  end

  window:delete()
  DoneObject(site)
end

-- A passenger station site has no resource rows, and neither has a line joining a built freight
-- station, which takes the station's own.
do
  local q, r = WorldToHex(point(450000, 570000))
  local first =
    FreightStation:PlaceConstructionSite(UICity, "FreightStation", point(HexToWorld(q, r)), 0, {})

  first.merge_leader:Complete(true)

  local station = first.merge_leader.merge_parent

  local line = FreightStation:PlaceConstructionSite(
    UICity,
    "FreightStation",
    point(HexToWorld(q, r + 2)),
    0,
    {}
  )
  local passenger = PlaceConstructionSite(UICity, "PassengerStation", point(150000, 470000), 0)

  for name, site in sorted_pairs { ["joining line"] = line, PassengerStation = passenger } do
    local window = XWindow:new({}, terminal.desktop)
    sectionConstructionSite.WhenBuiltAddSections(window, site)

    if next(ResourceRowsOf(window)) then
      failures[#failures + 1] = name .. ": a site has resource rows"
    end
    if name == "joining line" and not WhenBuilt.JoinsBuilt(line) then
      failures[#failures + 1] = "joining line: does not join the built freight station"
    end

    window:delete()
  end

  local leader = line.merge_leader

  leader:ReturnResources()
  DoneObject(line)
  DoneObject(leader)
  DoneObject(passenger)
  DoneObject(station)
end

-- A copy carries the copied building's range: the construction cursor previews it, and the
-- template's range without one.
local controller = GetConstructionController("construction")
local RADIUS_CASES = { { { UIWorkRadius = 12 }, 12 }, { nil, DroneHub:GetSelectionRadiusScale() } }
for _, case in ipairs(RADIUS_CASES) do
  controller:Activate("DroneHub", { copy_params = case[1] })

  local activated = controller.cursor_obj.GetSelectionRadiusScale
  controller:RecreateCursorObj(controller.cursor_obj:GetEntity())

  local recreated = controller.cursor_obj.GetSelectionRadiusScale
  controller:Deactivate()

  if activated ~= case[2] or recreated ~= case[2] then
    failures[#failures + 1] = "DroneHub: the copy cursor previews "
      .. tostring(activated)
      .. " then "
      .. tostring(recreated)
      .. ", not "
      .. case[2]
  end
end

-- The row of site's When Built section whose title has id.
local function FindRow(window, id)
  local found
  local function walk(win)
    local text = IsKindOf(win, "InfopanelActiveSection") and win:GetTitle()
    if text and text ~= "" and TGetID(text) == id then
      found = found or win
    end
    for _, child in ipairs(win) do
      walk(child)
    end
  end
  walk(window)
  return found
end

-- Heavy Workload is disabled while every shift is a Robots one, as the game's row is.
if WhenBuilt.SETTINGS_BY_KEY.robot_shifts then
  for _, robots in ipairs { { true, true, true }, { true, false, false } } do
    local site = PlaceConstructionSite(UICity, "MachinePartsFactory", point(150000, 470000), 0)
    local params = WhenBuilt.Params(site)
    params.robot_shifts, params.closed_shifts = robots, { false, false, false }

    local window = XWindow:new({}, terminal.desktop)
    sectionConstructionSite.WhenBuiltAddSections(window, site)

    local row = FindRow(window, 701688904107) -- Heavy Workload
    local all = robots[2]

    if not row or row:GetEnabled() == all then
      failures[#failures + 1] = "MachinePartsFactory: with Robots shifts "
        .. table.concat(table.map(robots, tostring), ",")
        .. ", Heavy Workload is "
        .. (row and (row:GetEnabled() and "enabled" or "disabled") or "missing")
    end

    window:delete()
    DoneObject(site)
  end
end

-- Under the law forbidding Heavy Workload, the row draws the value a site carries, and a click
-- turns it off but never on, as the game's ToggleOvertime.
local workload = LawDefs.Policy_HeavyWorkload_Protection
if workload then
  local active = ActiveLaws.Policy_HeavyWorkload_Protection
  for _, carried in ipairs { true, false } do
    local site = PlaceConstructionSite(UICity, "MachinePartsFactory", point(150000, 470000), 0)
    WhenBuilt.Params(site).overtime = carried

    ActiveLaws.Policy_HeavyWorkload_Protection = workload
    local window = XWindow:new({}, terminal.desktop)
    local ok, row, drawn = pcall(function()
      sectionConstructionSite.WhenBuiltAddSections(window, site)

      local row = FindRow(window, 701688904107) -- Heavy Workload
      local drawn = row and row.idIcon:GetRow()

      if row then
        row:OnActivate(site, false)
      end
      return row, drawn
    end)
    ActiveLaws.Policy_HeavyWorkload_Protection = active

    local problem = not ok and tostring(row)
      or not row and "is missing"
      or drawn ~= (carried and 2 or 1) and "draws it wrong"
      or WhenBuilt.View(site).overtime and "leaves it on after a click"

    if problem then
      failures[#failures + 1] = "MachinePartsFactory: under Policy_HeavyWorkload_Protection, with "
        .. "Heavy Workload "
        .. tostring(carried)
        .. ", the row "
        .. problem
    end

    window:delete()
    DoneObject(site)
  end
end

-- Under the law forbidding services in connected Domes, the service row looks forbidden and has no
-- hints, as the game's, whatever the value set.
local law = LawDefs.Policy_Services_DomeFocused
if law then
  local active = ActiveLaws.Policy_Services_DomeFocused
  for _, allowed in ipairs { true, false } do
    local site = PlaceConstructionSite(UICity, "DomeMicro", point(150000, 470000), 0)
    WhenBuilt.Params(site).allow_service_in_connected = allowed

    ActiveLaws.Policy_Services_DomeFocused = law
    local window = XWindow:new({}, terminal.desktop)
    local ok, err = pcall(sectionConstructionSite.WhenBuiltAddSections, window, site)
    ActiveLaws.Policy_Services_DomeFocused = active

    local row = ok and FindRow(window, TGetID(Dome.GetUIServiceInConnectedText()))

    if
      not row
      or row.idIcon:GetImage() ~= "UI/IconsRemaster/Sections/service_in_connected_domes_off.png"
      or row:GetRolloverHint() ~= ""
      or row:GetRolloverHintGamepad() ~= ""
    then
      failures[#failures + 1] = "DomeMicro: under Policy_Services_DomeFocused, with services "
        .. tostring(allowed)
        .. ", the service row "
        .. (row and "looks allowed or has hints" or "is missing " .. tostring(err or ""))
    end

    window:delete()
    DoneObject(site)
  end
end

-- A depot's site offers Copy as the depot does, the game refusing it on the site alone, and another
-- site of a template not counted as a building still does not. The game's own depots: the dev ones
-- have no build menu preset, which CanCopy requires. The fixture has landed no rocket, which keeps
-- the build menu locked, CanCopy included.
local COPIES = {
  UniversalStorageDepot = true,
  StorageMetals = true,
  WasteRockDumpBig = true,
  RCRoverBuilding = false,
}
local unlocked = g_UnlockedMenuAfterLanding
g_UnlockedMenuAfterLanding = true

for id, expected in sorted_pairs(COPIES) do
  local site = PlaceConstructionSite(UICity, id, point(150000, 470000), 0)
  local copies = site:CanCopy()

  if copies ~= expected then
    failures[#failures + 1] = id .. ": a site's CanCopy is " .. tostring(copies)
  end

  DoneObject(site)
end

g_UnlockedMenuAfterLanding = unlocked

return (#failures == 0 and "PASS" or "FAIL")
  .. " panels of "
  .. count
  .. " sites"
  .. (#failures > 0 and "\n" .. table.concat(failures, "\n") or "")
