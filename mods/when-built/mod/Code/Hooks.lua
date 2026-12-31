-- When Built: the "When Built" section, the site's stand-in methods (the items dialog's, the link
-- mode's), and the hooks into the game.

local M = WhenBuilt
local Matches, View, Get, Set, JoinsBuilt = M.Matches, M.View, M.Get, M.Set, M.JoinsBuilt
local ApplyExtras, GatherSettings = M.ApplyExtras, M.GatherSettings

-- The settings in the order the panel of class shows their rows: SETTINGS', but for a rocket.
local function RowOrder(class)
  if not IsKindOf(class, "UniversalRocketBase") then
    return M.SETTINGS
  end

  local order = {}

  for _, key in ipairs(M.ROCKET_ROWS) do
    order[#order + 1] = M.SETTINGS_BY_KEY[key]
  end
  for _, setting in ipairs(M.SETTINGS) do
    table.insert_unique(order, setting)
  end

  return order
end

-- The settings in the order the strip shows their buttons: SETTINGS', but for those that order
-- something (setting.orders), which come last, apart from what the building is set to.
local function ButtonOrder()
  local settings, orders = {}, {}

  for _, setting in ipairs(M.SETTINGS) do
    table.insert(setting.orders and orders or settings, setting)
  end

  return table.iappend(settings, orders)
end

-- As the finished building's panel shows them: the buttons of its strip, then the sections under
-- it.
local function AddSections(window, site)
  local view, class = View(site)
  if not view then
    return
  end

  -- Adds the setting's controls to parent by build, its button or row builder, where the site's
  -- building has it, on their own: a build failing leaves the setting's controls out of parent and
  -- every other one in place. Each window it adds holds the setting's key, by which
  -- smoke/controls.lua finds it.
  local function AddControls(parent, setting, build)
    local first = #parent + 1

    M.control_context = setting.key .. " (" .. class.class .. ")"
    local ok = M.Guard("build " .. M.control_context, function()
      if Matches(setting, view, class) then
        build(parent, site, view, class, setting)
      end
    end)
    M.control_context = nil

    for i = #parent, first, -1 do
      if ok then
        parent[i].WhenBuiltSetting = setting.key
      else
        parent[i]:delete()
      end
    end
  end

  local section = M.AddHeader(window, site)

  if #M.disabled > 0 then
    InfopanelText:new({
      Text = T {
        594802000042,
        "Features off: <count>. An update changed what they use. The game log lists them.",
        count = #M.disabled,
      },
    }, InfopanelSection.__content(section, site), site)
  end

  local strip, joins = M.AddStrip(section, site), JoinsBuilt(site)

  -- It acts on the site, not on the building, so it stands apart: right under the strip.
  if M.picks_after then
    local setting = { key = "build_after" }

    AddControls(window, setting, function()
      M.BuildAfterRow(window, site, setting)
    end)
  end

  for _, form in ipairs { "button", "row" } do
    for _, setting in ipairs(form == "row" and RowOrder(class) or ButtonOrder()) do
      if setting[form] and (not joins or setting.whole) then
        AddControls(form == "button" and strip or window, setting, setting[form])
      end
    end
  end

  -- A project leaves no building, and a line joining a built station takes that station's settings.
  if not joins and not M.IsProject(site) then
    local parent, props = M.DefaultPlace(section, strip)
    local default = { key = "default", broadcast = false }

    AddControls(parent, default, function()
      M.DefaultButton(parent, site, default, props)
    end)
  end

  local line = strip.parent
  if #strip == 0 then
    strip:delete()
  end
  if #line == 0 then
    line:delete()
  end
end

-- The items dialog (OpenInfopanelItems) lists dataset.object:GetInfopanelSelectorItems and its
-- items call setters on dataset.object, which must be a valid object: the site stands in for the
-- building, its list comes from the building class on a View, its setters edit the settings (on
-- every site of the building when the item passes broadcast: Ctrl+click).
local function SetListEntry(key)
  return function(site, slot, value, broadcast)
    M.Broadcast(site, broadcast, function(target)
      local list = table.copy(View(target)[key] or empty_table)
      list[slot] = value or false
      Set(target, key, list)
    end)
  end
end

local SetHarvest = SetListEntry("harvest_type")

-- Keeps on the site what a building's own setter, run on view, a View made for that call, wrote to
-- key.
local function Keep(site, view, key)
  local value = rawget(view, key)

  if value ~= nil then
    Set(site, key, value)
  end
end

-- The building class of an extender's site, while the uplink setting is on, else nil.
local function Extender(site)
  local setting = M.SETTINGS_BY_KEY.uplink_handle
  local view, class = View(site)

  return setting and view and Matches(setting, view, class) and class or nil
end

-- The game's link mode, run on an extender's site by its Link button (LinkButton, Header.lua),
-- makes the site its controlled unit (UnitDirectionModeDialog), which it asks what it asks of a
-- built extender: the extender class's own answer, run on the site. Run on any site by the row of
-- Build After, in modes of its own (M.IsPick), it gets that row's answers (BuildAfter.lua).
local function LinkMethod(name)
  return function(site, ...)
    local class = Extender(site)
    if class then
      return class[name](site, ...)
    end
  end
end

-- An uplink target's radius: a built one's, or the one a site's building will have, the radius set
-- on a hub's site (UIWorkRadius, which the hub's SetUIWorkRadius makes its work_radius).
local function UplinkRadius(target)
  if not IsKindOf(target, "ConstructionSite") then
    return target.work_radius
  end

  local view, class = View(target)
  local radius = M.SETTINGS_BY_KEY.UIWorkRadius

  return radius and Matches(radius, view, class) and view.UIWorkRadius or view.work_radius
