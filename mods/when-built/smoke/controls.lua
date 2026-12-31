-- The lookup every other step finds a setting's control by, whatever its form on the panel, run
-- first by sequence.sh: the global WhenBuiltPanel. The mod marks each window it adds for a setting
-- with the setting's key (WhenBuiltSetting), and with which of the setting's controls it is where
-- it has several (WhenBuiltItem: a resource or its group, an upgrade, a shift, a slot, the uplink's
-- "target" beside its Link button). An upgrade's bell sits inside its row, found by Panel.Bell. It
-- holds what else several steps need: the upgrade rows and the mod option that hides some, a
-- notification's window, a wait on the camera, a landscaping or Blast Mining project marked, and a
-- line of cables or pipes placed.

local Panel = {}

-- The table the site's settings are read from, a fresh copy for a case to write in place.
function Panel.Params(site)
  WhenBuilt.Edit(site, empty_func)

  return WhenBuilt.Stored(site)
end

-- The site's When Built section, built off screen: the caller deletes it.
function Panel.Open(site)
  local window = XWindow:new({}, terminal.desktop)

  sectionConstructionSite.WhenBuiltAddSections(window, site)
  window:Open() -- As a panel's sections are, some of the game's controls drawing only then.
  return window
end

-- The text as a player reads it on obj, its tags left out.
function Panel.Plain(text, obj)
  return (TTranslate(text or "", obj):gsub("<[^>]*>", ""))
end

-- The count of traits set that the site's Filter by Traits button tells, as text, or nil.
function Panel.TraitsSet(button)
  return Panel.Plain(button:GetRolloverText(), button.context):match("Traits set:%s*(%d+)$")
end

-- The button naming the target in the site's Uplink section, or nil.
function Panel.UplinkPill(window)
  local section = Panel.Control(window, "uplink_handle", "target")

  return section and GetFirstChildOfKind(section, "XTextButton", true)
end

-- The settings' controls in window (an Open one, or a site's infopanel), in the panel's order. The
-- Work Shifts title over the shift rows, which the mod marks WhenBuiltTitle, is none of them, nor
-- are the Set as Default button (Panel.DefaultButton) and the row of Build After
-- (Panel.BuildAfterRow).
local NO_SETTING = { default = true, build_after = true }

