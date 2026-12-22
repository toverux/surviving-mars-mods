-- When Built: the panel rows. Row builders take (window, site, view, class, setting) and draw like
-- the building's own infopanel controls, named beside each. A clickable row draws its setting's
-- control (Controls.lua).

local M = WhenBuilt
local Matches, View, WithTags, Params, Get = M.Matches, M.View, M.WithTags, M.Params, M.Get
local NextValue, SlotsClosedAfterToggle = M.NextValue, M.SlotsClosedAfterToggle
local Text, GuardContext = M.Text, M.GuardContext
local NewControl, CycleControl = M.NewControl, M.CycleControl

local SECTIONS = "UI/IconsRemaster/Sections/"

-- Vanilla slot rollovers (OpenSlot/ClosedSlot in Workplace.lua, sectionResidenceList).
local OPEN_SLOT = {
  "Icon",
  "UI/Infopanel/colonist_empty.tga",
  "RolloverTitle",
  T(4218), -- Free Work Slot
  "RolloverText",
  T(4219), -- Free work slot rollover
  "RolloverHint",
  T(7529), -- <right_click> Close this work slot
}
local CLOSED_SLOT = {
  "Icon",
  "UI/Infopanel/colonist_closed.tga",
  "RolloverTitle",
  T(4222), -- Closed Work Slot
  "RolloverText",
  T(4223), -- Closed work slot rollover
  "RolloverHint",
  T(7530), -- <right_click> Open this work slot
}
local OPEN_HOME = {
  "Icon",
  "UI/Infopanel/colonist_empty.png",
  "RolloverTitle",
  T(3976), -- Free slot
  "RolloverText",
  T(4175), -- Free residential slot rollover
  "RolloverHint",
  T(8988), -- <right_click> Close this residential slot
}
local CLOSED_HOME = {
  "Icon",
  "UI/Infopanel/colonist_closed.png",
  "RolloverTitle",
  T(4176), -- Closed slot
  "RolloverText",
  T(4177), -- Closed residential slot rollover
  "RolloverHint",
  T(8990), -- <right_click> Open this residential slot
}

local function YesNo(value)
  return value and T(1138) or T(1139) -- Yes, No
end

local function Guarded(phase, fn)
  return M.Guarded(GuardContext(phase), fn)
end

