-- When Built: the settings, one entry per copy_params key, in the order the game's building panel
-- (ipBuilding) creates their controls, which orders its strip's buttons and its sections alike.
-- checks/order.ts pins it. A site's panel shows the strip buttons first, then the rows, both in
-- this order, but for a rocket's rows (ROCKET_ROWS) and the order buttons (orders); the building
-- takes the settings in this order.
--   key       the building's field, a key ApplyCopyParams reads, or a key of the mod's own.
--   class     the buildings that have it (default: every one); except, the classes among them that
--             do not; unless, the name of a class member that is true on those that do not either;
--             when(view, class) narrows it.
--   strip     where the game shows it as a button of its panel's top strip: the panel class
--             (Lua/XDef) creating that button, or several, each for its buildings; true for the
--             mod's own button, which comes first.
--   section   the same for a section or row under the strip. A setting the game shows in both
--             places names both; a key another row edits, neither.
--   button    the builder of its strip button (Header.lua): ToggleButton, or one of its own.
--   game_button what ToggleButton reads of the game's button: { class = name }, the button's own
--             panel class, or the title, text, hint and hint_gamepad the game gives it inline,
--             the title a function of the View and the class where buildings differ.
--   orders    true: its button orders something to construct. It comes after the strip's others,
--             where the game puts it first.
--   row       the row builder (Rows.lua). A key another row edits has neither a button nor a row.
--   spawns    its row spawns the game's own class, the one section names. That class gone, the row
--             alone is left out.
--   values    the cycle of values a click steps through (default: booleans).
--   valid     valid(value, view, class): whether a stored value is one it takes, when values does
--             not say; view is the site's View, or the building it applies to.
--   get, set  the building's own getter and setter method names, when the value is not a field.
--   toggle    the building's own method stepping the value, used to apply it.
--   apply     apply(bld, value) when no single setter does, returning a note for the log line or
--             nil; false: the mod applies nothing, the game doing it, or the site alone reading it.
--   gather    gather(bld) for GetCopyParams, even where the game applies it (default: get, or the
--             field, where the mod applies it); false: copies leave it.
--   initial   initial(view, class): the value the building sets itself in Init or GameInit.
--   settle    settle(choices, class): what the game makes of the stored value as the building
--             completes (a law, a place where only Robots work, a lower capacity), a table of the
--             values by key, choices being the View of what is stored. The View answers with them,
--             and the building completes from them.
--   settles   the keys settle gives a value for.
--   loses     loses(view, class): whether the building may lose the settled values by itself, which
--             a site with nothing stored then hands it too.
--   default   false: a default (Defaults.lua) leaves it out, as it names one object of the map.
--   offered   offered(value, view, class): what of a default's value the player could set by hand
--             as the colony stands, or nil for none of it (default: a value it takes, whole). For
--             a value naming what a tech, a DLC or a rule can lock, or a number that can be more
--             than the colony allows.
--   beside    the other keys its row writes, which are no setting's and a default takes with it.
--   own       each of an elevator's two ends has its own, where they share every other setting.
--   whole     also set from a site joining a built building as a part of it.
--   shows     the building's getter whose result picks a PolicyRow's look (default: the value).
--   overridden overridden(view): a law decides in the value's place; the row shows no hints, as
--             the game's does, and a click still sets the value.
--   broadcast the label a Ctrl+click reaches, with its _Construction suffix left out (default:
--             the building's own); { class = name }: the sites of every building of that class, on
--             the surface and underground alike with both_maps; false where the game's control
--             does not broadcast.
--   broadcast_name the name the Set for all hints give what a broadcast label reaches (default: the
--             building's).
--   follow    follow(site, value): what else on the site changes once a CycleControl sets the
--             value, as the building's setter changes it.
--   pose      pose(body, view, class): moves body, an object drawing the building, as the setting
--             moves the finished building's model (Pose.lua), leaving a model that lacks what it
--             moves as it is.
--   needs     other methods of the building its functions call, or the game calls on the site in
--             the building's place, checked like get/set/toggle/shows.
--   answers   { [getter] = fn(view, res) }: the building's per-resource getters, which read
--             requests a site lacks; the View answers each with its fn, and Validate checks the
--             names.
--   check     check(): why it cannot work in this game, beyond the names above, or nil.
--   dlc       the DLC it needs; without it the setting is skipped, not disabled.
-- Resource rows (ResourceRows) take, besides answers (StorageModeRow takes resources alone):
--   resources resources(view, class): the resources the built building lists.
--   modes     the cycle of a resource's modes a click steps through, the last one refusing it.
--   default_state the mode the building holds as no value, where the site can store it
--             (smoke/sweep.lua).
--   mode      the getter in answers, or of depot, giving a resource's mode.
--   depot     depot(view): the stand-in whose methods draw the rows, where the depot is not the
--             building itself (default: the View).
--   write     write(params, view, resources, mode): records mode for each resource in params, the
--             site's table, view being the site's View.
--   row_title row_title(name, mode): the title of a resource's row, name being the resource's
--             (default: name).
--   row_hints row_hints(mode): its hint and its gamepad hint, whole, mode being the one a click
--             sets (default: the game's).
-- A compatibility entry (Compat.lua) marks each setting it adds:
--   compat    true: taken out and added again each time the mods load.
-- Validate (Core.lua) disables an entry whose names are gone from the game, so name every method an
-- entry calls on the building in get, set, toggle, shows, or needs. The mod builds the table under
-- Guard: a vanilla name it reads failing leaves the mod without settings, logged, rather than
-- failing the file.

local M = WhenBuilt

-- The settings a rocket's panel shows as rows, top to bottom: customUniversalRocket creates them
-- all, in an order of its own. checks/order.ts pins it.
M.ROCKET_ROWS = { "refuel_disabled", "UIWorkRadius", "queued_upgrades" }

-- The check of a value giving resources a state, { [res] = state }, states listing those allowed.
function M.ResourceStates(states)
  return function(value)
    if type(value) ~= "table" then
      return false
    end

    for res, state in pairs(value) do
      if type(res) ~= "string" or not table.find(states, state) then
        return false
      end
    end

    return true
  end
end

local function Settings()
  local MissingGlobal, MissingMethod = M.MissingGlobal, M.MissingMethod
  local ResourceStates = M.ResourceStates

  local PRIORITIES = {}
  for priority = 1, const.MaxBuildingPriority do
    PRIORITIES[priority] = priority
  end

  local SCHOOLS = { "SchoolBase", "SanatoriumBase" }

  local function WorkInConnected()
    return Dome.GetUIWorkInConnectedText()
  end

  local function ServiceInConnected()
    return Dome.GetUIServiceInConnectedText()
  end

  local function ServiceAreaRange(view)
    return view.service_area_min, view.service_area_max
  end

  local function OfferedRange(value, view)
    return Clamp(value, ServiceAreaRange(view))
  end

  -- The rollovers of sectionDome's connected-Domes rows, worded for the DLC's trains when it is on.
  local function WorkInConnectedRollover(view)
    local trains = IsDlcAvailable("alan")

    return M.WithTags(trains and T(138447928825) or T(8888), view) -- Work in connected Domes
  end

  local function ServiceInConnectedRollover(view)
    local trains = IsDlcAvailable("alan")

    return M.WithTags(trains and T(163857473145) or T(8896), view) -- Services in connected Domes
  end

  -- customMartianUniversity's Training Mode rollover.
  local function TrainingRollover(status)
    return function()
      return table.concat({
        T(665135822053), -- Training Mode rollover
        T { 214232600393, spec = status }, -- Current status:<spec>
      }, "<newline><left>")
    end
  end

  -- ipBuilding's condition on sectionDome, which it does not put on sectionMicroGHabitat.
  local function Shelters(view, class)
    return view.life_support or not IsKindOf(class, "Dome")
  end

  -- What a Ctrl+click on a policy reaches, by name: the Dome sites, or the Habitat sites too where
  -- a Habitat has the policy, as the game's reaches every Community.
  local DOMES, COMMUNITIES = T(542298613180), T(13926) -- Dome, Dome/Habitat

  -- A text of sectionDome, or the one sectionMicroGHabitat has in its place.
  local function PolicyText(dome, habitat)
    return function(view, class)
      return IsKindOf(class, "MicroGHabitatBase") and habitat or dome
    end
  end

  local function IsTable(value)
    return type(value) == "table"
  end

  local function IsNumber(value)
    return type(value) == "number"
  end

  -- The check of a setting whose slots CloseShiftSlots (Shifts.lua) closes.
  local function MissingForSlots()
    return MissingMethod("Colonist", "SetWorkplace", "UpdateWorkplace")
  end

  -- A check's reason for what the rows of a station and of an elevator read that is missing.
  local function MissingForGroups()
    return MissingGlobal {
      "GroupResourcesForIP",
      "GroupResourceIds",
      "SetLastExpandedResourceGroup",
      "IsGameRuleActive",
      "TransportableResourceIds",
    } or not g_Classes.sectionStorageRow and "no sectionStorageRow"
  end

  -- The depots' copy key, storage_modes, holds Store, Stockpile and a pending removal: the mode of
  -- a resource with no request yet when set to Remove (StorageDepot:SetResStorageMode). The
  -- universal depot lists its removed resources in forbidden_resources instead. Auto is in neither.
  local AreDepotModes = ResourceStates { "store", "stockpile", "remove" }

  local function Universal(class)
    return IsKindOf(class, "UniversalStorageDepotBase")
  end

  -- The resources a depot lists: the universal depot's adds to its template's list
  -- (UniversalStorageDepotBase:CreateResourceRequests), the multi-resource depot's expands the
  -- resource groups its Init copies (MultiResourceDepotBase:CreateResourceRequests), the mechanized
  -- depot's and the dump's are as declared.
  local function DepotResources(view, class)
    local depot = setmetatable({}, { __index = view })

    if Universal(class) then
      class.SetStorableResources(depot)
      return depot.storable_resources
    end

    if IsKindOf(class, "MultiResourceDepotBase") then
      depot.active_resource_groups = table.copy(view.storable_resource_groups or empty_table)
      return class.ExpandStorableResources(depot)
    end

    return view.storable_resources
  end

  local function Forbidden(view)
    local list = view.forbidden_resources
    return type(list) == "table" and list or empty_table
  end

  local function DepotMode(view, res)
    if table.find(Forbidden(view), res) then
      return "remove"
    end

    local modes = view.storage_modes
    return modes and modes[res] or "auto"
  end

  -- A station's transport states, Balance absent: the game's own keys are transport_policy, which
  -- holds Stockpile alone, and its requests, which a site lacks.
  local STATION_STATES = { "stockpile", "disabled" }

  -- The resources a station lists, or an elevator's shared depot: the resource groups their Init
  -- sets, expanded as MultiResourceDepotBase:CreateResourceRequests does.
  local function StationResources(view, class)
    local groups = view.active_resource_groups or view.storable_resource_groups
    local station = setmetatable({
      active_resource_groups = next(groups or empty_table) and table.copy(groups)
        or table.copy(TransportableResourceIds),
    }, { __index = view })

    if IsGameRuleActive("NoTerraforming") then
      table.remove_entry(station.active_resource_groups, "Seeds")
      station.active_resource_groups.Seeds = nil
    end

    return class.ExpandStorableResources(station)
  end

  -- A copy of a station whose resource was Remove while locked carries the game's pending removal
  -- in storage_modes (MultiResourceDepotBase:ApplyResStorageMode), which the site shows as Remove.
  local function StationState(view, res)
    local states = view.transport_states
    local modes = view.storage_modes
    local pending = type(modes) == "table" and modes[res] == "remove"

    return states and states[res] or pending and "disabled" or "balance"
  end

  -- Every request a station creates wants its desired_amount, which SetDesiredAmount clamps to what
  -- the station stores of any one resource.
  local function StationDesired(view, res)
    local station = setmetatable({
      storable_resources = StationResources(view, g_Classes[view.class]),
    }, { __index = view })

    return Clamp(view.desired_amount, 0, station:GetMaxStorageForAnyOneResource())
  end

  -- The depot an elevator's two ends share, which only a built pair has: its states are the site's.
  local ELEVATOR_STATES = { "bidirectional", "to_surface", "to_underground", "disabled" }

  local function ElevatorDepot(view)
    local states = view.resource_storage_states or empty_table

    return setmetatable({
      resource_storage_states = states,
      GetStorageState = function(_, res)
        return states[res] or "bidirectional"
      end,
    }, { __index = g_Classes.MapSharedDepot })
  end

  -- What a trade pad's picker offers as its export (idx 1) or its import (2), beside the resource
  -- its other side holds, or false.
  local function TradeOffers(view, class, idx, other)
    local pad = setmetatable({
      export_resource = idx == 2 and other,
      import_resource = idx == 1 and other,
    }, { __index = view })

    return class.GetTradeResources(pad, idx)
  end

  -- Whether shuttles may serve a built depot: a mechanized one's stockpile holds it.
  local function ShuttleAccess(bld)
    if IsKindOf(bld, "MechanizedDepot") then
      bld = bld.stockpiles and bld.stockpiles[1] or empty_table
    end

    return bld.user_include_in_lrt
  end

  local function MissingForPanel()
    return MissingGlobal { "XTemplates", "XDefs" }
  end

  -- Whether a value is a set of upgrades, { [upgrade_id] = true }.
  local function UpgradeSet(value)
    if type(value) ~= "table" then
      return false
    end

    for id, held in pairs(value) do
      if type(id) ~= "string" or held ~= true then
        return false
      end
    end

    return true
  end

  -- What a list of slots, each holding an id or none, keeps of those offers(id, slot) tells the
  -- game's picker offers. Nil where it keeps none: the building then starts with the game's own.
  local function OfferedSlots(value, slots, none, offers)
    if type(value) ~= "table" then
      return
    end

    local kept, any, lost = table.copy(value), false, false

    for slot = 1, slots do
      local id = kept[slot]

      if id and id ~= none then
        if offers(id, slot) then
          any = true
        else
          kept[slot], lost = none, true
        end
      end
    end

    return (any or not lost) and kept or nil
  end

  local function OfferedUpgrades(value)
    local offered = {}
    for id in pairs(value) do
      offered[id] = M.IsUpgradeOffered(id) or nil
    end

    return next(offered) and offered or nil
  end

  -- The traits a School's picker offers (SchoolBase:GetInfopanelSelectorItems). A Sanatorium's are
  -- settled as the game validates them.
  local function OfferedTrait(value, view, class)
    if not IsKindOf(class, "SchoolBase") then
      return value
    end

    local lists = { SchoolTraitsCombo(view) }
    if M.IsResearched(view, "InterplanetaryLearning") then
      lists[#lists + 1] = BuildingTraitsCombo(view, const.SchoolExtraTraits)
    end
    if M.IsResearched(view, "DreamSimulation") then
      lists[#lists + 1] = BuildingTraitsCombo(view, { "Dreamer" })
    end

    for _, list in ipairs(lists) do
      if table.find(list, "value", value) then
        return value
      end
    end
  end

  -- Whether the colony lets the building have Robots shifts. Its CanUseRobots answers yes as well
  -- where it already has one, as under a default.
  local function RobotsUnlocked(class)
    return RobotWorkCategoryUnlocked(RobotWorkCategory(class))
  end

  local TRADE_METHODS =
    { "GetTradeResources", "SetTradeOfferResource", "GetInfopanelSelectorItems" }

  return {
    {
      key = "notify",
      strip = true,
      button = M.NotifyButton,
      gather = false,
      whole = true,
      apply = function(bld, value)
        if value then
          AddObjectToNotification(bld, nil, M.NOTIFICATION)
        end
      end,
      check = function()
        return not NotificationPresets[M.NOTIFICATION] and "no notification preset"
      end,
    },
    -- The upgrades to notify of as each completes, set by the bell on their rows (Upgrades.lua). It
    -- comes before queued_upgrades, whose apply completes a free, instant one at once.
    {
      key = "notify_upgrades",
      class = "Building",
      needs = {
        "GetUpgradeDisplayName",
        "GetUpgradeID",
        "GetUpgradeTier",
        "HasUpgrade",
        "IsUpgradeBeingConstructed",
      },
      valid = UpgradeSet,
      offered = OfferedUpgrades,
      apply = M.CarryAsked,
      gather = false,
      check = M.UpgradesBroken,
    },
    -- Upgrades to start once built, { [upgrade_id] = true }: a key of the mod's own, as upgrades
    -- would shadow the template's list on the View, and an intent no building field holds.
    {
      key = "queued_upgrades",
      class = "Building",
      section = "sectionUpgrades",
      row = M.UpgradeRows,
      needs = {
        "ConstructUpgrade",
        "GetUpgradeTier",
        "HasUpgrade",
        "IsUpgradeBeingConstructed",
        "IsUpgradeBeingConstructedAndCanceled",
        "GetUpgradeID",
        "GetUpgradeDisplayName",
        "GetUpgradeDescription",
        "GetUpgradeIcon",
        "GetCostsTArray",
        "CanDisableUpgrade",
        "IsUpgradeOn",
        "CanBuildOnlyOnce",
      },
      check = function()
        if g_Classes.Building.queued_upgrades ~= nil then
          return "Building:queued_upgrades is taken"
        end

        return type(rawget(_G, "UISetupUpgradeButtonRollover")) ~= "function"
          and "no UISetupUpgradeButtonRollover"
      end,
      valid = UpgradeSet,
      offered = OfferedUpgrades,
      -- ConstructUpgrade toggles, so an upgrade the building already has or constructs is left
      -- alone, and it does not check the id is the building's: an id the template lacks (an update
      -- renamed it) is skipped and named. It refuses one the colony has not unlocked, which waits
      -- on the building for its research (Waiting.lua).
      apply = function(bld, value)
        local skipped, waiting = {}, {}
        for id in sorted_pairs(value) do
          if not bld:GetUpgradeTier(id) then
            skipped[#skipped + 1] = id
          elseif not M.IsStarted(bld, id) then
            if UIColony:IsUpgradeUnlocked(id) then
              bld:ConstructUpgrade(id)
            else
              waiting[#waiting + 1] = id
              M.Queue(bld, id, true)
            end
          end
        end

        local notes = {}
        if #skipped > 0 then
          notes[#notes + 1] = "skipped " .. table.concat(skipped, " ")
        end
        if #waiting > 0 then
          notes[#notes + 1] = "waiting for research " .. table.concat(waiting, " ")
        end

        return #notes > 0 and table.concat(notes, ", ") or nil
      end,
      -- What sectionUpgrades shows working (a built upgrade that cannot be turned off counts as
      -- on), what is under construction and not canceled, less what comes with the building, and
      -- what waits for its research.
      gather = function(bld)
        local queued = {}
        for _, upgrade in ipairs(bld.upgrades or empty_table) do
          local id = upgrade.id
          local on = bld:HasUpgrade(id) and (not bld:CanDisableUpgrade(id) or bld:IsUpgradeOn(id))

          local coming = on or bld:IsUpgradeBeingConstructed(id) or M.Queued(bld, id)

          if coming and not M.ComesInstalled(upgrade) then
            queued[id] = true
          end
        end

        return next(queued) and queued or nil
      end,
    },
    {
      key = "UIWorkRadius",
      class = "DroneControl",
      section = "sectionServiceArea",
      row = M.RangeSection,
      own = true,
      when = function(view)
        return view.show_service_area
      end,
      range = ServiceAreaRange,
      offered = OfferedRange,
      initial = function(view, class) -- DroneHubBase:GameInit opens hubs at their maximum.
        if IsKindOf(class, "DroneHubBase") then
          return view.service_area_max
        end
      end,
      needs = { "SetUIWorkRadius" },
      apply = function(bld, value)
        -- A rocket connects to what is in range as it lands, its door open (StartDroneControl).
        -- The setter's reconnect, sooner, would find nothing and keep it from connecting then: with
        -- the range already in place, the setter does none.
        local landing = IsKindOf(bld, "UniversalRocketBase") and not bld.landed
        if landing and type(value) == "number" then
          bld.work_radius = value
        end

        bld:SetUIWorkRadius(value)
      end,
      gather = function(bld)
        return bld.work_radius
      end,
    }, -- UIWorkRadius is not saved.
    -- The Filter by Traits of a Dome or a Habitat: the game's sparse map { trait_id = state }, a
    -- state among TraitFilterState's but Neutral, which the game never stores. The dialog is the
    -- game's, with the site as its dome (TraitsFilter.lua).
    -- The game has no Ctrl+click on its filter: the broadcast is the user's decision, setting a
    -- filter on every Dome and Habitat site at once, as Immigration's does. Keep it.
    {
      key = "traits_filter",
      class = { "Dome", "MicroGHabitatBase" },
      strip = { "sectionDome", "sectionMicroGHabitat" },
      button = M.TraitsFilterButton,
      when = Shelters,
      broadcast = "DomeBuildings",
      broadcast_name = COMMUNITIES,
      needs = { "ApplyTraitsFilter" },
      -- No site's dialog opens without the guard keeping it from the Command Center (Hooks.lua).
      check = function()
        if not M.TRAITS_GUARD then
          return "no guard on a trait's double-click"
        end

        return MissingGlobal {
          "TraitFilterState",
          "TraitPresets",
          "DomeTraitsCameraParams",
          "HintTrigger",
          "GetCargoSumTitle",
          "TraitsObject",
        } or not g_Classes.DomeTraits and "no DomeTraits"
      end,
      -- Shape only: one stale trait id must not void the whole filter.
      valid = function(value)
        if type(value) ~= "table" then
          return false
        end

        local states = {}
        for name, state in pairs(TraitFilterState) do
          states[state] = name ~= "Neutral"
        end

        for id, state in pairs(value) do
          if type(id) ~= "string" or not states[state] then
            return false
          end
        end

        return true
      end,
      initial = function() -- Community:Init.
        return {}
      end,
      -- A copy, as the game edits a dome's table in place on a category's APPLY. Then the game's
      -- step after every write (TraitsObject:ApplyDomeFilter): residents the filter scores 0 or
      -- below choose a dome again.
      apply = function(bld, value)
        local filter, dropped = {}, {}
        for id, state in sorted_pairs(value) do
          if TraitPresets[id] then
            filter[id] = state
          else
            dropped[#dropped + 1] = id
          end
        end

        bld.traits_filter = filter
        bld:ApplyTraitsFilter()

        if #dropped > 0 then
          return "dropped " .. table.concat(dropped, " ")
        end
      end,
    },
    {
      key = "birth_policy",
      class = "Dome",
      section = "sectionDome",
      row = M.PolicyRow,
      when = Shelters,
      broadcast = "DomeBuildings",
      broadcast_name = DOMES,
      -- Each with its look, in the order CycleBirthPolicy goes through them.
      values = { BirthPolicy.Forbidden, BirthPolicy.Enabled, BirthPolicy.Limited },
      toggle = "CycleBirthPolicy",
      title = T(8728), -- Birth Control Policy
      looks = {
        [BirthPolicy.Enabled] = {
          "birth_on.png",
          "ip_sections_on.png",
          T(8726), -- Births are allowed
          "green",
          T(8729), -- Birth Control Policy rollover, births allowed
        },
        [BirthPolicy.Limited] = {
          "birth_limit.png",
          "ip_sections_limit.png",
          T(13754), -- Births are forbidden when full
          "yellow",
          T {
            13763, -- Birth Control Policy rollover, with its status
            -- What GetBirthDomeStatusText says of a Dome with free living space, as a new one has.
            BirthDomeStatusText = T(13740), -- Status: births allowed, free living space
          },
        },
        [BirthPolicy.Forbidden] = {
          "birth_off.png",
          "ip_sections_off.png",
          T(8727), -- Births are forbidden
          "red",
          T(8732), -- Birth Control Policy rollover, births forbidden
        },
      },
    },
    {
      key = "allow_work_in_connected",
      class = "Dome",
      section = "sectionDome",
      row = M.PolicyRow,
      when = Shelters,
      broadcast = "DomeBuildings",
      broadcast_name = DOMES,
      toggle = "ToggleWorkInConnected",
      needs = { "GetUIWorkInConnectedText", "GetUIWorkInConnected" },
      title = WorkInConnected,
      looks = {
        [true] = {
          "work_in_connected_domes_on.png",
          "ip_sections_on.png",
          WorkInConnected,
          "green",
          WorkInConnectedRollover,
        },
        [false] = {
          "work_in_connected_domes_off.png",
          "ip_sections_off.png",
          WorkInConnected,
          "red",
          WorkInConnectedRollover,
        },
      },
    },
    {
      key = "allow_service_in_connected",
      class = "Dome",
      section = "sectionDome",
      row = M.PolicyRow,
      when = Shelters,
      broadcast = "DomeBuildings",
      broadcast_name = DOMES,
      toggle = "ToggleServiceInConnected",
      shows = "AllowsServiceFromConnected",
      -- sectionDome's hint, blank under the law that forbids services in connected Domes.
      overridden = function()
        return ActiveLaws.Policy_Services_DomeFocused
      end,
      needs = { "GetUIServiceInConnectedText", "GetUIServiceInConnected" },
      title = ServiceInConnected,
      looks = {
        [true] = {
          "service_in_connected_domes_on.png",
          "ip_sections_on.png",
          ServiceInConnected,
          "green",
          ServiceInConnectedRollover,
        },
        [false] = {
          "service_in_connected_domes_off.png",
          "ip_sections_off.png",
          ServiceInConnected,
          "red",
          ServiceInConnectedRollover,
        },
      },
    },
    {
      key = "accept_colonists",
      class = { "Dome", "MicroGHabitatBase" },
      section = { "sectionDome", "sectionMicroGHabitat" },
      row = M.PolicyRow,
      when = Shelters,
      broadcast = "DomeBuildings",
      broadcast_name = COMMUNITIES,
      toggle = "ToggleAcceptColonists",
      title = T(364), -- Immigration Policy
      looks = {
        [true] = {
          "accept_colonists_on.png",
          "ip_sections_on.png",
          T(8735), -- Accepts Colonists
          "green",
          PolicyText(T(7660), T(13568)), -- Immigration Policy rollover, accepting Colonists
        },
        [false] = {
          "accept_colonists_off.png",
          "ip_sections_off.png",
          T(8736), -- Quarantined
          "red",
          PolicyText(T(365), T(13571)), -- Immigration Policy rollover, quarantined
        },
      },
    },
    {
      key = "selected_crop",
      class = "FarmBase",
      section = "sectionCrop",
      row = M.CropRows,
      when = function(view)
        return view:ShowCropSelector()
      end,
      needs = {
        "ShowCropSelector",
        "GetCropsAvailable",
        "GetInfopanelSelectorItems",
        "GetCrop",
        "GetTextSelectNewCrop",
        "GetTextSelectNewCropRolloverHint",
        "GetTextSelectNewCropRolloverHintGamepad",
        "GetTextNoCropRollover",
        "GetCropOutputs",
        "GetUICropProductionText",
        "GetCropWaterDemand",
        "ApplyProductionBonus",
        "GetGrowthDuration",
        "SetCrop",
      },
      check = function()
        return MissingGlobal { "UICropUpdate" }
      end,
      initial = function(view) -- FarmBase:GameInit plants the first available crop.
        for _, crop_id in ipairs(view:GetCropsAvailable()) do
          if IsCropAvailable(crop_id) then
            return { crop_id }
          end
        end
        return {}
      end,
      offered = function(value, view)
        local crops = view:GetCropsAvailable()

        return OfferedSlots(value, M.HARVEST_SLOTS, false, function(id)
          return table.find(crops, id) and IsCropAvailable(id)
        end)
      end,
      apply = function(bld, value)
        for slot = 1, M.HARVEST_SLOTS do
          bld:SetCrop(slot, value[slot] or false)
        end
      end,
    },
    {
      key = "selected_recipes",
      class = "RecipeProductionBuilding",
      section = "sectionRecipeProductionBuilding",
      row = M.RecipeRows,
      needs = {
        "GetRecipes",
        "GetInfopanelSelectorItems",
        "SetRecipeAtSlot",
        "GetRecipeOutputAmount",
        "GetStoredResourceAmount",
      },
      initial = function(view) -- RecipeProductionBuilding:GameInit.
        for slot, slot_def in ipairs(view.RecipeSlots) do
          local recipes = view:GetRecipes(slot_def.id)
          if recipes and next(recipes) then
            return { [slot] = recipes[1].id }
          end
        end
        return {}
      end,
      offered = function(value, view)
        return OfferedSlots(value, #view.RecipeSlots, false, function(id, slot)
          local recipes = view:GetRecipes(view.RecipeSlots[slot].id)
          local recipe = table.find_value(recipes or empty_table, "id", id)

          return recipe and GetPresetLockStateAndText(recipe, view.player) == "enabled"
        end)
      end,
      apply = function(bld, value)
        for slot = 1, #bld.RecipeSlots do
          bld:SetRecipeAtSlot(slot, value[slot] or false)
        end
      end,
    },
    {
      key = "harvest_type",
      class = { "VegetationPlant", "Pasture" },
      section = { "sectionVegetationPlant", "sectionPasture" },
      row = M.HarvestRows,
      needs = {
        "GetHarvestType",
        "GetHarvestTypesTable",
        "GetHarvestTypeInfo",
        "GetDefaultHarvestTypeId",
        "GetInfopanelSelectorItems",
        "GetNextHarvestIndex",
        "SetHarvestType",
      },
      check = function()
        return MissingGlobal { "UIVegCropUpdate", "UIBreedUpdate", "HexToWorld" }
          or MissingMethod(
            "VegetationPlant",
            "GetCropDisplayName",
            "GetUICropProductionText",
            "GetUIPlantCount"
          )
          or MissingMethod("ForestationPlantBase", "GetDefaultPlantShape")
          or MissingMethod("OpenFarmBase", "GetDefaultPlantShape")
          or MissingMethod(
            "Pasture",
            "GetBreedOutputResources",
            "GetUIBreedProductionText",
            "IsResourceProductionAllowed",
            "ApplyOutputModifier"
          )
      end,
      -- A plant or breed gone with its DLC or mod would break the building's panel.
      valid = function(value, view, class)
        if type(value) ~= "table" then
          return false
        end

        local types = class:GetHarvestTypesTable()
        for slot = 1, M.HARVEST_SLOTS do
          local id = value[slot]
          if type(id) ~= "string" or id ~= class.no_harvest_type_id and not types[id] then
            return false
          end
        end

        return true
      end,
      initial = function(view) -- ThreeHarvestTypesBuilding:Init.
        local none = view.no_harvest_type_id
        return { view:GetDefaultHarvestTypeId(), none, none }
      end,
      -- A Ranch lists every breed of its kind, and none is locked.
      offered = function(value, view, class)
        local plants = IsKindOf(class, "VegetationPlant") and view:GetCropPresets()
        if not plants then
          return value
        end

        return OfferedSlots(value, M.HARVEST_SLOTS, view.no_harvest_type_id, function(id)
          local plant = table.find_value(plants, "id", id)

          return plant and view:CheckHarvestRequirements(plant)
        end)
      end,
      apply = function(bld, value)
        for slot = 1, M.HARVEST_SLOTS do
          if bld.harvest_type[slot] ~= value[slot] then
            bld:SetHarvestType(value[slot], slot)
          end
        end
      end,
    },
    {
      key = "UIRange",
      class = "UIRangeBuilding",
      section = {
        "sectionVegetationPlant",
        "customTriboelectricScrubber",
        "customSubsurfaceHeater",
      },
      row = M.RangeSection,
      needs = { "OnPreChangeRange", "OnPostChangeRange" },
      range = function(view, class)
        local meta = class:GetPropertyMetadata("UIRange")
        return meta.min, meta.max
      end,
      -- A range outside the bounds has no slider (Core Heat Convector).
      when = function(view, class)
        local meta = class:GetPropertyMetadata("UIRange")
        return meta
          and meta.min < meta.max
          and view.UIRange >= meta.min
          and view.UIRange <= meta.max
      end,
      apply = function(bld, value) -- SetUIRange only acts on the selected building.
        if value == bld.UIRange then
          return
        end
        bld:OnPreChangeRange(value)
        bld.UIRange = value
        bld:OnPostChangeRange()
      end,
      pose = function(body, view, class)
        M.PoseBall(body, view.UIRange, class)
      end,
    },
    -- Apart from UIWorkRadius: without the DLC, its missing class would disable drone hubs' too.
    {
      key = "work_radius",
      class = "RobotCenterBase",
      dlc = "alan",
      section = "customRobotCenterBase",
      row = M.RangeSection,
      range = ServiceAreaRange,
      offered = OfferedRange,
      set = "SetUIWorkRadius",
    },
    {
      key = "opened",
      class = "StirlingGeneratorBase",
      strip = "customStirlingGenerator",
      button = M.ToggleButton,
      toggle = "ToggleOpenedState",
      pose = function(body, view)
        M.PoseState(body, view:IsOpened() and "idleOpened" or "idle")
      end,
      needs = { "GetUIOpenStatus", "IsOpened" },
      game_button = { class = "customStirlingGenerator" },
    },
    -- How many Shuttles a hub and Trains a Station are to construct, under the building's own field
    -- names, which its panel's texts read, ordered by its own method. As a Vehicle Bay's orders
    -- below, a built one's go to neither its copy nor its rebuild.
    {
      key = "queued_shuttles_for_construction",
      class = "ShuttleHubBase",
      strip = { "customShuttleHub", "customJumperShuttleHub" },
      button = M.ShuttleButton,
      orders = true,
      section = { "customShuttleHub", "customJumperShuttleHub" },
      row = M.ShuttleSection,
      broadcast = false,
      when = M.HasOwnPanel,
      valid = M.IsCount,
      offered = function(value, view)
        local orders = Min(value, M.ShuttleRoom(view))

        return orders > 0 and orders or nil
      end,
      set = "QueueConstructShuttle",
      gather = false,
      needs = {
        "CreateResourceRequests",
        "GetShuttleConstructionCostsStr",
        "GetSingleShuttleCostStr",
      },
      check = MissingForPanel,
    },
    {
      key = "trains_in_construction",
      class = "Station",
      strip = "customStation",
      button = M.TrainButton,
      orders = true,
      section = "customStation",
      row = M.TrainSection,
      broadcast = false,
      when = M.HasOwnPanel,
      valid = M.IsCount,
      set = "ConstructTrain",
      gather = false,
      needs = {
        "ConstructTrain_Update",
        "GetConstructResourceAmountMP",
        "GetConstructResourceAmountMetal",
        "GetConstructResourceMP",
        "GetConstructResourceMetal",
        "GetConstructResourceTotalMP",
        "GetConstructResourceTotalMetal",
        "GetConstructTrainCostMP",
        "GetConstructTrainCostMetal",
        "GetServicingTrainsCount",
        "GetTrainsSectionRollover",
      },
      check = MissingForPanel,
    },
    {
      key = "transport_mode",
      class = "ShuttleHubBase",
      strip = { "customShuttleHub", "customJumperShuttleHub" },
      apply = false,
      button = M.ToggleButton,
      broadcast = false,
      values = { "all", "cargo", "people" },
      toggle = "ToggleTransportMode",
      needs = { "ToggleTransportMode_Update", "GetUITransportModeCurrentStatus" },
      game_button = {
        title = function(view, class)
          return IsKindOf(class, "JumperShuttleHubBase") and T(11500) -- Transport Mode
            or T(11423) -- Toggle Transport Mode
        end,
        text = T(11499), -- Transport Mode rollover, with its status
        hint = T(11501), -- <left_click> Toggle Transport Mode
        hint_gamepad = T(11502), -- <ButtonA> Toggle Transport Mode
      },
    },
    -- Whether a landed rocket refuses fuel, which a new one takes right away, with no destination.
    -- The game allows fuel again as the rocket gets one.
    {
      key = "refuel_disabled",
      class = "UniversalRocketBase",
      section = "customUniversalRocket",
      row = M.RefuelRow,
      broadcast = false,
      toggle = "ToggleRefuel",
      when = function(view)
        return view:IsPlayerControlled()
      end,
      needs = {
        "UIUpdateRefuelRow",
        "IsPlayerControlled",
        "IsRocketLanded",
        "GetFuelResourceRequest",
        "GetFuelResourceStored",
      },
    },
    {
      key = "training_policy",
      class = "MartianUniversityBase",
      section = "customMartianUniversity",
      row = M.PolicyRow,
      values = { "auto train", "train as needed" },
      toggle = "CycleTrainPolicy",
      title = T(277137283475), -- Training Mode
      looks = {
        ["auto train"] = {
          "train.png",
          "ip_sections_on.png",
          T(897843150643), -- Train specialists continuously
          "green",
          TrainingRollover(T(188710739870)), -- Train specialists continuously
        },
        ["train as needed"] = {
          "train_as_needed.png",
          "ip_sections_limit.png",
          T(657118553938), -- Train specialists when needed
          "yellow",
          TrainingRollover(T(957753052402)), -- Train specialists when needed
        },
      },
    },
    {
      key = "specialization",
      class = "MartianUniversityBase",
      section = "customMartianUniversity",
      row = M.SpecializationRow,
      set = "SetTrainedSpecialization",
      needs = { "GetInfopanelSelectorItems", "GetSpecialization" },
    },
    -- A trade pad's export and import, a resource or false, and "Funding" as an import. A repealed
    -- Black Market Trading law clears from a built pad what it alone allows
    -- (ResetBlackMarketTradeOffers). A site keeps such a choice, which reads as unset, and is not
    -- applied, while the game's picker would not offer it.
    {
      key = "export_resource",
      class = "TradePadBase",
      section = "customTradePad",
      row = M.ExportRows,
      needs = TRADE_METHODS,
      valid = function(value, view, class)
        return value == false or table.find(TradeOffers(view, class, 1, false), value) ~= nil
      end,
      apply = function(bld, value)
        bld:SetTradeOfferResource(1, value)
      end,
    },
    -- Applied after the export, which it is checked against. The two pickers differ under the law:
    -- beside Concrete as an import, Rare Metals are offered as an export, but not the reverse. A
    -- pair either one offers stands. Else the import is unset: Funding beside an export the black
    -- market does not buy, which would trade for nothing.
    {
      key = "import_resource",
      class = "TradePadBase",
      section = "customTradePad",
      row = M.ImportRow,
      needs = TRADE_METHODS,
      valid = function(value, view, class)
        if value == false then
          return true
        end

        local export = view.export_resource

        return table.find(TradeOffers(view, class, 2, false), value) ~= nil
          and (
            not export
            or table.find(TradeOffers(view, class, 2, export), value) ~= nil
            or table.find(TradeOffers(view, class, 1, value), export) ~= nil
          )
      end,
      apply = function(bld, value)
        bld:SetTradeOfferResource(2, value)
      end,
    },
    {
      key = "TradeAmount",
      class = "TradePadBase",
      section = "customTradePad",
      row = M.TradeAmountSection,
      set = "SetTradeAmount",
      check = function()
        local meta = g_Classes.TradePadBase:GetPropertyMetadata("TradeAmount")

        return not (meta and meta.min and meta.max and meta.step) and "no bounds on TradeAmount"
      end,
      valid = function(value, view, class)
        local meta = class:GetPropertyMetadata("TradeAmount")

        return type(value) == "number" and value >= meta.min and value <= meta.max
      end,
    },
    -- A Vehicle Bay's orders, under the building's own field names, which its panel's texts read:
    -- the Rover it constructs, by its building's name, then its queue of Drones and Biorobots. They
    -- are what a player plans on a site. A built bay's depend on the moment it is copied or
    -- destroyed, so neither its copy nor its rebuild gets them, as in the game.
    {
      key = "rover_construction_class",
      class = "DroneFactoryBase",
      section = "customDroneFactory",
      row = M.RoverRow,
      when = function(view)
        return M.IsResearched(view, "RoverPrinting")
      end,
      valid = M.IsRoverOffered,
      set = "SetRoverConstruction",
      gather = false,
      needs = {
        "GetInfopanelSelectorItems",
        "GetUIRoverConstructionIcon",
        "GetUIRoverConstructionResourcesText",
        "GetUIRoverConstructionTitle",
        "IsConstructingRover",
      },
      check = function()
        return MissingGlobal { "GetRoverConstructionOptions", "GetRoverConstructionResourceIds" }
      end,
    },
    {
      key = "construction_queue",
      class = "DroneFactoryBase",
      strip = "customDroneFactory",
      button = M.OrderButtons,
      orders = true,
      section = "customDroneFactory",
      row = M.OrderSection,
      broadcast = { class = "DroneFactoryBase", both_maps = true },
      when = M.CanQueue,
      initial = function() -- DroneFactoryBase:Init.
        return {}
      end,
      valid = M.IsQueue,
      offered = function(value, view)
        local orders = M.ResearchedOrders(view)
        local offered = table.ifilter(value, function(id)
          return table.find(orders, "id", id)
        end)

        return next(offered) and offered or nil
      end,
      apply = M.PlaceOrders,
      gather = false,
      needs = {
        "ConstructAndroid",
        "ConstructDrone",
        "GetConstructAndroidCost",
        "GetConstructAndroidInAllText",
        "GetConstructDroneCost",
        "GetConstructDroneInAllText",
        "GetConstructResource",
        "GetConstructResourceAmount",
        "GetConstructResourceTotal",
      },
    },
    -- { [res] = one of ELEVATOR_STATES }, Share absent: the game applies it, and both ends hold it.
    {
      key = "resource_storage_states",
      class = "ElevatorBase",
      section = "customElevator",
      row = M.ResourceRows,
      check = function()
        return MissingForGroups()
          or MissingMethod(
            "MapSharedDepot",
            "GetResAcceptIcon",
            "ResourceRolloverText",
            "ExpandStorableResources"
          )
      end,
      valid = ResourceStates(ELEVATOR_STATES),
      depot = ElevatorDepot,
      resources = function(view)
        return StationResources(ElevatorDepot(view), g_Classes.MapSharedDepot)
      end,
      modes = ELEVATOR_STATES, -- Elevator.lua's res_states.
      mode = "GetStorageState",
      write = function(params, view, resources, mode)
        local states = table.copy(view.resource_storage_states or empty_table)

        for _, res in ipairs(resources) do
          states[res] = mode ~= "bidirectional" and mode or nil
        end

        params.resource_storage_states = next(states) and states or nil
      end,
      apply = false,
    },
    {
      key = "trait1",
      class = SCHOOLS,
      section = "sectionTraits",
      row = M.TraitRows,
      needs = { "GetInfopanelSelectorItems", "SetTrait" },
      offered = OfferedTrait,
      settles = { "trait1", "trait2", "trait3" },
      -- A Sanatorium drops a trait it can no longer cure, a repealed law having let it. What a
      -- queued upgrade will let it cure stays, once the colony has unlocked it: until then, the
      -- building can stand without it for long. No need names ValidateTraits, which a School does
      -- without: with it gone, a Sanatorium's traits stay as stored.
      settle = function(choices, class)
        if not IsKindOf(class, "SanatoriumBase") then
          return empty_table
        end

        local queued = choices.queued_upgrades or empty_table
        local sanatorium = setmetatable({
          UpdateVisitors = empty_func,
          IsUpgradeOn = function(_, id)
            return queued[id] and UIColony:IsUpgradeUnlocked(id)
          end,
        }, { __index = choices })

        sanatorium:ValidateTraits()

        return {
          trait1 = sanatorium.trait1,
          trait2 = sanatorium.trait2,
          trait3 = sanatorium.trait3,
        }
      end,
    },
    { key = "trait2", class = SCHOOLS, offered = OfferedTrait },
    { key = "trait3", class = SCHOOLS, offered = OfferedTrait },
    {
      key = "closed_residence_slots",
      class = "Residence",
      section = "sectionResidence",
      needs = { "ClosePositions", "KickResident" },
      -- The game closes them before GameInit brings the bonuses to the building's capacity (the
      -- Architect's), which leaves the slots over the plain capacity open. The dome's homeless move
      -- into those during GameInit (seen in the game), and an occupied slot does not close: the
      -- newcomers in excess leave first. No home is placed instantly, which would skip this (read
      -- in the game's templates).
      apply = function(bld, value)
        for i = #bld.colonists, Max(bld.capacity - value, 0) + 1, -1 do
          bld:KickResident(bld.colonists[i], i)
        end

        bld:ClosePositions(bld.capacity - value + 1)
      end,
      gather = function(bld)
        return bld.closed > 0 and bld.closed or nil
      end,
      valid = IsNumber,
      settles = { "closed_residence_slots" },
      settle = function(choices)
        local closed = choices.closed_residence_slots or 0

        return {
          closed_residence_slots = M.FitClosed(closed, choices.counted_slots, choices.capacity),
        }
      end,
      row = M.ResidenceSection,
      when = function(view)
        return view.capacity > 0
      end,
    },
    -- How many slots a shift, or a home, had as its closed ones were counted, on the site or in the
    -- building it copies: a law or a bonus can change how many the building has (FitClosed).
    -- A count stored without it reads as taken before any.
    {
      key = "counted_slots",
      class = { "Workplace", "TrainingBuilding", "Residence" },
      apply = false,
      valid = IsNumber,
      initial = function(view, class)
        return view["base_" .. M.SlotLimit(class)]
      end,
      gather = function(bld)
        return bld[M.SlotLimit(bld)]
      end,
      settles = { "counted_slots" },
      settle = function(choices, class)
        return { counted_slots = choices[M.SlotLimit(class)] }
      end,
    },
    {
      key = "storage_mode",
      class = "MechanizedDepot",
      section = "sectionMultiResourceStorage",
      row = M.StorageModeRow,
      values = { "store", "stockpile", "remove" },
      resources = DepotResources,
      get = "GetStorageMode",
      set = "SetStorageMode",
      needs = { "GetResAcceptIcon", "ResourceRolloverText" },
      initial = function(view, class)
        return class.GetStorageMode(view)
      end,
    },
    -- The game applies both keys and copies them; the mechanized depots keep their storage_mode
    -- setting, the stations theirs.
    {
      key = "storage_modes",
      class = { "UniversalStorageDepotBase", "MultiResourceDepotBase", "WasteRockDumpSite" },
      except = "Station",
      section = "sectionMultiResourceStorage",
      row = M.ResourceRows,
      -- ipWasteRockSite draws the dump's rows with no condition.
      when = function(view, class)
        return IsKindOf(class, "WasteRockDumpSite") or view.show_depot_details
      end,
      needs = { "GetResAcceptIcon", "ResourceRolloverText", "GetStorageRowHints" },
      check = function()
        return MissingGlobal { "GroupResourcesForIP", "GroupResourceIds" }
          or MissingMethod("UniversalStorageDepotBase", "SetStorableResources")
          or MissingMethod("MultiResourceDepotBase", "ExpandStorableResources")
      end,
      -- A depot with no modes set copies as false (StorageDepot:GatherCopyParams).
      valid = function(value)
        return value == false or AreDepotModes(value)
      end,
      answers = { GetResStorageMode = DepotMode },
      resources = DepotResources,
      modes = { "store", "auto", "stockpile", "remove" }, -- StorageDepotModes.
      mode = "GetResStorageMode",
      beside = { "forbidden_resources" },
      write = function(params, view, resources, mode)
        local universal = Universal(g_Classes[view.class])
        local modes = table.copy(view.storage_modes or empty_table)
        local forbidden = table.icopy(Forbidden(view))

        for _, res in ipairs(resources) do
          local forbid = universal and mode == "remove"

          modes[res] = mode ~= "auto" and not forbid and mode or nil
          table.remove_entry(forbidden, res)
          if forbid then
            forbidden[#forbidden + 1] = res
          end
        end

        params.storage_modes = next(modes) and modes or nil
        if universal then
          params.forbidden_resources = forbidden
        end
      end,
      -- The game applies the modes, and a depot's requests take a pending removal as they are
      -- created (MultiResourceDepotBase:ApplyResStorageMode, and Hooks.lua for the dump).
      apply = false,
      -- The game copies storage_modes, which loses a removal once its request exists. The copy of a
      -- depot other than the universal one, which lists its removals in forbidden_resources, keeps
      -- it as a pending removal.
      gather = function(bld)
        local modes = table.copy(bld.storage_modes or empty_table)

        if not Universal(bld) then
          for res in pairs(bld.demand or empty_table) do
            if bld:GetResStorageMode(res) == "remove" then
              modes[res] = "remove"
            end
          end
        end

        return next(modes) and modes or false
      end,
    },
    -- { [res] = "stockpile" or "disabled" }: a key of the mod's own, as the game's getters run on
    -- the View read transport_policy and storage_modes. Ctrl+click reaches every station site, as
    -- Station:SetAcceptResourceState reaches every Station.
    {
      key = "transport_states",
      class = "Station",
      section = "sectionMultiResourceStorage",
      row = M.ResourceRows,
      broadcast = { class = "Station" },
      -- A station replacing the setter has states of its own, which these would offer, copy and
      -- apply wrongly: a compatibility entry may give it rows (Compat.lua).
      unless = "WhenBuiltOwnTransportStates",
      when = function(view)
        return view.show_depot_details
      end,
      needs = {
        "GetResAcceptIcon",
        "ResourceRolloverText",
        "SetAcceptResourceState",
        "IsResourceEnabled",
        "ExpandStorableResources",
        "GetMaxStorageForAnyOneResource",
      },
      check = MissingForGroups,
      valid = ResourceStates(STATION_STATES),
      answers = { GetTransportState = StationState, GetResDesiredAmount = StationDesired },
      resources = StationResources,
      modes = { "balance", "stockpile", "disabled" }, -- Station.lua's transport_states.
      mode = "GetTransportState",
      -- A copied pending removal goes, so the mod's key alone says what the player set.
      write = function(params, view, resources, mode)
        local states = table.copy(view.transport_states or empty_table)
        local modes = type(params.storage_modes) == "table" and params.storage_modes

        for _, res in ipairs(resources) do
          states[res] = mode ~= "balance" and mode or nil
          if modes then
            modes[res] = nil
          end
        end

        params.transport_states = next(states) and states or nil
        if modes and not next(modes) then
          params.storage_modes = nil
        end
      end,
      -- A resource locked when the station completes has no request yet, on which the setter
      -- asserts: the state waits where the game keeps it for one, a removal in storage_modes, which
      -- the request's creation consumes (ApplyResStorageMode), Stockpile in transport_policy.
      apply = function(bld, value)
        for res, state in sorted_pairs(value) do
          if (bld.demand or empty_table)[res] and (bld.supply or empty_table)[res] then
            bld:SetAcceptResourceState(res, state)
          elseif state == "disabled" then
            bld.storage_modes = bld.storage_modes or {}
            bld.storage_modes[res] = "remove"
          else
            bld.transport_policy[res] = state
          end
        end
      end,
      -- Remove only where the request exists and is suspended: a locked resource has none, and
      -- GetTransportState would call it Remove.
      -- A pending removal rides in the game's storage_modes.
      gather = function(bld)
        local states = {}

        for res, policy in pairs(bld.transport_policy or empty_table) do
          states[res] = policy == "stockpile" and policy or nil
        end
        for res in pairs(bld.demand or empty_table) do
          if not bld:IsResourceEnabled(res) then
            states[res] = "disabled"
          end
        end

        return next(states) and states or nil
      end,
    },
    {
      key = "overtime",
      class = "Workplace",
      section = "sectionWorkshifts",
      row = M.OvertimeRow,
      when = function(view)
        return view.max_workers > 0
      end,
      toggle = "ToggleOvertime",
      needs = { "GetUIOvertimeText", "GetUIOvertimeForbiddenText" },
      settles = { "overtime" },
      settle = function(choices)
        return { overtime = choices.overtime and not ActiveLaws.Policy_HeavyWorkload_Protection }
      end,
    },
    -- The shifts and what goes with them, each as SettleShifts (Shifts.lua) leaves it.
    {
      key = "closed_shifts",
      class = "ShiftsBuilding",
      section = "sectionWorkshiftsRow",
      apply = M.OpenShifts,
      row = M.ShiftRows,
      needs = { "IsClosedShift", "IsShiftEnabledByDefault", "OpenShift" },
      check = function()
        return MissingGlobal { "ShiftNames", "StatsImpacts" }
      end,
      valid = IsTable,
      initial = function(view) -- ShiftsBuilding:GameInit.
        local closed = {}
        for shift = 1, view.max_shifts do
          closed[shift] = not view:IsShiftEnabledByDefault(shift)
            or view.active_shift > 0 and view.active_shift ~= shift
        end
        return closed
      end,
      gather = false,
      settles = {
        "active_shift",
        "closed_shifts",
        "robot_shifts",
        "closed_robot_slots",
        "closed_workplaces",
        "closed_visitor_slots",
        "ui_working",
      },
      settle = M.SettleShifts,
      loses = M.LosesNight,
    },
    -- The shift of a single-shift building, which the game applies and copies.
    -- Night Shift Protection checks a new building before GameInit restores its closed shifts
    -- (Laws.lua: OnMsg.ConstructionComplete), and so moves off the night shift one that is turned
    -- off, which it leaves there once built.
    {
      key = "active_shift",
      class = "ShiftsBuilding",
      needs = { "IsClosedShift", "OpenShift" },
      valid = IsNumber,
      gather = false,
      apply = function(bld, value)
        if bld.active_shift == value then
          return
        end

        if bld:IsClosedShift(value) then
          bld.active_shift = value
        else
          bld:OpenShift(value)
        end
      end,
    },
    -- Robots shifts (DLC alan); ShiftRows draws them. The game keeps them with no Robotics Hub in
    -- range, warning on the building.
    {
      key = "robot_shifts",
      class = "Workplace",
      dlc = "alan",
      apply = false,
      needs = {
        "CanUseRobots",
        "GetWorkshiftState",
        "HasAnyRobotShift",
        "HasShiftInState",
        "IsRobotShift",
        "IsRobotsOnly",
        "GetEmptyRobotSlotProps",
        "GetWorkshiftUIRow",
      },
      valid = IsTable,
      offered = function(value, _, class)
        return RobotsUnlocked(class) and value or nil
      end,
      initial = function()
        return {}
      end,
    },
    {
      key = "closed_robot_slots",
      class = "Workplace",
      dlc = "alan",
      apply = false,
      valid = IsTable,
      initial = function()
        return {}
      end,
      -- A shift back to colonists keeps its count in the building (SetShiftRobots), which a site
      -- where only Robots work would show and its building drop: a copy leaves it behind.
      gather = function(bld)
        local closed = {}
        for shift, count in pairs(bld.closed_robot_slots or empty_table) do
          closed[shift] = bld.robot_shifts and bld.robot_shifts[shift] and count or 0
        end
        return closed
      end,
    },
    -- The game applies and copies them, then loses some as a law lowers the building's workers
    -- during its GameInit.
    {
      key = "closed_workplaces",
      class = "Workplace",
      needs = { "IsClosedShift", "ClosePositions" },
      check = MissingForSlots,
      valid = IsTable,
      apply = function(bld, value)
        M.CloseShiftSlots(bld, "workers", bld.max_workers, value)
      end,
      gather = false,
    },
    {
      key = "closed_visitor_slots",
      class = "TrainingBuilding",
      needs = { "IsClosedShift", "ClosePositions" },
      check = MissingForSlots,
      valid = IsTable,
      apply = function(bld, value)
        M.CloseShiftSlots(bld, "visitors", bld.max_visitors, value)
      end,
    },
    -- The extender's uplink, the target's handle: a key of the mod's own, as an object rides in no
    -- copy. Linked once built through the game's SetUplink, as the player's click would, with no
    -- range check: the game keeps a link out of range and warns. A target gone, or a link that
    -- would loop, leaves it unlinked. A target still a site is waited on: its handle goes to the
    -- built extender's field of the same name, and it links when the target completes unless the
    -- player linked it meanwhile; a target site completing first hands its new handle to the sites
    -- waiting on it (Hooks.lua). A rebuild keeps it, and a waiting extender's rebuild still waits;
    -- a Copy drops it at placement (Hooks.lua).
    {
      key = "uplink_handle",
      class = "DroneHubExtenderBase",
      strip = "customDroneHubExtender",
      section = "sectionUplink",
      button = M.LinkButton,
      row = M.UplinkSection,
      -- Validate looks for the class at load: were it gone, the log would say so there and the
      -- panel count it among the features that are off, where a row failing as it builds shows no
      -- note. Not in check, which would take the Link button too.
      spawns = true,
      default = false,
      broadcast = false,
      toggle = "ToggleLinkInteractionMode",
      -- What the game's link mode asks of its controlled unit, which the site answers with
      -- (SITE_METHODS, Hooks.lua).
      needs = {
        "ToggleLinkInteractionMode_Update",
        "SetUplink",
        "CanBeControlled",
        "SetInteractionState",
        "OnInteractionModeChanged",
        "GetCursor",
        "ResolveObjAt",
        "CanInteractWithObject",
        "InteractWithObject",
      },
      check = function()
        return MissingGlobal { "GetUnitControlDlg", "SelectionArrowAdd", "HandleToObject" }
          or g_Classes.DroneHubExtenderBase.uplink_handle ~= nil
            and "DroneHubExtenderBase:uplink_handle is taken"
      end,
      valid = IsNumber,
      apply = function(bld, value)
        return M.LinkUplink(bld, M.UplinkTarget(value))
      end,
      gather = function(bld)
        return IsValid(bld.uplink) and bld.uplink.handle
          or not bld.uplink and bld.uplink_handle
          or nil
      end,
    },
    {
      key = "priority",
      class = "Building",
      strip = "ipBuilding",
      apply = false,
      button = M.PriorityButton,
      needs = { "GetUIPriority" },
      when = function(view)
        return view.prio_button
      end,
      values = PRIORITIES,
    },
    {
      key = "ui_working",
      class = "Building",
      strip = "ipBuilding",
      -- The game applies it, then turns a building with every shift closed off in GameInit, and on
      -- as a shift opens (OpenShifts). A training building's own button turns it on without opening
      -- one, so its site can be on too.
      apply = function(bld, value)
        if IsKindOf(bld, "ShiftsBuilding") then
          bld:SetUIWorking(value)
        end
      end,
      gather = false,
      button = M.ToggleButton,
      when = function(view)
        return view.on_off_button
      end,
      toggle = "ToggleWorking",
      follow = M.PowerShifts,
      needs = { "ToggleWorking_Update", "GetUIWorkingStatus", "SetUIWorking" },
      game_button = {
        title = T(627191661712), -- Turn On/Off
        text = T(382329017655), -- Turn On/Off rollover, with its status
      },
    },
    {
      key = "working",
      class = "Building",
      apply = false, -- What working-dependent getters read.
      initial = function(view)
        return view.ui_working
      end,
    },
    {
      key = "filter_residents",
      class = "HotelBase",
      strip = "ipBuilding",
      button = M.ToggleButton,
      values = { "Everyone", "Tourists" },
      toggle = "ToggleTouristOnly",
      needs = { "ToggleTouristOnly_Update", "GetUITouristOnlyStatus" },
      game_button = {
        title = T(129927784288), -- Tourist Restrictions On/Off
        text = T(178777171911), -- Tourist Restrictions rollover, with its status
        hint = T(238148642034), -- <left_click> Activate, Ctrl+click Activate for all
        hint_gamepad = T(919224409562), -- <ButtonA> Activate, <ButtonY> Activate for all
      },
    },
    {
      key = "specialist_enforce_mode",
      class = "Workplace",
      strip = "sectionWorkplace",
      button = M.ToggleButton,
      when = function(view)
        return view.max_workers > 0
      end,
      toggle = "ToggleSpecialistEnforce",
      needs = { "ToggleSpecialistEnforce_Update" },
      game_button = { class = "sectionWorkplace" },
    },
    -- A mechanized depot keeps this on its first stockpile, and the game's own Copy leaves it out.
    {
      key = "user_include_in_lrt",
      class = { "StorageDepot", "MechanizedDepot", "Elevator" },
      except = "UniversalRocketBase", -- A depot by its class, whose panel has no such button.
      strip = "ipBuilding",
      button = M.ToggleButton,
      toggle = "ToggleLRTService",
      needs = { "ToggleLRTService_Update" },
      check = function()
        local stockpile = g_Classes[g_Classes.MechanizedDepot.stockpile_class]
        if type(stockpile and stockpile.user_include_in_lrt) ~= "boolean" then
          return "no shuttle access on a mechanized depot's stockpile"
        end
      end,
      apply = function(bld, value)
        -- Only on a change: SetLRTService flips the flag of a depot no shuttle serves (the Space
        -- Elevator) before its toggle refuses.
        if ShuttleAccess(bld) ~= value then
          bld:ToggleLRTService()
        end
      end,
      gather = ShuttleAccess,
      initial = function(view, class)
        if IsKindOf(class, "MechanizedDepot") then
          return g_Classes[class.stockpile_class].user_include_in_lrt
        end
      end,
      game_button = {
        title = T(11254), -- Shuttle Access
        text = T(11233), -- Shuttle Access rollover, with its status
        hint = T(11255), -- <left_click> Toggle, Ctrl+click Toggle for all
        hint_gamepad = T(454042608125), -- <ButtonA> Toggle, <ButtonY> Toggle for all
      },
    },
    {
      key = "stockpiles",
      class = "MechanizedDepot",
      apply = false, -- What the depot's shuttle button reads its state from.
      initial = function(view)
        return { view }
      end,
    },
    -- Whether a power switch or a pipe valve splits its grid.
    {
      key = "switched_state",
      class = "SupplyGridSwitch",
      strip = "ipSwitch",
      button = M.SwitchButton,
      toggle = "Switch",
      pose = function(body, view)
        M.PoseState(body, view.switched_state and view.off_state or view.on_state)
      end,
    },
  }
end

-- Marks each class with a SetAcceptResourceState of its own, for its subclasses to inherit the
-- mark. Before the game builds its classes: it then copies every inherited method into each, and
-- none tells its own.
OnMsg.ClassesPreprocess = M.Guarded("own transport states", function(classdefs)
  for name, def in pairs(classdefs) do
    if name ~= "Station" and rawget(def, "SetAcceptResourceState") then
      def.WhenBuiltOwnTransportStates = true
    end
  end
end)

local ok, settings = M.Guard("settings table", Settings)

M.ALL = ok and settings or {}
