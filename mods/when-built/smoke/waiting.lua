-- The upgrades waiting for their research on finished buildings (Waiting.lua), run three times
-- (tools/game.sh smoke). smoke/locked.lua covers their rows, and a real research.
--   1  a site completes with a locked upgrade and its bell, another once that upgrade unlocked, and
--      others stand: one underground, a lander, one destroyed and one deleted before the research.
--      A default recorded from a site holds a locked upgrade, and a new site starts with it.
--   2  the site completed first waits, and its log line says so. A copy, and the rebuild of the
--      ruin, take what waits. An unlock the colony overrules by force starts nothing. The unlock
--      then starts what waits on every map, a lander in flight included, not on the ruin, and the
--      bells stay. The notification lists each name once with its count. The pass a load runs
--      starts what unlocked unseen, drops an id the building no longer has with one log line, and
--      an instant upgrade completes at once. One applied by force does not start too.
--   3  a click on the notification goes through the buildings of every entry, from map to map and
--      back round, one on an entry through its own, the gamepad's Y backwards. A demolished
--      building is dropped, and the notification with the last.

local M = WhenBuilt
local Panel = WhenBuiltPanel

local PLANT = "PolymerPlant"
local AUTOMATION = "PolymerPlant_Automation"
local AMPLIFY = "PolymerPlant_Amplify"
local MAINTENANCE = "PolymerPlant_PredictiveMaintenance"
local FLOW = "PolymerPlant_MaterialFlowOptimization"
local CARGO = "LanderRocket_ExtendedCargoModule"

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

local function Ids(set)
  return table.concat(table.keys(set or empty_table, true), " ")
end

local state = rawget(_G, "WhenBuiltWaiting")

local function Place(x, city)
  return PlaceConstructionSite(city or UICity, PLANT, point(x, 470000), 0)
end

if not state then
  UIColony:UnlockUpgrade(AMPLIFY)
  for _, id in ipairs { AUTOMATION, MAINTENANCE, FLOW, CARGO } do
    UIColony:LockUpgrade(id)
  end

  state = { run = 2, defaults = UIColony.WhenBuiltDefaults }

  local before = table.icopy(UIColony.labels.AllRockets or empty_table)
  PlaceConstructionSite(UICity, "UniversalLanderRocketBuilding", point(330000, 440000), 0):Complete(
    true
  )
  state.before = before

  local first = Place(100000)
  for _, id in ipairs { AMPLIFY, FLOW, MAINTENANCE } do
    M.Queue(first, id, true)
  end
  M.Edit(first, function(params)
    params.notify_upgrades = { [FLOW] = true }
  end)
  state.first = first:Complete(true)

  state.late = Place(145000)
  M.Queue(state.late, FLOW, true)

  for name, x in sorted_pairs { ruin = 190000, gone = 235000, plain = 280000, forced = 325000 } do
    state[name] = Place(x):Complete(true)
  end
  state.under = Place(300000, UndergroundMap.City):Complete(true)

  -- A default holds a locked upgrade as it does any other.
  UIColony.WhenBuiltDefaults = nil
  local window = Panel.Open(state.late)
  Panel.Click(Panel.DefaultButton(window))
  window:delete()
  local default = (UIColony.WhenBuiltDefaults or empty_table)[PLANT] or empty_table
  Is(Ids(default.queued_upgrades), FLOW, "a default holds")

  local fresh = Place(400000)
  Is(Ids(M.View(fresh).queued_upgrades), FLOW, "a new site starts with")
  DoneObject(fresh)
  UIColony.WhenBuiltDefaults = state.defaults

  rawset(_G, "WhenBuiltWaiting", state)
  return Result("waiting: placed")
end

local first, late, ruin, gone, plain, forced, under =
  state.first, state.late, state.ruin, state.gone, state.plain, state.forced, state.under

local function Constructing(bld, id)
  return bld:IsUpgradeBeingConstructed(id)
end