-- Adds a clickable row showing control. look.update(self, view) draws all but the hints from the
-- View; look.class is the window class (default: the game's active section), look.title_align the
-- title's (default: center), look.build(row) adds what update draws on. Returns the row.
local function AddRow(parent, control, look)
  local class = g_Classes[look.class or "InfopanelActiveSection"]

  local row = class:new({
    WhenBuiltItem = control.item,
    TitleHAlign = look.title_align or "center",
    OnContextUpdate = function(self)
      control:Draw(self, look.update)
    end,
    OnActivate = function(self, context, gamepad)
      control:Press(gamepad, self)
    end,
    OnAltActivate = function(self, context, gamepad)
      control:AltPress(gamepad, self)
    end,
    OnShortcut = function(self, shortcut, ...)
      return self.enabled and control:Shortcut(shortcut, self)
        or class.OnShortcut(self, shortcut, ...)
    end,
  }, parent, control.site)

  if look.build then
    look.build(row)
  end

  row:OnContextUpdate(control.site)
  return row
end

-- fn, a window's GetRolloverText, under Guard: a failure leaves the rollover empty.
local function GuardedText(context, fn)
  return function(...)
    local ok, text = M.Guard(context, fn, ...)
    return ok and text or ""
  end
end

-- A row drawn like the policy rows of a Dome (sectionDome) or a Habitat (sectionMicroGHabitat):
-- setting.looks[value] = { icon, back, title, color, text }, value being what setting.shows
-- returns, or the setting's value; setting.title and the look's text its rollover. A title or text
-- may be a function of the View and the class. Under setting.overridden, the row has no hints.
local function PolicyRow(window, site, view, class, setting)
  local control = CycleControl(site, setting, {
    hint = function(view)
      return setting.overridden and setting.overridden(view) and ""
        or T(594802000014, "<left_click> Change")
    end,
  })

  AddRow(window, control, {
    update = function(self, view)
      local value = view[setting.key]
      if setting.shows then
        value = view[setting.shows](view)
      end

      local look = setting.looks[value]
      self:SetIcon(SECTIONS .. look[1])
      self:SetIconBack(SECTIONS .. look[2])
      self:SetTitle(Text(look[3], view, class))
      self:SetRolloverImageColor(look[4], true)
      self:SetRolloverTitle(Text(setting.title, view, class))
      self:SetRolloverText(Text(look[5], view, class))
    end,
  })
end

-- As the depot's storage row (sectionStorageRow), drawn by the depot's own functions.
local function StorageModeRow(window, site, view, class, setting)
  local res = view.storable_resources[1] -- As MechanizedDepot:GameInit sets resource.

  local control = CycleControl(site, setting, {
    hint = T(
      594802000015,
      "<left_click> Select next storage mode <right_click> Select previous storage mode"
    ),
  })

  AddRow(window, control, {
    title_align = "left",
    update = function(self, view)
      self:SetIcon(view:GetResAcceptIcon(res))
      self:SetIconBack(SECTIONS .. "ip_sections_base.png")
      self:SetTitle(Resources[res].display_name)
      self:SetRolloverTitle(Resources[res].display_name)
      self:SetRolloverText(view:ResourceRolloverText(res))
    end,
  })
end

-- As the building's resource row (sectionStorageRow), cycling the resource through setting.modes;
-- Shift+click and the gamepad's X set every resource where the building's row does.
local function ResourceRow(window, site, view, setting, res)
  local name = Resources[res].display_name
  local cycle = { values = setting.modes }

  -- A depot row never reads sectionStorageRow, which only the station setting's check names: a game
  -- update renaming it leaves the depot rows drawing.
  local function hints(view)
    if view.storage_row_hint then
      return view:GetStorageRowHints()
    end
    return sectionStorageRow.RolloverHint, sectionStorageRow.RolloverHintGamepad
  end

  local control = NewControl(site, setting, {
    item = res,
    all = view.storage_row_hint,
    own_hints = true,
    hint = function(view)
      local hint = hints(view)

      return WithTags(hint, view)
    end,
    hint_gamepad = function(view)
      local _, hint = hints(view)

      return WithTags(hint, view)
    end,
    change = function(step, broadcast, all)
      local view = View(site)
      local mode = NextValue(cycle, view[setting.mode](view, res), step)

      return function(target)
        local view, class = View(target)
        if view and Matches(setting, view, class) then
          setting.write(
            Params(target),
            view,
            all and setting.resources(view, class) or { res },
            mode
          )
        end
      end
    end,
  })

  return AddRow(window, control, {
    title_align = "left",
    update = function(self, view)
      local style = view[setting.mode](view, res) == setting.modes[#setting.modes]
          and "InfopanelResourceNoAccept"
        or "InfopanelResourceAccept"

      self:SetIcon(view:GetResAcceptIcon(res))
      self:SetIconBack(SECTIONS .. "ip_sections_base.png")
      self.idSectionTitle:SetTextStyle(style)
      self:SetTitle(name)
      self:SetRolloverTitle(name)
      self:SetRolloverText(view:ResourceRolloverText(res))
    end,
  })
end

-- A resource group's title, as sectionResourceGroupStorage draws it: a plain one where the groups
-- stay expanded, else a row opening or closing its group, one group open at a time
-- (contextResourceAcceptToggles), the last one opened remembered as the game remembers it.
local function ResourceGroupTitle(window, site, group, groups)
  local resource = Resources[group.id]
  local title = resource and resource.display_name or T(12018) -- Other Resources

  if not groups then
    local section = InfopanelSection:new({ Title = title, Icon = "" }, window, site)

    section.idSectionTitle:SetTextStyle("SectionTitleR")
    return
  end

  local section = InfopanelActiveSection:new({
    WhenBuiltItem = group.id,
    Title = title,
    Icon = "UI/CommonRemaster/action_arrow.png",
    TitleHAlign = "left",
    OnActivate = Guarded("click", function()
      local open = not group.open

      for _, other in ipairs(groups) do
        other.expand(open and other == group)
      end

      SetLastExpandedResourceGroup(open and group.id)
    end),
  }, window, site)

  section.idSectionTitle:SetTextStyle("SectionTitleR")
  section.idIcon:SetImageColor(const.GameColorD)
  section.idIcon:SetImageFit("scale-down")
  section.idIcon:SetHAlign("center")
  section.idIcon:SetVAlign("center")
  section.idIcon:SetScaleModifier(point(1200, 1200))
  section.idActiveBar:SetVisible(false)

  -- sectionResourceGroupStorage:SetExpanded.
  group.expand = function(open)
    group.open = open

    for _, row in ipairs(group.rows) do
      row:SetVisible(open)
    end

    section.idIcon:SetAngle(open and 60 * 90 or 0)
    section:SetIconBack(SECTIONS .. (open and "ip_sections_on.png" or "ip_sections_base.png"))
    if open then
      section:SetRolloverImageColor("green", true)
    else
      section.idRollover:SetDesaturation(0)
      section.idRollover:SetImageColor(RGBA(255, 255, 255, 255))
    end
  end
end

-- As the building's storage section (sectionMultiResourceStorage, contextResourceAcceptToggles,
-- sectionResourceGroupStorage): a row per resource it lists, under its group's title. The groups
-- stay expanded where there is one or the building says so (hide_ip_res_expansion), and a lone
-- group of other resources has no title then; else one group is open, the last one opened or the
-- first (ApplyStoredResourceGroupExpansion).
local function ResourceRows(window, site, view, class, setting)
  local groups = {}
  for _, group in ipairs(GroupResourcesForIP(setting.resources(view, class))) do
    if GroupResourceIds[group.id] or group.id == "other_resources" then
      groups[#groups + 1] = { id = group.id, items = group.items, rows = {} }
    end
  end

  local fixed = #groups <= 1 or view.hide_ip_res_expansion
  local titled = not (fixed and #groups == 1 and groups[1].id == "other_resources")

  for _, group in ipairs(groups) do
    if titled then
      ResourceGroupTitle(window, site, group, not fixed and groups)
    end

    for _, res in ipairs(group.items) do
      local row = ResourceRow(window, site, view, setting, res)

      row.FoldWhenHidden = true
      group.rows[#group.rows + 1] = row
    end
  end

  if not fixed then
    local last = rawget(_G, "g_LastExpandedResourceGroup")
    local open = table.find_value(groups, "id", last) or groups[1]

    for _, group in ipairs(groups) do
      group.expand(group == open)
    end
  end
end

-- The title of the building's Work Shifts section (sectionWorkshifts), over the first of the rows
-- the game lists under it, whose builders each call this before adding theirs. A failure costs the
-- title alone, its rollover or its icons: it belongs to no one setting, so Validate checks nothing
-- it calls.
local function AddShiftsTitle(window, site)
  if table.find(window, "WhenBuiltTitle", true) then
    return
  end

  M.Guard("build Work Shifts title", function()
    local view = View(site)
    if not view:ShowUIWorkshiftsTitle() then
      return
    end

    local section = InfopanelSection:new({
      WhenBuiltTitle = true,
      Title = T(888354654725), -- Work Shifts
      ShowRightTitle = false,
      Icon = SECTIONS .. "workshifts.png",
      RolloverTitle = T(840230680628), -- Work Shifts
      -- The getter behind the title's own text, <UIWorkshiftsRollover>, which shows raw and logs
      -- nothing once the getter is gone.
      GetRolloverText = GuardedText("draw Work Shifts rollover", function()
        return View(site):GetUIWorkshiftsRollover()
      end),
      -- The colonist and robot icons, once Robots is researched (DLC alan), where the rows offer
      -- Robots.
      OnContextUpdate = M.SETTINGS_BY_KEY.robot_shifts
        and M.Guarded("draw Work Shifts title", function(self)
          UIWorkshiftsTitleUpdate(self, View(site))
        end),
    }, window, site)

    section:OnContextUpdate(site)
  end)
end

-- As the building's Heavy Workload row (sectionWorkshifts).
local function OvertimeRow(window, site, view, class, setting)
  AddShiftsTitle(window, site)

  local control = NewControl(site, setting, {
    hint = T(594802000016, "<left_click> Toggle Heavy Workload"),
    change = function()
      local on = View(site).overtime

      -- Workplace:ToggleOvertime turns it on only where no law forbids it, and off always.
      if on or not ActiveLaws.Policy_HeavyWorkload_Protection then
        local value = not on

        return function(target)
          Params(target).overtime = value
        end
      end
    end,
  })

  AddRow(window, control, {
    title_align = "left",
    update = function(self, view)
      -- Every working shift a Robots one, where the robot_shifts setting is on: sectionWorkshifts
      -- disables the row then, and a disabled row takes no click.
      local robots_only = M.SETTINGS_BY_KEY.robot_shifts
        and view:HasAnyRobotShift()
        and not view:HasShiftInState("open")

      self:SetEnabled(not robots_only)
      self:SetIcon("UI/InfopanelRemaster/infopanel_workshift_time.png")
      self.idIcon:SetColumns(2)
      self.idIcon:SetRows(2)
      self.idIcon:SetColumn(1)
      self.idIcon:SetRow(view.overtime and 2 or 1)
      self:SetTitle(T(701688904107)) -- Heavy Workload
      self:SetTitleRight(view:GetUIOvertimeText())
      self:SetRolloverTitle(T(701688904107)) -- Heavy Workload
      self:SetRolloverText(WithTags(T(435300397929), view)) -- Heavy Workload rollover
    end,
  })
end

-- A shift's state, "open", "closed", or "robots" (DLC alan): the building's GetWorkshiftState,
-- which the game's Ctrl+click compares, where the robot_shifts setting is on. Off, a copy can still
-- carry robot_shifts, which the View returns and the row could not draw nor leave.
local function ShiftState(view, shift)
  if M.SETTINGS_BY_KEY.robot_shifts then
    return view:GetWorkshiftState(shift)
  end
  return view.closed_shifts[shift] and "closed" or "open"
end

local function CanUseRobots(view, workplace)
  return workplace and M.SETTINGS_BY_KEY.robot_shifts and view.CanUseRobots and view:CanUseRobots()
end

-- Night Shift Protection bans colonists from night shifts (UIWorkshiftUpdate, CanCycleToState).
local function NightBanned(view, shift, workplace, training)
  return shift == 3
    and ActiveLaws.Policy_NightWork_Protection
    and (workplace and view.automation == 0 or training)
end

-- The state a click moves the shift to, as the building's CycleWorkshiftState: Open, Closed,
-- Robots, skipping what the building cannot take. A single-shift building moves its shift to the
-- clicked one instead, and a click on that shift switches it between colonists and Robots.
-- Under the Full Automation law a click on the building switches its other shifts along; here it
-- does not, and on completion the game closes the Robots shifts beside a colonist one.
local CYCLE = { open = "closed", closed = "robots", robots = "open" }
local function NextState(view, shift, workplace, training)
  local robots = CanUseRobots(view, workplace)

  local function allowed(state)
    if state == "robots" then
      return robots
    end
    if state == "open" then
      return not NightBanned(view, shift, workplace, training)
        and not (robots and view:IsRobotsOnly())
    end
    return view.active_shift == 0
  end

  local state = ShiftState(view, shift)
  if view.active_shift > 0 and shift ~= view.active_shift then
    return ShiftState(view, view.active_shift)
  end

  local next_state = CYCLE[state]
  while next_state ~= state and not allowed(next_state) do
    next_state = CYCLE[next_state]
  end
  return next_state
end

local function ShiftStates(view)
  local states = {}
  for shift = 1, view.max_shifts do
    states[shift] = ShiftState(view, shift)
  end

  return states
end

local function AllClosed(states)
  for _, state in ipairs(states) do
    if state ~= "closed" then
      return false
    end
  end

  return true
end

-- The key of the shifts' closed slots and how many a shift has: colonists' workplaces, or a
-- training building's visitors. Neither, nil and 0.
local function ShiftSlots(view, class)
  if IsKindOf(class, "Workplace") and view.max_workers > 0 then
    return "closed_workplaces", view.max_workers
  end

  if IsKindOf(class, "TrainingBuilding") and view.max_visitors > 0 then
    return "closed_visitor_slots", view.max_visitors
  end

  return nil, 0
end

-- Writes the shift states, with each changed shift's slots as the building's OpenShift, CloseShift
-- and SetShiftRobots leave them: a closed or Robots shift closes all its colonist slots, an open
-- one none, and a new Robots shift opens all its Robot slots. A shift no longer Robots drops its
-- count of closed Robot slots, as a building's copy does. As they do, closing the last open shift
-- turns the building off, and opening one while all are closed turns it on.
local function SetShiftState(site, shift, state)
  local view, class = View(site)
  local slots_key, max = ShiftSlots(view, class)
  local states = ShiftStates(view)

  local before = table.copy(states)
  if view.active_shift > 0 then -- Single-shift buildings move their shift.
    Params(site).active_shift = shift
    for i = 1, view.max_shifts do
      states[i] = i == shift and state or "closed"
    end
  else
    states[shift] = state
  end

  local closed, slots = {}, slots_key and table.copy(view[slots_key] or empty_table)
  local robots, robot_slots = {}, table.copy(view.closed_robot_slots or empty_table)
  for i = 1, view.max_shifts do
    closed[i] = states[i] == "closed"
    robots[i] = states[i] == "robots"
    if slots and (robots[i] or states[i] ~= before[i]) then
      slots[i] = states[i] ~= "open" and max or 0
    end
    if not robots[i] or before[i] ~= "robots" then
      robot_slots[i] = 0
    end
  end

  if slots_key then
    Params(site)[slots_key] = slots
  end

  if M.SETTINGS_BY_KEY.robot_shifts then
    Params(site).robot_shifts = robots
    Params(site).closed_robot_slots = robot_slots
  end

  Params(site).closed_shifts = closed

  local was_closed, all_closed = AllClosed(before), AllClosed(states)
  if was_closed ~= all_closed then
    Params(site).ui_working = not all_closed
  end
end

-- Worker, trainee or Robot slot icons in a sectionWorkshiftsRow's idWorkers strip
-- (UIWorkshiftUpdate): the first open ones, then closed ones, closed counted in view[key][shift].
local function UpdateSlots(row, site, view, shift, slots)
  local strip = row.idWorkers

  if #strip ~= slots.max then
    strip:DeleteChildren()
    for i = 1, slots.max do
      local person = XTemplateSpawn("InfopanelPerson", strip)
      person.OnPress = empty_func
      person.OnAltPress = Guarded("click slot", function()
        local key = rawget(person, "slots_key")

        -- The game copies a Robots shift's slots only with its state, which a site where only
        -- Robots work shows before any click.
        if key == "closed_robot_slots" then
          SetShiftState(site, shift, "robots")
        end

        local closed = table.copy(View(site)[key] or empty_table)

        closed[shift] = SlotsClosedAfterToggle(closed[shift] or 0, i, slots.max)
        Params(site)[key] = closed
        ObjModified(site)
      end)
    end
    strip:ResolveRelativeFocusOrder()
  end

  strip:SetVisible(slots.max > 0 and not slots.hidden)

  local open = slots.max - ((view[slots.key] or empty_table)[shift] or 0)
  for i, person in ipairs(strip) do
    rawset(person, "slots_key", slots.key)
    SetObjPropertyList(person, slots.props(i <= open))
  end
end

-- Turned on with every shift closed, a building opens its second one (ShiftsBuilding's
-- OnSetUIWorking): the site does the same. Where only Robots work, that shift is theirs, or closes
-- again and turns the building off (EnforceMachineDomeShifts, read in the game's source). The
-- second needs a cheat or another mod: the game lets no workplace be placed there before its Robots
-- are unlocked (MachineDome.lua), so the shift rows do not handle it.
-- A training building's own button opens none (TrainingBuilding's OnSetUIWorking), nor does its
-- site's.
local function PowerShifts(site, on)
  if not on or not M.SETTINGS_BY_KEY.closed_shifts then
    return
  end

  local view, class = View(site)
  if not IsKindOf(class, "ShiftsBuilding") or IsKindOf(class, "TrainingBuilding") then
    return
  end

  if not AllClosed(ShiftStates(view)) then
    return
  end

  local workplace = ShiftSlots(view, class) == "closed_workplaces"
  if not (workplace and M.SETTINGS_BY_KEY.robot_shifts and view:IsRobotsOnly()) then
    SetShiftState(site, 2, "open")
  elseif CanUseRobots(view, workplace) then
    SetShiftState(site, 2, "robots")
  else
    Params(site).ui_working = false
  end
end

-- A shift row's rollover, as UIWorkshiftUpdate's GetRolloverText builds it, without the lines of a
-- running building (a missing crew, the shift's performance).
local function ShiftRollover(view, class, shift, robots)
  local night_banned = NightBanned(view, shift, robots) -- Only a workplace takes Robots.
  local full_automation = ActiveLaws.Policy_RobotUse_FullAutomation

  local items = {
    not robots and T(7360) -- Toggle the current work shift ON or OFF
      or night_banned and T(180242867132) -- The Night Shift, under Night Shift Protection
      or full_automation and T(197322195531) -- ON, OFF or Robots, under Full Automation
      or T(725179235081), -- Set the current work shift to ON, OFF or Robots
  }

  if robots and night_banned and full_automation and not view:IsRobotsOnly() then
    items[#items + 1] = T(864697965208) -- Full Automation's rule
  end

  if IsKindOf(class, "Workplace") then
    if view.active_shift > 0 then
      items[#items + 1] = T(228) -- This building operates on a single work shift
    else
      local crew = T(7361) -- A separate crew for each shift
      items[#items + 1] = robots and T { 335095837268, crew = crew } or crew -- And Robots
    end

    local night = shift == 3 and StatsImpacts.NightShift
    local stats = night and night:Condition(nil, view, shift) and night:GetUIStatText() or ""
    if stats ~= "" then
      items[#items + 1] = ""
      items[#items + 1] = T { 948271635260, stats = stats } -- Night shift: <stats>
    end
  end

  local hours = const.DefaultWorkshifts[shift]
  items[#items + 1] = ""
  items[#items + 1] = T { 7363, number1 = hours[1], number2 = hours[2] } -- Working hours

  local state = ShiftState(view, shift)
  local status = state == "robots" and T(448696100812) -- ROBOTS
    or state == "closed" and T(6771) -- OFF
    or T(6772) -- ON
  items[#items + 1] = T { 7364, status = status } -- Status:<status>

  return table.concat(items, "<newline><left>")
end

-- As the building's Work Shifts rows (UIWorkshiftUpdate), with their worker, trainee or Robot slots
-- (closed_workplaces, closed_visitor_slots, closed_robot_slots).
local function ShiftRows(window, site, view, class, setting)
  local slots_key, max = ShiftSlots(view, class)
  local workplace = slots_key == "closed_workplaces"
  local training = slots_key == "closed_visitor_slots"
  local guard = GuardContext("rollover")

  local function slot_props(is_open)
    return is_open and OPEN_SLOT or CLOSED_SLOT
  end

  AddShiftsTitle(window, site)

  for shift = 1, view.max_shifts do
    local control = NewControl(site, setting, {
      item = shift,
      hint = function(view)
        return CanUseRobots(view, workplace)
            and T(594802000037, "<left_click> Cycle work shift: ON, OFF, Robots")
          or T(594802000038, "<left_click> Toggle work shift")
      end,

      -- A Ctrl+click cycles the shift on each site whose shift is in the clicked one's state, as
      -- the game's shift rows do (CycleWorkshiftState).
      change = function()
        local state = ShiftState(View(site), shift)

        return function(target)
          local view = View(target)

          if ShiftState(view, shift) == state then
            SetShiftState(target, shift, NextState(view, shift, workplace, training))
          end
        end
      end,
    })

    AddRow(window, control, {
      class = "sectionWorkshiftsRow",
      update = function(self, view)
        self.FoldWhenHidden = true
        local robots = CanUseRobots(view, workplace)
        self:SetVisible(not NightBanned(view, shift, workplace, training) or robots)

        local state = ShiftState(view, shift)
        local single_shift = view.active_shift > 0

        self:SetRolloverTitle(ShiftNames[shift])
        self.GetRolloverText = GuardedText(guard, function()
          return ShiftRollover(view, class, shift, robots)
        end)

        if state == "closed" then
          self:SetIcon(SECTIONS .. "workshifts_stop.tga")
          self:SetTitle(
            workplace and single_shift and T(130) -- N/A
              or slots_key and T(7359) -- Stopped Work Shift
              or T {
                6771, -- OFF
                red = TLookupTag("<infopanel_red>"),
                ["/red"] = TLookupTag("</infopanel_red>"),
              }
          )
        else
          self:SetIcon(SECTIONS .. "workshifts_active.tga")
          self:SetTitle(slots_key and "" or T {
            6772, -- ON
            green = TLookupTag("<infopanel_green>"),
            ["/green"] = TLookupTag("</infopanel_green>"),
          })
        end
        self:SetTitleRight("")

        -- The DLC's Robots look.
        local ui_row = state == "robots" and view:GetWorkshiftUIRow(shift)
        if ui_row then
          self:SetIcon(ui_row.icon)
          self:SetTitle(ui_row.title or "")
        end

        UpdateSlots(self, site, view, shift, state == "robots" and {
          key = "closed_robot_slots",
          max = view.max_workers,
          props = function(is_open)
            return view:GetEmptyRobotSlotProps(is_open)
          end,
        } or {
          key = slots_key,
          max = max,
          props = slot_props,
          hidden = state == "closed",
        })
      end,
    })
  end
end

-- As the building's Residents section (sectionResidence, sectionResidenceList).
local function ResidenceSection(window, site, view, class, setting)
  local capacity = view.capacity

  local section = InfopanelSection:new({
    Title = sectionResidence.Title,
    Icon = SECTIONS .. "colonist.png",
    TitleHAlign = "stretch",
    RolloverText = sectionResidence.RolloverText,
  }, window, site)

  local list = XWindow:new(
    { HAlign = "center", LayoutMethod = "HWrap" },
    InfopanelSection.__content(section, site),
    site
  )

  local function closed()
    return Get(site, setting.key, 0)
  end

  for i = 1, capacity do
    InfopanelPerson:new({
      OnPress = empty_func,
      OnAltPress = Guarded("click slot", function()
        local count = SlotsClosedAfterToggle(closed(), i, capacity)

        Params(site)[setting.key] = count > 0 and count or nil
        ObjModified(site)
      end),
    }, list)
  end

  section.OnContextUpdate = Guarded("draw", function(self)
    local open = capacity - closed()

    self:SetTitleRight(Untranslated(open .. " / " .. capacity))

    for i, person in ipairs(list) do
      SetObjPropertyList(person, i <= open and OPEN_HOME or CLOSED_HOME)
    end
  end)

  section:OnContextUpdate(site)
end

-- The construction sites a hub built from site would serve at range: those within it
-- (DroneNode:IsInWorkRange) it connects to, switched on with nothing left to clear (auto_connect,
-- DroneControl's ConnectTaskRequesters), a group by its leader once any member is
-- (ConstructionSite:AddCommandCenter).
local function SitesInRange(site, range)
  local sites, seen = {}, {}
  for _, label in ipairs { "ConstructionSite", "ConstructionSiteWithHeightSurfaces" } do
    for _, other in ipairs(UICity.labels[label] or empty_table) do
      local leader = other.construction_group and other.construction_group[1] or other
      if
        other ~= site
        and other.auto_connect
        and not seen[leader]
        and HexAxialDistance(site, other) <= range
      then
        seen[leader] = true
        sites[#sites + 1] = leader
      end
    end
  end
  return sites
end

-- The game's range sections, by the building class they show on: { class, section }, section
-- holding Title and RolloverText: the game's section class by name, or a table. The last entry is
-- for a range section only the mod knows of.
local RANGE_SECTIONS = {
  { "TriboelectricScrubberBase", "customTriboelectricScrubber" },
  { "SubsurfaceHeaterBase", "customSubsurfaceHeater" },
  { "DroneControl", "sectionServiceArea" },
  { -- customRobotCenterBase builds its section inline.
    "RobotCenterBase",
    {
      Title = T(416358064936), -- Service Area
      RolloverText = T(366908776814), -- Robotics Hub service area rollover
    },
  },
  { -- sectionVegetationPlant builds its section inline.
    "ForestationPlantBase",
    {
      Title = T(11942), -- Plantation area
      RolloverText = T(11941), -- Plantation area rollover, with its range
    },
  },
  {
    false,
    {
      Title = T(994862568830), -- Service area
      RolloverText = T(
        594802000022,
        "Range the building gets when construction completes, in hexes."
      ),
    },
  },
}

-- Adds a slider to section. def: its bounds min and max, its step, its value, and change(value),
-- which runs on each move.
local function AddSlider(section, site, def)
  local slider = InfopanelSlider:new({
    OnScroll = Guarded("scroll", function(self, scroll)
      def.change(scroll)
    end),
    -- The game's handler steps the property named by BindTo, which this slider has none of.
    OnShortcut = Guarded("shortcut", function(self, shortcut, source)
      local steps = shortcut == "RightShoulder" and 1 or shortcut == "LeftShoulder" and -1
      if not steps then
        return XScrollThumb.OnShortcut(self, shortcut, source)
      end
      self:ScrollTo(Clamp(self.Scroll + steps * def.step, def.min, def.max))
      return "break"
    end),
  }, InfopanelSection.__content(section, site), site)

  slider:SetStepSize(def.step)
  slider:SetScrollRange(def.min, def.max)
  slider:SetScroll(def.value)
end

-- As the building's range section (RANGE_SECTIONS); setting.range(view, class) gives min, max.
local function RangeSection(window, site, view, class, setting)
  local min, max = setting.range(view, class)
  local game
  for _, entry in ipairs(RANGE_SECTIONS) do
    game = (not entry[1] or IsKindOf(class, entry[1])) and entry[2]
    if type(game) == "string" then
      game = g_Classes[game] -- A game section class gone in an update leaves the next entry's.
    end
    if game then
      break
    end
  end

  local guard = GuardContext("rollover")
  local section = InfopanelSection:new({
    Title = game.Title,
    TitleRight = Untranslated(tostring(view[setting.key])),
    RolloverHintGamepad = T(253409130526), -- LB / RB: change service radius
    Icon = SECTIONS .. "facility.png",
    -- Built when shown, as the game's tags are: the sites in a hub's range change meanwhile.
    GetRolloverText = GuardedText(guard, function()
      local view = View(site)
      local range = view[setting.key]

      -- A drone hub's GetSelectionRadiusScale reads work_radius, which the site does not store.
      return WithTags(game.RolloverText, view, {
        SelectionRadiusScale = range,
        constructions = IsKindOf(class, "DroneControl") and SitesInRange(site, range),
      })
    end),
  }, window, site)

  AddSlider(section, site, {
    min = min,
    max = max,
    step = 1,
    value = view[setting.key],
    change = function(range)
      Params(site)[setting.key] = range
      section:SetTitleRight(Untranslated(tostring(range)))
      XUpdateRolloverWindow(section)
    end,
  })
end

-- The extender's Uplink section: the game's own (sectionUplink), the one section class the mod
-- spawns, as it reads nothing but its target from its context. That context is a stand-in for the
-- extender, holding the site's target. The section draws once, so its pill, the button naming the
-- target and selecting it, is handed the current one on each of the site's changes.
local function UplinkSection(window, site, view, class, setting)
  local game = g_Classes[setting.section]
  if not game then
    return
  end

  local function Target()
    return M.UplinkTarget(View(site)[setting.key]) or false
  end

  local section = game:new({ WhenBuiltItem = "target" }, window, { uplink = Target() })
  local pill = GetFirstChildOfKind(section, "XTextButton", true)

  -- Raised as the section builds, which leaves it out whole.
  if not pill then
    error("no target button in " .. setting.section)
  end

  -- A window of the mod's own hears the site, so the section keeps every handler it has.
  XContextWindow:new({
    Dock = "ignore",
    OnContextUpdate = Guarded("draw", function()
      pill:SetContext(Target())
    end),
  }, section, site)
end

-- Adds a row whose click opens the game's items dialog beside it, on the building's list idx, with
-- the site as its object (SITE_METHODS, Hooks.lua). picker holds its hints, as for NewControl, and
-- its look, as for AddRow.
local function AddPickerRow(window, site, setting, idx, picker)
  local control = NewControl(site, setting, {
    item = idx,
    broadcast = false,
    hint = picker.hint,
    hint_gamepad = picker.hint_gamepad,
    change = function(step, broadcast, all, win)
      OpenInfopanelItems(site, win, idx)
    end,
  })

  AddRow(window, control, picker)
end

-- As the building's trait slots (sectionTraits).
local function TraitRows(window, site, view, class, setting)
  for n = 1, view.max_traits do
    AddPickerRow(window, site, setting, n, {
      hint = WithTags(T(988789013053), view), -- Trait hint: Change, Ctrl+click Select in all
      hint_gamepad = WithTags(T(958322390788), view), -- Trait hint, gamepad
      update = function(self, view)
        local trait_id = view["trait" .. n]
        local trait = TraitPresets[trait_id]

        self:SetIcon(SECTIONS .. "traits.png")
        self:SetTitle(
          trait_id == "auto" and T { 7421, trait_name = T(669) } -- Trait: <trait_name>, Auto
            or trait and T { 7421, trait_name = trait.display_name } -- Trait: <trait_name>
            or T(7422) -- Select a Trait
        )
        self:SetRolloverTitle(T(594802000024, "Trait When Built"))
        self:SetRolloverText(T(257506711483)) -- Trait rollover
      end,
    })
  end
end

-- The slot count of the farm's crops (sectionCrop) and of ThreeHarvestTypesBuilding.
local HARVEST_SLOTS = 3

-- What the game's harvest sections add to a slot's row, which the functions drawing it write to:
-- the output at its right, and the growth bar, which a site never shows.
local function AddHarvestParts(row)
  row:SetRolloverTemplate("RolloverCropItem")

  XText:new({
    Id = "idCropProduction",
    Dock = "right",
    VAlign = "center",
    FoldWhenHidden = true,
    TextStyle = "FarmCropLine",
    Translate = true,
    Text = Untranslated("<production_text>"),
  }, row.idContent, {})

  XWindow:new({ Id = "idProgress", Dock = "ignore", Visible = false }, row.idContent)
end

-- A row per harvest slot, drawn by the game's own function for the building's: draw(row, view, n).
-- The View answers as a working building with nothing growing yet, so the row shows no growth and
-- no "not working" line.
local function AddHarvestRows(window, site, setting, picker)
  local draw, rollover = GuardContext("draw"), GuardContext("rollover")

  for n = 1, HARVEST_SLOTS do
    AddPickerRow(window, site, setting, n, {
      title_align = "left",
      hint = picker.hint,
      hint_gamepad = picker.hint_gamepad,
      build = AddHarvestParts,
      update = function(self, view)
        local activate = self.OnActivate

        view.working, view.GetNextHarvestIndex = true, empty_func
        self.GetRolloverText = nil -- The last draw's, which a draw that raises would wrap again.
        M.Guard(draw, picker.draw, self, view, n)

        -- The game's opens the items dialog on the building it drew.
        self.OnActivate = activate

        local game = self.GetRolloverText
        self.GetRolloverText = GuardedText(rollover, function()
          return game { context = view } -- UICropUpdate's reads the farm from its row's context.
        end)
      end,
    })
  end
end

-- As the farm's crop slots (sectionCrop).
local function CropRows(window, site, view, class, setting)
  AddHarvestRows(window, site, setting, {
    draw = UICropUpdate,
    hint = WithTags(view:GetTextSelectNewCropRolloverHint(), view),
    hint_gamepad = WithTags(view:GetTextSelectNewCropRolloverHintGamepad(), view),
  })
end

local function DrawPlant(row, view, n)
  UIVegCropUpdate(row, view, n)
  row:SetTitle(view:GetHarvestType(n)) -- The game's title is a tag its row fills from the plant.
end

-- As the plant slots of a Forestation Plant or an Open Farm (sectionVegetationPlant), or the breed
-- slots of a ranch (sectionPasture).
local function HarvestRows(window, site, view, class, setting)
  if IsKindOf(class, "VegetationPlant") then
    AddHarvestRows(window, site, setting, {
      draw = DrawPlant,
      hint = WithTags(T(12633), view), -- Plant hint: Select new crop, Ctrl+click Select in all
      hint_gamepad = WithTags(T(484355656658), view), -- Plant hint, gamepad
    })
    return
  end

  -- Breed hint: Select new breed, Ctrl+click Select in all Outside Ranches or Ranches.
  local open = IsKindOf(class, "OpenPastureBase")

  AddHarvestRows(window, site, setting, {
    draw = UIBreedUpdate,
    hint = open and T(12639) or T(12641),
    hint_gamepad = open and T(12640) or T(12642),
  })
end

-- A recipe slot's rollover, as UIRecipeSlotUpdate's GetRolloverText builds it, without the lines
-- of a running building (time remaining, paused).
local function RecipeRollover(view, recipe)
  local function resources(entries, amount)
    local list = {}
    for _, entry in ipairs(entries) do
      list[#list + 1] = Untranslated {
        " <resource(amount, res)>",
        amount = amount(entry.amount),
        res = entry.resource,
      }
    end
    return TList(list, " ")
  end

  local texts = {}
  if next(recipe.InputResources) then
    texts[#texts + 1] = T {
      139326175734, -- Input <input>
      input = resources(recipe.InputResources, function(amount)
        return amount
      end),
    }
  end
  if next(recipe.OutputResources) then
    texts[#texts + 1] = T {
      271407445811, -- Output <output>
      output = resources(recipe.OutputResources, function(amount)
        return view:GetRecipeOutputAmount(amount)
      end),
    }
  end
  return table.concat(texts, "\n<left>")
end

-- As the building's recipe slots (sectionRecipeProductionBuilding, UIRecipeSlotUpdate).
local function RecipeRows(window, site, view, class, setting)
  for slot, slot_def in ipairs(view.RecipeSlots) do
    local recipes = view:GetRecipes(slot_def.id)

    if recipes and next(recipes) then
      AddPickerRow(window, site, setting, slot, {
        title_align = "left",
        hint = T(342026793024), -- <left_click> Select new recipe
        hint_gamepad = T(472674965919), -- <ButtonA> Select new recipe
        update = function(self, view)
          local recipe = ResourceProductionRecipes[view.selected_recipes[slot]]
          local slot_name = slot_def.display_name
          local icon = recipe and (recipe.Icon or "") ~= "" and recipe.Icon
            or "UI/IconsRemaster/Meals/meal_placeholder.png"

          self:SetIcon(recipe and icon or "UI/InfopanelRemaster/ip_recipe_add.tga")
          self.idIcon:SetColumns(recipe and 2 or 1)
          self:SetTitle(recipe and recipe.DisplayName or (slot_name or "") ~= "" and T {
            195128034728, -- Choose <slot_name> recipe
            slot_name = slot_name,
          } or T(811000765360)) -- Choose a recipe
          self:SetRolloverTitle(recipe and recipe.DisplayName or "")
          -- 852150819594: Select a recipe to produce.
          self:SetRolloverText(recipe and RecipeRollover(view, recipe) or T(852150819594))
        end,
      })
    end
  end
end

-- As the university's Training row (customMartianUniversity).
local function SpecializationRow(window, site, view, class, setting)
  AddPickerRow(window, site, setting, 1, {
    title_align = "left",
    hint = T(703125928773), -- Specialization hint: Select, Ctrl+click Select in all Universities
    hint_gamepad = T(896744390747), -- Specialization hint, gamepad
    update = function(self, view)
      self:SetIcon(SECTIONS .. "traits.png")
      self:SetTitle(T(440284296071)) -- Training
      self:SetTitleRight(view:GetSpecialization())
      self:SetRolloverTitle(T(240)) -- Specialization
      self:SetRolloverText(
        T(241) -- Specialization rollover
      )
    end,
  })
end

-- What each rival pays in Funding for its black market resource, at the site's Export Amount: the
-- section customTradePad lists it in, over the export row, under the Black Market Trading law. It
-- sets nothing: a failure costs it alone, not the row under it.
local function AddBlackMarket(window, site)
  local first = #window + 1

  local ok = M.Guard("build Black Market", function()
    if not ActiveLaws.Policy_BlackMarketTrading then
      return
    end

    local section = InfopanelSection:new({
      WhenBuiltItem = "prices",
      Title = T(741973700326), -- Black Market
      RolloverText = T(771072658397), -- Black Market rollover
      Icon = SECTIONS .. "facility.png",
    }, window, site)

    local content, lines = InfopanelSection.__content(section, site), {}
    for _, rival in ipairs(table.keys(RivalAIs)) do
      local sponsor = MissionSponsors[rival]
      local res = sponsor.black_market_resource
      local line = InfopanelTextValue:new({}, content, site)

      line:SetNameText(T {
        820485519205, -- <icon> <resource(resource)>
        resource = res,
        icon = TLookupTag("<icon_" .. res .. ">"),
      })
      lines[#lines + 1] = { window = line, price = sponsor.black_market_price }
    end

    section.OnContextUpdate = M.Guarded("draw Black Market", function()
      local amount = View(site).TradeAmount

      for _, line in ipairs(lines) do
        line.window:SetValueText(T {
          415300404357, -- <funding(price)>
          price = MulDivRound(line.price, amount, const.ResourceScale),
        })
      end
    end)
    section:OnContextUpdate(site)
  end)

  if not ok then
    for i = #window, first, -1 do
      window[i]:delete()
    end
  end
end

-- A resource row of the pad's (customTradePad), on its picker idx. look: chosen(res) its icon and
-- title with a resource chosen, none its title without, text its rollover.
local function TradeRow(window, site, setting, idx, look)
  AddPickerRow(window, site, setting, idx, {
    hint = T(7604), -- <left_click> Select
    hint_gamepad = T(3545), -- <ButtonA> Select
    update = function(self, view)
      local res = view[setting.key]
      local icon, title = "resource_no_accept.png", look.none

      if res then
        icon, title = look.chosen(res)
      end

      self:SetIcon(SECTIONS .. icon)
      self:SetTitle(title)
      self:SetRolloverText(look.text)
    end,
  })
end

-- As the pad's Black Market section and its export row (customTradePad).
local function ExportRows(window, site, view, class, setting)
  AddBlackMarket(window, site)

  TradeRow(window, site, setting, 1, {
    none = T(11504), -- Choose export resource
    text = T(170747035825), -- Export rollover
    chosen = function(res)
      return res .. "_6.tga", T { 11503, res = res } -- Offering: <resource(res)>
    end,
  })
end

-- As the pad's import row (customTradePad).
local function ImportRow(window, site, view, class, setting)
  TradeRow(window, site, setting, 2, {
    none = T(11506), -- Choose import resource
    text = T(604691162884), -- Import rollover
    chosen = function(res)
      local icon = res == "Funding" and "Funding.png" or res .. "_5.tga"

      return icon, T { 11505, res = res } -- Requesting: <resource(res)>
    end,
  })
end

-- As the pad's Export Amount section (customTradePad).
local function TradeAmountSection(window, site, view, class, setting)
  local meta = class:GetPropertyMetadata(setting.key)

  local section = InfopanelSection:new({
    Title = T(701791429323), -- Export Amount
    RolloverText = T(988022647874), -- Export Amount rollover
    RolloverHintGamepad = T(11553), -- LB / RB: change export amount
    Icon = SECTIONS .. "facility.png",
    OnContextUpdate = Guarded("draw", function(self)
      self:SetTitleRight(WithTags(T(475305973923), View(site))) -- <resource(TradeAmount)>
    end),
  }, window, site)

  AddSlider(section, site, {
    min = meta.min,
    max = meta.max,
    step = meta.step,
    value = view[setting.key],
    change = function(amount)
      Params(site)[setting.key] = amount
      ObjModified(site) -- The Black Market's prices follow.
    end,
  })
  section:OnContextUpdate(site)
end

-- As a landed rocket's Refuel row (customUniversalRocket), drawn by the rocket's own update on the
-- site's rocket as it stands once built: landed, with no destination and no fuel. The update writes
-- the row's hints too.
local function RefuelRow(window, site, view, class, setting)
  local control = CycleControl(site, setting, {
    hint = function(_, row)
      return row.RolloverHint
    end,
    hint_gamepad = function(_, row)
      return row.RolloverHintGamepad
    end,
  })

  control.alt = false -- The game's row takes no right click.

  AddRow(window, control, {
    update = function(self, view)
      local landed = setmetatable({
        working = true,
        command = "CmdWaitOrder",
      }, { __index = view })

      landed:UIUpdateRefuelRow(self)
    end,
  })
end

local function Queued(view, id)
  local queued = view.queued_upgrades
  return queued and queued[id] or false
end

-- A queued upgrade's rollover: the game's (UISetupUpgradeButtonRollover) with its status saying
-- when construction starts.
local function QueuedRollover(view, tier, id)
  local status = T(594802000048, "Upgrade construction starts when the building is complete.")
  local costs, available = view:GetCostsTArray(id)
  if costs ~= "" then
    status = status .. "\n" .. T(7516) .. costs .. "\n" .. T(11433) .. available -- Cost, Available
  end

  return Untranslated {
    "<description><newline><newline><status>",
    description = view:GetUpgradeDescription(tier),
    status = status,
  }
end

-- As the building's upgrade sections (sectionUpgrades): one row per upgrade the colony has
-- unlocked, in the template's order, a queued one drawn as under construction on the lit
-- background.
local function UpgradeRows(window, site, view, class, setting)
  local guard = GuardContext("rollover")

  for tier = 1, #(view.upgrades or empty_table) do
    local id = view:GetUpgradeID(tier)

    if UIColony:IsUpgradeUnlocked(id) then
      local control = NewControl(site, setting, {
        item = id,
        hint = T(981073571813), -- <left_click> Toggle
        change = function()
          local queue = not Queued(View(site), id)

          return function(target)
            local queued = table.copy(View(target).queued_upgrades or empty_table)
            queued[id] = queue or nil
            Params(target).queued_upgrades = next(queued) and queued or nil
          end
        end,
      })

      local row = AddRow(window, control, {
        title_align = "left",
        update = function(self, view)
          local queued = Queued(view, id)
          local icon = view:GetUpgradeIcon(tier) or "UI/IconsRemaster/Upgrades/amplify_01"

          self:SetIcon(queued and (icon:gsub("_01", "_02")) or icon)
          self:SetIconBack(SECTIONS .. (queued and "ip_sections_on.png" or "ip_sections_base.png"))
          self:SetTitle(T { 11444, name = view:GetUpgradeDisplayName(tier) }) -- Upgrade: <name>
          self:SetTitleRight(YesNo(queued))
        end,
      })

      -- Installed once, as sectionUpgrades does. The game's hints start or cancel the upgrade's
      -- construction: the row keeps its own.
      M.Guard(guard, UISetupUpgradeButtonRollover, row, view, tier)
      row.GetRolloverHint, row.GetRolloverHintGamepad = nil, nil

      local game = row.GetRolloverText
      row.GetRolloverText = GuardedText(guard, function(win)
        return Queued(view, id) and QueuedRollover(view, tier, id) or game(win)
      end)
    end
  end
end

M.HARVEST_SLOTS = HARVEST_SLOTS
M.PolicyRow = PolicyRow
M.StorageModeRow = StorageModeRow
M.ResourceRows = ResourceRows
M.OvertimeRow = OvertimeRow
M.ShiftRows = ShiftRows
M.PowerShifts = PowerShifts
M.ResidenceSection = ResidenceSection
M.RangeSection = RangeSection
M.UplinkSection = UplinkSection
M.TraitRows = TraitRows
M.CropRows = CropRows
M.HarvestRows = HarvestRows
M.RecipeRows = RecipeRows
M.SpecializationRow = SpecializationRow
M.ExportRows = ExportRows
M.ImportRow = ImportRow
M.TradeAmountSection = TradeAmountSection
M.RefuelRow = RefuelRow
M.UpgradeRows = UpgradeRows