end

local LinkMode = LinkMethod("OnInteractionModeChanged")
local LinkCursor, LinkControlled = LinkMethod("GetCursor"), LinkMethod("CanBeControlled")

local SITE_METHODS = {
  SetInteractionState = LinkMethod("SetInteractionState"),
  -- A mode of Build After never goes in the site's interaction_mode, which a save holds.
  OnInteractionModeChanged = function(site, old, new)
    LinkMode(site, old, not M.IsPick(new) and new)
    ObjModified(site)
  end,
  GetCursor = function(site)
    return M.PickingSite(site) and const.DefaultInteractionCursor or LinkCursor(site)
  end,
  ResolveObjAt = LinkMethod("ResolveObjAt"),
  CanBeControlled = function(site, mode)
    return M.IsPick(mode) or LinkControlled(site, mode)
  end,
  -- DroneHubExtenderBase:CanInteractWithObject's rule, whose range and loop checks read fields of a
  -- built extender: a hub or extender, built (a ruin included) or a site; not the site itself; the
  -- site in the target's radius, a site's read through its View; no link up the target's chain back
  -- to the site. With the game's texts.
  CanInteractWithObject = function(site, obj, mode)
    if M.IsPick(mode) then
      return M.CanPick(site, obj, mode)
    end

    local class = M.UplinkClass(obj)
    if
      not Extender(site)
      or not class
      or IsKindOf(class, "AncientArtifactInterfaceBase")
      or site.interaction_mode ~= "set_uplink"
    then
      return false
    end

    if obj == site then
      return false, T(13051) -- <red>Cannot link with self</red>
    end

    if HexAxialDistance(site, obj) > UplinkRadius(obj) then
      return false, T(13052) -- <red>Extender is out of Uplink range</red>
    end

    if M.UplinkLoops(obj, site) then
      return false, T(13053) -- <red>Link would cause a loop</red>
    end

    return true, IsKindOf(class, "DroneHubExtenderBase") and T(13054) or T(13055) -- Connect to ...
  end,
  -- DroneHubExtenderBase:InteractWithObject, the link kept for completion.
  InteractWithObject = function(site, obj, mode)
    if M.IsPick(mode) then
      return M.PickSite(site, obj, mode)
    end

    local class = Extender(site)
    if not class then
      return false
    end

    Set(site, "uplink_handle", obj.handle)
    ObjModified(site)
    class.SetInteractionState(site, false)
    return true
  end,
  GetInfopanelSelectorItems = function(site, dataset, list)
    local view, class = View(site)
    if not view or not class.GetInfopanelSelectorItems then
      return empty_table
    end

    return class.GetInfopanelSelectorItems(view, dataset, list)
  end,
  SetTrait = function(site, idx, trait, broadcast)
    M.Broadcast(site, broadcast, function(target)
      local view, class = View(target)

      -- The building's own SetTrait decides, refusing a trait another slot holds.
      class.SetTrait(view, idx, trait)
      Keep(target, view, "trait" .. idx)
    end)
  end,
  SetTrainedSpecialization = function(site, specialization, broadcast)
    M.Broadcast(site, broadcast, function(target)
      Set(target, "specialization", specialization)
    end)
  end,
  -- A trade pad's export (idx 1) or import (2), false for none. A Ctrl+click skips a site whose
  -- picker does not offer the resource, as the game's does a pad. The pad's own setter decides, as
  -- for a trait: a resource picked on one side is cleared from the other. None keeps the other side
  -- as stored: a choice a repealed law hides reads as none, which the setter would write over it.
  SetTradeOfferResource = function(site, idx, resource, broadcast)
    M.Broadcast(site, broadcast, function(target)
      local view, class = View(target)
      if resource and not table.find(view:GetTradeResources(idx), resource) then
        return
      end

      class.SetTradeOfferResource(view, idx, resource)
      if resource or idx == 1 then
        Keep(target, view, "export_resource")
      end
      if resource or idx == 2 then
        Keep(target, view, "import_resource")
      end
    end)
  end,
  -- A Vehicle Bay's Rover, by its building's name, or false for None.
  SetRoverConstruction = function(site, id)
    Set(site, "rover_construction_class", id or nil)
    ObjModified(site)
  end,
  SetCrop = SetListEntry("selected_crop"),
  SetRecipeAtSlot = SetListEntry("selected_recipes"),
  SetHarvestType = function(site, id, slot, broadcast)
    SetHarvest(site, slot, id, broadcast)
  end,
  -- The recipe picker's rollover (RolloverRecipeItem) reads these; a site stores nothing.
  GetRecipeOutputAmount = function(site, amount)
    local view, class = View(site)
    return class.GetRecipeOutputAmount(view, amount)
  end,
  GetStoredResourceAmount = function()
    return 0
  end,
  -- The traits filter dialog's APPLY (TraitsObject:ApplyDomeFilter) calls this once it has written
  -- the site's traits_filter field (OpenTraitsFilter, TraitsFilter.lua): the whole filter on the
  -- main page, that category's traits on a category page. A dialog opened to set for all sets it on
  -- every Dome and Habitat site.
  ApplyTraitsFilter = function(site)
    local setting, dlg = M.SETTINGS_BY_KEY.traits_filter, GetDialog("DomeTraits")
    local filter = site.traits_filter

    M.Broadcast(site, dlg and dlg.context.WhenBuiltSetForAll, function(target)
      local view, class = View(target)
      if view and Matches(setting, view, class) then
        Set(target, "traits_filter", table.copy(filter))
      end
    end, setting.broadcast)
  end,
}

