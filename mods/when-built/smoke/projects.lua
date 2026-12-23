-- Landscaping and Blast Mining projects, run three times (tools/game.sh smoke).
--   1  marks the projects as the game's own tools do, a Clear one underground: a landscaping site
--      placed like a building raises errors of the game's own. They join their tool's label in
--      their GameInit.
--   2  a project's section holds Notify alone, off, under a header with no rollover, the button
--      with a project's title and rollover. A click turns it on, a Ctrl+click reaches the projects
--      of the same tool on the same map and no other, and the gamepad's A and Y do the same.
--      Completes all but the Blast Mining one: Project Complete lists each that asked for it, by
--      its tool's name and icon, and their count once there are several; the one canceled and the
--      one with Notify off add nothing, and Construction Complete gets none of them. Clicks go
--      round the entries, moving the camera to each, on its map, with nothing selected, and a
--      right click closes the notification. An entry whose map is gone goes, and the notification
--      with its last one. A change of map, or an entry picked in the hover list, leaves the clicks
--      where they were in the round, in Construction Complete too, given buildings on two maps.
--      Another completion starts the round again, and the pointer leaving after a click does not.
--   3  the Blast Mining project, blasted until it ends, adds nothing at a blast and one entry at
--      its end.

local M = WhenBuilt

