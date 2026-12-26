-- The bell on an upgrade's row, Notify When Upgraded, run four times (tools/game.sh smoke).
--   1  places the sites, which join their building's label in their GameInit.
--   2  on a site: with its upgrade off the bell is disabled, says so, and does nothing. With it on,
--      a click asks, the row's own setting untouched, and a second one no longer asks. A Ctrl+click
--      and the gamepad's Y reach the sites of the building with the upgrade on, and no other.
--      Turning the upgrade off takes its bell with it. A copy of the site keeps its bells.
--      Completes the sites, one with an upgrade that is free and instant.
--   3  on the finished building: it carries what its site asked for, and its rows show it, a copy
--      of it asking for nothing. The bell of an upgrade not started is disabled, one under
--      construction asks by a click, and by a Ctrl+click on every finished building constructing
--      it, not on a site. An upgrade canceled and started again still asks. A built upgrade's row
--      is the game's, with no bell. Upgrade Complete lists each upgrade asked for once it
--      completes, by its building's name and its own, two of one building apart, and none other.
--   4  a click on it shows and selects each building in turn. One demolished is dropped, and the
--      notification with the last.

local M = WhenBuilt
local Panel = WhenBuiltPanel

local AI = "MachinePartsFactory_FactoryAI"
local AUTOMATION = "MachinePartsFactory_Automation"
local AMPLIFY = "MachinePartsFactory_Amplify"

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

local function Place(x)
  return PlaceConstructionSite(UICity, "MachinePartsFactory", point(x, 470000), 0)
end

-- The ids in a set, in order.
local function Ids(set)
  return table.concat(table.keys(set or empty_table, true), " ")
end

local function Want(...)
  local ids = { ... }
  table.sort(ids)

  return table.concat(ids, " ")
end

-- What a site or a finished building asks for.
local function Asked(obj)
  return Ids(
    IsKindOf(obj, "ConstructionSite") and M.Get(obj, "notify_upgrades") or obj.notify_upgrades
  )
end

-- Runs fn on the bell of an upgrade, on obj's panel, and on its row.
local function OnBell(obj, id, fn)
  local site = IsKindOf(obj, "ConstructionSite")
  local window = site and Panel.Open(obj) or Panel.OpenUpgrades(obj)
  local bell = Panel.Bell(window, id)

  Expect(bell, id .. ": no bell")
  if bell then
    fn(bell, bell.parent)
  end
  window:delete()
end

local function Click(obj, id, how)
  OnBell(obj, id, function(bell)
    Panel.Click(bell, how)
  end)
end

local function ClickRow(site, id)
  OnBell(site, id, function(_, row)
    Panel.Click(row)
  end)
end

-- Expects a bell disabled, or on or off ("disabled", "ON", "OFF"), and its texts to say so.
local function ExpectBell(case, obj, id, state)
  OnBell(obj, id, function(bell)
    local text = Panel.Plain(bell:GetRolloverText(), obj)
    local hint = Panel.Plain(bell:GetRolloverHint(), obj)
    local pad = Panel.Plain(bell:GetRolloverHintGamepad(), obj)
    local disabled = state == "disabled"
    local site = IsKindOf(obj, "ConstructionSite")
    local first = site and "Turn on the upgrade first." or "Start the upgrade first."
    local all = site and "Set for all Machine Parts Factory sites"
      or "Set for all Machine Parts Factories"

    Expect(bell:GetVisible() and bell.enabled == not disabled, case .. ": not " .. state)
    Expect(
      Panel.Plain(bell:GetRolloverTitle(), obj) == "Notify When Upgraded",
      case .. ": it has another title"
    )
    Expect(text:find(disabled and first or state, 1, true), case .. ": it says " .. text)
    if disabled then
      Expect(hint == "" and pad == "", case .. ": it hints " .. hint .. pad)
    else
      Expect(
        hint:find("Toggle", 1, true) and hint:find(all, 1, true) and pad:find(all, 1, true),
        case .. ": it hints " .. hint .. " / " .. pad
      )
    end
  end)
end

local state = rawget(_G, "WhenBuiltUpgrades")