local SITE_FALLBACKS = { -- What a failing method returns.
  CanBeControlled = false,
  CanInteractWithObject = false,
  InteractWithObject = false,
  GetInfopanelSelectorItems = empty_table,
  GetRecipeOutputAmount = 0,
}

---- Hooks ----------------------------------------------------------------------
-- Through the library's Hook (Lib.lua). A wrapper returns the game's own result, except the site's
-- range preview, which answers in the game's place and falls back to its result, and the traits
-- guard, which answers "break" on a site and when its check fails.
-- The hook a wrapper calls runs under Guard.

M.Hook(
  "sectionConstructionSite",
  "Init",
  "AddSections",
  M.Guarded("panel", AddSections),
  function(original, hook)
    return function(window, parent, site, ...)
      local results = table.pack(original(window, parent, site, ...))
      hook(window, site)
      return table.unpack(results, 1, results.n)
    end
  end
)

-- The built extenders in city waiting on the site of this handle (their uplink_handle field).
local function Waiting(city, handle)
  local waiting = {}
  for _, extender in ipairs(M.LabelBuilt(city, "DroneHubExtenderBase")) do
    if extender.uplink_handle == handle then
      waiting[#waiting + 1] = extender
    end
  end

  return waiting
end

-- A built extender's wait on bld's site ends once bld's GameInit is done: it links to bld
-- (LinkUplink), unless the player linked it meanwhile, bld is gone, or the link would loop.
-- One log line.
-- handle: bld's, which it waits on now.
local function EndWait(extender, bld, handle)
  if not IsValid(extender) or extender.uplink_handle ~= handle then
    return
  end

  extender.uplink_handle = nil

  local outcome = M.LinkUplink(extender, bld) or "linked"

  M.Log("%s %d waiting on %s %d: %s", extender.class, extender.handle, bld.class, handle, outcome)
end

-- A hub or extender's site completing hands what waits on it to a new building with a handle of its
-- own: each extender site whose target it was takes the building's, as does a building completed
-- whose settings are still to apply, and each built extender waiting on it, which links once the
-- building's GameInit is done.
-- handle: the site's, nil from a wrapper a 1.03 save holds.
local function FollowUplink(bld, handle)
  if not handle or not M.SETTINGS_BY_KEY.uplink_handle or not M.UplinkClass(bld) then
    return
  end

  for _, site in ipairs(M.LabelSites(bld, { class = "DroneHubExtenderBase" })) do
    if Get(site, "uplink_handle") == handle then
      Set(site, "uplink_handle", bld.handle)
      ObjModified(site)
    end
  end

  -- Each building's own table, which no other site shares once it holds a link.
  for _, params in pairs(M.applying) do
    if params.uplink_handle == handle then
      params.uplink_handle = bld.handle
    end
  end

  local waiting = Waiting(bld.city, handle)
  if #waiting == 0 then
    return
  end

  for _, extender in ipairs(waiting) do
    extender.uplink_handle = bld.handle

    -- A ruin's rebuild is placed from the settings gathered as it was destroyed (Building:Destroy).
    local rebuild = extender.destroyed and extender.orig_state and extender.orig_state[3]
    if type(rebuild) == "table" and rebuild.uplink_handle == handle then
      rebuild.uplink_handle = bld.handle
    end
  end

  local built_handle = bld.handle -- Read now: a building deleted meanwhile may have lost it.

  M.AfterGameInit(bld, "uplink wait (" .. bld.class .. ")", function()
    for _, extender in ipairs(waiting) do
      M.Guard("uplink wait (" .. extender.class .. ")", EndWait, extender, bld, built_handle)
    end
  end)
end

-- A finished building's upgrade rows get their bells as the game makes them, then the rows of the
-- upgrades the colony has not unlocked.
M.Hook(
  "sectionUpgrades",
  "Init",
  "UpgradeBells",
  M.Guarded("upgrade rows", function(section, _, context)
    local bld = ResolvePropObj(context)

    if IsValid(bld) and M.IsBuilt(bld) then
      M.Guard("upgrade bells", M.AddBells, section, bld)
      M.Guard("add locked upgrades", M.AddLocked, section, bld)
    end
  end),
  M.After
)

OnMsg.BuildingUpgraded = M.Guarded("upgrade complete", M.OnUpgraded)

local StartWaiting = M.Guarded("start waiting upgrades", M.StartWaiting)

-- Once the call that unlocks it is over: an upgrade applied by force is unlocked before the
-- building has it, and one started in between would leave its deliveries to no upgrade (traced in
-- Building:ApplyUpgrade). All those a tech unlocks start in one pass.
function OnMsg.UpgradeUnlocked()
  DelayedCall(0, StartWaiting)
end

-- Those unlocked while the mod was off, once the game has brought the save up to date.
OnMsg.PostLoadGame = StartWaiting

-- The sites completing, whose removal (ConstructionSite:Done, run by Complete) leaves no target
-- gone.
local completing = setmetatable({}, { __mode = "k" })

-- A save can hold a thread about to run this wrapper, or 1.03's, which passes no handle: it reads
-- nothing of the mod's but through the hook, whose arguments keep their order.
M.Hook("ConstructionSite", "Complete", "ApplyExtras", function(bld, params, handle)
  if params then
    M.Guard("complete (" .. bld.class .. ")", ApplyExtras, bld, params)
  end

  M.Guard("uplink follow (" .. bld.class .. ")", FollowUplink, bld, handle)
end, function(original, hook)
  return function(site, ...)
    local params, handle = site.copy_params, site.handle

    completing[site] = true
    local results = table.pack(original(site, ...))
    completing[site] = nil

    local bld = results[1]

    if IsValid(bld) then
      hook(bld, params, handle)
    end

    return table.unpack(results, 1, results.n)
  end
end)

-- Around the one above, which reads what the site then holds.
M.Hook("ConstructionSite", "Complete", "HandOver", function(site)
  M.Guard("hand over (" .. tostring(site.building_class) .. ")", M.HandOver, site)
end, function(original, hook)
  return function(site, ...)
    hook(site)

    return original(site, ...)
  end
end)

-- A switch or valve's site turns the cable or pipe under it into one and returns nothing: the
-- settings apply to that element, once, where this Complete made it a switch.
M.Hook("GridSwitchConstructionSite", "Complete", "ApplySwitchExtras", function(element, params)
  M.Guard("complete (" .. element.class .. ")", ApplyExtras, element, params)
end, function(original, hook)
  return function(site, ...)
    local params, element = site.copy_params, site.obj_to_turn_into_switch
    local plain = IsValid(element) and not element.is_switch
    local results = table.pack(original(site, ...))

    if params and plain and IsValid(element) and element.is_switch then
      hook(element, params)
    end

    return table.unpack(results, 1, results.n)
  end
end)

-- A project that asked for it notifies once this Complete has removed its site. Every project
-- completes here: the landscaping tools' sites inherit this Complete, and Blast Mining, whose own
-- only fires a blast, calls it by this class as the project ends. Canceling does not come here.
-- The hook runs twice: on the site alone, answering what to list, then with that once it is gone.
M.PROJECT_HOOK = M.Hook(
  "LandscapeConstructionSiteBase",
  "Complete",
  "NotifyProject",
  function(site, project)
    local context = "project (" .. tostring(site.building_class) .. ")"
    if project then
      M.Guard(context, AddObjectToNotification, project, nil, M.PROJECT_NOTIFICATION)
      return
    end

    local ok, read = M.Guard(context, M.ReadProject, site)

    return ok and read or nil
  end,
  function(original, hook)
    local function Completed(site, project, ...)
      if project and not IsValid(site) then
        hook(site, project)
      end

      return ...
    end

    return function(site, ...)
      return Completed(site, hook(site), original(site, ...))
    end
  end
)

-- A hub or extender's site removed other than by completing (canceled, deleted) ends the wait of
-- each built extender waiting on it, which stays unlinked.
OnMsg.ConstructionSiteRemoved = M.Guarded("uplink gone", function(site)
  if completing[site] or not M.SETTINGS_BY_KEY.uplink_handle or not M.UplinkClass(site) then
    return
  end

  for _, extender in ipairs(Waiting(site.city, site.handle)) do
    extender.uplink_handle = nil
  end
end)

-- The sites waiting on one gone, completed or canceled (BuildAfter.lua): the game announces a
-- site's canceling before it removes the site.
OnMsg.ConstructionSiteCanceled = M.Guarded("build after", M.SiteCanceled)
OnMsg.ConstructionSiteRemoved = M.Guarded("build after", M.SiteGone)

-- A deferred site turned on, by its button or another site's Ctrl+click, waits no more.
M.Hook(
  "ConstructionSite",
  "OnSetUIWorking",
  "ForgetDeferred",
  M.Guarded("build after", function(site, work)
    if work and M.defers then
      M.Forget(site)
    end
  end),
  M.After
)

-- The nanites of two breakthroughs work on a site even turned off: not on a deferred one. Each of
-- these methods does nothing but their work.
for class, method in sorted_pairs {
  ConstructionSite = "BuildingUpdate",
  ClearWasteRockConstructionSite = "BuildingUpdateNanites",
  LandscapeConstructionSite = "BuildingUpdateNanites",
  TerrainPaintConstructionSite = "BuildingUpdate",
} do
  M.Hook(class, method, "Hold" .. class, function(site)
    local ok, waits = M.Guard("build after", M.IsDeferred, site)

    return ok and waits
  end, function(original, hook)
    return function(site, ...)
      if not hook(site) then
        return original(site, ...)
      end
    end
  end)
end

-- A dump's requests ignore a pending removal in storage_modes, which its getter reads as Remove
-- while the dump stores: it is applied as the requests are created, after a site's completion as
-- after an instant placement (ConstructionController:Place), where the mod's apply never runs.
M.Hook(
  "WasteRockDumpSite",
  "CreateResourceRequests",
  "PendingRemoval",
  M.Guarded("pending removal", function(dump)
    for res, mode in sorted_pairs(dump.storage_modes or empty_table) do
      if mode == "remove" then
        dump.storage_modes[res] = nil
        dump:SetResStorageMode(res, "remove")
      end
    end
  end),
  M.After
)

-- On a site's traits filter dialog (TraitsFilter.lua), double-clicking a trait or pressing the
-- gamepad's X on it would close the dialog and open the Command Center on the site, which leaves
-- the game with no interface: it does nothing. Unlike the mod's other hooks it fails closed, as the
-- game's own result is that broken state: a failing check does nothing too, and the traits_filter
-- setting is disabled without this hook (its check).
M.TRAITS_GUARD = M.Hook(
  "PropDomeFilter",
  "OnMouseButtonDoubleClick",
  "SiteTraitsGuard",
  function(control)
    return IsKindOf(GetDialog(control).context.dome, "ConstructionSite")
  end,
  function(original, hook)
    return function(control, ...)
      local ok, site = M.Guard("traits double-click", hook, control)

      if not ok or site then
        return "break"
      end

      return original(control, ...)
    end
  end
)

-- Copying a site carries the settings set on it, and to the sites placed from the copy what holds
-- for a site alone: its construction priority, and the site it waits for (Build After).
-- The game puts the construction priority under priority, the key the building's is applied from
-- (Building:GatherCopyParams), so they are here, keyed by the copy's table.
local copied_priority = setmetatable({}, { __mode = "k" })
local copied_after = setmetatable({}, { __mode = "k" })

local function CopySettings(site, params)
  copied_priority[params] = params.priority
  params.priority = nil
  copied_after[params] = M.DeferredHandle(site)

  for key, value in pairs(table.copy(M.Stored(site) or empty_table, true)) do
    params[key] = value
  end
end

-- The Copy button and Building:Destroy (for the rebuild) gather through GetCopyParams; the Copy
-- button works on a site too.
M.Hook("BaseBuilding", "GetCopyParams", "GatherSettings", function(bld, params)
  if type(params) == "table" then
    M.Guard(
      "gather (" .. bld.class .. ")",
      IsKindOf(bld, "ConstructionSite") and CopySettings or GatherSettings,
      bld,
      params
    )
  end
end, function(original, hook)
  return function(bld, ...)
    local results = table.pack(original(bld, ...))
    hook(bld, results[1])

    return table.unpack(results, 1, results.n)
  end
end)

-- PlaceConstructionSite announces each site it places, which holds the copy it was placed from. An
-- elevator's two ends hold none: their group's leader has it alone, and completes into nothing, so
-- each end takes it from there. The site's priority button sets the priority the same way.
-- Each site gets a table of its own, as the game hands one to every site a Copy places, and an
-- elevator's depot then keeps the resource states in it as they are: two would share them.
-- A Copy (marked is_copy, Infopanel.lua) leaves the extender's uplink behind, as the game never
-- copies a link, while a rebuild's copy keeps it.
OnMsg.ConstructionSitePlaced = M.Guarded("copied site", function(site)
  local group = site.construction_group
  local copy = site.copy_params or group and group[1].copy_params
  if not copy then
    if not M.script_places then
      M.StartFromDefault(site)
    end
    return
  end

  site.copy_params = table.copy(copy, true)
  if copy.is_copy then
    site.copy_params.uplink_handle = nil
  end

  local priority = copied_priority[copy]

  if priority then
    site:SetPriority(priority)
  end
  if copied_after[copy] then
    M.DeferCopy(site, copied_after[copy])
  end
end)

-- After the one above, which gives the site the settings it is posed by.
OnMsg.ConstructionSitePlaced = M.PoseSite

-- A building with nothing to clear under it can stand as soon as it is placed, with no site to
-- start from its default: the game then applies the copy the controller holds, so the default
-- stands in for one while it places.
-- The game's scripts place through a controller too, naming the building. Theirs are no choice of
-- the player's, so neither the building nor its site takes a default: M.script_places tells the
-- handler above, and each placement sets it anew, should one end in an error.
M.Hook("ConstructionController", "Place", "InstantDefault", function(controller, scripted)
  local template = controller.template_obj

  if not scripted and not controller.copy_params and template and template.instant_build then
    return M.DefaultParams(controller.template)
  end
end, function(original, hook)
  return function(controller, scripted, ...)
    local ok, params = M.Guard("default of a building placed", hook, controller, scripted, ...)
    local default = ok and params

    if default then
      controller.copy_params = default
    end
    M.script_places = not not scripted

    local results = table.pack(original(controller, scripted, ...))

    M.script_places = false
    if default then
      controller.copy_params = false
    end

    return table.unpack(results, 1, results.n)
  end
end)

-- The sites of a save made without the mod, or by a release that did not pose them.
OnMsg.LoadGame = M.Guarded("pose loaded sites", function()
  AllMapsForEach(true, "ConstructionSite", M.PoseSite)
end)

OnMsg.LoadGame = M.Guarded("read deferred sites", M.ReadDeferred)

-- Selecting a built extender draws arrows up its uplink chain (DroneHubExtender.lua's
-- OnMsg.SelectionChange), whose walk stops at an extender waiting on a site; selecting an extender
-- or its site draws them up the chain by the game's walk through built links, waits and site
-- targets alike (UplinkChain).
OnMsg.SelectionChange = M.Guarded("uplink arrows", function()
  local obj = SelectedObj
  local extender = IsKindOf(obj, "ConstructionSite") and Extender(obj)
    or M.SETTINGS_BY_KEY.uplink_handle and IsKindOf(obj, "DroneHubExtenderBase")
  if not extender then
    return
  end

  for i, target in ipairs(M.UplinkChain(obj)) do
    if i > 1 then
      M.ArrowOver(target)
    end
  end
end)

-- Selecting a site draws them over what it waits for, up to the first to complete.
OnMsg.SelectionChange = M.Guarded("build after arrows", function()
  M.DrawDeferredArrows(SelectedObj)
end)

-- CanCopy, which the Copy shortcut and button ask, lets a template not counted as a building
-- through only on a StorageDepot, which a depot's site is not: every depot's site refuses Copy.
-- Such a site answers as its building's class does, through the game's own CanCopy, which resolves
-- a class's template from its name and keeps the build menu check the game's.
M.Hook("BaseBuilding", "CanCopy", "DepotSiteCopy", function(site)
  local class = g_Classes[site.building_class]

  return IsKindOf(class, "StorageDepot") and class:CanCopy()
end, function(original, hook)
  return function(bld, ...)
    local result = original(bld, ...)

    if result or not IsKindOf(bld, "ConstructionSite") then
      return result
    end

    local ok, answer = M.Guard("copy (" .. tostring(bld.building_class) .. ")", hook, bld)

    return ok and answer or result
  end
end)

-- A range preview (HexRange) asks for GetSelectionRadiusScale, which the game answers from the
-- building class's defaults, on a site as on the construction cursor. The range stored for the
-- building (copy_params: set on the site, or carried by a copy) is what it will show: these hooks
-- answer with it. Where none is stored they leave the game's answer, but on a rocket's site, which
-- has none (RocketRange).
local function StoredRange(value_of)
  for _, setting in ipairs(M.SETTINGS) do
    local value = setting.range and value_of(setting.key)
    if type(value) == "number" then
      return value
    end
  end
end

-- The range of the rocket a site becomes, or nil for any other site.
local function RocketRange(site)
  if not M.SETTINGS_BY_KEY.UIWorkRadius then
    return
  end

  local view, class = View(site)

  return view and IsKindOf(class, "UniversalRocketBase") and class.GetSelectionRadiusScale(view)
    or nil
end

M.Hook("ConstructionSite", "GetSelectionRadiusScale", "SiteRadius", function(site)
  return StoredRange(function(key)
    return Get(site, key)
  end) or RocketRange(site)
end, function(original, hook)
  return function(site, ...)
    local ok, range = M.Guard("range preview", hook, site)
    if ok and range then
      return range
    end

    return original(site, ...)
  end
end)

-- Selecting a site previews its building's range, but not a rocket's: ShowObjHexRange asks the
-- placer's class for the range, which has none. This shows it as that function would, and the game
-- hides it with the selection.
OnMsg.SelectedObjChange = M.Guarded("rocket range", function(obj)
  if IsKindOf(obj, "ConstructionSite") and RocketRange(obj) then
    local bind = "GetSelectionRadiusScale"

    ShowHexRange(obj, bind, { bind_func = bind, anchor = obj, sources = { obj }, style = "auto" })
  end
end)

-- A change of map draws the notifications anew, and a click on one then starts again at its first
-- entry, never to reach those past it. The mod's own keep their place, whoever changed the map.
-- They also stay held open, as a click leaves them: else the pointer leaving closes the hover list,
-- which forgets the place (traced in ScheduleClosePopupCheck and DestroyRolloverPopup,
-- MarsNotifications.lua).
local cycles = {}

-- Those the game's own CycleItems goes round: the started upgrades' has its own (CycleStarted).
local game_cycled = {
  [M.NOTIFICATION] = true,
  [M.PROJECT_NOTIFICATION] = true,
  [M.UPGRADE_NOTIFICATION] = true,
  [M.STUCK_NOTIFICATION] = true,
}

-- Runs fn on the window of each of the mod's notifications on screen, and its preset's id.
local function OnNotifications(fn)
  for _, win in ipairs(GetGameNotificationsDlg() or empty_table) do
    local notification = ResolvePropObj(win.context, "NotificationPreset")
    local id = notification and notification.id

    if game_cycled[id] then
      fn(win, id)
    end
  end
end

OnMsg.CurrentMapChange = M.Guarded("notification cycles", function()
  OnNotifications(function(win, id)
    cycles[id] = win.last_cycle_idx
  end)
end)

OnMsg.CurrentMapChangeDone = M.Guarded("notification cycles", function()
  OnNotifications(function(win, id)
    if cycles[id] then
      win.last_cycle_idx, win.close_popup_on_leave = cycles[id], false
    end
  end)
  cycles = {}
end)

-- A new entry starts the round again, as in the game, where a click on the map forgets the place by
-- closing the hover list: one kept across a change of map has no list to close, so that click
-- spares it (traced in CloseNotificationPopup, MarsNotifications.lua).
-- With no list open, DestroyRolloverPopup only forgets the place.
OnMsg.AddNotificationObject = M.Guarded("notification cycles", function(notification)
  OnNotifications(function(win, id)
    if id == notification.id and not win.popup then
      win:DestroyRolloverPopup()
    end
  end)
end)

-- A click on the notification of started upgrades goes through every building of its entries.
M.Hook("XGameNotification", "CycleItems", "CycleStarted", function(window, step)
  local notification = ResolvePropObj(window.context, "NotificationPreset")
  if notification.id ~= M.STARTED_NOTIFICATION then
    return false
  end

  M.CycleStarted(window, step or 1)
  return true
end, function(original, hook)
  return function(window, ...)
    local ok, cycled = M.Guard("cycle started upgrades", hook, window, ...)

    if not (ok and cycled) then
      return original(window, ...)
    end
  end
end)

-- What a construction controller's next site starts from: the copy it holds, or the building's
-- default.
local function StartsFrom(controller)
  return controller.copy_params or M.DefaultParams(controller.template)
end

-- Activate and RecreateCursorObj set the cursor's range from the template and draw it
-- (Construction.lua); this runs after both and redraws it. They also make its model, which is then
-- posed as the site's will be.
local function CursorRange(controller)
  local params, cursor = StartsFrom(controller), controller.cursor_obj
  local range = params and StoredRange(function(key)
    return params[key]
  end)

  if range then
    cursor.GetSelectionRadiusScale = range
    RefreshObjHexRanges(cursor)
  end
end

local function DressCursor(controller)
  M.Guard("cursor range", CursorRange, controller)
  M.Guard("cursor pose", function()
    M.PoseCursor(controller, StartsFrom(controller))
  end)
end

for _, method in ipairs { "Activate", "RecreateCursorObj" } do
  M.Hook("ConstructionController", method, "CursorRange" .. method, DressCursor, M.After)
end

-- The site's stand-in methods are new on sites; the mod leaves alone one the game or another mod
-- already defines, and validation disables the settings that need it (M.site_refused).
M.site_refused = {}

for name, method in pairs(SITE_METHODS) do
  if not M.AddMethod("ConstructionSite", name, method, SITE_FALLBACKS[name]) then
    M.site_refused[name] = true
  end
end

-- Validation needs built classes and the building templates (a broadcast label). At startup the
-- templates fill after DataLoaded, so it waits for ModsReloaded; a code reload runs after both.
local function Ready()
  M.Guard("validate", M.Validate)
  M.Guard("read deferred sites", M.ReadDeferred)
end

OnMsg.ModsReloaded = Ready
if next(BuildingTemplates) then
  Ready()
end
