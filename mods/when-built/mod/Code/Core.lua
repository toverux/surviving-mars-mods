-- When Built: set a building's settings on its construction site.
--
-- Settings live in site.copy_params, the table the game's Copy button fills and
-- ConstructionSite:Complete hands to bld:ApplyCopyParams, keyed by the building's own field names.
-- Settings.lua declares each one: which buildings have it, where the game shows it, its strip
-- button (Header.lua) or its row (Rows.lua), each drawing its control (Controls.lua), and how it
-- reaches the building. The panel reads every value through a View of the future building; the mod
-- applies its keys once the building's GameInit is done and gathers them back into GetCopyParams,
-- so copies keep them (Hooks.lua). This file: the model and the apply.
-- The files share the WhenBuilt table, which the library (Lib.lua) creates, filled in load order
-- (metadata.lua).

local M = WhenBuilt

M.NOTIFICATION = "WhenBuiltComplete"

-- A loaded mod's files are mounted here, packed or not.
M.IMAGES = "Mod/" .. CurrentModId .. "/Images/"

-- A game update that renames what a setting uses is expected: validation (Validate) disables that
-- setting with one log line, no error. Anything else runs under Guard (Lib.lua).

---- Settings model -------------------------------------------------------------

-- Site classes whose Complete is none the mod hooks to apply a site's settings
-- (ConstructionSite.Complete and GridSwitchConstructionSite.Complete, Hooks.lua): their rows would
-- apply nothing. smoke/panels.lua fails on a site class with a Complete of its own that it has not
-- classified.
M.OWN_COMPLETE = {
  "LandscapeConstructionSiteBase",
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
-- (setting.whole). Other groups (an elevator's two ends) complete into a building each and share
-- one table. copy_params is false on a normally placed site.
local function JoinsBuilt(site)
  local leader = site.merge_leader
  return leader and IsValid(leader.merge_parent)
end

local function Holders(site)
  local leader = site.merge_leader
  if leader and not JoinsBuilt(site) then
    return { leader.construction_group[2] }
  end

  return not leader and site.construction_group or { site }
end

local function Shared(site)
  for _, holder in ipairs(Holders(site)) do
    if holder.copy_params then
      return holder.copy_params
    end
  end
end

-- The site's table to write to, a copy on every call: the construction controller gives every site
-- one Copy places the same table (Construction.lua: instance.copy_params = self.copy_params), so
-- writing it in place would change the sibling sites too.
local function Params(site)
  local params = Shared(site)

  -- Workplace and universal depot ApplyCopyParams iterate these without a nil check.
  params = params and table.copy(params, true)
    or { closed_workplaces = {}, forbidden_resources = {} }

  for _, holder in ipairs(Holders(site)) do
    holder.copy_params = params
  end

  -- A new freight station's other lines become its parts, which keep their defaults as when placed
  -- without Copy: the shared table Copy gave them goes.
  local leader = site.merge_leader
  if leader and not JoinsBuilt(site) then
    for i = 3, #leader.construction_group do
      leader.construction_group[i].copy_params = false
    end
  end

  return params
end

local function Get(site, key, default)
  local params = Shared(site)
  local value = params and params[key]

  if value == nil then
    return default
  end

  return value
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

-- The sites in a label (a SETTINGS broadcast), or of every building of a class ({ class = name }).
local function LabelSites(site, label)
  local suffix = g_ConstructionSiteLabelSuffix

  if type(label) == "string" then
    return site.city.labels[label .. suffix] or empty_table
  end

  return ClassLabels(site.city, label.class, suffix)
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

-- Whether obj (a building or its class) is of the setting's classes and not of its except ones.
local function Has(obj, setting)
  return (not setting.class or Is(obj, setting.class))
    and not (setting.except and Is(obj, setting.except))
end

-- Whether setting is one a building of class has, view being its site's View.
local function Matches(setting, view, class)
  return Has(class, setting) and (not setting.when or setting.when(view, class))
end

-- The labels the building will join (Building:AddToCityLabels), recorded instead of joined.
local function Labels(view, class)
  local labels = { class.class }

  local recorder = {
    AddToLabel = function(_, label)
      labels[#labels + 1] = label
    end,
  }

  -- UniversalRocketBase:AddToCityLabels, not called: every class's is combined into it, and
  -- Building's tells the whole game of a new building.
  if IsKindOf(class, "UniversalRocketBase") then
    table.iappend(labels, { "AllRockets", "UniversalRocketBase", view.RocketType })
  end

  local default_label = view.default_label
  if default_label and default_label ~= class.class then
    labels[#labels + 1] = default_label

    if
      default_label == "Building"
      and not IsKindOf(class, "Dome")
      and not table.find(view.custom_labels or empty_table, "DomeBuildings")
    then
      labels[#labels + 1] = "BuildingNoDomes"
    end
  end

  class.SetCustomLabels(view, recorder, true)

  -- A dome's supply grid adds what it feeds to this label, which the Water Reclamation Spire
  -- modifies: seen in the game, a built farm's water halved under such a modifier.
  if IsValid(view.parent_dome) then
    labels[#labels + 1] = "SupplyGridBuildings"
  end

  return labels
end

-- A modifiable property's value with the label modifiers (techs, upgrades) the building will get.
local function Modified(site, labels, view, key, value)
  local containers = { UIColony, site.city }
  if IsValid(site.parent_dome) then
    containers[#containers + 1] = site.parent_dome
  end

  local modifiers = {}
  for _, container in ipairs(containers) do
    for _, label in ipairs(labels) do
      for _, modifier in pairs((container.label_modifiers or empty_table)[label] or empty_table) do
        modifiers[#modifiers + 1] = modifier
      end
    end
  end

  return Modifiable.ModifyValueWithNonAppliedModifications(view, value, key, modifiers)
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

-- Read-only stand-in for the future building: its settings, then the value it sets itself (a
-- setting's initial), then template, then class, with modifiers on modifiable properties.
-- The building class's own methods run on it (item lists, button looks, shift defaults); a
-- setting's getter (setting.get) answers with the setting, and a per-resource getter it answers
-- (setting.answers) with its function. A text bound to it (WithTags) fills its tags from it.
-- Returns view, class; nil for a site SiteClass leaves out.
local function View(site)
  local class, template = SiteClass(site)
  if not class then
    return
  end

  local labels
  local function Modify(view, value, key)
    labels = labels or Labels(view, class)
    return Modified(site, labels, view, key, value)
  end

  local view = {
    city = site.city,
    player = site.player,
    class = class.class,
    parent_dome = site.parent_dome,
    ResolveValue = ResolveValue,
    -- The building's reads the modifiers applied to it, which the View has none of.
    ModifyValue = Modify,
    GetPlantHexes = class.GetPlantHexes and function(view)
      return PlantHexes(site, view, class)
    end,
  }

  setmetatable(view, {
    __index = function(view, key)
      local value = Get(site, key)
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
    end,
  })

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

-- The value after value in the setting's cycle (setting.values, or booleans), step 1 or -1.
local function NextValue(setting, value, step)
  local values = setting.values
  if not values then
    return not value
  end

  local i = table.find(values, value) or 1
  return values[(i - 1 + step) % #values + 1]
end

-- Same arithmetic as the buildings' ClosePositions/OpenPositions on an empty building:
-- closing slot i closes it and every slot after it; opening it opens it and every slot before.
local function SlotsClosedAfterToggle(closed, i, max)
  return i <= max - closed and max - i + 1 or max - i
end

---- Applying what the game does not carry ---------------------------------------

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

-- Splits M.ALL into the working M.SETTINGS and M.disabled, logs the load banner. Runs once the game
-- has built its classes and building templates: at ModsReloaded on startup, at once on a code
-- reload (Hooks.lua).
function M.Validate()
  M.SETTINGS, M.SETTINGS_BY_KEY, M.SETTINGS_BY_GETTER = {}, {}, {}
  M.disabled = table.icopy(M.hook_problems)

  local skipped = {}
  for _, setting in ipairs(M.ALL or empty_table) do
    local ok, why = M.Guard("validate " .. setting.key, Broken, setting)
    why = ok and why or not ok and "validation failed"
    if why then
      M.disabled[#M.disabled + 1] = { what = "setting " .. setting.key, why = why }
    elseif setting.dlc and not IsDlcAvailable(setting.dlc) then
      skipped[#skipped + 1] =
        string.format("skipped setting %s: needs DLC %s", setting.key, setting.dlc)
    else
      M.SETTINGS[#M.SETTINGS + 1] = setting
      M.SETTINGS_BY_KEY[setting.key] = setting
      if setting.get then
        M.SETTINGS_BY_GETTER[setting.get] = setting
      end
      for name in pairs(setting.answers or empty_table) do
        M.SETTINGS_BY_GETTER[name] = setting
      end
      if setting.spawns and not g_Classes[setting.section] then
        M.disabled[#M.disabled + 1] =
          { what = "section of " .. setting.key, why = "no class " .. setting.section }
      end
    end
  end

  M.Banner(string.format("%d settings, %d disabled", #M.SETTINGS, #M.disabled), skipped)
end

M.SETTINGS, M.SETTINGS_BY_KEY, M.SETTINGS_BY_GETTER = {}, {}, {} -- Until Validate runs.

M.Has, M.Matches, M.View, M.WithTags, M.Params, M.Get, M.Shared, M.JoinsBuilt, M.Broadcast =
  Has, Matches, View, WithTags, Params, Get, Shared, JoinsBuilt, Broadcast
M.LabelSites, M.LabelBuilt = LabelSites, LabelBuilt
M.UplinkClass, M.UplinkTarget, M.UplinkChain, M.UplinkLoops, M.LinkUplink =
  UplinkClass, UplinkTarget, UplinkChain, UplinkLoops, LinkUplink
M.NextValue, M.SlotsClosedAfterToggle = NextValue, SlotsClosedAfterToggle
M.ApplyExtras, M.GatherSettings, M.AfterGameInit, M.applying =
  ApplyExtras, GatherSettings, AfterGameInit, applying
M.Observed = Observed -- For smoke/.
