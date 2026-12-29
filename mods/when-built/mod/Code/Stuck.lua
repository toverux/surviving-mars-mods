-- When Built: the notification of stuck sites, those still short of a resource that drones could
-- bring and that got no delivery for the number of Sols the mod options set.
-- Every game hour goes over the sites of every map, and compares what each has received with what
-- it had: whoever brought it, a drone, a rover, or the construction nanites.
--
-- A site keeps its wait in WhenBuiltWait, which a save holds: its fields and their shape are read
-- by every later release.
--   since       the game time its wait started at, absent while it cannot receive.
--   delivered   what it had received by then, all resources together, compared with itself alone.
--   dismissed   true once the player dismissed its notification, until its next delivery.

local M = WhenBuilt

M.STUCK_NOTIFICATION = "WhenBuiltStuckSites"

---- The options ----------------------------------------------------------------

-- The bounds of the slider (items.lua), which a gamepad's entry ignores, and its default.
local MIN_SOLS, MAX_SOLS, DEFAULT_SOLS = 1, 10, 3

local function IsOn()
  return M.stuck_notifies and (CurrentModOptions or empty_table).NotifyStuckSites ~= false
end

-- How many Sols a site waits before it is stuck.
local function Patience()
  local sols = tonumber((CurrentModOptions or empty_table).StuckAfterSols) or DEFAULT_SOLS

  return Clamp(math.floor(sols), MIN_SOLS, MAX_SOLS)
end

---- A site's wait --------------------------------------------------------------

-- Whether the site is short of a resource, its ground cleared. RC Terraformers alone work a
-- landscaping project, which gets no delivery. A Blast Mining one waits for its Fuel, then, once
-- constructed, for the player.
local function IsShort(site)
  if M.IsProject(site) and not IsKindOf(site, "BlastMiningConstructionSite") then
    return false
  end

  return site.construction_resources and site:IsWaitingResources() and not site:IsConstructed()
end

-- Whether drones may bring something to the site: the player or the game knows why otherwise.
local function CanReceive(site)
  return site:IsWorkPermittedAndAlive() and not site:IsHalted() and not site:IsOutsideCommandRange()
end

-- What the site has received. A change of its cost moves both terms, and is no delivery. A project
-- has no cost to read: what it still lacks tells as much.
local function Delivered(site)
  local costs, delivered = site.construction_costs_at_start or empty_table, 0

  for res, request in pairs(site.construction_resources) do
    delivered = delivered + (costs[res] or 0) - request:GetActualAmount()
  end

  return delivered
end

-- Brings the site's wait up to date, and returns it, or nil where it lacks nothing.
local function UpdateWait(site)
  if not IsShort(site) then
    site.WhenBuiltWait = nil
    return
  end

  local wait, delivered = site.WhenBuiltWait, Delivered(site)

  if type(wait) ~= "table" or delivered > (wait.delivered or delivered) then
    wait = {}
    site.WhenBuiltWait = wait
  end

  wait.delivered = delivered
  wait.since = CanReceive(site) and (wait.since or GameTime()) or nil

  return wait
end

-- Whether the notification is to list a site, or a group by its leader, which holds what the whole
-- group lacks. A site that raises is not listed, and costs the others nothing.
local function IsStuck(site)
  local ok, wait = M.Guard("wait of " .. tostring(site.building_class), UpdateWait, site)

  return ok
    and wait
    and not wait.dismissed
    and wait.since
    and GameTime() - wait.since >= Patience() * const.DayDuration
end

---- The notification -----------------------------------------------------------

-- The site that stands for a group in the notification: its leader can be an object of its own,
-- with no model and no place to view.
local function Shown(leader)
  if not IsKindOf(leader, "ConstructionGroupLeader") then
    return leader
  end

  for i = 2, #leader.construction_group do
    if IsValid(leader.construction_group[i]) then
      return leader.construction_group[i]
    end
  end
end

local function StaysListed(site)
  if not IsOn() or not IsValid(site) then
    return false
  end

  local leader = site:GetConstructionGroupLeader()

  return IsValid(leader) and IsStuck(leader)
end