if not state then
  for _, id in ipairs { AI, AUTOMATION, AMPLIFY } do
    UIColony:UnlockUpgrade(id)
  end

  rawset(_G, "WhenBuiltUpgrades", {
    run = 2,
    a = Place(100000),
    b = Place(145000),
    site = Place(190000),
    instant = Place(235000),
  })

  return Result("upgrades: placed")
end

local a, b, instant = state.a, state.b, state.instant

if state.run == 2 then
  state.run = 3

  local off = state.site

  ExpectBell("upgrade off", a, AI, "disabled")
  Click(a, AI)
  Expect(Asked(a) == "", "a disabled bell asked for " .. Asked(a))

  ClickRow(a, AI)
  ClickRow(b, AI)
  ExpectBell("upgrade on", a, AI, "OFF")
  Click(a, AI)
  Expect(Asked(a) == AI and Asked(b) == "", "a click asked for " .. Asked(a) .. "/" .. Asked(b))
  Expect(Ids(M.Get(a, "queued_upgrades")) == AI, "a click on the bell changed the upgrade")
  ExpectBell("asked", a, AI, "ON")
  Click(a, AI)
  Expect(Asked(a) == "", "a second click left " .. Asked(a))

  Click(a, AI, { ctrl = true })
  Expect(Asked(a) == AI and Asked(b) == AI, "Ctrl+click did not reach both sites")
  Expect(
    Asked(off) == "" and M.Get(off, "queued_upgrades") == nil,
    "Ctrl+click reached a site with the upgrade off"
  )
  Click(a, AI, { button = "Y" })
  Expect(Asked(a) == "" and Asked(b) == "", "the gamepad's Y did not reach both sites")
  Click(a, AI, { button = "A" })
  Expect(Asked(a) == AI and Asked(b) == "", "the gamepad's A did not ask on its site alone")

  ClickRow(a, AI)
  Expect(M.Get(a, "notify_upgrades") == nil, "the upgrade off, its site asks for " .. Asked(a))
  ClickRow(a, AI)
  ExpectBell("upgrade on again", a, AI, "OFF")

  Click(a, AI)
  for _, id in ipairs { AMPLIFY, AUTOMATION } do
    ClickRow(a, id)
  end
  Click(a, AMPLIFY)
  Expect(Asked(a) == Want(AI, AMPLIFY), "two bells on, it asks for " .. Asked(a))

  local copy = a:GetCopyParams()
  Expect(Ids(copy.notify_upgrades) == Want(AI, AMPLIFY), "a copy of the site lost its bells")

  ClickRow(instant, AI)
  Click(instant, AI)

  state.a, state.b, state.instant = a:Complete(true), b:Complete(true), instant:Complete(true)

  -- An upgrade that completes as the building starts it.
  state.instant.GetUpgradeTime = function()
    return 0
  end
  state.instant.GetUpgradeCost = state.instant.GetUpgradeTime
  RemoveNotification(M.UPGRADE_NOTIFICATION)
  return Result("upgrades: asked on sites")
end

local function Notification()
  return FindNotification(M.UPGRADE_NOTIFICATION)
end

-- What Upgrade Complete lists, latest first.
local function Listed()
  local notification, listed = Notification(), {}

  for i, item in ipairs(notification and notification:GetItems() or empty_table) do
    listed[i] = TTranslate(item.ItemText, item)
  end

  return table.concat(listed, ", ")
end

