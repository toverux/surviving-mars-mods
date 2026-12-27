-- Scene helpers for a check that runs game time (the smr-play skill), in the global SmrPlay.
-- Run once per game session, and again after a restart; a re-run keeps the objects it tracks.
-- Watch's lines start "SMRPLAY " in the game log, which tools/game.sh watch streams.

local P = rawget(_G, "SmrPlay") or { objects = {} }
rawset(_G, "SmrPlay", P)

local TAG = "SMRPLAY "

local function Log(line)
  print(TAG .. line)
  FlushLogFile()
end

-- Runs fn(obj) once obj's GameInit is done; game time must be running.
local function AfterInit(obj, fn)
  CreateGameTimeThread(function()
    while IsValid(obj) and GameInitThreads[obj] do
      Sleep(1)
    end

    if IsValid(obj) then
      fn(obj)
    end
  end)
end

-- Whether the developer menu's search box can take the keyboard focus. It does on a click or a "~",
-- and when the focused window closes, if it is the last visible window that had the focus
-- (XDesktop:NextFocusCandidate): a check that reads the focus, or sends a press to it, then fails.
local function SetSearchFocus(allowed)
  local box = XShortcutsTarget and XShortcutsTarget.idMenubarSearchbox
  local edit = box and box.idEdit
  if not edit then
    return
  end

  edit:SetFocus(false)
  edit.SetFocus = not allowed and empty_func or nil
end

-- Whether the desktop stays active with the game's window in the background. The window losing the
-- system's focus takes the focused control's effects away, and presses sent after it miss: a check
-- that reads the focus then fails. P.background is whether the window is there while held.
local function HoldActive(held)
  local desktop = terminal.desktop
  desktop.OnSystemActivate, desktop.OnSystemInactivate = nil, nil

  if held then
    P.background = P.background or desktop.inactive
    desktop:OnSystemActivate()

    desktop.OnSystemActivate = function()
      P.background = false
    end
    desktop.OnSystemInactivate = function()
      P.background = true
    end
    return
  end

  if P.background then
    desktop:OnSystemInactivate()
  end
  P.background = nil
end

local MODIFIERS = { [const.vkControl] = true, [const.vkShift] = true, [const.vkAlt] = true }

-- Whether Ctrl, Shift, and Alt read as up whatever the keyboard says. The game reads them even
-- with its window in the background, so one held for another window changes what a check's click
-- does: a Ctrl+click goes round a notification's entries backwards. P.pressed is the game's own
-- read while held.
local function HoldModifiers(held)
  local pressed = P.pressed or terminal.IsKeyPressed

  terminal.IsKeyPressed = not held and pressed
    or function(vk)
      return not MODIFIERS[vk] and pressed(vk)
    end
  P.pressed = held and pressed or nil
end

local BAR_WIDTH, BAR_HEIGHT = 480, 8
-- Steep, for no rock wall to stand between the camera and the ground of an underground.
local VIEW_BACK, VIEW_UP = 60 * guim, 170 * guim

function P.HideProgress()
  if P.progress and P.progress.window_state ~= "destroying" then
    P.progress:delete()
  end
  P.progress = nil
end

-- A label and a bar over the game, for whoever watches a long run: the step it is at, done of
-- total. It yields until they are drawn, since the step that follows can hold the game on that
-- frame.
function P.Progress(text, done, total)
  P.HideProgress()

  P.progress = XWindow:new({
    HAlign = "center",
    VAlign = "top",
    Margins = box(0, 120, 0, 0),
    Padding = box(12, 8, 12, 10),
    LayoutMethod = "VList",
    LayoutVSpacing = 6,
    Background = RGBA(0, 0, 0, 200),
    ZOrder = 1000000,
    HandleMouse = false,
  }, terminal.desktop)

  local label = XText:new({ TextStyle = "OnScreenHintText", HandleMouse = false }, P.progress)
  label:SetText(string.format("%d/%d  %s", done, total, text))

  local bar = XWindow:new({
    MinWidth = BAR_WIDTH,
    MaxWidth = BAR_WIDTH,
    MinHeight = BAR_HEIGHT,
    MaxHeight = BAR_HEIGHT,
    Background = RGBA(255, 255, 255, 60),
  }, P.progress)
  local width = BAR_WIDTH * Clamp(done, 0, total) // Max(total, 1)

  XWindow:new({
    HAlign = "left",
    MinWidth = width,
    MaxWidth = width,
    Background = RGB(90, 200, 255),
  }, bar)

  P.progress:Open()
  WaitNextFrame(2)
