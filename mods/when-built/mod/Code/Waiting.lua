-- When Built: the upgrades that wait for their research on a finished building, started once the
-- colony unlocks them, and the notification saying so.
-- They are the building's queued_upgrades field, { [upgrade id] = true }, absent once empty: the
-- name and shape a site's setting has (Settings.lua), which hands it those still locked as it
-- completes. A click on their row queues or cancels them (Locked.lua). A save keeps the field.

local M = WhenBuilt
local WithUpgrade = M.WithUpgrade

M.STARTED_NOTIFICATION = "WhenBuiltUpgradesStarted"

---- The notification -----------------------------------------------------------

-- The entry the notification shows under a name, compared as the player reads it: a name can have
-- several text ids.
local function FindEntry(notification, name)
  local text = TTranslate(name)

  for _, entry in ipairs(notification and notification:GetObjects() or empty_table) do
    if TTranslate(entry.name) == text then
      return entry
    end
  end
end

-- Lists the buildings under the upgrade's name. A save keeps the entry: its fields and their shape
-- are read by every later release.
--   name, icon   the upgrade's.
--   buildings    the buildings it started in.
local function NotifyStarted(name, icon, buildings)
  if not M.started_notifies then
    return
  end

  local notification = FindNotification(M.STARTED_NOTIFICATION)
  local entry = FindEntry(notification, name)

  if not entry then
    entry = { name = name, icon = icon, buildings = buildings }
    AddObjectToNotification(entry, nil, M.STARTED_NOTIFICATION)
    return
  end

  for _, bld in ipairs(buildings) do
    table.insert_unique(entry.buildings, bld)
  end
  ObjModified(notification)
end

-- Drops the demolished buildings, and an entry with its last one.
local function HasBuildings(entry)
  return #table.validate(entry.buildings) > 0
end

-- Where each notification's round of the buildings is, kept by the notification and not its window,
-- which a change of map makes anew: the entry and the building viewed last, and the building's
-- index in the entry.
local places = setmetatable({}, { __mode = "k" })

-- The index in the entry of the building to view after the place's, step 1 or -1, or nil past the
-- entry's end. From another entry's place, it is the entry's first, or its last backwards. Only a
-- building with a place on a map can be viewed: a rocket in flight has none.
local function NextBuilding(entry, place, step)
  local buildings = entry.buildings
  local i = step > 0 and 0 or #buildings + 1

  if place and place.entry == entry then
    -- The one after a building dropped since took its index.
    i = table.find(buildings, place.bld) or place.at - (step > 0 and 1 or 0)
  end

  repeat
    i = i + step
  until not buildings[i] or IsValidPos(buildings[i])

  return buildings[i] and i
end

-- Views the entry's next building, step 1, or the one before, -1, on whichever map it is, going
-- round.
local function ViewNext(notification, entry, step)
  local at = NextBuilding(entry, places[notification], step) or NextBuilding(entry, nil, step)

  if at then
    places[notification] = { entry = entry, bld = entry.buildings[at], at = at }
    NotificationViewObj(entry.buildings[at])
  end
end

-- A click on the notification, step 1, or its backwards one, -1, in place of the game's CycleItems
-- (Hooks.lua), which views each entry once: the round through the buildings of every entry.
-- ViewNext, which a click on an entry calls too, views the building.
local function CycleStarted(window, step)
  local notification = ResolvePropObj(window.context, "NotificationPreset")
  local items, place = notification:GetItems(), places[notification]
  local at = place and table.find(items, "obj", place.entry)

  if not at or not NextBuilding(place.entry, place, step) then
    at = at or step > 0 and 0 or #items + 1
    places[notification] = nil

    for _ = 1, #items do
      at = (at + step - 1) % #items + 1
      if NextBuilding(items[at].obj, nil, step) then
        break
      end
    end
  end

  window:SelectItem(SubContext(items[at], { step = step }), at)
end

