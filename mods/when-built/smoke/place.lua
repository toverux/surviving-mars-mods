-- Smoke test, step 1 (tools/game.sh smoke): quick-builds one site per setting family with
-- copy_params as the panel writes them. check.lua then compares the buildings.
-- A case with lines = n places n adjacent freight station lines, which merge into one station; the
-- settings go on the last line and are expected on the station. A case with dlc runs only with that
-- DLC.
-- before() runs before the site is placed, and returns the objects it made, which check.lua
-- deletes once it has compared the copies; after(bld) runs on the building as soon as it completes,
-- before the mod applies the settings; unlock(bld) runs in check.lua's first run, once the mod has
-- applied them and the copy's params are gathered, before the comparison, and the text it returns
-- is a mismatch. site(site) runs there too, on the site its copy is placed from, before it
-- completes, and the text it returns is a mismatch of the copy. check(bld) runs there on the
-- building and on its copy, and the text it returns is a mismatch. copy is what the copy is
-- expected to hold, when it differs from the building.
-- pos() gives the site's position, in place of its own in the row.
-- label names a case whose class another case has. instant names the game's template its copy is,
-- placed with no site as ConstructionController:Place places an instant one.

local AI, AUTOMATION, AMPLIFY =
  "MachinePartsFactory_FactoryAI", "MachinePartsFactory_Automation", "MachinePartsFactory_Amplify"
for _, id in ipairs { AI, AUTOMATION, AMPLIFY } do
  UIColony:UnlockUpgrade(id)
end

-- A station's transport states, and what the station and its copy hold of them.
local STATES = { Metals = "stockpile", Concrete = "disabled" }
local TRANSPORTED = {
  ["transport_policy.Metals"] = "stockpile",
  ["GetTransportState(Metals)"] = "stockpile",
  ["GetTransportState(Concrete)"] = "disabled",
  ["GetTransportState(Polymers)"] = "balance",
}

-- Resources locked as the station completes, which none of the other cases reads: the station has
-- no request for them until they unlock.
local LOCKED = { "MachineParts", "Electronics", "PreciousMetals" }

local function SetLocked(locked)
  local set = locked and AddPresetLockStateReason or RemovePresetLockStateReason

  for _, res in ipairs(LOCKED) do
    set(Resources[res], "locked", "WhenBuiltSmoke")
  end
end

-- The extender's uplink, to a Drone Hub built before its site, whose handle is known only then. The
-- hub stands between the rows of sites and copies, away from the map's edge, where a hub's
-- requester scan raises the game's own error (Landscape_ForEachHex).
local UPLINK, LINKED = {}, {}

-- A mechanized depot's check: its stockpile holds shuttle access as allowed, the shuttles' manager
-- serves that stockpile only where it is, and a site set the same shows the button of the depot's
-- own panel.
local function ShuttleAccess(allowed)
  local function Look(button)
    if not button then
      return "no button"
    end

    local halo = button.idRollover

    return table.concat({
      button:GetIcon(),
      TTranslate(button:GetRolloverTitle(), button.context),
      TTranslate(button:GetRolloverText(), button.context),
      tostring(halo:GetImageColor()),
      tostring(halo:GetDesaturation()),
    }, " | ")
  end

  return function(depot)
    local pile = depot.stockpiles[1]
    local served = GetLRManager(depot).registered_storages[pile] or false

    if pile.user_include_in_lrt ~= allowed or served ~= allowed then
      return "shuttle access "
        .. tostring(pile.user_include_in_lrt)
        .. ", served by shuttles "
        .. tostring(served)
    end

    local panel = WhenBuiltPanel.OpenInfopanel(depot)
    local want = Look(panel:ResolveId("ToggleLRTServiceButton"))
    panel:delete()

    local site = PlaceConstructionSite(UICity, "MechanizedDepotConcrete", point(100000, 520000), 0)
    WhenBuiltPanel.Params(site).user_include_in_lrt = allowed
    local window = WhenBuiltPanel.Open(site)
    local got = Look(WhenBuiltPanel.Control(window, "user_include_in_lrt"))
    window:delete()
    DoneObject(site)

    if want == "no button" or got ~= want then
      return "a site's button is " .. got .. ", the depot's " .. want
    end
  end
end

