-- When Built: a building's work shifts on its site: what the player chose, what the game makes of
-- it as the building completes (SettleShifts), and what a click changes, then what the built
-- building gets back of them (OpenShifts, CloseShiftSlots). Rows.lua draws them.
-- A shift's state is "open", "closed", or "robots" (DLC alan).
-- A click stores every shift as the site then shows it, a law's changes included.

local M = WhenBuilt
local View, Edit, Set = M.View, M.Edit, M.Set
local SlotLimit, FitClosed, SlotsClosedAfterToggle =
  M.SlotLimit, M.FitClosed, M.SlotsClosedAfterToggle

local NIGHT_LAW = "Policy_NightWork_Protection"
local AUTOMATION_LAW = "Policy_RobotUse_FullAutomation"

-- The key of the shifts' closed slots, by the property giving how many a shift has: colonists'
-- workplaces, or a training building's visitors.
local CLOSED = { max_workers = "closed_workplaces", max_visitors = "closed_visitor_slots" }

-- A shift's state: the building's GetWorkshiftState, which the game's Ctrl+click compares, where
-- the robot_shifts setting is on. Off, a copy can still carry robot_shifts, which the View returns
-- and the row could not draw nor leave.
local function ShiftState(view, shift)
  if M.SETTINGS_BY_KEY.robot_shifts then
    return view:GetWorkshiftState(shift)
  end

  return view.closed_shifts[shift] and "closed" or "open"
end

local function ShiftStates(view)
  local states = {}
  for shift = 1, view.max_shifts do
    states[shift] = ShiftState(view, shift)
  end

  return states
end

-- Whether any shift but except is in state.
local function HasState(states, state, except)
  for shift, found in ipairs(states) do
    if found == state and shift ~= except then
      return true
    end
  end

  return false
end

local function AllClosed(states)
  return not HasState(states, "open") and not HasState(states, "robots")
end

-- The key of the shifts' closed slots and how many a shift has, which can be none: a law can take
-- the last worker of a building. For a building that never has any, nil and 0.
local function ShiftSlots(view, class)
  local limit = SlotLimit(class)
  local key = CLOSED[limit]

  return key, key and view[limit] or 0
end

local function HasRobotShifts(view, class)
  local key, max = ShiftSlots(view, class)

  return M.SETTINGS_BY_KEY.robot_shifts and key == "closed_workplaces" and max > 0
end

local function CanUseRobots(view, class)
  return HasRobotShifts(view, class) and view:CanUseRobots()
end

local function RobotsOnly(view, class)
  return HasRobotShifts(view, class) and view:IsRobotsOnly()
end

-- What Night Shift Protection, which bans colonists from the night shift, makes of an open shift:
-- "closed", "automated" for a workplace's that runs without them (UIWorkshiftUpdate,
-- CanCycleToState), or nil where it changes nothing.
local function NightRule(view, class, shift)
  if shift ~= 3 or not ActiveLaws[NIGHT_LAW] then
    return
  end

  local key, max = ShiftSlots(view, class)
  if max > 0 then
    return key == "closed_workplaces" and view.automation > 0 and "automated" or "closed"
  end
end

local function NightBanned(view, class, shift)
  return NightRule(view, class, shift) == "closed"
end

-- The state of a shift that opens, which where only Robots work is never "open".
local function OpenState(view, class)
  if not RobotsOnly(view, class) then
    return "open"
  end

  return CanUseRobots(view, class) and "robots" or "closed"
end

-- Whether the building may lose a night shift its site shows open under Night Shift Protection,
-- which leaves open one that no colonist works. The law checks a new building as each law and bonus
-- reaches it, so also while its shifts have workers and no automation yet (OpenShifts).
local function LosesNight(view, class)
  return ActiveLaws[NIGHT_LAW]
    and IsKindOf(class, "Workplace")
    and view.max_shifts >= 3
    and ShiftState(view, 3) == "open"
end