if not NotificationPresets[M.STARTED_NOTIFICATION] then
  M.Guard("started notification preset", PlaceObj, "NotificationPreset", {
    id = M.STARTED_NOTIFICATION,
    group = "Default",
    Title = T(594802000082, "Waiting Upgrades Started"),
    -- The game counts only entries that are objects.
    RightTitle = Untranslated("<GetCountWhenMany>"),
    ItemText = Untranslated("<upgrade> (<building_count>)"),
    Image = M.IMAGES .. "notification_started.png",
    FxAction = "UINotification",
    Expiration = 60000,
    GameTime = false,
    -- The entry goes in as obj, by which a click tells one from the next.
    GetObjectItem = function(self, entry)
      return SubContext(self, {
        obj = entry,
        upgrade = entry.name,
        building_count = #entry.buildings,
        obj_icon = entry.icon,
        obj_icon_columns = 1,
        obj_icon_back = true,
      })
    end,
    -- A click on an entry has no step.
    ViewFunc = function(notification, entry, item)
      M.Guard("view started upgrades", ViewNext, notification, entry, item.step or 1)
    end,
    -- The game's own validation passes any entry that is no object.
    UpdatePeriod = 1000,
    UpdateFunc = function(self)
      M.Guard("validate started upgrades", ValidateNotificationObjects, self, HasBuildings)
    end,
  })
end

---- Starting -------------------------------------------------------------------

-- Every building of the colony with upgrades waiting, on every map: true takes in the rockets in
-- flight, which stand at no place on theirs.
local function WaitingBuildings()
  local waiting = {}

  AllMapsForEach(true, "Building", function(bld)
    if bld.queued_upgrades and IsValid(bld) and not bld.destroyed then
      waiting[#waiting + 1] = bld
    end
  end)

  return waiting
end

-- Starts what the colony has unlocked of what waits on bld, telling started(id), and drops what bld
-- no longer has, telling gone(id). The game can announce an upgrade it still locks, which keeps
-- waiting.
local function StartOn(bld, started, gone)
  local waiting = bld.queued_upgrades
  if type(waiting) ~= "table" then
    bld.queued_upgrades = nil
    return
  end

  for id in sorted_pairs(table.copy(waiting)) do
    if not bld:GetUpgradeTier(id) then
      M.Queue(bld, id, false)
      gone(id)
    elseif UIColony:IsUpgradeUnlocked(id) then
      local before = M.IsStarted(bld, id)

      if not before then
        bld:ConstructUpgrade(id)
      end

      if M.IsStarted(bld, id) then
        if not before then
          started(id)
        end

        -- Its bell stays, for its completion.
        bld.queued_upgrades = WithUpgrade(bld.queued_upgrades, id, false)
      end
    end
  end

  ObjModified(bld)
end

-- Starts every waiting upgrade the colony has unlocked, and says which.
function M.StartWaiting()
  if not M.SETTINGS_BY_KEY.queued_upgrades then
    return
  end

  local starts, gone = {}, {}

  for _, bld in ipairs(WaitingBuildings()) do
    M.Guard("start waiting upgrades (" .. bld.class .. ")", StartOn, bld, function(id)
      starts[id] = starts[id] or {}
      table.insert(starts[id], bld)
    end, function(id)
      gone[id] = (gone[id] or 0) + 1
    end)
  end

  for id, count in sorted_pairs(gone) do
    M.Log("waiting upgrade %s dropped, no longer the building's: %d buildings", id, count)
  end

  for id, buildings in sorted_pairs(starts) do
    local first = buildings[1]
    local tier = first:GetUpgradeTier(id)

    M.Log("waiting upgrade %s started: %d buildings", id, #buildings)
    M.Guard(
      "notify started upgrades",
      NotifyStarted,
      first:GetUpgradeDisplayName(tier),
      first:GetUpgradeIcon(tier),
      buildings
    )
  end
end

---- Validation -----------------------------------------------------------------

local function StartedBroken()
  if not NotificationPresets[M.STARTED_NOTIFICATION] then
    return "no notification preset"
  end

  return M.MissingGlobal {
    "AddObjectToNotification",
    "FindNotification",
    "NotificationViewObj",
    "SubContext",
    "ValidateNotificationObjects",
  } or M.MissingMethod("NotificationPreset", "GetCountWhenMany", "GetItems", "GetObjects")
end

-- Sets whether the upgrades started are notified (M.started_notifies). What breaks it goes in
-- M.disabled, once.
function M.ValidateStarted()
  M.started_notifies = M.SETTINGS_BY_KEY.queued_upgrades ~= nil
    and M.Works("notification of upgrades started", StartedBroken)
end

M.CycleStarted = CycleStarted