if state.run == 3 then
  state.run = 4

  local factory = TTranslate(BuildingTemplates.MachinePartsFactory.display_name) .. ": "

  Expect(instant:HasUpgrade(AI), "the instant upgrade did not complete")
  Expect(Listed() == factory .. "Factory AI", "one instant upgrade, it lists " .. Listed())
  Expect(not instant.notify_upgrades, "a completed upgrade is still asked for")
  RemoveNotification(M.UPGRADE_NOTIFICATION)

  Expect(Asked(a) == Want(AI, AMPLIFY), "the finished building asks for " .. Asked(a))
  Expect(Asked(b) == "", "a building whose site asked for nothing asks for " .. Asked(b))
  Expect(a:GetCopyParams().notify_upgrades == nil, "a copy of the finished building asks")
  ExpectBell("built, asked", a, AI, "ON")
  ExpectBell("built, not asked", a, AUTOMATION, "OFF")
  ExpectBell("built, its site not asked", b, AI, "OFF")
  ExpectBell("built, not started", b, AUTOMATION, "disabled")
  Click(b, AUTOMATION)
  Expect(Asked(b) == "", "a disabled bell asked for " .. Asked(b))

  Click(a, AI)
  Expect(Asked(a) == AMPLIFY, "a click on the finished building left " .. Asked(a))
  ClickRow(state.site, AI)
  Click(a, AI, { ctrl = true })
  Expect(Asked(a) == Want(AI, AMPLIFY) and Asked(b) == AI, "Ctrl+click missed a building")
  Expect(Asked(state.site) == "" and Asked(instant) == "", "Ctrl+click reached another object")
  Expect(a:IsUpgradeBeingConstructed(AI), "a click on the bell canceled the upgrade")

  a:ConstructUpgrade(AMPLIFY)
  ExpectBell("built, canceled", a, AMPLIFY, "disabled")
  a:ConstructUpgrade(AMPLIFY)
  ExpectBell("built, started again", a, AMPLIFY, "ON")

  a:ApplyUpgrade(AUTOMATION)
  Expect(not Notification(), "an upgrade not asked for is listed: " .. Listed())
  a:ApplyUpgrade(AI)
  Expect(Listed() == factory .. "Factory AI", "one completed, it lists " .. Listed())
  OnBell(a, AI, function(bell, row)
    Expect(not bell:GetVisible(), "a built upgrade has a bell")
    Expect(row.idContent.Margins == box(2, 0, 20, 0), "a built upgrade's row is not the game's")
  end)

  b:ApplyUpgrade(AI)
  a:ApplyUpgrade(AMPLIFY)
  Expect(not a.notify_upgrades and not b.notify_upgrades, "completed, they are still asked for")

  local built = FindNotification(M.NOTIFICATION)
  Expect(
    not built or not table.find(built.objects, a),
    "Construction Complete lists a building for its upgrade"
  )

  return Result("upgrades: asked on finished buildings, and completed")
end

rawset(_G, "WhenBuiltUpgrades", nil)

-- The latest first, each building once in a row.
local names = { "Amplify", "Factory AI", "Factory AI" }
for i, name in ipairs(names) do
  names[i] = "Machine Parts Factory: " .. name
end
Expect(Listed() == table.concat(names, ", "), "three completed, it lists " .. Listed())

local notification, window = Notification(), nil
for _, win in ipairs(GetGameNotificationsDlg()) do
  if notification and ResolvePropObj(win.context, "NotificationPreset") == notification then
    window = win
  end
end

Expect(window, "Upgrade Complete is not on screen")
if window then
  Expect(
    TTranslate(notification:GetNotificationTitle(), notification) == "Upgrade Complete",
    "it has another title"
  )
  Expect(
    TTranslate(window.context:GetNotificationRightTitle(), window.context) == "3",
    "it does not count three upgrades"
  )

  for _, bld in ipairs { a, b, a } do
    SelectObj(false)
    window:CreateRolloverPopup()
    window:OnMouseButtonDown(nil, "L")

    local deadline = RealTime() + 5000
    while SelectedObj ~= bld and RealTime() < deadline do
      Sleep(50)
    end
    Expect(SelectedObj == bld, "a click selects " .. tostring(SelectedObj and SelectedObj.handle))
  end
  SelectObj(false)

  DoneObject(b)
  Sleep(2500)
  Expect(Listed() == names[1] .. ", " .. names[2], "one demolished, it lists " .. Listed())
end

for _, obj in ipairs { a, instant, state.site } do
  DoneObject(obj)
end
Sleep(2500)
Expect(not Notification(), "with no building left, it lists " .. Listed())
Expect(not next(M.failures), "recorded " .. table.concat(table.keys(M.failures, true), ", "))

return Result("upgrades: viewed")