-- What the game makes of the shifts chosen on a site, by copy_params key, choices being the View of
-- them (setting.settle), rule by rule in the game's order:
--   Where only Robots work, a shift left open becomes theirs, or closes while they are locked
--   (EnforceMachineDomeShifts).
--   Night Shift Protection closes a colonist night shift, moves a single-shift building's to the
--   first shift, or bars the colonists from an automated one (BanWorkplaceNightShift).
--   Full Automation closes the Robots shifts of a building with a colonist one
--   (EnforceFullAutomation).
--   With every shift closed the building is off (ShiftsBuilding:CloseShift), but for a training
--   building, whose button turns it on without opening one.
--   A closed or a Robots shift has all its colonist slots closed.
local function SettleShifts(choices, class)
  local states, active = ShiftStates(choices), choices.active_shift
  local slots_key, max = ShiftSlots(choices, class)
  local slots = slots_key and table.copy(choices[slots_key] or empty_table)
  local robot_slots, counted = choices.closed_robot_slots or empty_table, choices.counted_slots
  local chosen_closed = AllClosed(states)

  for shift, state in ipairs(states) do
    if state == "open" then
      states[shift] = OpenState(choices, class)
    end
  end

  local night = states[3] == "open" and NightRule(choices, class, 3)
  if night == "closed" then
    states[3] = "closed"

    if active == 3 then
      active, states[1], slots[1] = 1, "open", 0
    end
  end

  if ActiveLaws[AUTOMATION_LAW] and HasState(states, "open") then
    for shift, state in ipairs(states) do
      if state == "robots" then
        states[shift] = "closed"
      end
    end
  end

  local closed, robots, closed_robots = {}, {}, {}

  for shift, state in ipairs(states) do
    closed[shift], robots[shift] = state == "closed", state == "robots"
    closed_robots[shift] = robots[shift] and FitClosed(robot_slots[shift] or 0, counted, max) or 0

    if slots then
      local all = state ~= "open" or night == "automated" and shift == 3

      slots[shift] = all and max or FitClosed(slots[shift] or 0, counted, max)
    end
  end

  local settled = { closed_shifts = closed, active_shift = active }

  if slots_key then
    settled[slots_key] = slots
  end

  if AllClosed(states) and not (chosen_closed and IsKindOf(class, "TrainingBuilding")) then
    settled.ui_working = false
  end

  if M.SETTINGS_BY_KEY.robot_shifts and IsKindOf(class, "Workplace") then
    settled.robot_shifts, settled.closed_robot_slots = robots, closed_robots
  end

  return settled
end

-- Stores the shift states, active being the shift of a single-shift building, with each changed
-- shift's slots as the building's OpenShift, CloseShift, and SetShiftRobots leave them: an open one
-- has every colonist slot open, and a new Robots shift every Robot slot. As they do, closing the
-- last open shift turns the building off, and opening one while all are closed turns it on.
local function StoreShifts(site, states, active)
  local view, class = View(site)
  local slots_key, max = ShiftSlots(view, class)
  local before = ShiftStates(view)

  local slots = slots_key and table.copy(view[slots_key])
  local closed, robots, robot_slots = {}, {}, table.copy(view.closed_robot_slots or empty_table)

  for shift, state in ipairs(states) do
    closed[shift], robots[shift] = state == "closed", state == "robots"

    if state ~= before[shift] then
      robot_slots[shift] = 0

      if slots then
        slots[shift] = state == "open" and 0 or max
      end
    end
  end

  local was_closed, all_closed = AllClosed(before), AllClosed(states)

  Edit(site, function(params)
    params.closed_shifts, params.active_shift = closed, active

    if slots_key then
      params[slots_key], params.counted_slots = slots, max
    end

    if M.SETTINGS_BY_KEY.robot_shifts and IsKindOf(class, "Workplace") then
      params.robot_shifts, params.closed_robot_slots = robots, robot_slots
    end

    if was_closed ~= all_closed then
      params.ui_working = not all_closed
    end
  end)
end

-- The shift whose last click switched the site's other shifts along, { site, shift }, or false: the
-- next click on it closes it alone. As the game's own (IsLawSwitchedShift), it ends with the
-- selection.
local switched = false

local function IsSwitched(site, shift)
  return switched and switched[1] == site and switched[2] == shift or false
end

function OnMsg.SelectedObjChange()
  switched = false
end

local CYCLE = { open = "closed", closed = "robots", robots = "open" }

-- The states a click on shift moves the building's shifts to, as its CycleWorkshiftState: Open,
-- Closed, Robots, skipping what the building cannot take. Where only Robots work, Robots or Closed.
-- Under Full Automation (CycleFullAutomationShift), a closed shift opens as what the others are,
-- and an active one switches every active shift between colonists and Robots, unless close, which
-- closes it alone.
-- Returns the states, and whether others switched along.
local function CycledStates(view, class, shift, close)
  local states = ShiftStates(view)
  local state, robots = states[shift], CanUseRobots(view, class)

  local function Allowed(next_state, other)
    if next_state == "robots" then
      return robots
    end

    return next_state ~= "open" or not NightBanned(view, class, other or shift)
  end

  if RobotsOnly(view, class) then
    states[shift] = state == "robots" and "closed" or OpenState(view, class)
    return states, false
  end

  if not (robots and ActiveLaws[AUTOMATION_LAW]) then
    local next_state = CYCLE[state]
    while not Allowed(next_state) do -- Closed always is.
      next_state = CYCLE[next_state]
    end

    states[shift] = next_state
    return states, false
  end

  local next_state, switch = "closed", false

  if state == "closed" then
    local others_open = HasState(states, "open", shift)
    next_state = others_open and "open" or "robots"

    -- A banned colonist night shift opens as a Robots one, and takes the others along.
    if not Allowed(next_state) then
      next_state = next_state == "open" and "robots" or "open"
      switch = others_open or HasState(states, "robots", shift)
    end
  elseif not close then
    next_state, switch = state == "open" and "robots" or "open", true
  end

  if not Allowed(next_state) then
    next_state, switch = "closed", false
  end

  for other in ipairs(states) do
    if other == shift or switch and states[other] ~= "closed" then
      states[other] = Allowed(next_state, other) and next_state or "closed"
    end
  end

  return states, switch