if state.run == 2 then
  state.run = 3
  Panel.WaitBuilt { first, ruin, plain, forced, under }

  local lander = table.subtraction(UIColony.labels.AllRockets or empty_table, state.before)[1]
  state.lander = lander
  Expect(lander, "no lander")

  Expect(Constructing(first, AMPLIFY), "an unlocked upgrade did not start as its site completed")
  Is(Ids(first.queued_upgrades), FLOW .. " " .. MAINTENANCE, "the site completed, what waits")
  Is(Ids(first.notify_upgrades), FLOW, "the site completed, its bells")
  Expect(
    SmrPlay.Logged("waiting for research " .. FLOW .. " " .. MAINTENANCE) > 0,
    "no log line for the upgrades left waiting"
  )

  M.Queue(under, FLOW, true)
  M.Queue(ruin, FLOW, true)
  M.Queue(gone, FLOW, true)
  if lander then
    M.Queue(lander, CARGO, true)
    lander:DetachFromMap() -- As CmdFlyToLocation does on its way.
  end

  Is(
    Ids(first:GetCopyParams().queued_upgrades),
    AMPLIFY .. " " .. FLOW .. " " .. MAINTENANCE,
    "a copy of the building takes"
  )
  ruin:Destroy()
  DoneObject(gone)

  RemoveNotification(M.STARTED_NOTIFICATION)
  UIColony:ForceLockUpgrade(FLOW)
  UIColony:UnlockUpgrade(FLOW)
  Sleep(100) -- The start follows the call that unlocks.
  Is(Ids(first.queued_upgrades), FLOW .. " " .. MAINTENANCE, "locked by force, what waits")
  Expect(not FindNotification(M.STARTED_NOTIFICATION), "locked by force, it notified")

  UIColony.force_locked_upgrades[FLOW] = nil
  UIColony:UnlockUpgrade(FLOW)
  UIColony:UnlockUpgrade(CARGO)
  Panel.WaitFor(function()
    return FindNotification(M.STARTED_NOTIFICATION)
  end)
  Expect(Constructing(first, FLOW), "the unlock did not start it")
  Expect(Constructing(under, FLOW), "the unlock did not start it underground")
  Expect(lander and Constructing(lander, CARGO), "the unlock did not start the lander's in flight")
  Expect(not Constructing(ruin, FLOW), "the unlock started a ruin's")
  Is(Ids(first.queued_upgrades), MAINTENANCE, "one unlocked, what waits")
  Is(rawget(under, "queued_upgrades"), nil, "all unlocked, the field")
  Is(Ids(first.notify_upgrades), FLOW, "one started, its bell")
  Is(
    Panel.Listed(M.STARTED_NOTIFICATION),
    "Material Flow Optimization (2), Extended Cargo Module (1)",
    "started"
  )

  local rebuild = ruin:Rebuild()
  Is(Ids(M.View(rebuild).queued_upgrades), FLOW, "the rebuild takes")
  state.rebuilt = rebuild:Complete(true)
  state.late = late:Complete(true)

  -- As a load does: unlocked with nobody listening, an id gone from the building, two at once.
  RemoveNotification(M.STARTED_NOTIFICATION)
  local lines = SmrPlay.Logged("WhenBuiltNoSuchUpgrade dropped")
  for _, bld in ipairs { plain, under } do
    bld.queued_upgrades = { [MAINTENANCE] = true, WhenBuiltNoSuchUpgrade = true }
  end
  under.GetUpgradeTime = function()
    return 0
  end
  under.GetUpgradeCost = under.GetUpgradeTime
  UIColony.unlocked_upgrades[MAINTENANCE] = true
  M.StartWaiting()
  Expect(Constructing(plain, MAINTENANCE), "a load did not start what unlocked meanwhile")
  Expect(under:HasUpgrade(MAINTENANCE), "an instant upgrade did not complete")
  Is(Panel.Listed(M.STARTED_NOTIFICATION), "Predictive Maintenance (3)", "started by a load")
  Is(SmrPlay.Logged("WhenBuiltNoSuchUpgrade dropped"), lines + 1, "log lines of a dropped id")
  for name, bld in sorted_pairs { first = first, plain = plain, under = under } do
    Is(rawget(bld, "queued_upgrades"), nil, "after the load, the field of the " .. name)
  end

  -- An upgrade applied by force, as the game's Upgrade All cheat does, is unlocked on the way: it
  -- is not to start too, which would leave its deliveries to no upgrade.
  RemoveNotification(M.STARTED_NOTIFICATION)
  M.Queue(forced, AUTOMATION, true)
  forced:ApplyUpgrade(AUTOMATION, true)
  Panel.WaitFor(function()
    return not rawget(forced, "queued_upgrades")
  end)

  local deliveries = 0
  for _, request in ipairs(forced.task_requests) do
    deliveries = deliveries + (request:IsAnyFlagSet(const.rfUpgrade) and 1 or 0)
  end

  Expect(forced:HasUpgrade(AUTOMATION), "applied by force, it is not built")
  Is(rawget(forced, "queued_upgrades"), nil, "applied by force, the field")
  Is(deliveries, 0, "applied by force, its deliveries")
  Expect(not FindNotification(M.STARTED_NOTIFICATION), "applied by force, it notified")

  UIColony:LockUpgrade(AUTOMATION)

  Expect(not next(M.failures), "recorded " .. table.concat(table.keys(M.failures, true), ", "))
  return Result("waiting: started")