-- The capacity bonus of the Apartments case, taken away once its copy is checked.
local BONUS = { closed_residence_slots = BuildingTemplates.Apartments.capacity + 1 }
local checked = 0

local function SetCapacityBonus(amount)
  local bonus = amount
    and { prop = "capacity", amount = amount, percent = 0, id = "WhenBuiltSmoke" }

  UICity:SetLabelModifier("Apartments", "WhenBuiltSmoke", bonus or nil)
end

local function BonusClosed(bld)
  local closed, want = bld.closed, BONUS.closed_residence_slots

  checked = checked + 1
  if checked == 2 then
    SetCapacityBonus(nil)
  end

  return closed ~= want and "closed=" .. closed .. " (want " .. want .. ")" or nil
end

local function With(expect, more)
  local merged = table.copy(expect)

  for path, want in pairs(more) do
    merged[path] = want
  end

  return merged
end

local cases = {
  {
    "MachinePartsFactory",
    {
      priority = 3,
      ui_working = false,
      overtime = true,
      notify = true,
      specialist_enforce_mode = true,
      closed_shifts = { false, true, false },
      closed_workplaces = { 2 },
      queued_upgrades = { [AI] = true, [AMPLIFY] = true },
    },
    {
      priority = 3,
      ui_working = false,
      overtime = true,
      specialist_enforce_mode = true,
      ["closed_shifts.2"] = true,
      ["closed_workplaces.1"] = 2,
      ["upgrades_under_construction." .. AI .. ".canceled"] = false,
      ["upgrades_under_construction." .. AMPLIFY .. ".canceled"] = false,
      ["upgrades_under_construction." .. AUTOMATION] = "nil",
    },
  },
  -- The replay leaves alone an upgrade the building already constructs, which ConstructUpgrade
  -- would cancel.
  {
    "MachinePartsFactory",
    { queued_upgrades = { [AI] = true } },
    { ["upgrades_under_construction." .. AI .. ".canceled"] = false },
    label = "MachinePartsFactory constructing",
    after = function(bld)
      bld:ConstructUpgrade(AI)
    end,
  },
  -- A copy queues a built upgrade that is on, and leaves out a switched-off one and a canceled one
  -- (partly delivered, so the game keeps it).
  {
    "MachinePartsFactory",
    {},
    {
      ["upgrades_built." .. AI] = true,
      ["upgrade_on_off_state." .. AUTOMATION] = false,
      ["upgrades_under_construction." .. AMPLIFY .. ".canceled"] = true,
    },
    label = "MachinePartsFactory upgraded",
    after = function(bld)
      bld:ApplyUpgrade(AI)
      bld:ApplyUpgrade(AUTOMATION)
      bld:ToggleUpgradeOnOff(AUTOMATION)
      bld:ConstructUpgrade(AMPLIFY)

      local req = bld.upgrades_under_construction[AMPLIFY].reqs[1]
      req:SetAmount(req:GetActualAmount() - 1000)
      bld:ConstructUpgrade(AMPLIFY)
    end,
    copy = {
      ["upgrades_under_construction." .. AI .. ".canceled"] = false,
      ["upgrades_under_construction." .. AUTOMATION] = "nil",
      ["upgrades_under_construction." .. AMPLIFY] = "nil",
      ["upgrades_built." .. AI] = "nil",
    },
  },
  {
    "MetalsExtractor",
    {
      robot_shifts = { false, true, false },
      closed_robot_slots = { [2] = 1 },
      closed_workplaces = { [2] = 4 },
      closed_shifts = { false, false, true },
    },
    {
      ["GetShiftState(1)"] = "open",
      ["GetShiftState(2)"] = "robots",
      ["GetShiftState(3)"] = "closed",
      ["closed_shifts.2"] = false, -- GetShiftState reads "robots" on a closed one too.
      ["closed_robot_slots.2"] = 1,
      ["closed_workplaces.2"] = 4,
    },
    label = "MetalsExtractor mixing shifts",
    dlc = "alan",
  },
  {
    "MetalsExtractor",
    {
      robot_shifts = { true, true, true },
      closed_robot_slots = { 0, 0, 0 },
      closed_workplaces = { 4, 4, 4 },
      closed_shifts = { false, false, false },
    },
    {
      ["GetShiftState(1)"] = "robots",
      ["GetShiftState(2)"] = "robots",
      ["GetShiftState(3)"] = "robots",
      ["closed_workplaces.1"] = 4,
      ["closed_workplaces.2"] = 4,
      ["closed_workplaces.3"] = 4,
    },
    label = "MetalsExtractor all Robots",
    dlc = "alan",
  },
  { "StirlingGenerator", { opened = true }, { opened = true } },
  { "Hotel", { filter_residents = "Tourists" }, { filter_residents = "Tourists" } },
  { "ShuttleHub", { transport_mode = "people" }, { transport_mode = "people" } },
  -- Off a passage, an elevator has no depot, which takes the states once it links the two ends.
  {
    "Elevator",
    {
      user_include_in_lrt = false,
      resource_storage_states = { Metals = "to_surface", Concrete = "disabled" },
    },
    {
      user_include_in_lrt = false,
      ["copied_resource_storage_states.Metals"] = "to_surface",
      ["copied_resource_storage_states.Concrete"] = "disabled",
    },
  },
  { "StationSmall", { transport_states = STATES }, TRANSPORTED },
  {
    "FreightStation",
    { ui_working = false, notify = true, transport_states = STATES },
    With(TRANSPORTED, { ui_working = false, ["parts.2.class"] = "FreightStationPart" }),
    lines = 3,
    copy = With(TRANSPORTED, { ui_working = false }),
  },
  -- The states set on locked resources wait and apply once they unlock. The copy, gathered while
  -- they are locked, carries them and calls the untouched one Balance, not Remove.
  {
    "StationSmall",
    { transport_states = { MachineParts = "disabled", Electronics = "stockpile" } },
    {
      ["transport_policy.Electronics"] = "stockpile",
      ["GetTransportState(MachineParts)"] = "disabled",
      ["GetTransportState(Electronics)"] = "stockpile",
      ["GetTransportState(PreciousMetals)"] = "balance",
    },
    label = "StationSmall locked",
    before = function()
      SetLocked(true)
    end,
    -- A request on a locked resource would apply the states through the setter, leaving the pending
    -- path untested.
    unlock = function(bld)
      local requested = bld.demand.MachineParts

      SetLocked(false)
      return requested and "MachineParts had a request while locked"
    end,
  },
  {
    "MechanizedDepotConcrete",
    { storage_mode = "stockpile" },
    { stockpiling = true, is_unloading = false },
    check = ShuttleAccess(true),
  },
  {
    "MechanizedDepotConcrete",
    { user_include_in_lrt = false },
    { ["GetStorageMode()"] = "store" },
    label = "MechanizedDepotConcrete without shuttles",
    check = ShuttleAccess(false),
  },
  -- The Remove mode takes the stockpile out of the shuttles' manager, and puts it back where they
  -- serve it.
  {
    "MechanizedDepotConcrete",
    { storage_mode = "remove", user_include_in_lrt = false },
    { ["GetStorageMode()"] = "remove" },
    label = "MechanizedDepotConcrete removing without shuttles",
    check = ShuttleAccess(false),
  },
  -- Not Food, which another mod (FTF Light) refuses on every new universal depot.
  {
    "SmrDevDepot",
    {
      storage_modes = { Metals = "store", Concrete = "stockpile" },
      forbidden_resources = { "Polymers" },
    },
    {
      ["GetResStorageMode(Metals)"] = "store",
      ["GetResStorageMode(Concrete)"] = "stockpile",
      ["GetResStorageMode(Polymers)"] = "remove",
      ["GetResStorageMode(Fuel)"] = "auto",
    },
  },
  -- Copied as the game's own depot is placed, instantly.
  {
    "SmrDevDump",
    { storage_modes = { WasteRock = "remove" } },
    { ["GetResStorageMode(WasteRock)"] = "remove", ["storage_modes.WasteRock"] = "nil" },
    instant = "WasteRockDumpBig",
  },
  {
    "SmrDevFoodDepot",
    { storage_modes = { Herbs = "remove", Spices = "stockpile", Sugar = "store" } },
    {
      ["GetResStorageMode(Herbs)"] = "remove",
      ["GetResStorageMode(Spices)"] = "stockpile",
      ["GetResStorageMode(Sugar)"] = "store",
      ["GetResStorageMode(Bread)"] = "auto",
    },
    dlc = "norman",
    instant = "UniversalIngredientsDepot",
  },
  { "TriboelectricScrubber", { UIRange = 7 }, { UIRange = 7 } },
  { "DroneHub", { UIWorkRadius = 20 }, { work_radius = 20 } },
  {
    "TradePad",
    { export_resource = "Concrete", import_resource = "Metals", TradeAmount = 20000 },
    { export_resource = "Concrete", import_resource = "Metals", TradeAmount = 20000 },
  },
  { "RobotCenter", { work_radius = 12 }, { work_radius = 12 }, dlc = "alan" },
  { "RobotCenter_Large", { work_radius = 30 }, { work_radius = 30 }, dlc = "alan" },
  {
    "DroneHubExtender",
    UPLINK,
    LINKED,
    copy = { ["uplink.handle"] = "nil" }, -- The game never copies the link.
    before = function()
      local hub = PlaceConstructionSite(UICity, "DroneHub", point(300000, 445000), 0):Complete(true)

      UPLINK.uplink_handle = hub.handle
      LINKED["uplink.handle"] = hub.handle
      return { hub }
    end,
  },
  {
    "DomeBasic",
    {
      traits_filter = {
        Enthusiast = TraitFilterState.Positive,
        Coward = TraitFilterState.Negative,
      },
      birth_policy = 0,
      accept_colonists = false,
      allow_work_in_connected = false,
      allow_service_in_connected = false,
    },
    {
      ["traits_filter.Enthusiast"] = TraitFilterState.Positive,
      ["traits_filter.Coward"] = TraitFilterState.Negative,
      birth_policy = 0,
      accept_colonists = false,
      allow_work_in_connected = false,
      allow_service_in_connected = false,
    },
    -- The copy's site, and a site placed from its own GetCopyParams, tell 2 traits set.
    site = function(site)
      local again = PlaceConstructionSite(UICity, "DomeBasic", point(100000, 520000), 0)

      again.copy_params = site:GetCopyParams()

      local bad = {}
      for name, target in sorted_pairs { copy = site, ["copy of the copy"] = again } do
        local window = WhenBuiltPanel.Open(target)
        local button = WhenBuiltPanel.Control(window, "traits_filter")
        local count = button and WhenBuiltPanel.TraitsSet(button)

        window:delete()

        if count ~= "2" then
          bad[#bad + 1] = name .. "'s site's Filter by Traits counts " .. tostring(count)
        end
      end
      DoneObject(again)

      return #bad > 0 and table.concat(bad, ", ") or nil
    end,
  },
  { "School", { trait1 = "Enthusiast" }, { trait1 = "Enthusiast" } },
  {
    "MartianUniversity",
    {
      specialization = "geologist",
      training_policy = "train as needed",
      closed_visitor_slots = { [2] = 2 },
    },
    {
      specialization = "geologist",
      training_policy = "train as needed",
      ["closed_visitor_slots.2"] = 2,
    },
  },
  {
    "FoodProcessingPlant",
    { selected_recipes = { "Processor_Cheese" } },
    { ["selected_recipes.1"] = "Processor_Cheese" },
  },
  {
    "MinistryEconomy",
    {
      active_shift = 2,
      closed_shifts = { true, false, true },
      closed_workplaces = { [2] = 2 },
    },
    {
      active_shift = 2,
      ["closed_shifts.1"] = true,
      ["closed_shifts.2"] = false,
      ["closed_workplaces.2"] = 2,
    },
  },
  { "Apartments", { closed_residence_slots = 14 }, { closed = 14 } },
  -- Slots closed when the site had four more, which a bonus gone since gave: they were closed ones.
  {
    "Apartments",
    { closed_residence_slots = 14, counted_slots = BuildingTemplates.Apartments.capacity + 4 },
    { closed = 10 },
    label = "Apartments with fewer slots than counted",
  },
  -- More slots closed than the plain capacity, under a capacity bonus such as the Architect's, in a
  -- dome whose homeless move into the others before the mod closes them.
  {
    "Apartments",
    BONUS,
    {},
    label = "Apartments under a capacity bonus",
    before = function()
      SetCapacityBonus(2)

      local homeless = {}
      for i = 1, 2 do
        homeless[i] = UICity.labels.Dome[1]:SpawnColonist(GenerateColonistData(UICity, "Adult"))
      end
      return homeless
    end,
    pos = function()
      return UICity.labels.Dome[1]:GetPos()
    end,
    check = BonusClosed,
  },
  -- Every shift closed turns the building off, and turning it on opens the second shift: a site's
  -- shift rows and power button do the same (StoreShifts and PowerShifts, Shifts.lua).
  {
    "MachinePartsFactory",
    { closed_shifts = { true, true, true } },
    { ["closed_shifts.1"] = true, ["closed_shifts.2"] = false, ["closed_shifts.3"] = true },
    label = "MachinePartsFactory closed",
    check = function(bld)
      local off = not bld.ui_working

      bld:SetUIWorking(true)
      return not off and "on with every shift closed" or nil
    end,
  },
  -- A School turned on with every shift closed stays on, and so does its copy.
  {
    "School",
    { closed_shifts = { true, true, true }, ui_working = true },
    { ui_working = true, ["closed_shifts.1"] = true, ["closed_shifts.2"] = true },
    label = "School on, closed",
  },
  -- No shuttle serves it, and its copy keeps the flag as it was.
  { "SpaceElevator", {}, { user_include_in_lrt = true } },
  {
    "ForestationPlant",
    { harvest_type = { "None", "Grass", "Lichen" }, UIRange = 15 },
    {
      ["harvest_type.1"] = "None",
      ["harvest_type.2"] = "Grass",
      ["harvest_type.3"] = "Lichen",
      UIRange = 15,
    },
  },
  {
    "OpenPasture",
    { harvest_type = { "Cow", "None", "Pig" } },
    {
      ["harvest_type.1"] = "Cow",
      ["harvest_type.2"] = "None",
      ["harvest_type.3"] = "Pig",
    },
  },
  {
    "FarmSmall",
    {
      selected_crop = { "WheatSmall", "CornSmall", false },
      active_shift = 3,
      closed_shifts = { true, true, false },
    },
    {
      ["selected_crop.1"] = "WheatSmall",
      ["selected_crop.2"] = "CornSmall",
      ["selected_crop.3"] = false,
      active_shift = 3,
      ["closed_shifts.1"] = true,
      ["closed_shifts.3"] = false,
    },
  },
  {
    "MicroGHabitat",
    {
      traits_filter = { Enthusiast = TraitFilterState.Positive },
      accept_colonists = false,
    },
    {
      ["traits_filter.Enthusiast"] = TraitFilterState.Positive,
      accept_colonists = false,
    },
  },
  {
    "NaturalistHabitat",
    {
      traits_filter = { Enthusiast = TraitFilterState.Positive },
      accept_colonists = false,
    },
    {
      ["traits_filter.Enthusiast"] = TraitFilterState.Positive,
      accept_colonists = false,
    },
  },
}

local pending = {}

local function PlaceLines(i, case)
  local q, r = WorldToHex(point(100000 + i * 45000, 420000))

  local site
  for line = 1, case.lines do
    site = g_Classes[case[1]]:PlaceConstructionSite(
      UICity,
      case[1],
      point(HexToWorld(q, r + 2 * (line - 1))),
      0,
      {}
    )
  end

  table.overwrite(WhenBuiltPanel.Params(site), case[2])

  local leader = site.merge_leader
  leader:Complete(true)

  return leader.merge_parent
end

for i, case in ipairs(cases) do
  if case.dlc and not IsDlcAvailable(case.dlc) then
    goto next
  end

  local made = case.before and case.before()

  local bld
  if case.lines then
    bld = PlaceLines(i, case)
  else
    local pos = case.pos and case.pos() or point(100000 + i * 45000, 420000)
    local site = PlaceConstructionSite(UICity, case[1], pos, 0)

    site.copy_params = case[2]
    case[2].closed_workplaces = case[2].closed_workplaces or {}
    case[2].forbidden_resources = case[2].forbidden_resources or {}
    bld = site:Complete(true)
  end

  if case.after then
    case.after(bld)
  end

  pending[#pending + 1] = {
    class = case[1],
    label = case.label,
    handle = bld.handle,
    expect = case[3],
    copy = case.copy,
    instant = case.instant,
    unlock = case.unlock,
    site = case.site,
    check = case.check,
    notify = case[2].notify,
    made = made,
  }
  ::next::
end

rawset(_G, "WhenBuiltSmoke", pending)
return #pending .. " buildings placed"