end

-- Clicks shift on site. A single-shift building's shift moves to the one opened.
local function ClickShift(site, shift, close)
  local view, class = View(site)
  local states, switch = CycledStates(view, class, shift, close)
  local active = view.active_shift

  if active > 0 and states[shift] ~= "closed" then
    active = shift

    for other in ipairs(states) do
      if other ~= shift then
        states[other] = "closed"
      end
    end
  end

  StoreShifts(site, states, active)

  return switch
end

-- The edit a click on shift makes (NewControl's change): the clicked site, and under a Ctrl+click
-- each site whose shift is in the same state, as the game's shift rows do (CycleWorkshiftState).
-- The clicked site alone decides whether a switched shift closes, for the others too.
local function CycleShift(site, shift)
  local state, close = ShiftState(View(site), shift), IsSwitched(site, shift)

  return function(target)
    if ShiftState(View(target), shift) ~= state then
      return
    end

    local switch = ClickShift(target, shift, close)
    if target == site then
      switched = switch and { site, shift }
    end
  end
end

-- Clicks slot i of shift, key naming whose: a Robots shift's (closed_robot_slots) or another's.
-- One a law has taken since it was drawn, alone or with its shift, does nothing, nor does a
-- colonist one of an automated night, which the game keeps closed (OpenPositions).
local function ClickSlot(site, shift, key, i)
  local view, class = View(site)
  local _, max = ShiftSlots(view, class)
  local state = key == "closed_robot_slots" and "robots" or "open"

  local gone = i > max or ShiftState(view, shift) ~= state
  if gone or state == "open" and NightRule(view, class, shift) == "automated" then
    return
  end

  local slots = table.copy(view[key] or empty_table)
  slots[shift] = SlotsClosedAfterToggle(slots[shift] or 0, i, max)

  StoreShifts(site, ShiftStates(view), view.active_shift)
  Set(site, key, slots)
end

-- Turned on with every shift closed, a building opens its second one (ShiftsBuilding's
-- OnSetUIWorking): the site does the same. Where only Robots work, that shift is theirs, or closes
-- again and turns the building off (EnforceMachineDomeShifts).
-- A training building's own button opens none (TrainingBuilding's OnSetUIWorking): its site keeps
-- the shifts closed as it shows them, a law's closing included, and is on.
local function PowerShifts(site, on)
  local view, class = View(site)
  if not on or not M.SETTINGS_BY_KEY.closed_shifts or not IsKindOf(class, "ShiftsBuilding") then
    return
  end

  local states, active = ShiftStates(view), view.active_shift
  if not AllClosed(states) then
    return
  end

  if not IsKindOf(class, "TrainingBuilding") then
    -- A single-shift building's shift moves there too (OpenShift).
    active = active > 0 and 2 or 0
    states[2] = OpenState(view, class)
  end

  StoreShifts(site, states, active)
end

-- Opens a built building's shifts that its site showed open, closed being the site's closed_shifts,
-- and that it closed by itself: Night Shift Protection closes the night shift of a new building
-- that no colonist works once the other laws and bonuses reach it (LosesNight).
-- Closing the last shift and opening one switch the building off and on, which ui_working, applied
-- after, sets again.
local function OpenShifts(bld, closed)
  for shift = 1, bld.max_shifts do
    if not closed[shift] and bld:IsClosedShift(shift) then
      bld:OpenShift(shift)
    end
  end
end

-- Closes a built building's slots as its site showed them, value holding how many each shift has:
-- those in occupants (its workers or its visitors) over what is left open leave first, as an
-- occupied slot does not close. They move in as the building's GameInit runs. A shift value leaves
-- out stays as the game made it, and so does a Robots shift, which a copy or the game can give the
-- building with the robot_shifts setting disabled.
local function CloseShiftSlots(bld, occupants, max, value)
  for shift = 1, bld.max_shifts do
    local closed, robots = value[shift], bld.IsRobotShift and bld:IsRobotShift(shift)

    if closed and not robots and not bld:IsClosedShift(shift) then
      local units, leaving = bld[occupants][shift] or empty_table, {}

      for i = #units, Max(max - closed, 0) + 1, -1 do
        leaving[#leaving + 1] = units[i]
        units[i]:SetWorkplace(false)
      end

      bld:ClosePositions(shift, max - closed + 1)

      for _, unit in ipairs(leaving) do
        unit:UpdateWorkplace()
      end
    end
  end
end

M.ShiftState, M.ShiftSlots = ShiftState, ShiftSlots
M.CanUseRobots, M.NightBanned, M.LosesNight = CanUseRobots, NightBanned, LosesNight
M.SettleShifts, M.CycleShift, M.ClickSlot = SettleShifts, CycleShift, ClickSlot
M.PowerShifts, M.OpenShifts, M.CloseShiftSlots = PowerShifts, OpenShifts, CloseShiftSlots
