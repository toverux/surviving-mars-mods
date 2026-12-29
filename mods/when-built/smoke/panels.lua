-- Builds the When Built section for a site of every building template, off screen, and lists the
-- templates whose controls recorded a failure (tools/game.sh smoke runs it after check.lua). It
-- also fails on a construction site class with a Complete of its own that is not classified: in
-- COVERED below if it runs ConstructionSite.Complete or the mod hooks it, else in
-- WhenBuilt.OWN_COMPLETE, whose sites get no When Built section. Group leaders complete their
-- member sites. A switch or valve's site stands on no cable or pipe here, and has no section
-- (switch.lua).

local COVERED = {
  GridSwitchConstructionSite = true,
  TunnelConstructionSite = true,
  ConstructionGroupLeader = true,
  FreightStationConstructionGroup = true,
  TrainTrackConstructionGroupLeader = true,
  -- The projects (projects.lua).
  LandscapeConstructionSiteBase = true,
  LandscapeConstructionSite = true,
  ClearWasteRockConstructionSite = true,
  TerrainPaintConstructionSite = true,
  BlastMiningConstructionSite = true,
}

local failures, count, titled = {}, 0, 0
ClassDescendantsList("ConstructionSite", function(name, class)
  if
    class.Complete ~= ConstructionSite.Complete
    and not COVERED[name]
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

-- What the finished building's panel shows, read off the game: Notify first, the buttons of its
-- strip from the left, the mod's order buttons moved last, then the sections under it from the top.
-- checks/order.ts pins the order for every building. The upgrades still locked count, as a player
-- knows of a tech for one of each building here that has some.
local ORDERS = {
  DomeBasic = "notify traits_filter priority ui_working birth_policy allow_work_in_connected "
    .. "allow_service_in_connected accept_colonists",
  DroneFactory = "notify priority ui_working specialist_enforce_mode construction_queue "
    .. "queued_upgrades rover_construction_class construction_queue overtime closed_shifts",
  DroneHubExtender = "notify uplink_handle priority ui_working uplink_handle",
  Elevator = "notify priority ui_working user_include_in_lrt UIWorkRadius resource_storage_states",
  Farm = "notify priority ui_working specialist_enforce_mode queued_upgrades selected_crop "
    .. "overtime closed_shifts",
  ForestationPlant = "notify priority ui_working harvest_type UIRange",
  MicroGHabitat = "notify traits_filter priority ui_working accept_colonists "
    .. "closed_residence_slots",
  NaturalistHabitat = "notify traits_filter priority ui_working accept_colonists "
    .. "closed_residence_slots",
  Hotel = "notify priority ui_working filter_residents queued_upgrades closed_residence_slots",
  InsidePasture = "notify priority ui_working specialist_enforce_mode queued_upgrades "
    .. "harvest_type overtime closed_shifts",
  MachinePartsFactory = "notify priority ui_working specialist_enforce_mode queued_upgrades "
    .. "overtime closed_shifts",
  MartianUniversity = "notify priority ui_working training_policy specialization closed_shifts",
  MechanizedDepotConcrete = "notify priority ui_working user_include_in_lrt storage_mode",
  ShuttleHub = "notify transport_mode priority ui_working queued_shuttles_for_construction",
  StationSmall = "notify priority ui_working user_include_in_lrt trains_in_construction "
    .. "queued_upgrades trains_in_construction transport_states",
  TradePad = "notify export_resource import_resource TradeAmount",
}

-- The settings a When Built section shows, top to bottom, each once.
local function Order(window)
  local keys = {}

  for _, control in ipairs(WhenBuiltPanel.Controls(window)) do
    if control.WhenBuiltSetting ~= keys[#keys] then
      keys[#keys + 1] = control.WhenBuiltSetting
    end
  end

  return table.concat(keys, " ")
end

for id in sorted_pairs(BuildingTemplates) do
  -- A template with no class, such as the nameless one a mod can add, raises once its site is on the
  -- map, and the site left behind breaks the game's construction cursor for the steps after.
  local ok, site = false, nil
  if WhenBuiltPanel.TemplateClass(id) then
    ok, site = pcall(PlaceConstructionSite, UICity, id, point(150000, 470000), 0)
  end
  if ok and IsValid(site) then
    count = count + 1

    local _, class = WhenBuilt.View(site)
    local before = table.copy(WhenBuilt.failures)
    local window = WhenBuiltPanel.Open(site)

    -- A range slider sits where its title says (a range outside its bounds gets no slider), and
    -- every text fills its tags. A trade pad's amount is no range (trade.lua).
    local function walk(win, section)
      if IsKindOf(win, "InfopanelSection") then
        section = win
      end
      if win.GetRolloverText then -- Sections, rows, slot icons.
        table.iappend(failures, UnfilledTags(id, win))
      end

      if
        IsKindOf(win, "InfopanelSlider")
        and section
        and rawget(section, "WhenBuiltSetting") ~= "TradeAmount"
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

    -- The sites of a Dome that shelters colonists and of a Habitat have the traits filter and
    -- Immigration, with the texts of their own building's section, and no other site has.
    local button = WhenBuiltPanel.Control(window, "traits_filter")
    local row = WhenBuiltPanel.Control(window, "accept_colonists")
    local filter, immigration = button ~= nil, row ~= nil
    local habitat = IsKindOf(class, "MicroGHabitatBase")
    local shelters = (habitat or IsKindOf(class, "Dome") and class.life_support) and true or false

    if habitat and button and row then
      local text = TTranslate(button:GetRolloverText(), site)

      if not text:find(TTranslate(T(13561), site), 1, true) then
        failures[#failures + 1] = id .. ": Filter by Traits says " .. text
      end
      for accepts, text_id in pairs { [true] = 13568, [false] = 13571 } do
        WhenBuiltPanel.Params(site).accept_colonists = accepts
        row:OnContextUpdate(site)
        if TGetID(row:GetRolloverText()) ~= text_id then
          failures[#failures + 1] = id .. ": Immigration does not show the Habitat's own rollover"
        end
      end
    end

    local order = Order(window)

    -- The Work Shifts title shows where the game's own section, given the building's View, shows
    -- it, right over the first shift setting. defaults.lua compares it with the built panel's.
    local titles = WhenBuiltPanel.ShiftsTitles(window)
    local game = XWindow:new({}, terminal.desktop)

    if IsKindOf(class, "ShiftsBuilding") then
      sectionWorkshifts:new(nil, game, WhenBuilt.View(site))
    end

    local want = #WhenBuiltPanel.ShiftsTitles(game)

    game:delete()
    titled = titled + want

    if #titles ~= want then
      failures[#failures + 1] = id .. ": " .. #titles .. " Work Shifts titles, want " .. want
    elseif titles[1] and titles[1].row ~= WhenBuiltPanel.FirstShift(window) then
      failures[#failures + 1] = id .. ": the Work Shifts title is not over the first shift setting"
    end

    window:delete()
    DoneObject(site)

    if ORDERS[id] and order ~= ORDERS[id] then
      failures[#failures + 1] = id .. ": shows " .. order .. ", want " .. ORDERS[id]
    end

    if filter ~= shelters or immigration ~= shelters then
      failures[#failures + 1] = id
        .. ": Filter by Traits is "
        .. (filter and "shown" or "missing")
        .. ", Immigration "
        .. (immigration and "shown" or "missing")
    end

    for context, n in pairs(WhenBuilt.failures) do
      if n ~= before[context] then
        failures[#failures + 1] = id .. ": " .. context
      end
    end
  end
end

-- The range slider: a controller's shoulder buttons step it (the game's own handler needs BindTo),
-- as its gamepad hint says, the site's range preview follows it, and so does its rollover: the
-- range the mod passes wins over the View's, which a drone hub reads from work_radius, a field the
-- site does not store. A Robotics Hub's rollover names no range, as the game's.
local RANGES =
  { TriboelectricScrubber = "UIRange", ForestationPlant = "UIRange", DroneHub = "UIWorkRadius" }
if WhenBuilt.SETTINGS_BY_KEY.work_radius then
  RANGES.RobotCenter, RANGES.RobotCenter_Large = "work_radius", "work_radius"
end

for id, key in sorted_pairs(RANGES) do
  local site = PlaceConstructionSite(UICity, id, point(150000, 470000), 0)
  local window = WhenBuiltPanel.Open(site)
  local section = WhenBuiltPanel.Control(window, key)
  local slider = section and GetFirstChildOfKind(section.idContent, "InfopanelSlider")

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
  elseif
    key ~= "work_radius"
    and not TTranslate(section:GetRolloverText(), site):find("%f[%d]" .. scroll .. "%f[%D]")
  then
    failures[#failures + 1] = id .. ": the range rollover does not say " .. scroll
  elseif
    not TTranslate(section:GetRolloverHintGamepad(), site):find("change service radius", 1, true)
  then
    failures[#failures + 1] = id .. ": the range's gamepad hint does not name the shoulder buttons"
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

WhenBuiltPanel.Params(bakery).priority = 1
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
  WhenBuiltPanel.Params(site).ui_working = false

  local window = WhenBuiltPanel.Open(site)
  local control = WhenBuiltPanel.Control(window, "ui_working")
  local text = control and TTranslate(control:GetRolloverText(), site)
  local gamepad = control and TTranslate(control:GetRolloverHintGamepad(), site)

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

-- The rows of a When Built section for the setting key of a depot or a station, by resource, with
-- their groups' titles, by group.
local function ResourceRowsOf(window, key)
  local rows = {}

  for _, control in ipairs(WhenBuiltPanel.Controls(window)) do
    if control.WhenBuiltSetting == key and rawget(control, "WhenBuiltItem") then
      rows[control.WhenBuiltItem] = control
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
  local window = WhenBuiltPanel.Open(site)
  local rows = ResourceRowsOf(window, "storage_modes")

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

  WhenBuiltPanel.Params(site).transport_states = { Metals = "stockpile", Polymers = "disabled" }

  SetLastExpandedResourceGroup(false) -- The first group opens.

  local window = WhenBuiltPanel.Open(site)
  local rows = ResourceRowsOf(window, "transport_states")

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

  local header = rows.AdvancedResources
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
    local window = WhenBuiltPanel.Open(site)

    if
      next(ResourceRowsOf(window, "storage_modes"))
      or next(ResourceRowsOf(window, "transport_states"))
    then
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

-- Heavy Workload is disabled while every shift is a Robots one, as the game's row is.
if WhenBuilt.SETTINGS_BY_KEY.robot_shifts then
  for _, robots in ipairs { { true, true, true }, { true, false, false } } do
    local site = PlaceConstructionSite(UICity, "MachinePartsFactory", point(150000, 470000), 0)
    local params = WhenBuiltPanel.Params(site)
    params.robot_shifts, params.closed_shifts = robots, { false, false, false }

    local window = WhenBuiltPanel.Open(site)
    local row = WhenBuiltPanel.Control(window, "overtime")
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

-- Under the law forbidding Heavy Workload, the row draws it off whatever the site carries, as its
-- building will be, and a click never turns it on, as the game's ToggleOvertime. A site carrying it
-- keeps it for the law's repeal.
for _, carried in ipairs { true, false } do
  local site = PlaceConstructionSite(UICity, "MachinePartsFactory", point(150000, 470000), 0)
  WhenBuiltPanel.Params(site).overtime = carried

  local problem = WhenBuiltPanel.Under("H", function()
    local window = WhenBuiltPanel.Open(site)
    local row = WhenBuiltPanel.Control(window, "overtime")
    local drawn = row and row.idIcon:GetRow()

    if row then
      WhenBuiltPanel.Click(row)
    end
    window:delete()

    return not row and "is missing"
      or drawn ~= 1 and "draws it on"
      or WhenBuilt.View(site).overtime and "turns it on when clicked"
  end)
  problem = problem
    or WhenBuilt.View(site).overtime ~= carried and "loses the site's value for the law's repeal"

  if problem then
    failures[#failures + 1] = "MachinePartsFactory: under its ban, with Heavy Workload "
      .. tostring(carried)
      .. ", the row "
      .. problem
  end
  DoneObject(site)
end

-- Under the law forbidding services in connected Domes, the service row looks forbidden and has no
-- hints, as the game's, whatever the value set.
local law = "Policy_Services_DomeFocused"
if WhenBuiltPanel.Has(LawDefs[law], law) then
  for _, allowed in ipairs { true, false } do
    local site = PlaceConstructionSite(UICity, "DomeMicro", point(150000, 470000), 0)
    WhenBuiltPanel.Params(site).allow_service_in_connected = allowed

    WhenBuiltPanel.SetLaw(law, true)
    local ok, window = pcall(WhenBuiltPanel.Open, site)
    WhenBuiltPanel.SetLaw(law, false)

    local row = ok and WhenBuiltPanel.Control(window, "allow_service_in_connected")

    if
      not row
      or row.idIcon:GetImage() ~= "UI/IconsRemaster/Sections/service_in_connected_domes_off.png"
      or row:GetRolloverHint() ~= ""
      or row:GetRolloverHintGamepad() ~= ""
    then
      failures[#failures + 1] = "DomeMicro: under Policy_Services_DomeFocused, with services "
        .. tostring(allowed)
        .. ", the service row "
        .. (
          row and "looks allowed or has hints"
          or "is missing" .. (ok and "" or ": " .. tostring(window))
        )
    end

    if ok then
      window:delete()
    end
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
  UniversalLanderRocketBuilding = false,
  UniversalRocketBuilding = false,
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
  .. " sites, "
  .. titled
  .. " with the Work Shifts title"
  .. (#failures > 0 and "\n" .. table.concat(failures, "\n") or "")
