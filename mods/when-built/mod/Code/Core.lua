-- When Built: set a building's settings on its construction site.
--
-- Settings live in site.copy_params, the table the game's Copy button fills and
-- ConstructionSite:Complete hands to bld:ApplyCopyParams, keyed by the building's own field names.
-- Settings.lua declares each one: which buildings have it, where the game shows it, its strip
-- button (Header.lua) or its row (Rows.lua), each drawing its control (Controls.lua), and how it
-- reaches the building; Shifts.lua holds the rules of the work shifts. The panel reads every value
-- through a View of the future building; the mod applies its keys once the building's GameInit is
-- done and gathers them back into GetCopyParams, so copies keep them (Hooks.lua). This file: the
-- model, the apply, and what a click on a home's slot changes.
-- The files share the WhenBuilt table, which the library (Lib.lua) creates, filled in load order
-- (metadata.lua).

local M = WhenBuilt

M.NOTIFICATION = "WhenBuiltComplete"

-- A loaded mod's files are mounted here, packed or not.
M.IMAGES = "Mod/" .. CurrentModId .. "/Images/"

-- A game update that renames what a setting uses is expected: validation (Validate) disables that
-- setting with one log line, no error. Anything else runs under Guard (Lib.lua).

---- Settings model -------------------------------------------------------------

-- Site classes whose Complete is none the mod hooks (ConstructionSite's,
-- GridSwitchConstructionSite's and a project's, LandscapeConstructionSiteBase's, Hooks.lua): their
-- rows would apply nothing. smoke/panels.lua fails on a site class with a Complete of its own that
-- it has not classified.
M.OWN_COMPLETE = {
  "CableConstructionSite",
  "PipeConstructionSite",
  "PassageConstructionSite",
  "TrainTrackConstructionSite",
  "TrainTrackJunctionElementConstructionSite",
  "TrackJunctionConstructionSite",
}

local function Template(site)
  return not IsKindOfClasses(site, M.OWN_COMPLETE) and BuildingTemplates[site.building_class]
end

local function BuildingClass(id, template)
  local class = template.template_class ~= "" and template.template_class or id
  return g_Classes[class]
end

-- A placer is a building that only places what the player builds: once complete, a rocket's or a
-- rover's puts the real one on a spot of its model, then deletes itself (GameInit of
-- RocketBuildingBase and of BaseRoverBuilding, the first built from the second).
-- Returns the class name of what obj, a building or its class, places, and that spot, or nil.
local function Places(obj)
  if IsKindOf(obj, "RocketBuildingBase") then
    local ok, name = M.Guard("placer (" .. obj.class .. ")", obj.GetConstructionRocketEntity, obj)

    return ok and name or nil, "Rocket"
  end

  if IsKindOf(obj, "BaseRoverBuilding") and obj.rover_class then
    return obj.rover_class, "Rover"
  end
end

-- The class and template of the building a site completes into; nil for a site Template leaves out.
-- A placer's site is read as the building it places. A rover is none, and has no template: its site
-- is read as the placer.
-- A switch or valve's site turns the cable or pipe under it into one, which is no Building: its
-- template's class only stands for it in the build menu.
local function SiteClass(site)
  local template = Template(site)
  if not template then
    return
  end

  if IsKindOf(site, "GridSwitchConstructionSite") then
    local element = site.obj_to_turn_into_switch
    if not IsValid(element) then
      return
    end

    return g_Classes[element.class], template
  end

  local class = BuildingClass(site.building_class, template)
  local placed = Places(class)
  local real = placed and BuildingTemplates[placed]
  if real then
    return BuildingClass(placed, real), real
  end

  return class, template
end