end

-- Puts the view on a city's map, from far over pos, for whoever watches: out of the planetary view,
-- which generating an asteroid opens, and with the underground lit, as CheatRevealDarkness lights
-- it.
function P.View(city, pos)
  ClosePlanetaryView()
  ChangeCurrentMapSlot(city:GetMapSlot(), false)

  if CurrentMap == UndergroundMap then
    SetLightmodel(CurrentMap, 1, LightmodelPresets.LevelDesign, 0)
    UpdateRevealDarkness(CurrentMap, true)
  end

  local look = pos:SetTerrainZ(CurrentMap)
  cameraRTS.SetCamera(look + point(0, -VIEW_BACK, VIEW_UP), look, 0)
end

-- The main map's disaster schedulers, each to the global set while its disaster runs, if any.
local DISASTERS = {
  ColdWave = "g_ColdWave",
  DustDevils = false,
  DustStorm = "g_DustStorm",
  Meteors = false,
  MeteorStorm = "g_MeteorStorm",
}

-- Has the disaster schedulers follow the NoDisasters rule, which the game reads only as it creates
-- them (pinned by dev/checks/disasters.ts). One whose disaster runs is left to end it, and one that
-- came due under the rule strikes once time runs after it.
local function ApplyDisasterRule()
  for name, active in pairs(DISASTERS) do
    if not (active and rawget(_G, active)) then
      ObjRepeatRestart(MainMap, name)
    end
  end

  ObjRepeatRestart(UndergroundMap, "UndergroundMarsquake")
  -- The magnetic field's marsquakes, which belong to no map.
  PeriodicRepeatUpdateThreads()

  -- Each dust devil marker has its own thread; the message starts those the rule allows.
  MainMap:MapForEach(true, "PrefabFeatureMarker", function(marker)
    if marker.FeatureType == "Dust Devils" then
      DeleteThread(marker.thread)
      marker.thread = false
    end
  end)
  Msg("DisasterSettingsApplied", MainMap)
end

-- Game time runs at speed (default 4, or "pause") with nothing to stop or disturb it: popups and
-- story events take their first choice without pausing, as under the game's own tests
-- (config.NoUserInteraction), no disaster starts (the NoDisasters game rule), the developer menu's
-- search box takes no focus, the game keeps its own with its window in the background, and no key
-- held on the keyboard modifies a click. End undoes all five, and takes Progress's label away,
-- before a save: a popup answered this way can leave the game unable to save.
function P.Begin(speed)
  table.change(config, "SmrPlay", { NoUserInteraction = true })
  Game.game_rules = Game.game_rules or {}
  table.change(Game.game_rules, "SmrPlay", { NoDisasters = true })
  ApplyDisasterRule()
  SetSearchFocus(false)
  HoldActive(true)
  HoldModifiers(true)

  SetGameSpeed(speed or 4)
end

function P.End()
  table.restore(config, "SmrPlay", true)
  table.restore(Game.game_rules, "SmrPlay", true)
  ApplyDisasterRule()
  SetSearchFocus(true)
  HoldActive(false)
  HoldModifiers(false)
  SetGameSpeed("pause")
  P.HideProgress()
end