local failures = {}
local function Expect(ok, text)
  if not ok then
    failures[#failures + 1] = text
  end
end

local function Result(text)
  return (#failures == 0 and "PASS " or "FAIL ")
    .. text
    .. (#failures > 0 and "\n" .. table.concat(failures, "\n") or "")
end

local FLATTEN, RAMP, CLEAR = "LandscapeTerrace", "LandscapeRamp", "LandscapeClearWasteRock"
local RED, DARK, BLAST = "LandscapeTextureSandRed", "LandscapeTextureSandDark", "BlastMining"

-- By name: the project's tool, its map where not the surface, the brush's radius in metres.
local PROJECTS = {
  { "flatten", FLATTEN },
  { "flatten2", FLATTEN },
  { "canceled", FLATTEN },
  { "silent", FLATTEN },
  { "ramp", RAMP },
  { "clear", CLEAR },
  { "red", RED },
  { "dark", DARK },
  { "under", CLEAR, map = "UndergroundMap" },
  { "under2", CLEAR, map = "UndergroundMap" },
}
if IsDlcAvailable("alan") then
  PROJECTS[#PROJECTS + 1] = { "blast", BLAST, radius = 30 }
end

local state = rawget(_G, "WhenBuiltProjects")

if not state then
  state = { run = 2, sites = {}, places = {}, home = CurrentMap.slot }

  local taken = {}
  for _, project in ipairs(PROJECTS) do
    local name, tool = project[1], project[2]
    local map = project.map or "MainMap"

    taken[map] = taken[map] or {}
    ChangeCurrentMapSlot(_G[map].slot, false)

    local site = WhenBuiltPanel.MarkProject(tool, project.radius, taken[map])
    if site then
      state.sites[name], state.places[name] = site, site:GetPos()
    else
      failures[#failures + 1] = name .. ": no ground takes a project of " .. tool
    end
  end
  ChangeCurrentMapSlot(state.home, false)

  if #failures == 0 then
    rawset(_G, "WhenBuiltProjects", state)
  else
    for _, site in pairs(state.sites) do
      site:Cancel()
    end
  end

  return Result("projects: marked")
end

local sites, places = state.sites, state.places

local function Projects()
  return FindNotification(M.PROJECT_NOTIFICATION)
end

-- What Project Complete lists, latest first: each entry's text and icon.
local function Listed()
  local notification, listed = Projects(), {}

  for i, item in ipairs(notification and notification:GetItems() or empty_table) do
    listed[i] = TTranslate(item.ItemText, item) .. " " .. tostring(item.display_icon)
  end

  return table.concat(listed, "\n")
end

-- What it lists for these projects, given in the order they completed.
local function Want(...)
  local want = {}

  for _, name in ripairs { ... } do
    local template = BuildingTemplates[sites[name].building_class]
    want[#want + 1] = TTranslate(template.display_name) .. " " .. template.display_icon
  end

  return table.concat(want, "\n")
end

-- The window of the notification, Project Complete by default, which the player clicks.
local function Window(id)
  local notification = FindNotification(id or M.PROJECT_NOTIFICATION)

  for _, win in ipairs(GetGameNotificationsDlg()) do
    if ResolvePropObj(win.context, "NotificationPreset") == notification then
      return win
    end
  end
end

local function Count()
  local win = Window()

  return win and TTranslate(win.context:GetNotificationRightTitle(), win.context)
end

-- Where the camera looks once it rests on the place on its map with the object selected, or nothing
-- where object is nil, or else after ten seconds. A view on another map starts once its loading
-- screen closes, however long it takes. That map may already show the place, from the last time
-- there, before the game selects the object.
local function LookOn(place, map, object)
  local deadline = RealTime() + 10000
  local look
  local rests = 0

  repeat
    Sleep(100)
    look = select(2, cameraRTS.GetPosLookAt())
    local resting = not CameraTransitionThread and not cameraRTS.IsMoving()
    local there = CurrentMap == map and look:Dist2D(place) < 5000 and (SelectedObj or nil) == object
    rests = resting and there and not GetLoadingScreenDialog() and rests + 1 or 0
  until rests == 2 or RealTime() > deadline

  return look
end

local function MapOf(name)
  return _G[table.find_value(PROJECTS, 1, name).map or "MainMap"]
end

-- Clicks a notification with its hover list open, as under the pointer ("mouse") or the focus
-- ("gamepad"), or picks an entry in the list, how being its row. Expects the named project in view
-- and nothing selected, on Project Complete, or given the building built at its place, that one in
-- view and selected, on Construction Complete.
local function Turn(case, how, name, bld)
  local id = bld and M.NOTIFICATION or M.PROJECT_NOTIFICATION
  local place, map = bld and bld:GetPos() or places[name], MapOf(name)
  local win = Window(id)

  Expect(win, case .. ": no notification on screen")
  if not win then
    return
  end

  if how == "gamepad" then
    win:SetFocus(true)
    win:OnShortcut("ButtonA", "gamepad")
  else
    win:CreateRolloverPopup()
    if how == "mouse" then
      win:OnMouseButtonDown(nil, "L")
    else
      win:SelectItem(FindNotification(id):GetItems()[how], how)
    end
  end

  local look = LookOn(place, map, bld)

  Expect(CurrentMap == map, case .. ": shows another map")
  Expect(
    look:Dist2D(place) < 5000,
    case .. ": shows " .. tostring(look) .. ", want " .. tostring(place)
  )
  Expect((SelectedObj or nil) == bld, case .. ": selects " .. tostring(SelectedObj))
end

-- Construction Complete over two maps, the latest underground.
local function TurnBuildings()
  local built = {}

  local function Build(name)
    local site = PlaceConstructionSite(MapOf(name).City, "MoistureVaporator", places[name], 0)

    built[name] = site:Complete(true)
  end

  local function TurnTo(case, how, name)
    Turn("Construction Complete, " .. case, how, name, built[name])
  end

  RemoveNotification(M.NOTIFICATION)
  for _, name in ipairs { "flatten", "ramp", "under" } do
    Build(name)
  end
  Sleep(200)
  for _, name in ipairs { "flatten", "ramp", "under" } do
    AddObjectToNotification(built[name], nil, M.NOTIFICATION)
  end
  Sleep(200)

  TurnTo("latest", "mouse", "under")
  TurnTo("second", "mouse", "ramp")

  -- The pointer comes back on it, drawn anew by the change of map, and leaves: its list closes
  -- 100 ms later, unless the click before keeps it open.
  local win = Window(M.NOTIFICATION)
  if win then
    win:CreateRolloverPopup()
    win:ScheduleClosePopupCheck()
    Sleep(300)
  end
  TurnTo("third, after leaving it", "mouse", "flatten")

  TurnTo("round again", "mouse", "under")
  TurnTo("second, gamepad", "gamepad", "ramp")
  TurnTo("latest, picked", 1, "under")
  TurnTo("third, after a pick", "mouse", "flatten")

  -- The latest again, though the last click changed the map.
  Build("clear")
  AddObjectToNotification(built.clear, nil, M.NOTIFICATION)
  Sleep(200)
  TurnTo("one more completed", "mouse", "clear")

  SelectObj(false)
  ChangeCurrentMapSlot(state.home, false)
  RemoveNotification(M.NOTIFICATION)
  for _, bld in pairs(built) do
    DoneObject(bld)
  end
end

-- Runs fn while the game knows nothing of the map's city, as once an asteroid's map is removed, for
-- longer than the notification waits between two checks.
local function WithoutCity(map, fn)
  local city = map.City

  HandleToObject[city.handle] = nil
  Sleep(2500)
  local ok, err = pcall(fn)
  HandleToObject[city.handle] = city

  if not ok then
    error(err, 0)
  end
end

-- Runs fn on the project's Notify button and section, its section open.
local function OnNotify(name, fn)
  local window = WhenBuiltPanel.Open(sites[name])
  local button = WhenBuiltPanel.Control(window, "notify")
  local result

  Expect(button, name .. ": no Notify button")
  if button then
    result = fn(button, window)
  end

  window:delete()
  return result
end

local function Click(name, how)
  OnNotify(name, function(button)
    WhenBuiltPanel.Click(button, how)
  end)
end

-- The names of the projects whose Notify is on.
local function On()
  local on = {}

  for name, site in sorted_pairs(sites) do
    if IsValid(site) and M.Get(site, "notify") then
      on[#on + 1] = name
    end
  end

  return table.concat(on, " ")
end

if state.run == 2 then
  state.run = 3

  for name, site in sorted_pairs(sites) do
    OnNotify(name, function(button, window)
      local keys = {}
      for _, control in ipairs(WhenBuiltPanel.Controls(window)) do
        keys[#keys + 1] = control.WhenBuiltSetting
      end
      keys = table.concat(keys, " ")

      local title = WhenBuiltPanel.Plain(button:GetRolloverTitle(), site)
      local text = WhenBuiltPanel.Plain(button:GetRolloverText(), site)
      local header = window[1]

      Expect(keys == "notify", name .. ": the section shows " .. keys)
      Expect(title == "Notify When Done", name .. ": the button is titled " .. title)
      Expect(
        text:find(
          "Show a notification when the project completes. Click it to view the area.",
          1,
          true
        ) and text:find("OFF", 1, true),
        name .. ": the button says " .. text
      )
      Expect(
        WhenBuiltPanel.Plain(header:GetTitle(), site) == "When Built"
          and header:GetRolloverText() == "",
        name .. ": the header has a rollover, or another title"
      )
    end)
  end
  Expect(On() == "", "on at first: " .. On())

  Click("flatten")
  Expect(On() == "flatten", "a click turned on: " .. On())
  Click("flatten2", { ctrl = true })
  Expect(On() == "canceled flatten flatten2 silent", "a Ctrl+click turned on: " .. On())
  Click("clear", { ctrl = true })
  Expect(On() == "canceled clear flatten flatten2 silent", "Ctrl+click on Clear: " .. On())

  Click("red", { button = "A" })
  Expect(On() == "canceled clear flatten flatten2 red silent", "A turned on: " .. On())
  Click("clear", { button = "Y" })
  Expect(On() == "canceled flatten flatten2 red silent", "Y turned off: " .. On())

  -- On: every project but silent and dark.
  for _, name in ipairs { "ramp", "clear", "under", "under2", "silent" } do
    Click(name)
  end
  if sites.blast then
    Click("blast")
  end

  local built = FindNotification(M.NOTIFICATION)
  local before = built and #built.objects or 0

  RemoveNotification(Projects())
  sites.canceled:Cancel()
  sites.silent:Complete(true)
  sites.dark:Complete(true)
  Expect(not Projects(), "a project canceled, or with Notify off, notified: " .. Listed())

  sites.flatten:Complete(true)
  Sleep(200)
  Expect(Listed() == Want("flatten"), "one completed, it lists " .. Listed())
  Expect(Count() == "", "one completed, it counts " .. tostring(Count()))

  sites.flatten:Complete(true) -- As a player clicking Quick build again.
  for _, name in ipairs { "flatten2", "ramp", "clear", "red", "under" } do
    sites[name]:Complete(true)
  end
  Sleep(200)
  Expect(
    Listed() == Want("flatten", "flatten2", "ramp", "clear", "red", "under"),
    "all completed, it lists " .. Listed()
  )
  Expect(Count() == "6", "all completed, it counts " .. tostring(Count()))

  local win, notification = Window(), Projects()
  if not win then
    return Result("projects: no notification on screen")
  end

  Expect(
    TTranslate(notification:GetNotificationTitle(), notification) == "Project Complete",
    "it has another title"
  )
  Expect(notification.Expiration == 60000 and not notification.GameTime, "it stays another time")
  Expect(
    notification.FxAction == NotificationPresets[M.NOTIFICATION].FxAction,
    "it has not Construction Complete's sound"
  )

  built = FindNotification(M.NOTIFICATION)
  Expect((built and #built.objects or 0) == before, "Construction Complete lists a project")

  -- The latest first: underground, then the surface's, then round to it again.
  SelectObj(false)
  for _, name in ipairs { "under", "red", "clear", "ramp", "flatten2", "flatten", "under" } do
    Turn(name, "mouse", name)
  end
  for _, name in ipairs { "red", "clear" } do
    Turn(name .. ", gamepad", "gamepad", name)
  end
  Turn("flatten, picked", 6, "flatten")
  Turn("ramp, after a pick", "mouse", "ramp")
  Turn("under, picked", 1, "under")
  Turn("flatten2, after a pick", "mouse", "flatten2")
  ChangeCurrentMapSlot(state.home, false)
  Expect(Projects() == notification, "a click closed it")

  WithoutCity(UndergroundMap, function()
    Expect(
      Listed() == Want("flatten", "flatten2", "ramp", "clear", "red"),
      "with the underground gone, it lists " .. Listed()
    )
  end)

  win = Window()
  Expect(win, "it expired, its clicks too slow, before the right click")
  if win then
    win:OnMouseButtonDown(nil, "R")
    Expect(not Projects(), "a right click leaves it")
  end

  TurnBuildings()

  sites.under2:Complete(true)
  Expect(Listed() == Want("under2"), "one completed anew, it lists " .. Listed())
  WithoutCity(UndergroundMap, function()
    Expect(not Projects(), "with its one map gone, it lists " .. Listed())
  end)

  return Result("projects: set, completed and viewed")
end

rawset(_G, "WhenBuiltProjects", nil)

local blast = sites.blast
if not blast then
  return Result("projects: no Blast Mining without its DLC")
end

-- Complete fires a blast, the project then starting again a level down until it cannot.
local blasts, deadline = 0, RealTime() + 60000
SetGameSpeed(4)
while IsValid(blast) and RealTime() < deadline do
  if blast.state == "setup" or blast.state == "ready" then
    Expect(not Projects(), "after " .. blasts .. " blasts, it lists " .. Listed())
    blasts = blasts + 1
    blast:Complete(true)
  end
  Sleep(50)
end
SetGameSpeed("pause")

Expect(not IsValid(blast), "the Blast Mining project did not end in a minute")
Expect(blasts > 1, "the Blast Mining project ended at its first blast")
Expect(Listed() == Want("blast"), "Blast Mining ended, it lists " .. Listed())
RemoveNotification(Projects())

return Result("projects: Blast Mining, ended after " .. blasts .. " blasts")