end

rawset(_G, "WhenBuiltWaiting", nil)

Panel.WaitBuilt { state.late, state.rebuilt }
Expect(Constructing(state.late, FLOW), "a site completed after the research did not start it")
Expect(Constructing(state.rebuilt, FLOW), "the rebuilt did not start it")

-- Two entries: Flow in three buildings, the second underground, then Maintenance in one.
RemoveNotification(M.STARTED_NOTIFICATION)
for _, id in ipairs { FLOW, MAINTENANCE } do
  local blds = id == FLOW and { plain, under, state.late } or { state.rebuilt }

  UIColony:LockUpgrade(id)
  for _, bld in ipairs(blds) do
    if bld:IsUpgradeBeingConstructed(id) then
      bld:StopUpgradeConstruction(id)
    end
    M.Queue(bld, id, true)
  end
  UIColony:UnlockUpgrade(id)
  Panel.WaitFor(function()
    return blds[1]:IsUpgradeBeingConstructed(id)
  end)
end
Is(
  Panel.Listed(M.STARTED_NOTIFICATION),
  "Predictive Maintenance (1), Material Flow Optimization (3)",
  "two entries"
)

-- The buildings of an upgrade's entry, in the order a click goes through them.
local function Started(id)
  local name = TTranslate(plain:GetUpgradeDisplayName(plain:GetUpgradeTier(id)))
  local notification = FindNotification(M.STARTED_NOTIFICATION)

  for _, entry in ipairs(notification and notification.objects or empty_table) do
    if TTranslate(entry.name) == name then
      return table.icopy(entry.buildings)
    end
  end

  return empty_table
end

local flow, home = Started(FLOW), CurrentMap.slot

-- Clicks the notification as a player does, how being "mouse", the gamepad's "A" or "Y", or an
-- entry's place in its list, and expects the building viewed and selected on its map.
local function Turn(case, how, bld)
  local win = Panel.NotificationWindow(M.STARTED_NOTIFICATION)

  Expect(win, case .. ": not on screen")
  if not win then
    return
  end

  if how == "A" or how == "Y" then
    win:SetFocus(true)
    win:OnShortcut("Button" .. how, "gamepad")
  else
    win:CreateRolloverPopup()
    if how == "mouse" then
      win:OnMouseButtonDown(nil, "L")
    else
      win:SelectItem(FindNotification(M.STARTED_NOTIFICATION):GetItems()[how], how)
    end
  end

  Panel.LookOn(bld:GetPos(), bld:GetMap(), bld)
  Expect(
    CurrentMap == bld:GetMap() and SelectedObj == bld,
    case .. ": selects " .. tostring(SelectedObj and SelectedObj.handle) .. ", want " .. bld.handle
  )
end

Is(#flow, 3, "buildings of an entry")
if #flow == 3 then
  local notification = FindNotification(M.STARTED_NOTIFICATION)
  Is(
    TTranslate(notification:GetNotificationTitle(), notification),
    "Waiting Upgrades Started",
    "its title"
  )

  Turn("a click", "mouse", state.rebuilt)
  Turn("a second", "mouse", flow[1])
  Turn("a third", "mouse", flow[2])
  Turn("a fourth", "A", flow[3])
  Turn("round again", "mouse", state.rebuilt)
  Turn("backwards", "Y", flow[3])
  Turn("backwards again", "Y", flow[2])
  Turn("an entry", 2, flow[3])
  Turn("an entry, round its own", 2, flow[1])
  Turn("on from an entry", "mouse", flow[2])

  DoneObject(table.remove(flow, 2))
  Sleep(2500)
  Is(
    Panel.Listed(M.STARTED_NOTIFICATION),
    "Predictive Maintenance (1), Material Flow Optimization (2)",
    "one demolished"
  )
  Turn("on from one demolished", "mouse", flow[2])
end

SelectObj(false)
if CurrentMap.slot ~= home then
  ChangeCurrentMapSlot(home, false)
end
for _, obj in ipairs { first, late, state.rebuilt, plain, forced, under, state.lander, ruin } do
  if IsValid(obj) then
    DoneObject(obj)
  end
end
Sleep(2500)
Expect(not FindNotification(M.STARTED_NOTIFICATION), "with no building left, it is still there")
Expect(not next(M.failures), "recorded " .. table.concat(table.keys(M.failures, true), ", "))

return Result("waiting: viewed")