-- Brings the wait of every map's sites up to date, the option on or off, and has the notification
-- list the stuck ones alone.
function M.CheckSites()
  if not M.stuck_notifies then
    return
  end

  local stuck, on = {}, IsOn()

  AllMapsForEach(true, "ConstructionSite", function(site)
    if not IsValid(site) or site:GetConstructionGroupLeader() ~= site then
      return
    end

    if IsStuck(site) and on then
      stuck[#stuck + 1] = Shown(site)
    end
  end)

  SetNotificationObjects(stuck, nil, M.STUCK_NOTIFICATION)
end

-- What the site still lacks, as the game writes an amount: its construction resources in the order
-- the game lists them, then a project's Fuel, which is none of them.
local function Missing(site)
  local requests = site:GetConstructionGroupLeader().construction_resources or empty_table
  local names, parts = table.icopy(GroupResourceIds.ConstructionResources), {}

  for res in sorted_pairs(requests) do
    table.insert_unique(names, res)
  end

  for _, res in ipairs(names) do
    local amount = requests[res] and requests[res]:GetActualAmount() or 0

    if amount > 0 then
      parts[#parts + 1] = Untranslated { "<resource(amount,res)>", amount = amount, res = res }
    end
  end

  return table.concat(parts, "  ")
end

-- Silences the sites listed, each until its next delivery.
local function Dismiss(notification)
  for _, site in ipairs(notification:GetObjects()) do
    local leader = IsValid(site) and site:GetConstructionGroupLeader()
    local wait = IsValid(leader) and leader.WhenBuiltWait

    if wait then
      wait.dismissed = true
    end
  end
end

if not NotificationPresets[M.STUCK_NOTIFICATION] then
  M.Guard("stuck notification preset", PlaceObj, "NotificationPreset", {
    id = M.STUCK_NOTIFICATION,
    group = "Default",
    Title = T(594802000083, "Construction Site Stuck"),
    TitlePl = T(594802000084, "Construction Sites Stuck"),
    RightTitle = Untranslated("<GetCountWhenMany>"),
    -- The line over the list, which follows the option.
    GetNotificationText = function()
      local time = GetFormattedExpirationString(0, Patience() * const.DayDuration)

      return T { 594802000085, "No deliveries for <time>:", time = time }
    end,
    ItemText = Untranslated("<DisplayName><newline><missing>"),
    Image = M.IMAGES .. "notification_stuck.png",
    FxAction = "UINotification",
    GameTime = false,
    GetObjectItem = function(self, site)
      local ok, missing = M.Guard("missing resources", Missing, site)
      -- A passage's pieces have no icon of their own.
      local passage = site.building_class == "PassageGridElement"

      return SubContext(site, {
        obj = site,
        missing = ok and missing or "",
        display_icon = passage and PassageBase.display_icon or site:GetPinIcon(),
        obj_icon_big = true,
      }, self)
    end,
    DismissFunc = function(self)
      M.Guard("dismiss stuck sites", Dismiss, self)
    end,
    -- A delivery takes a site off the list without waiting for the hour.
    UpdatePeriod = 1000,
    UpdateFunc = function(self)
      M.Guard("validate stuck sites", ValidateNotificationObjects, self, StaysListed)
    end,
  })
end

---- When it runs ---------------------------------------------------------------

local CheckSites = M.Guarded("check sites", function()
  if UIColony then
    M.CheckSites()
  end
end)

OnMsg.NewHour = CheckSites

-- Sent too as the mod loads, before any game.
function OnMsg.ApplyModOptions(id)
  if id == CurrentModId then
    CheckSites()
  end
end

---- Validation -----------------------------------------------------------------

local function StuckBroken()
  if not NotificationPresets[M.STUCK_NOTIFICATION] then
    return "no notification preset"
  end

  return M.MissingGlobal {
    "AllMapsForEach",
    "GetFormattedExpirationString",
    "GroupResourceIds",
    "PassageBase",
    "SetNotificationObjects",
    "SubContext",
    "ValidateNotificationObjects",
  } or M.MissingMethod("NotificationPreset", "GetCountWhenMany", "GetObjects") or M.MissingMethod(
    "ConstructionSite",
    "GetConstructionGroupLeader",
    "GetPinIcon",
    "IsConstructed",
    "IsHalted",
    "IsOutsideCommandRange",
    "IsWaitingResources",
    "IsWorkPermittedAndAlive"
  )
end

-- Sets whether stuck sites notify (M.stuck_notifies). What breaks it goes in M.disabled, once.
function M.ValidateStuck()
  M.stuck_notifies = M.Works("notification of stuck sites", StuckBroken)
end