-- A construction group's sites complete together. Freight station lines merge into one building
-- (FreightStationConstructionSite:GetCompletedClass): the first line, or the station's own site in
-- a rebuild, becomes the station and the others parts of it, so the settings live on that line
-- alone; a line joining a built station keeps its own table, for what applies to the whole
-- (setting.whole). Other groups (an elevator's two ends) complete into a building each, from the
-- table each site holds: a setting is written to all of them, but for what each end sets for itself
-- (setting.own).
-- copy_params is false on a site never given a setting.
local function JoinsBuilt(site)
  local leader = site.merge_leader
  return leader and IsValid(leader.merge_parent)
end

-- The site whose table this one's building completes from: its own, but for a new freight line.
local function Holder(site)
  local leader = site.merge_leader

  return leader and not JoinsBuilt(site) and leader.construction_group[2] or site
end

-- How many lines the building will have: a new freight station's sites each add one to it, all but
-- their group's leader.
local function Lines(site)
  local leader = site.merge_leader

  return leader and not JoinsBuilt(site) and #leader.construction_group - 1 or 1
end

-- The sites a setting of this one is written to. A group's leader is a site too, which completes
-- into nothing.
local function Holders(site)
  local group = not site.merge_leader and site.construction_group
  if not group then
    return { Holder(site) }
  end

  return table.ifilter(group, function(member)
    return not IsKindOf(member, "ConstructionGroupLeader")
  end)
end

-- The table the site's settings are read from, or nil.
local function Stored(site)
  return Holder(site).copy_params or nil
end

-- The table of a site with no setting. Workplace and universal depot ApplyCopyParams iterate these
-- two keys without a nil check.
local function NewParams()
  return { closed_workplaces = {}, forbidden_resources = {} }
end

-- Changes the site's settings by edit(params), run on the table of each site that shares them, or,
-- under own, on this site's alone. Each is a copy, made on every call: in a save by an earlier
-- release, the sites one Copy placed hold the same table, and writing it in place would change them
-- all. A site's model follows its settings, whichever changed.
local function Edit(site, edit, own)
  for _, holder in ipairs(own and { site } or Holders(site)) do
    local params = holder.copy_params and table.copy(holder.copy_params, true) or NewParams()

    edit(params)
    holder.copy_params = params
    M.PoseSite(holder)
  end

  -- A new freight station's other lines become its parts, which keep their defaults as when placed
  -- without Copy: the table Copy gave them goes.
  local leader = site.merge_leader
  if leader and not JoinsBuilt(site) then
    for i = 3, #leader.construction_group do
      leader.construction_group[i].copy_params = false
    end
  end
end

-- Sets one of the site's settings, nil to unset it.
local function Set(site, key, value)
  local setting = M.SETTINGS_BY_KEY[key]

  Edit(site, function(params)
    params[key] = value
  end, setting and setting.own)
end

local function Get(site, key)
  local params = Stored(site)

  return params and params[key]
end

-- What a city's labels hold of every building of a class, its sites with the site suffix: a site
-- joins its template's label, whatever labels the built class adds, and a built building that of
-- its class, which a template's building is named after.
local function ClassLabels(city, class, suffix)
  local objs = {}
  for id, template in sorted_pairs(BuildingTemplates) do
    if IsKindOf(BuildingClass(id, template), class) then
      table.iappend(objs, city.labels[id .. suffix] or empty_table)
    end
  end

  return objs
end

-- The sites in a label (a SETTINGS broadcast), or of every building of a class ({ class = name }),
-- on the site's map, or under both_maps on the surface and underground alike.
local function LabelSites(site, label)
  local suffix = g_ConstructionSiteLabelSuffix

  if type(label) == "string" then
    return site.city.labels[label .. suffix] or empty_table
  end

  if not label.both_maps then
    return ClassLabels(site.city, label.class, suffix)
  end

  local sites = ClassLabels(MainCity, label.class, suffix)
  if UndergroundMap then
    table.iappend(sites, ClassLabels(UndergroundMap.City, label.class, suffix))
  end

  return sites
end

-- The built buildings of a class in a city.
local function LabelBuilt(city, class)
  return ClassLabels(city, class, "")
end

-- Ctrl+click, as on the game's own buttons: edit(site) runs on the clicked site and, under
-- broadcast, on every other site of the building, as the game runs a setter on each.
-- BroadcastAction keeps to the site's own building (other templates can share its label); a label
-- (a SETTINGS broadcast) reaches every site in it instead, as Community:SetPolicyState reaches
-- every Dome and Habitat.
-- Broadcast skips a construction group's leader, whose member sites are in the label already, and
-- a line joining a built station, which becomes a part of that station and takes its settings.
local function Broadcast(site, broadcast, edit, label)
  edit(site)
  ObjModified(site)

  if not broadcast then
    return
  end

  local function Other(other)
    if
      other ~= site
      and not IsKindOf(other, "ConstructionGroupLeader")
      and not JoinsBuilt(other)
    then
      edit(other)
      ObjModified(other)
    end
  end

  if not label then
    return BroadcastAction(site, Other)
  end

  for _, other in ipairs(LabelSites(site, label)) do
    Other(other)
  end
end

-- A stored value a setting can take: what its valid() accepts, one of its values, a boolean for a
-- toggled flag. Saved games and other mods are input; anything else reads as unset.
-- view: the site's View, or the building the value applies to.
local function Valid(key, value, view, class)
  local setting = M.SETTINGS_BY_KEY[key]
  if not setting then
    return true
  end

  -- One that raises an error costs its own value alone. The game's list of a trade pad's imports
  -- does, under the Black Market Trading law with no rival left (TradePadBase:GetTradeResources).
  if setting.valid then
    local ok, valid =
      M.Guard("valid " .. key .. " (" .. class.class .. ")", setting.valid, value, view, class)

    return ok and valid
  end

  if setting.values then
    return table.find(setting.values, value) ~= nil
  end

  if setting.toggle then
    return type(value) == "boolean"
  end

  return true
end

local Is = IsKindOfClasses -- A class name or a list of them.

-- Whether obj (a building or its class) is of the setting's classes and not of its except ones,
-- nor marked with its unless.
local function Has(obj, setting)
  return (not setting.class or Is(obj, setting.class))
    and not (setting.except and Is(obj, setting.except))
    and not (setting.unless and obj[setting.unless])
end

-- Whether setting is one a building of class has, view being its site's View.
local function Matches(setting, view, class)
  return Has(class, setting) and (not setting.when or setting.when(view, class))
end

-- The labels every building of a class, or of a list of them, joins by itself, beside those of
-- Building:AddToCityLabels: a modifier on one reaches its buildings.
-- smoke/defaults.lua fails on one missing here.
local CLASS_LABELS = {
  AllStorageDepots = {
    "UniversalStorageDepotBase",
    "MultiResourceDepotBase",
    "MechanizedDepot",
    "WasteRockDumpSite",
    "ElevatorBase",
  },
  BaseFarm = "FarmBase",
  BaseHeater = "BaseHeater",
  Community = "Community",
  ComputeConsumer = "ComputeConsumer",
  ComputeProducer = "ComputeProducer",
  Dome = "Dome",
  DroneControl = "DroneControl",
  DustGenerator = "DustGenerator",
  FactionTargetBuilding = "FactionTargetBuilding",
  FactoryBuildings = "FactoryBuilding",
  FactoryBuildingWorkplaces = "FactoryBuildingWorkplace",
  FoodBuilding = "FoodBuilding",
  GenerateFundingBuildings = "GenerateFundingBuildingBase",
  OpenAirBuilding = "OpenAirBuilding",
  Recharger = "Recharger",
  Residence = "Residence",
  ResourceExploiter = "BuildingDepositExploiterComponent",
  ResourceProducer = "ResourceProducer",
  ShiftsBuilding = "ShiftsBuilding",
  SolarPanelBuilding = "SolarPanelBuilding",
  Station = "Station",
  TerraformingBuilding = "TerraformingBuildingBase",
  TrainingBuilding = "TrainingBuilding",
  WaterReclamationSpires = "WaterReclamationSpire",
  Workforce = "Workforce",
  Workplace = "Workplace",
}

-- The Dome a building outside every Dome joins as it is built, by its class: fn(site) answering the
-- Dome and the labels of it the building joins, or nil. None of the game's does; a compatibility
-- entry fills this (Compat.lua).
M.JOINED_DOMES = {}

-- The Dome whose modifiers reach a site's building, and the labels of it the building joins: nil
-- for all of its own, as in the Dome it stands in.
local function DomeOf(site, class)
  if IsValid(site.parent_dome) then
    return site.parent_dome
  end

  for name, joined in pairs(M.JOINED_DOMES) do
    -- The cursor's stand-in (Defaults.lua) is no placed object: it has no Dome near it.
    if IsKindOf(class, name) and IsValid(site) then
      local ok, dome, labels = M.Guard("dome of " .. class.class, joined, site)

      if ok and IsValid(dome) then
        return dome, labels
      end
    end
  end

  return site.parent_dome
end

-- The labels the building will join (Building:AddToCityLabels, and its class's own), recorded
-- instead of joined, each once, as a modifier reaches a building once however many times it joins.
local function Labels(view, class)
  local labels = { class.class }

  local recorder = {
    AddToLabel = function(_, label)
      table.insert_unique(labels, label)
    end,
  }

  -- UniversalRocketBase:AddToCityLabels, not called: every class's is combined into it, and
  -- Building's tells the whole game of a new building.
  if IsKindOf(class, "UniversalRocketBase") then
    table.iappend(labels, { "AllRockets", "UniversalRocketBase", view.RocketType })
  end

  local default_label = view.default_label
  if default_label and default_label ~= class.class then
    table.insert_unique(labels, default_label)

    if
      default_label == "Building"
      and not IsKindOf(class, "Dome")
      and not table.find(view.custom_labels or empty_table, "DomeBuildings")
    then
      table.insert_unique(labels, "BuildingNoDomes")
    end
  end

  class.SetCustomLabels(view, recorder, true)

  for label, classes in pairs(CLASS_LABELS) do
    if Is(class, classes) then
      table.insert_unique(labels, label)
    end
  end

  if IsValid(view.parent_dome) then
    -- A dome's supply grid adds what it feeds to this label, on which the Water Reclamation Spire
    -- lowers the use of water. A building using none is not told apart: its use stays 0.
    table.insert_unique(labels, "SupplyGridBuildings")

    if IsKindOf(class, "BaseResearchLab") then
      table.insert_unique(labels, "BaseResearchLab")
    end

    if view.dome_spot == "Spire" then
      table.insert_unique(labels, "Spire")
    end
  end

  return labels
end

-- A modifiable property's value with the label modifiers (techs, laws, upgrades) the building will
-- get, kept to the property's bounds as Modifiable:UpdateModifier keeps it.
-- dome_labels: those of the building's Dome it joins, where they are not labels.
local function Modified(labels, dome_labels, view, key, value)
  local containers = { UIColony, view.city }
  if IsValid(view.parent_dome) then
    containers[#containers + 1] = view.parent_dome
  end

  local modifiers, found = {}, false
  for _, container in ipairs(containers) do
    for _, label in ipairs(container == view.parent_dome and dome_labels or labels) do
      for _, modifier in pairs((container.label_modifiers or empty_table)[label] or empty_table) do
        modifiers[#modifiers + 1] = modifier
        found = found or modifier.prop == key
      end
    end
  end

  -- A building none changes keeps a value outside the bounds.
  if not found then
    return value
  end

  value = Modifiable.ModifyValueWithNonAppliedModifications(view, value, key, modifiers)
  local meta = g_Classes[view.class]:GetPropertyMetadata(key) or empty_table

  return Clamp(value, meta.min or min_int64, meta.max or max_int64)
end

-- A text's tag <X>, as the building's ResolveValue reads it: GetX, else X. The building's own, the
-- native GetProperty, answers nil on the View. A method X is left to the site: the game would call
-- it with the site as self, unguarded.
local function TagValue(view, id)
  local getter = view["Get" .. id]
  if type(getter) == "function" then
    return getter(view)
  end

  local value = view[id]
  if type(value) ~= "function" then
    return value
  end
end

-- A failed lookup fills the tag with nothing: on nil, the game would ask the site, whose value is
-- not the building's.
local function ResolveValue(view, id)
  local ok, value = M.Guard("tag " .. id .. " (" .. view.class .. ")", TagValue, view, id)
  if not ok then
    return ""
  end

  return value
end

-- The hexes a plant building will plant, which its GetPlantHexes works out from its position: the
-- shape the construction cursor reads, an Open Farm leaving out the hexes no unit can walk on.
local function PlantHexes(site, view, class)
  local shape = view:GetDefaultPlantShape(site:GetPos())
  if not IsKindOf(class, "OpenFarmBase") then
    return shape
  end

  local map = site:GetMap()
  return table.ifilter(shape, function(hex)
    return map:IsPassable(HexToWorld(hex:x(), hex:y()))
  end)
end

-- What the game makes of the settings a setting settles (setting.settle), by key: read on choices,
-- the View of what is stored. A failure leaves them as stored.
local function Settle(setting, choices, class)
  local ok, settled =
    M.Guard("settle " .. setting.key .. " (" .. class.class .. ")", setting.settle, choices, class)

  return ok and settled or empty_table
end

-- Read-only stand-in for the future building: its settings, then the value it sets itself (a
-- setting's initial), then template, then class, with modifiers on modifiable properties.
-- A setting reads as the game will leave it (setting.settle): a law or a place can overrule what
-- the player chose, which stays stored, and counts again once it no longer does.
-- The building class's own methods run on it (item lists, button looks, shift defaults); a
-- setting's getter (setting.get) answers with the setting, and a per-resource getter it answers
-- (setting.answers) with its function. A text bound to it (WithTags) fills its tags from it.
-- A View reads the site's settings once, so it is made anew after a change.
-- settings: those to read in place of the site's own, for what it would show with them.
-- Returns view, class; nil for a site SiteClass leaves out.
local function View(site, settings)
  local class, template = SiteClass(site)
  if not class then
    return
  end

  local params = settings or Stored(site) or empty_table
  local dome, dome_labels = DomeOf(site, class)

  local labels
  local function Modify(view, value, key)
    labels = labels or Labels(view, class)
    return Modified(labels, dome_labels, view, key, value)
  end

  local function Lookup(view, key)
    local value = params[key]
    if value ~= nil and Valid(key, value, view, class) then
      return value
    end

    local getter = M.SETTINGS_BY_GETTER[key]
    if getter and Has(class, getter) then
      return getter.answers and getter.answers[key]
        or function(view)
          return view[getter.key]
        end
    end

    local setting = M.SETTINGS_BY_KEY[key]
    if setting and setting.initial and Has(class, setting) then
      value = setting.initial(view, class)
      if value ~= nil then
        return value
      end
    end

    if type(class[key]) == "function" then
      return class[key]
    end -- Not the template's methods.

    value = template[key]
    if value == nil then
      value = class[key]
    end

    if type(value) == "number" then
      local meta = class:GetPropertyMetadata(key)
      if meta and meta.modifiable then
        value = Modify(view, value, key)
      end
    end

    return value
  end

  local function New(lookup)
    return setmetatable({
      city = site.city,
      player = site.player,
      class = class.class,
      parent_dome = dome,
      lines = Lines(site),
      ResolveValue = ResolveValue,
      -- The building's reads the modifiers applied to it, which the View has none of.
      ModifyValue = Modify,
      GetPlantHexes = class.GetPlantHexes and function(view)
        return PlantHexes(site, view, class)
      end,
    }, { __index = lookup })
  end

  local settled = {}

  local view = New(function(view, key)
    local setting = M.SETTLED_BY[key]

    if setting and Has(class, setting) then
      settled[setting] = settled[setting] or Settle(setting, New(Lookup), class)

      local value = settled[setting][key]
      if value ~= nil then
        return value
      end
    end

    return Lookup(view, key)
  end)

  return view, class
end

-- A text (a T object) with its tags filled as the building's would be: from params, the tags the
-- mod computes, then from the View, then from the rollover's context, the site. Wrapped by id: the
-- game fills the tags of a wrapped T object from its own context first, ahead of params.
local function WithTags(text, view, params)
  -- A fresh table, so a table passed by mistake (View's class) is never written into.
  local t = table.copy(params)

  t[1], t[2], t[3] = TGetID(text), TDevModeGetEnglishText(text), view
  return T(t)
end

-- What obj is as an extender's uplink, for IsKindOf: a built hub or extender itself (a ruin
-- included), or the class a hub or extender's site completes into; nil for anything else.
local function UplinkClass(obj)
  if not IsValid(obj) then
    return
  end

  local class = IsKindOf(obj, "ConstructionSite") and SiteClass(obj) or obj
  return IsKindOfClasses(class, "DroneHubBase", "DroneHubExtenderBase") and class or nil
end

-- The hub or extender, built or a site, that an extender's uplink handle names (the uplink_handle
-- setting, on a site or a built extender waiting on a site), or nil. The handle is resolved on
-- every read, so a target deleted since reads as none.
local function UplinkTarget(handle)
  local target = type(handle) == "number" and HandleToObject[handle]
  return UplinkClass(target) and target
end

-- The uplink chain from target up: each link, a built extender's uplink, the site it waits on while
-- it has none, or a site's target, until a hub, an unlinked extender, or a link already walked.
local function UplinkChain(target)
  local chain, walked = {}, {}

  while target and not walked[target] do
    chain[#chain + 1], walked[target] = target, true

    if IsKindOf(target, "ConstructionSite") then
      target = UplinkTarget(Get(target, "uplink_handle"))
    elseif target:HasMember("uplink") then
      target = target.uplink or UplinkTarget(target.uplink_handle)
    else
      target = nil
    end
  end

  return chain
end

-- Whether linking extender, built or a site, to target would close a loop: target's chain up
-- reaches extender.
local function UplinkLoops(target, extender)
  return table.find(UplinkChain(target), extender) ~= nil
end

-- Draws the game's selection arrow over obj, built or a site.
-- A site clips what is attached to it as a part not built yet, but for the game's signs
-- (DoUpdateSignsVisibility), which leave its clip plane as this does. The arrow then stands over
-- what the site shows: its model and its sign.
local function ArrowOver(obj)
  SelectionArrowAdd(obj)

  local arrow = SelectionArrowsOwners[obj]
  if not arrow or not IsKindOf(obj, "ConstructionSite") then
    return
  end

  local ground, top = obj:GetVisualPos():z(), 0
  obj:ForEachAttach(function(part)
    if part ~= arrow and part:GetVisible() then
      top = Max(top, part:GetObjectBBox():maxz() - ground)
    end
  end)

  arrow:DisableInheritedClipPlane()
  arrow:SetAttachOffset(point(0, 0, Max(0, top - arrow:GetEntityBBox():minz() + 100)))
end

-- The value after value in the setting's cycle (setting.values, or booleans), step 1 or -1.
local function NextValue(setting, value, step)
  local values = setting.values
  if not values then
    return not value
  end

  local i = table.find(values, value) or 1
  return values[(i - 1 + step) % #values + 1]
end

-- What a setting's resource rows are read from: the building, or the depot it holds.
local function DepotOf(setting, view)
  return setting.depot and setting.depot(view) or view
end

local function ResourceMode(setting, view, res)
  local depot = DepotOf(setting, view)

  return depot[setting.mode](depot, res)
end

-- Same arithmetic as the buildings' ClosePositions/OpenPositions on an empty building:
-- closing slot i closes it and every slot after it; opening it opens it and every slot before.
local function SlotsClosedAfterToggle(closed, i, max)
  return i <= max - closed and max - i + 1 or max - i
end

-- Clicks slot i of a home. One a law has taken since it was drawn does nothing.
local function ClickHome(site, i)
  local view = View(site)
  local capacity = view.capacity
  if i > capacity then
    return
  end

  local closed = SlotsClosedAfterToggle(view.closed_residence_slots, i, capacity)

  Edit(site, function(params)
    params.closed_residence_slots = closed > 0 and closed or nil
    params.counted_slots = closed > 0 and capacity or nil
  end)
end

-- The property giving how many slots a building of class has, in each shift or as a home, or nil.
local function SlotLimit(class)
  return IsKindOf(class, "Workplace") and "max_workers"
    or IsKindOf(class, "TrainingBuilding") and "max_visitors"
    or IsKindOf(class, "Residence") and "capacity"
    or nil
end

-- How many of a building's max slots a stored count closes, counted being how many it had when the
-- count was taken (the counted_slots setting). As in a built building, the slots a law or a bonus
-- took since are closed ones first, and those it gave are open. Without counted, that setting
-- disabled, none is taken to have changed.
local function FitClosed(closed, counted, max)
  return Clamp(closed - Max((counted or max) - max, 0), 0, max)
end

---- Applying what the game does not carry ---------------------------------------

-- Hands the building, as its site completes, what the site shows: the settings the game settles
-- (setting.settle) are written settled, so the game's own ApplyCopyParams finds nothing to
-- overrule. Otherwise a banned night shift comes back once the building's GameInit restores the
-- copy's shifts over the law's.
-- A site holding none of them is left alone, unless its building would lose them by itself
-- (setting.loses).
local function HandOver(site)
  local params = Stored(site) or empty_table
  local view, class = View(site)
  if not view then
    return
  end

  local handed = {}

  for _, setting in ipairs(M.SETTINGS) do
    if setting.settles and Has(class, setting) then
      local held = setting.loses and setting.loses(view, class)

      for _, key in ipairs(setting.settles) do
        local value = params[key]
        held = held or value ~= nil and (type(value) ~= "table" or next(value) ~= nil)
      end

      if held then
        table.iappend(handed, setting.settles)
      end
    end
  end

  if #handed > 0 then
    Edit(site, function(params)
      for _, key in ipairs(handed) do
        params[key] = view[key]
      end
    end)
  end
end

-- Through the building's own setter (setting.set, or setting.apply), its own toggle (cycled until
-- the value comes round, at most one full cycle, while it changes anything), or the field.
-- Returns setting.apply's note on the outcome, if any.
local function ApplySetting(bld, setting, value)
  local key = setting.key
  if setting.set then
    bld[setting.set](bld, value)
  elseif setting.apply then
    return setting.apply(bld, value)
  elseif setting.toggle then
    for _ = 1, setting.values and #setting.values or 2 do
      local before = bld[key]
      if before == value then
        break
      end

      bld[setting.toggle](bld)
      if bld[key] == before then
        break
      end -- The building refused (a law, a state).
    end
  else
    bld[key] = value
  end
end

-- What the building holds for the setting after applying, to compare with what was asked.
local function Observed(bld, setting)
  if setting.gather then
    return setting.gather(bld)
  end
  if setting.get then
    return bld[setting.get](bld)
  end
  return bld[setting.key]
end

-- The outcome of applying one setting: ignored (not a value it takes), applied, refused (the
-- building holds another value), failed, or applied with a check that failed (the value the
-- building holds could not be read back), then the apply's note.
local function Outcome(bld, setting, value)
  local key = setting.key
  if not Valid(key, value, bld, bld) then
    return "ignored, not a value it takes"
  end

  local applied, note = true, nil
  if setting.apply ~= false then
    applied, note =
      M.Guard("apply " .. key .. " (" .. bld.class .. ")", ApplySetting, bld, setting, value)
  end

  if not applied then
    return "failed"
  end

  local ok, held = M.Guard("check " .. key .. " (" .. bld.class .. ")", Observed, bld, setting)
  local outcome = "applied"
  if not ok then
    outcome = "applied, check failed"
  elseif held ~= nil and type(value) ~= "table" and held ~= value then
    outcome = "refused, is " .. tostring(held)
  end

  return note and outcome .. ", " .. note or outcome
end

-- Once GameInit is done, which resets some settings (DroneHubBase sets the radius to its maximum).
-- Each setting applies on its own, so one failing leaves the others applied.
-- whole: only what applies to the whole a part belongs to. Logs one line with each setting's
-- outcome.
local function ApplySettings(bld, params, whole)
  local outcomes = {}
  for _, setting in ipairs(M.SETTINGS) do
    local key, value = setting.key, params[setting.key]
    if value ~= nil and Has(bld, setting) and (not whole or setting.whole) then
      outcomes[#outcomes + 1] = key
        .. "="
        .. ValueToLuaCode(value):gsub("%s+", " ")
        .. " "
        .. Outcome(bld, setting, value)
    end
  end

  if #outcomes > 0 then
    M.Log("%s %d built: %s", bld.class, bld.handle, table.concat(outcomes, ", "))
  end

  ObjModified(bld)
end

local function GatherSettings(bld, params)
  for _, setting in ipairs(M.SETTINGS) do
    local gathers = setting.gather or setting.apply ~= false and setting.gather ~= false
    if gathers and Has(bld, setting) then
      local ok, value =
        M.Guard("gather " .. setting.key .. " (" .. bld.class .. ")", Observed, bld, setting)
      if ok then
        params[setting.key] = type(value) == "table" and table.copy(value) or value
      end
    end
  end
end

-- GameInit runs from a thread after creation. Once the building's has started, a new thread queues
-- behind the GameInits of what it created (a mechanized depot's stockpile).
-- A site completing into a part of another building (a freight station line; selecting the part
-- selects the whole) applies only what applies to the whole.
local function Initializing(bld)
  return IsValid(bld) and GameInitThreads[bld]
end

-- Runs fn under Guard once bld's GameInit is done, or bld is gone.
local function AfterGameInit(bld, context, fn)
  CreateGameTimeThread(function()
    -- The wait itself sleeps, which Guard's procall forbids: only its test is guarded.
    repeat
      local ok, initializing = M.Guard(context, Initializing, bld)
      if ok and initializing then
        Sleep(1)
      end
    until not (ok and initializing)

    CreateGameTimeThread(M.Guarded(context, fn))
  end)
end

-- Links a built extender to target, a hub or extender built or a site, through the game's SetUplink
-- as the player's click would, unless the player linked it already (pausing on the completion tick,
-- or while it waited), target is gone, or the link would loop. A site target is waited on, its
-- handle in the extender's uplink_handle field until it completes (FollowUplink, Hooks.lua).
-- Returns why it did not link, or nil once linked.
local function LinkUplink(extender, target)
  if extender.uplink then
    return "kept the link set by hand"
  end

  if not IsValid(target) then
    return "target gone, left unlinked"
  end

  if UplinkLoops(target, extender) then
    return "link would loop, left unlinked"
  end

  if IsKindOf(target, "ConstructionSite") then
    extender.uplink_handle = target.handle
    return "target still a site, waiting"
  end

  extender:SetUplink(target)
end

-- The copy params of each building completed whose settings are still to apply, by building: an
-- uplink target completing meanwhile hands them its new handle (FollowUplink, Hooks.lua).
local applying = setmetatable({}, { __mode = "k" })

local function ApplyToWhole(bld, params)
  if not IsValid(bld) then
    return
  end

  local whole = SelectionPropagate(bld)
  if whole == bld then
    ApplySettings(bld, params)
  elseif IsKindOf(whole, "Building") then
    ApplySettings(whole, params, true)
  end
end

-- For a placer just completed, the class name of what it places, and a function answering that
-- object once placed, or nil where nothing new of that class is on its spot. Nil for any other
-- building.
local function PlacedBy(bld)
  local name, spot = Places(bld)
  if not name then
    return
  end

  local map, pos = bld:GetMap(), bld:GetSpotPos(bld:GetSpotBeginIndex(spot))
  local before = map:MapGet(pos, guim, name)

  local function Find()
    return table.subtraction(map:MapGet(pos, guim, name), before)[1]
  end

  return name, Find
end

local function ApplyExtras(bld, params)
  local context, class = "apply (" .. bld.class .. ")", bld.class
  local name, find = PlacedBy(bld)

  applying[bld] = params

  AfterGameInit(bld, context, function()
    applying[bld] = nil

    if not name then
      ApplyToWhole(bld, params)
      return
    end

    local placed = find()
    if not placed then
      M.Log("%s built: no %s where it places one, settings not applied", class, name)
      return
    end

    AfterGameInit(placed, context, function()
      -- The game applied its own keys to the placer. Of them a rocket shows the priority, which
      -- Building applies; its depot part would only reset the storage modes of its cargo requests.
      if IsValid(placed) and IsKindOf(placed, "Building") then
        Building.ApplyCopyParams(placed, params)
      end

      ApplyToWhole(placed, params)
    end)
  end)
end

if not NotificationPresets[M.NOTIFICATION] then
  M.Guard("notification preset", PlaceObj, "NotificationPreset", {
    id = M.NOTIFICATION,
    group = "Default",
    Title = T(594802000001, "Construction Complete"),
    ItemText = T(100525517456, "<DisplayName>"),
    Image = M.IMAGES .. "notification.png",
    FxAction = "UINotification",
    Expiration = 60000,
    GameTime = false,
    CloseOnRead = true,
    -- Validation drops demolished buildings, which the cycle would view as nothing.
    UpdatePeriod = 1000,
  })
end

---- Validation -----------------------------------------------------------------

-- A check's reason for the first of the class's methods the mod's code calls that is missing.
function M.MissingMethod(class, ...)
  for _, method in ipairs { ... } do
    if type((g_Classes[class] or empty_table)[method]) ~= "function" then
      return "no " .. class .. ":" .. method
    end
  end
end

-- A check's reason for the first of the game globals the mod's code reads that is missing.
function M.MissingGlobal(names)
  for _, name in ipairs(names) do
    if rawget(_G, name) == nil then
      return "no " .. name
    end
  end
end

-- Why the setting cannot work in this game, or nil: a class it names is gone, or a method it calls
-- by name (get, set, toggle, shows, needs, answers), its button class, a site method it needs
-- that the mod could not add, or what its check() reports. Lookups run on built
-- classes, which hold inherited methods.
local function Broken(setting)
  if setting.dlc and not IsDlcAvailable(setting.dlc) then
    return
  end

  local classes = type(setting.class) == "table" and setting.class or { setting.class }
  local methods = { setting.get, setting.set, setting.toggle, setting.shows }
  for _, name in ipairs(setting.needs or empty_table) do
    methods[#methods + 1] = name
  end
  for name in pairs(setting.answers or empty_table) do
    methods[#methods + 1] = name
  end

  for _, name in ipairs(classes) do
    local class = g_Classes[name]
    if not class then
      return "no class " .. name
    end

    for _, method in pairs(methods) do
      if type(class[method]) ~= "function" then
        return "no " .. name .. ":" .. method
      end
    end
  end

  for _, method in pairs(methods) do
    if M.site_refused[method] then
      return "no site method " .. method
    end
  end

  local button = setting.game_button
  if button and button.class and not g_Classes[button.class] then
    return "no button class " .. button.class
  end

  -- A renamed class there would let the setting reach the buildings it leaves out.
  local except = setting.except
  if except and not g_Classes[except] then
    return "no class " .. except
  end

  -- A renamed label would leave Ctrl+click reaching no other site, silently.
  local label = setting.broadcast
  if type(label) == "table" and not g_Classes[label.class] then
    return "no class " .. label.class
  end

  if type(label) == "string" then
    local found
    for _, template in pairs(BuildingTemplates) do
      found = found or table.find(template.custom_labels or empty_table, label)
    end

    if not found then
      return "no building template has label " .. label
    end
  end

  return setting.check and setting.check()
end

-- Whether a feature works: broken(...) tells what breaks it, or nothing. That goes in M.disabled,
-- under the feature's name.
function M.Works(what, broken, ...)
  local ok, why = M.Guard("validate " .. what, broken, ...)
  why = ok and why or not ok and "validation failed"

  if why then
    M.disabled[#M.disabled + 1] = { what = what, why = why }
  end

  return not why
end

-- Splits M.ALL into the working M.SETTINGS and M.disabled, logs the load banner. Runs once the game
-- has built its classes and building templates, and every mod has loaded: at ModsReloaded on
-- startup, at once on a code reload (Hooks.lua).
function M.Validate()
  M.SETTINGS, M.SETTINGS_BY_KEY, M.SETTINGS_BY_GETTER, M.SETTLED_BY = {}, {}, {}, {}
  M.disabled = table.icopy(M.hook_problems)

  -- First, as an entry can add a setting.
  M.Guard("compatibility", M.ApplyCompat)

  local skipped = {}
  for _, setting in ipairs(M.ALL or empty_table) do
    local works = M.Works("setting " .. setting.key, Broken, setting)

    if works and setting.dlc and not IsDlcAvailable(setting.dlc) then
      skipped[#skipped + 1] =
        string.format("skipped setting %s: needs DLC %s", setting.key, setting.dlc)
    elseif works then
      M.SETTINGS[#M.SETTINGS + 1] = setting
      M.SETTINGS_BY_KEY[setting.key] = setting
      if setting.get then
        M.SETTINGS_BY_GETTER[setting.get] = setting
      end
      for name in pairs(setting.answers or empty_table) do
        M.SETTINGS_BY_GETTER[name] = setting
      end
      for _, key in ipairs(setting.settles or empty_table) do
        M.SETTLED_BY[key] = setting
      end
      if setting.spawns and not g_Classes[setting.section] then
        M.disabled[#M.disabled + 1] =
          { what = "section of " .. setting.key, why = "no class " .. setting.section }
      end
    end
  end

  M.ValidateProjects()
  M.ValidateLocked()
  M.ValidateStarted()
  M.ValidateStuck()
  M.ValidateDefaults()
  M.ValidateBuildAfter()

  M.Banner(string.format("%d settings, %d disabled", #M.SETTINGS, #M.disabled), skipped)
end

-- Until Validate runs.
M.SETTINGS, M.SETTINGS_BY_KEY, M.SETTINGS_BY_GETTER, M.SETTLED_BY = {}, {}, {}, {}

M.Has, M.Matches, M.Valid, M.View, M.WithTags, M.JoinsBuilt, M.Broadcast =
  Has, Matches, Valid, View, WithTags, JoinsBuilt, Broadcast
M.Holder, M.NewParams, M.Stored, M.Get, M.Set, M.Edit = Holder, NewParams, Stored, Get, Set, Edit
M.DepotOf, M.ResourceMode = DepotOf, ResourceMode
M.LabelSites, M.LabelBuilt = LabelSites, LabelBuilt
M.UplinkClass, M.UplinkTarget, M.UplinkChain, M.UplinkLoops, M.LinkUplink =
  UplinkClass, UplinkTarget, UplinkChain, UplinkLoops, LinkUplink
M.ArrowOver = ArrowOver
M.NextValue, M.SlotsClosedAfterToggle, M.ClickHome = NextValue, SlotsClosedAfterToggle, ClickHome
M.SlotLimit, M.FitClosed = SlotLimit, FitClosed
M.HandOver, M.ApplyExtras, M.GatherSettings, M.AfterGameInit, M.applying =
  HandOver, ApplyExtras, GatherSettings, AfterGameInit, applying
-- For smoke/.
M.Observed, M.Labels = Observed, Labels
