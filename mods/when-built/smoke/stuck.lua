-- The notification of stuck sites (Stuck.lua), run twice (tools/game.sh smoke).
--   1  places, by drone hubs with no drones: a factory's site, a cable line's, one turned off, a
--      Flatten project, a Blast Mining one, one underground, and one out of the hubs' range. Then
--      runs game time over an hour.
--   2  the hour started the wait of those that can receive, a line's kept by its leader, and of no
--      other. A wait short of the option by an hour lists nothing, one reaching it lists each site
--      once by its name and what it lacks, a line as one, under the line that follows the option.
--      Clicks go round them, from map to map. The options act as they are applied, out of the
--      slider's bounds too, and a site turned off while the switch is waits anew. A delivery takes
--      a site off the list within the hour and starts its wait again, a change of its cost does
--      not. Dismissed, the sites stay silent, one more stuck is listed alone, and a delivery ends
--      the silence of its site. Turned off, a site leaves the list, and waits anew once on. A
--      project with its Fuel waits no more. The last one completed closes the notification.

local M = WhenBuilt
local Panel = WhenBuiltPanel

local ID, SOL, HOUR = M.STUCK_NOTIFICATION, const.DayDuration, const.HourDuration
local FACTORY = "MachinePartsFactory"

local failures = {}
local function Expect(ok, text)
  if not ok then
    failures[#failures + 1] = text
  end
end

local function Is(value, want, text)
  Expect(value == want, text .. ": " .. tostring(value) .. ", want " .. tostring(want))
end

local function Result(text)
  return (#failures == 0 and "PASS " or "FAIL ")
    .. text
    .. (#failures > 0 and "\n" .. table.concat(failures, "\n") or "")
end

local state = rawget(_G, "WhenBuiltStuck")

if not state then
  state = { hubs = {}, sites = {} }

  local function Hub(pos, city)
    local hub = PlaceConstructionSite(city or UICity, "DroneHub", pos, 0):Complete(true)
    hub:SetBase("electricity_consumption", 0)
    hub.starting_drones = 0
    state.hubs[#state.hubs + 1] = hub
  end

  local function Place(name, class, pos, city)
    state.sites[name] = PlaceConstructionSite(city or UICity, class, pos, 0)
  end

  Hub(point(200000, 440000))
  Place("plant", FACTORY, point(225000, 440000))
  Place("off", "PolymerPlant", point(200000, 465000))
  Place("far", FACTORY, point(700000, 100000))
  state.sites.off:SetUIWorking(false)

  local q, r = Panel.PlaceLine(PlaceCableLine, { x = 120000, y = 290000 }, true)
  if q then
    local piece = HexGetCable(GetObjectHexGrid(UICity), q, r)

    state.sites.line = piece and piece:GetConstructionGroupLeader()
  end

  Hub(point(300000, 440000), UndergroundMap.City)
  Place("under", FACTORY, point(325000, 440000), UndergroundMap.City)

  local taken = {}
  state.sites.flatten = Panel.MarkProject("LandscapeTerrace", nil, taken)
  if IsDlcAvailable("alan") then
    state.sites.blast = Panel.MarkProject("BlastMining", 30, taken)
  end

  for _, name in ipairs { "line", "flatten", IsDlcAvailable("alan") and "blast" or nil } do
    Expect(state.sites[name], "no ground takes the " .. name)
  end

  local function Run(time)
    local start = GameTime()

    SetGameSpeed(4)
    Panel.WaitFor(function()
      return GameTime() - start > time
    end, 30000)
    SetGameSpeed("pause")
    Expect(GameTime() - start > time, "game time did not run " .. time .. " ms")
  end

  -- A hub built in the same instant as a site leaves it out: these two get theirs once they stand.
  Run(1000)
  for name, away in sorted_pairs { blast = point(33000, 0), line = point(0, 25000) } do
    local site = state.sites[name]
    local piece = site and (site.construction_group and site.construction_group[2] or site)

    if piece then
      Hub(piece:GetPos() + away)
    end
  end
  Run(HOUR + 5000)

  rawset(_G, "WhenBuiltStuck", state)
  return Result("stuck: placed")
end

rawset(_G, "WhenBuiltStuck", nil)

local sites = state.sites
local home = CurrentMap.slot

local function Since(name)
  return (sites[name].WhenBuiltWait or empty_table).since
end

-- Has the site wait for that long, as far as its own field tells.
local function Age(name, time)
  local wait = sites[name].WhenBuiltWait

  Expect(wait, name .. ": it has no wait to age")
  if wait then
    wait.since = GameTime() - time
  end
end

-- Sets the mod's options as their dialog does.
local function Apply(sols, on)
  local options = table.find_value(ModsLoaded, "id", "WhenBuilt").options

  options:SetProperty("StuckAfterSols", sols)
  options:SetProperty("NotifyStuckSites", on ~= false)
  Msg("ApplyModOptions", "WhenBuilt")
end

local function Name(name)
  local site = sites[name]
  return TTranslate(
    (site.construction_group and site.construction_group[2] or site):GetDisplayName()
  )
end

-- What the notification is to say of a site: its name over what it lacks.
local function Row(name)
  local lacks = {}
  local requests = sites[name].construction_resources

  for _, res in ipairs(name == "blast" and { "Fuel" } or GroupResourceIds.ConstructionResources) do
    local amount = requests[res] and requests[res]:GetActualAmount() or 0
    if amount > 0 then
      lacks[#lacks + 1] =
        TTranslate(Untranslated { "<resource(amount,res)>", amount = amount, res = res })
    end
  end

  return Name(name) .. "\n" .. table.concat(lacks, "  ")
end

-- Expects these sites in the list and no other, in any order. The game draws a list anew a moment
-- after it changed.
local function Lists(case, ...)
  Sleep(200)

  local want = {}
  for _, name in ipairs { ... } do
    want[#want + 1] = Row(name)
  end
  table.sort(want)

  local notification, listed = FindNotification(ID), {}
  for _, item in ipairs(notification and notification:GetItems() or empty_table) do
    listed[#listed + 1] = TTranslate(item.ItemText, item):gsub("<newline>", "\n")
  end
  table.sort(listed)

  Is(table.concat(listed, "\n"), table.concat(want, "\n"), case .. ", listed")
end

-- Delivers one unit of the first resource the site lacks, as a rover does.
local function Deliver(name)
  for res, request in sorted_pairs(sites[name].construction_resources) do
    if request:GetActualAmount() > const.ResourceScale then
      return sites[name]:AddResource(const.ResourceScale, res)
    end
  end
end

local blast = sites.blast and "blast"
local waiting = { "plant", "line", "under", blast }

local def = table.find_value(ModsLoaded, "id", "WhenBuilt")
Is(def.default_options.NotifyStuckSites, true, "the switch's default in the metadata")
Is(def.default_options.StuckAfterSols, 3, "the slider's default in the metadata")
for name, want in sorted_pairs { NotifyStuckSites = true, StuckAfterSols = 3 } do
  local option = table.find_value(def:GetOptionItems(), "name", name)
  Is(option and option.DefaultValue, want, "the default of " .. name)
end

-- The hour.
for _, name in ipairs(waiting) do
  Expect(Since(name), name .. ": an hour started no wait")
end
for _, name in ipairs { "off", "far", "flatten" } do
  Is(Since(name), nil, name .. ": its wait")
end
Is(rawget(sites.line.construction_group[2], "WhenBuiltWait"), nil, "the wait of a line's piece")

-- The wait's length.
RemoveNotification(ID)
for _, name in ipairs(waiting) do
  Age(name, 3 * SOL - HOUR)
end
M.CheckSites()
Expect(not FindNotification(ID), "an hour short: " .. Panel.Listed(ID))

for _, name in ipairs(waiting) do
  Age(name, 3 * SOL)
end
M.CheckSites()
M.CheckSites()
Lists("three Sols", table.unpack(waiting))

local function Text()
  local notification = FindNotification(ID)
  return notification
    and TTranslate(notification:GetNotificationTitle(), notification)
      .. " / "
      .. TTranslate(notification:GetNotificationText(), notification)
      .. " / "
      .. TTranslate(notification:GetNotificationRightTitle(), notification)
end
Is(Text(), "Construction Sites Stuck / No deliveries for 3 Sols: / " .. #waiting, "it says")
Is(FindNotification(ID).NotificationTemplate, "Notification", "its look")

-- Clicks: each site viewed and selected on its map.
Sleep(200)
local seen = {}
for i = 1, #waiting do
  local win = Panel.NotificationWindow(ID)
  if not win then
    Expect(false, "not on screen")
    break
  end
  win:CreateRolloverPopup()
  win:OnMouseButtonDown(nil, "L")

  local bld = FindNotification(ID):GetItems()[i].obj
  Panel.LookOn(
    bld:GetVisualPos(),
    bld:GetMap(),
    IsKindOf(bld, "CableConstructionSite") and SelectedObj or bld
  )
  Expect(CurrentMap == bld:GetMap(), "click " .. i .. " shows another map")
  Expect(
    SelectedObj == bld or IsKindOf(bld, "CableConstructionSite"),
    "click " .. i .. " selects " .. tostring(SelectedObj and SelectedObj.building_class)
  )
  seen[bld] = true
end
Is(#table.keys(seen), #waiting, "sites the clicks reach")
SelectObj(false)
if CurrentMap.slot ~= home then
  ChangeCurrentMapSlot(home, false)
end

-- The options.
Apply(4)
Expect(not FindNotification(ID), "at four Sols: " .. Panel.Listed(ID))
Apply(1)
Lists("at one Sol", table.unpack(waiting))
Is(Text(), "Construction Sites Stuck / No deliveries for 1 Sol: / " .. #waiting, "at one Sol")
Apply(0)
Is(Text(), "Construction Sites Stuck / No deliveries for 1 Sol: / " .. #waiting, "at none")
Apply(80.0)
Expect(not FindNotification(ID), "at 80.0, three Sols are listed")
Age("plant", 10 * SOL)
M.CheckSites()
Lists("at 80.0, ten Sols", "plant")
Is(Text(), "Construction Site Stuck / No deliveries for 10 Sols: / ", "at 80.0")
Apply(3, false)
Expect(not FindNotification(ID), "off: " .. Panel.Listed(ID))
M.CheckSites()
Expect(not FindNotification(ID), "off, an hour later: " .. Panel.Listed(ID))
Apply(3)
Lists("on again", table.unpack(waiting))

Apply(3, false)
sites.under:SetUIWorking(false)
M.CheckSites()
Is(Since("under"), nil, "turned off while the switch is, the wait")
sites.under:SetUIWorking(true)
Apply(3)
Lists("turned off while the switch was", "plant", "line", blast)
Age("under", 3 * SOL)

-- A change of cost, then a delivery, seen within the hour.
local since = Since("plant")
local cost = UIColony.construction_cost
local requests = sites.plant.construction_resources
local res = next(requests)
local lacked = requests[res]:GetActualAmount()
cost:ModifyConstructionCost("add", FACTORY, res, 100)
sites.plant:RefreshConstructionResources()
Expect(requests[res]:GetActualAmount() > lacked, "the cost did not change")
M.CheckSites()
Is(Since("plant"), since, "a change of cost, the wait")
cost:ModifyConstructionCost("remove", FACTORY, res, 100)
sites.plant:RefreshConstructionResources()
M.CheckSites()
Is(requests[res]:GetActualAmount(), lacked, "the cost put back")
Is(Since("plant"), since, "the cost put back, the wait")

Deliver("plant")
if blast then
  Deliver("blast")
end
Sleep(2500)
Lists("a delivery", "line", "under")
Is(Since("plant"), GameTime(), "a delivery, the wait")

-- Dismissed by a right click.
Age("plant", 3 * SOL)
M.CheckSites()
Lists("before the right click", "plant", "line", "under")
Sleep(200)
local win = Panel.NotificationWindow(ID)
Expect(win, "not on screen for the right click")
if win then
  win:OnMouseButtonDown(nil, "R")
end
M.CheckSites()
Expect(not FindNotification(ID), "dismissed: " .. Panel.Listed(ID))

sites.off:SetUIWorking(true)
M.CheckSites()
Is(Since("off"), GameTime(), "turned on, the wait")
Age("off", 3 * SOL)
M.CheckSites()
Lists("dismissed, one more stuck", "off")

Deliver("plant")
M.CheckSites()
Age("plant", 3 * SOL)
M.CheckSites()
Lists("dismissed, then a delivery", "off", "plant")

-- Turned off, and dismissed for good though turned off meanwhile.
sites.off:SetUIWorking(false)
sites.under:SetUIWorking(false)
M.CheckSites()
Lists("turned off", "plant")
sites.off:SetUIWorking(true)
sites.under:SetUIWorking(true)
M.CheckSites()
Is(Since("off"), GameTime(), "turned on again, the wait")
Age("under", 3 * SOL)
M.CheckSites()
Lists("dismissed, turned off and on", "plant")

-- A Blast Mining project with its Fuel waits for the player.
if blast then
  local fuel = sites.blast.construction_resources.Fuel

  sites.blast:AddResource(fuel:GetActualAmount(), "Fuel")
  M.CheckSites()
  Is(sites.blast.state, "ready", "a project with its Fuel")
  Is(rawget(sites.blast, "WhenBuiltWait"), nil, "a project with its Fuel, its wait")
end

sites.plant:Complete(true)
Sleep(2500)
Expect(not FindNotification(ID), "the last one completed: " .. Panel.Listed(ID))

for _, piece in ripairs(sites.line.construction_group) do
  if IsValid(piece) then
    DoneObject(piece)
  end
end
for _, project in ipairs { sites.flatten, sites.blast or nil } do
  project:Cancel()
end
for _, site in pairs(sites) do
  if IsValid(site) then
    DoneObject(site)
  end
end
for _, hub in ipairs(state.hubs) do
  for _, drone in ripairs(hub.drones) do
    DoneObject(drone)
  end
  DoneObject(hub)
end
CurrentMap:MapDelete(point(225000, 440000), 5000, FACTORY)

Expect(not next(M.failures), "recorded " .. table.concat(table.keys(M.failures, true), ", "))

return Result("stuck: listed, dismissed and delivered")