function Panel.Controls(window)
  local controls = {}

  local function walk(win)
    local key = rawget(win, "WhenBuiltSetting")

    if key and not NO_SETTING[key] and not rawget(win, "WhenBuiltTitle") then
      controls[#controls + 1] = win
    end
    for _, child in ipairs(win) do
      walk(child)
    end
  end
  walk(window)

  return controls
end

-- The Work Shifts titles in window, a game's panel or the mod's section, each with the window under
-- it: { title, row }. A panel that shows the title has one.
function Panel.ShiftsTitles(window)
  local titles = {}

  local function walk(win)
    for i, child in ipairs(win) do
      if
        IsKindOf(child, "InfopanelSection") and TGetID(child:GetRolloverTitle()) == 840230680628
      then
        titles[#titles + 1] = { title = child, row = win[i + 1] }
      end
      walk(child)
    end
  end
  walk(window)

  return titles
end

local function Marked(window, key)
  if rawget(window, "WhenBuiltSetting") == key then
    return window
  end

  for _, child in ipairs(window) do
    local marked = Marked(child, key)
    if marked then
      return marked
    end
  end
end

-- The Set as Default button in window, or nil.
function Panel.DefaultButton(window)
  return Marked(window, "default")
end

-- The row of Build After in window, or nil.
function Panel.BuildAfterRow(window)
  return Marked(window, "build_after")
end

-- The setting's control in window, or nil: the one for item, or its first.
function Panel.Control(window, key, item)
  for _, win in ipairs(Panel.Controls(window)) do
    local of_item = item == nil or rawget(win, "WhenBuiltItem") == item

    if win.WhenBuiltSetting == key and of_item then
      return win
    end
  end
end

-- A finished building's upgrade section, built off screen: the caller deletes it.
function Panel.OpenUpgrades(bld)
  local window = XWindow:new({}, terminal.desktop)

  sectionUpgrades:new(nil, window, bld)
  window:Open()
  return window
end

-- The bell on the row of an upgrade in window, a site's or a finished building's, or nil. The mod
-- marks it with the upgrade's id (WhenBuiltBell).
function Panel.Bell(window, id)
  if rawget(window, "WhenBuiltBell") == id then
    return window
  end

  for _, child in ipairs(window) do
    local bell = Panel.Bell(child, id)
    if bell then
      return bell
    end
  end
end

-- obj's upgrade rows, a site's or a finished building's, built off screen: the caller deletes the
-- window.
function Panel.OpenUpgradeRows(obj)
  return IsKindOf(obj, "ConstructionSite") and Panel.Open(obj) or Panel.OpenUpgrades(obj)
end

-- The upgrade rows on obj's panel, window, top to bottom, the mod's and the game's:
-- { id, row, locked }. The mod marks the row of an upgrade the colony has not unlocked with its id
-- (WhenBuiltLocked), and the game's own rows run ProcessUpgrade on a click.
function Panel.UpgradeRows(window, obj)
  local rows = {}

  local function walk(win)
    local locked = rawget(win, "WhenBuiltLocked")
    local id = locked

    if not id and rawget(win, "WhenBuiltSetting") == "queued_upgrades" then
      id = rawget(win, "WhenBuiltItem")
    elseif not id and rawget(win, "ProcessUpgrade") then
      id = obj:GetUpgradeID(win.context.i)
    end

    if id then
      rows[#rows + 1] = { id = id, row = win, locked = locked ~= nil }
      return
    end
    for _, child in ipairs(win) do
      walk(child)
    end
  end
  walk(window)

  return rows
end

-- The row of an upgrade on obj's panel, window, or nil.
function Panel.UpgradeRow(window, obj, id)
  local found = table.find_value(Panel.UpgradeRows(window, obj), "id", id)

  return found and found.row
end

-- Sets an option of the mod, as its dialog does before it applies it.
function Panel.SetOption(name, value)
  local mod = table.find_value(ModsLoaded, "id", "WhenBuilt")

  mod.options:SetProperty(name, value)
end

-- Sets the option Locked Upgrades, to a label of its.
function Panel.SetLevel(label)
  Panel.SetOption("LockedUpgrades", label)
end

-- Clicks the site's Set as Default button, keeping nothing for the player's next games.
function Panel.SetAsDefault(site)
  local window = Panel.Open(site)

  Panel.SetOption("KeepDefaults", false)
  local ok, err = pcall(Panel.Click, Panel.DefaultButton(window))
  Panel.SetOption("KeepDefaults", true)

  window:delete()
  if not ok then
    error(err, 0)
  end
end

-- Waits until done() holds, for five seconds of real time at most, or limit ms.
function Panel.WaitFor(done, limit)
  local deadline = RealTime() + (limit or 5000)

  while not done() and RealTime() < deadline do
    Sleep(50)
  end
end

-- The window of a notification on screen, which the player clicks, or nil.
function Panel.NotificationWindow(id)
  local notification = FindNotification(id)

  for _, win in ipairs(notification and GetGameNotificationsDlg() or empty_table) do
    if ResolvePropObj(win.context, "NotificationPreset") == notification then
      return win
    end
  end
end

-- What a notification lists, latest first, as the player reads it.
function Panel.Listed(id)
  local notification = FindNotification(id)
  local listed = {}

  for i, item in ipairs(notification and notification:GetItems() or empty_table) do
    listed[i] = TTranslate(item.ItemText, item)
  end

  return table.concat(listed, ", ")
end

-- Where the camera looks once it rests on the place on its map with the object selected, or nothing
-- where object is nil, or else after ten seconds. A view on another map starts once its loading
-- screen closes, however long it takes. That map may already show the place, from the last time
-- there, before the game selects the object.
function Panel.LookOn(place, map, object)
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

-- The first of the shift settings' controls in window, or nil.
function Panel.FirstShift(window)
  return Panel.Control(window, "overtime") or Panel.Control(window, "closed_shifts")
end

-- Clicks win, a setting's control, as a player clicks its window: a strip button's press, or a
-- row's activation. how says what is held or pressed: ctrl, shift, right (the right button), or the
-- gamepad's button ("A", "X", "Y" or "RB").
function Panel.Click(win, how)
  how = how or empty_table

  local gamepad = how.button ~= nil

  -- IsMassUIModifierPressed reads Ctrl through terminal.IsKeyPressed.
  local pressed = terminal.IsKeyPressed
  terminal.IsKeyPressed = function(vk)
    -- Not the real keys, which a keystroke elsewhere on the machine can hold.
    if vk == const.vkControl then
      return how.ctrl
    end
    if vk == const.vkShift then
      return how.shift
    end

    return pressed(vk)
  end

  local ok, err = pcall(function()
    if how.button == "X" then
      win:OnShortcut("ButtonX", "gamepad")
    elseif how.button == "RB" then
      win:OnShortcut("RightShoulder", "gamepad")
    elseif IsKindOf(win, "XButton") then
      if how.button == "Y" then
        win:OnShortcut("ButtonY", "gamepad")
      else
        win:Press(how.right, false, gamepad)
      end
    elseif how.right or how.button == "Y" then
      win:OnAltActivate(win.context, gamepad)
    else
      win:OnActivate(win.context, gamepad)
    end
  end)

  terminal.IsKeyPressed = pressed
  if not ok then
    error(err, 0)
  end
end

-- The points of the map in view a project of the tool may go: at the rocks for a Clear one, which
-- completes by itself at once with nothing to clear, else on a grid.
local function Spots(tool)
  local spots = {}

  if tool == "LandscapeClearWasteRock" then
    CurrentMap:MapForEach("map", "WasteRockObstructor", function(rock)
      spots[#spots + 1] = rock:GetPos():SetInvalidZ()
    end)
  else
    for y = 240000, 520000, 40000 do
      for x = 100000, 520000, 60000 do
        spots[#spots + 1] = point(x, y)
      end
    end
  end

  return spots
end

-- Marks a project of the tool on the first ground of the map in view that takes it, away from the
-- places taken, which it joins, as the game's own tool does: a landscaping site placed like a
-- building raises errors of the game's own. Returns its site, or nil where no ground takes it.
function Panel.MarkProject(tool, radius, taken)
  local controller = GetConstructionController(BuildingTemplates[tool].construction_mode)

  for _, pt in ipairs(Spots(tool)) do
    local free = not table.findfirst(taken, function(_, place)
      return pt:Dist2D(place) < 60000
    end)

    if free then
      controller:Activate(tool)
      controller.brush_radius = Max(controller.brush_radius_min, (radius or 15) * guim)
      controller:UpdateCursor(pt)

      local marked = controller:BeginStroke()
      if marked and not controller.paint_stroke then
        controller:UpdateCursor(pt + point(50000, 0)) -- A ramp's other end.
      end
      marked = marked and controller:EndStroke()

      local landscape = CurrentMap.Landscapes[LandscapeMark]
      controller:Deactivate(nil, not marked and "cancel" or nil)

      if marked and landscape.site then
        taken[#taken + 1] = pt
        return landscape.site
      end
    end
  end
end

-- Places a line of three cables or pipes (place, the game's own function), as their sites where
-- unbuilt, on the next stretch of flat, clear ground of a scan of the map, spot holding where the
-- scan is. Returns the line's first hex, or nothing with no ground left.
function Panel.PlaceLine(place, spot, unbuilt)
  while spot.y <= 340000 do
    local q, r = WorldToHex(point(spot.x, spot.y))

    spot.x = spot.x + 20000
    if spot.x > 460000 then
      spot.x, spot.y = 120000, spot.y + 10000
    end

    local _, tried = place(UICity, q, r, 0, 2, true, false)
    local clear = true

    for step = 0, 2 do
      local cell = tried.data[step]
      clear = clear
        and cell.status == SupplyGridElementHexStatus.clear
        and not cell.bld
        and not cell.cable
        and not cell.pipe
        and #cell.rocks + #cell.stockpiles == 0
    end

    if clear then
      place(UICity, q, r, 0, 2, false, unbuilt or false)
      return q, r
    end
  end
end

rawset(_G, "WhenBuiltPanel", Panel)

return "controls: ready"