local function Track(obj)
  P.objects[#P.objects + 1] = obj
  return obj
end

local function NewSite(class, pos, params)
  local site = PlaceConstructionSite(UICity, class, pos, 0)
  if params then
    site.copy_params = params
  end

  return site
end

-- A construction site left unbuilt; params become its copy_params. An instant_build template
-- (depots, dumps) completes on placement: it is refused. Clear deletes the building it completes
-- into too: ConstructionSite:Complete calls the site's on_complete_functor with the building, then
-- deletes the site (read in the game's source).
function P.Site(class, pos, params)
  assert(not BuildingTemplates[class].instant_build, class .. " is instant_build")

  local site = Track(NewSite(class, pos, params))
  local prior = site.on_complete_functor
  site.on_complete_functor = function(site, bld)
    Track(bld)
    if prior then
      prior(site, bld)
    end
  end

  return site
end

-- A building completed at once from a site, as the player's would complete.
function P.Build(class, pos, params)
  return Track(NewSite(class, pos, params):Complete(true))
end

-- A drone hub that works unpowered, with drones that never run out of battery.
function P.Hub(pos, drones)
  local hub = P.Build("DroneHub", pos)
  hub:SetBase("electricity_consumption", 0)
  hub.ProvidesRemoteBatteryCharging = return_true

  AfterInit(hub, function()
    hub:UpdateWorking()
    for _ = 1, drones or 4 do
      hub:SpawnDrone()
    end
  end)

  return hub
end

-- A universal depot full of every resource.
function P.Depot(pos)
  local depot = P.Build("UniversalStorageDepot", pos)
  AfterInit(depot, function()
    depot:CheatFill()
  end)

  return depot
end

local function PausedBy()
  local reasons = {}
  for reason in pairs(PauseReasons) do
    reasons[#reasons + 1] = type(reason) == "table" and (reason.class or "object")
      or tostring(reason)
  end

  return table.concat(reasons, " ")
end

-- Logs probe()'s line each time it changes, with the game time, and each pause and resume with its
-- reasons, until probe returns true as its second result ("end done"), probe fails ("end failed"),
-- or timeout ms of real time pass ("end timeout"). It also logs "alive" every 30 s, for game.sh
-- watch to tell a quiet watch from a game gone.
function P.Watch(probe, timeout)
  if P.watch then
    DeleteThread(P.watch)
  end

  P.watch = CreateRealTimeThread(function()
    local deadline, beat, last, paused = RealTime() + (timeout or 180000), 0
    while RealTime() < deadline do
      if RealTime() >= beat then
        beat = RealTime() + 30000
        Log("alive")
      end

      local now = not not IsPaused()
      if now ~= paused then
        paused = now
        Log(now and "paused: " .. PausedBy() or "running")
      end

      local ok, line, done = pcall(probe)
      if not ok then
        return Log("end failed: " .. tostring(line))
      end

      if line ~= last then
        last = line
        Log(string.format("t=%d %s", GameTime(), tostring(line)))
      end

      if done then
        return Log("end done")
      end

      Sleep(1000)
    end

    Log("end timeout")
  end)
end

-- The mod log's lines holding text after line first, by default among the last 30.
function P.Logged(text, first)
  local count = 0

  for i = (first or math.max(0, #ModMessageLog - 30)) + 1, #ModMessageLog do
    count = count + (ModMessageLog[i]:find(text, 1, true) and 1 or 0)
  end

  return count
end

-- A class method removed, its own and the one its parents give it, as a game update could: a
-- function that hides it, and returns the one that puts it back. The game copies some methods into
-- each class under the one defining them, which keep theirs.
function P.Without(class, method)
  return function()
    local own, meta = rawget(class, method), getmetatable(class)
    local hidden = table.copy(meta)

    hidden.__index = function(_, key)
      if meta and key ~= method then
        return meta.__index[key]
      end
    end
    rawset(class, method, nil)
    setmetatable(class, hidden)

    return function()
      setmetatable(class, meta)
      rawset(class, method, own)
    end
  end
end

-- Deletes every object the helpers placed, a hub's drones first.
function P.Clear()
  for _, obj in ipairs(P.objects) do
    if IsValid(obj) then
      for i = #(obj.drones or empty_table), 1, -1 do
        DoneObject(obj.drones[i])
      end
      DoneObject(obj)
    end
  end

  P.objects = {}
end

return "SmrPlay ready"
