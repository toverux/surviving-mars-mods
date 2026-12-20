-- When Built: the panel rows. Row builders take (window, site, view, class, setting) and draw like
-- the building's own infopanel controls, named beside each. Their callbacks run under Guard, named
-- after M.row_context, the setting AddSections is building (Hooks.lua).

local M = WhenBuilt
local Matches, View, Params, Get, NextValue, SlotsClosedAfterToggle =
  M.Matches, M.View, M.Params, M.Get, M.NextValue, M.SlotsClosedAfterToggle

local SECTIONS = "UI/IconsRemaster/Sections/"
local IPBUTTONS = "UI/IconsRemaster/IPButtons/"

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

-- The game's button icons are two-column sprites (idle, rollover) with an upright hex baked in,
-- unlike a row's icon. Images/Buttons holds the glyph of each, cut out of its sprite, to draw on
-- the section hex named here, the one of its sprite's colour.
local BUTTON_BACKS = {
  normal_priority = "base",
  high_priority = "base",
  urgent_priority = "base",
  turn_off = "on",
  turn_on = "off",
  turn_warning = "limit",
  specialization_all = "base",
  specialization_off = "base",
  specialization_on = "base",
  colonists_all = "base",
  colonists_accept = "base",
  tourist = "base",
  shuttle_allowed = "on",
  shuttle_forbidden = "off",
  shuttle_transport_all = "base",
  shuttle_transport_cargo = "base",
  shuttle_transport_people = "base",
  open = "base",
  close = "base",
  link_drone_hub_extender = "base",
  cancel = "on",
}

-- Shows a button's icon (the game's sprite path) as a row icon; a sprite without a glyph draws as
-- it is, with its own hex.
local function SetButtonIcon(row, icon)
  local name = icon:match("([%w_]+)%.%a+$")
  local back = BUTTON_BACKS[name]

  if back then
    row:SetIcon(M.IMAGES .. "Buttons/" .. name .. ".png")
    row:SetIconBack(SECTIONS .. "ip_sections_" .. back .. ".png")
    row.idIcon:SetColumns(1)
    return
  end
  row:SetIconBack("")
  row:SetIcon(icon)
  row.idIcon:SetColumns(2)
  row.idIcon:SetColumn(1)
end

local function YesNo(value)
  return value and T(1138) or T(1139) -- Yes, No
end

local function OnOff(value)
  return value and T(471481748053) or T(561095844673) -- On, Off
end

-- Guards a callback under the row being built.
local function Guarded(phase, fn)
  return M.Guarded(phase .. " " .. (M.row_context or "row"), fn)
end

-- A text (a T object) with its tags filled as the building's would be: from params, the tags the
-- mod computes, then from the View, then from the rollover's context, the site. Wrapped by id: the
-- game fills the tags of a wrapped T object from its own context first, ahead of params.
local function WithTags(text, view, params)
  -- A fresh table, so a table passed by mistake (View's class) is never written into.
  local t = table.copy(params)

  t[1], t[2], t[3] = TGetID(text), TDevModeGetEnglishText(text), view
  return T(t)
end

-- Takes a text, or a function of the View returning one.
local function Text(text, view)
  if type(text) == "function" then
    return text(view)
  end
  return text
end

-- Game names a row reads beside its setting, under one Guard context: a break costs only the Ctrl
-- line or the Ctrl+click, with one log line, and the row keeps working.
local function CtrlHeld()
  local ok, held = M.Guard("broadcast", IsMassUIModifierPressed)
  return ok and held
end

local function BuiltOnlyOnce(site)
  local ok, once = M.Guard("broadcast", site.CanBuildOnlyOnce, site)
  return ok and once
end

local function ShiftHeld()
  local ok, held = M.Guard("all resources", terminal.IsKeyPressed, const.vkShift)
  return ok and held
end

-- A clickable row; row.update(self, view) draws it from a fresh View.
-- row.change(step, win, all, broadcast) (step 1 on left click or the gamepad's A, -1 on right
-- click; win is the row; broadcast: Ctrl or the gamepad's Y held) returns the edit to make, a
-- function of the site, which under broadcast it makes on every site of the building (M.Broadcast),
-- as the game's rows do. row.all: Shift+click and the gamepad's X pass all, as on the game's
-- storage rows. row.alt_alone: a right click edits the clicked site alone, Ctrl held or not.
-- row.alt_x: the gamepad's X makes the right click. row.broadcast, as the SETTINGS field: a label
-- to reach instead, or false for a row that does neither, a picker (its items do it) or a control
-- the game does not broadcast. row.hint and row.hint_gamepad, texts or functions of the View, are
-- its hints without the broadcast lines, which follow them, row.hint_gamepad in place of the Change
-- line; a row whose update blanks its hint gets none. Under row.own_hints they are the game's own,
-- broadcast lines included, and the row takes no right click, as the game's storage row
-- (XSection:OnAltActivate is empty). Returns the row.
local function AddRow(parent, site, row)
  local broadcasts = row.broadcast ~= false

  local function Click(self, step, broadcast, all)
    local edit = row.change(step, self, all, broadcasts and broadcast)
    if edit then
      M.Broadcast(site, broadcasts and broadcast, edit, row.broadcast)
    end
  end

  local name = row.broadcast and T(542298613180, "Dome")
    or BuildingTemplates[site.building_class].display_name

  -- The game drops these lines on a building built only once, but not on the dome rows.
  local hints = broadcasts and not row.own_hints and (row.broadcast or not BuiltOnlyOnce(site))

  local win = g_Classes[row.class or "InfopanelActiveSection"]:new({
    TitleHAlign = row.title_align or "center",
    OnContextUpdate = Guarded("draw", function(self)
      local view = View(site)
      -- The Y line follows this, not what update sets: a toggle's game update writes its own.
      local hint_gamepad = Text(row.hint_gamepad, view) or T(594802000047, "<ButtonA> Change")

      self:SetRolloverHint(Text(row.hint, view)) -- row.update may set its own.
      self:SetRolloverHintGamepad(hint_gamepad)
      row.update(self, view)

      if hints and self:GetRolloverHint() ~= "" then
        self:SetRolloverHint(T {
          594802000044,
          "<hint><newline><em>Ctrl + <left_click></em> Set for all <name> sites",
          hint = self:GetRolloverHint(),
          name = name,
        })
        self:SetRolloverHintGamepad(T {
          594802000050,
          "<hint><newline><ButtonY> Set for all <name> sites",
          hint = hint_gamepad,
          name = name,
        })
      end
    end),
    OnActivate = Guarded("click", function(self, context, gamepad)
      Click(self, 1, not gamepad and CtrlHeld(), not gamepad and row.all and ShiftHeld())
    end),
    OnAltActivate = Guarded("click", function(self, context, gamepad)
      if not gamepad and not row.own_hints then
        Click(self, -1, not row.alt_alone and CtrlHeld())
      elseif gamepad and broadcasts then
        Click(self, 1, true)
      end
    end),
  }, parent, site)

  if row.all or row.alt_x then
    local Shortcut = Guarded("click", function(self, shortcut)
      if shortcut == "ButtonX" and self.enabled then
        if row.all then
          Click(self, 1, false, true)
        else
          Click(self, -1, false)
        end
        return "break"
      end
    end)

    win.OnShortcut = function(self, shortcut, source)
      return Shortcut(self, shortcut) or InfopanelActiveSection.OnShortcut(self, shortcut, source)
    end
  end

  win:OnContextUpdate(site)
  return win
end

-- A row cycling the setting through its values; a Ctrl+click sets the clicked site's new value on
-- the other sites the setting applies to (setting.broadcast: a wider label, or false).
local function AddCycleRow(window, site, setting, row)
  row.broadcast = setting.broadcast
  row.change = function(step)
    local value = NextValue(setting, View(site)[setting.key], step)

    return function(target)
      local view, class = View(target)
      if view and Matches(setting, view, class) then
        Params(target)[setting.key] = value
      end
    end
  end

  AddRow(window, site, row)
end

local function NotifyRow(window, site, view, class, setting)
  AddCycleRow(window, site, setting, {
    title_align = "left",
    hint = T(981073571813), -- <left_click> Toggle
    update = function(self, view)
      self:SetIcon(M.IMAGES .. (view.notify and "notify_on.png" or "notify.png"))
      self:SetIconBack(SECTIONS .. (view.notify and "ip_sections_on.png" or "ip_sections_base.png"))
      self:SetTitle(T(594802000007, "Notify When Built"))
      self:SetTitleRight(YesNo(view.notify))
      self:SetRolloverTitle(T(594802000008, "Notify When Built"))
      self:SetRolloverText(
        T(
          594802000009,
          "Show a notification when construction completes. Click it to view the building."
        )
      )
    end,
  })
end

-- As the building's priority button (ipBuilding).
local function PriorityRow(window, site, view, class, setting)
  AddCycleRow(window, site, setting, {
    title_align = "left",
    -- <left_click> Increase priority <right_click> Decrease priority<binding>, with no shortcut
    -- line: the priority shortcut, pressed on a site, sets the site's construction priority.
    hint = T { 567899375279, binding = "" },
    update = function(self, view)
      SetButtonIcon(
        self,
        IPBUTTONS
          .. (
            ({ "normal_priority.png", "high_priority.png" })[view.priority]
            or "urgent_priority.png"
          )
      )
      self:SetTitle(T(172)) -- Priority
      self:SetTitleRight(view:GetUIPriority())
      self:SetRolloverTitle(T(594802000011, "Priority When Built"))
      self:SetRolloverText(WithTags(T(370449987367), view)) -- Priority rollover
    end,
  })
end

-- A building's top-bar toggle button (InfopanelButton) as a row: the button's own class gives its
-- static look (setting.button.class), its OnContextUpdate and the building's <toggle>_Update its
-- state. setting.button.status names the status getter (Get<status>) shown on the right, else
-- On/Off. The rollover is bound to the View (WithTags) last, as <toggle>_Update may replace it.
local function ButtonRow(window, site, view, class, setting)
  local button = setting.button
  local vanilla = button.class and g_Classes[button.class]

  AddCycleRow(window, site, setting, {
    title_align = "left",
    update = function(self, view)
      local value = view[setting.key]
      local status = button.status and view["Get" .. button.status](view) or OnOff(value)

      self:SetIcon(vanilla and vanilla.Icon or "")
      self:SetRolloverTitle(button.title or vanilla.RolloverTitle)
      self:SetRolloverText(button.text or vanilla.RolloverText)

      if vanilla and vanilla.OnContextUpdate ~= InfopanelButton.OnContextUpdate then
        vanilla.OnContextUpdate(self, view)
      end

      local update = view[setting.toggle .. "_Update"]
      if update then
        update(view, self)
      end

      self:SetRolloverText(WithTags(self:GetRolloverText(), view))
      SetButtonIcon(self, self.idIcon:GetImage()) -- The row keeps its icon on idIcon.
      self:SetRolloverHint(T(981073571813)) -- <left_click> Toggle
      self:SetTitle(self:GetRolloverTitle())
      self:SetTitleRight(status)
    end,
  })
end

-- A row drawn like the dome's own policy rows (sectionDome): setting.looks[value] = { icon, back,
-- title, color, text }, value being what setting.shows returns, or the setting's value;
-- setting.title and the look's text its rollover. A title or text may be a function of the View.
-- Under setting.overridden, the row has no hints.
local function PolicyRow(window, site, view, class, setting)
  AddCycleRow(window, site, setting, {
    hint = T(594802000014, "<left_click> Change"),
    update = function(self, view)
      local value = view[setting.key]
      if setting.shows then
        value = view[setting.shows](view)
      end

      local look = setting.looks[value]
      self:SetIcon(SECTIONS .. look[1])
      self:SetIconBack(SECTIONS .. look[2])
      self:SetTitle(Text(look[3], view))
      self:SetRolloverImageColor(look[4], true)
      self:SetRolloverTitle(Text(setting.title, view))
      self:SetRolloverText(Text(look[5], view))

      if setting.overridden and setting.overridden(view) then
        self:SetRolloverHint("")
        self:SetRolloverHintGamepad("")
      end
    end,
  })
end

-- As the depot's storage row (sectionStorageRow), drawn by the depot's own functions.
local function StorageModeRow(window, site, view, class, setting)
  local res = view.storable_resources[1] -- As MechanizedDepot:GameInit sets resource.

  AddCycleRow(window, site, setting, {
    title_align = "left",
    hint = T(
      594802000015,
      "<left_click> Select next storage mode <right_click> Select previous storage mode"
    ),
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
-- Shift+click and the gamepad's X set every resource where the building's row does. Its hints are
-- the building's GetStorageRowHints under storage_row_hint, the row's own otherwise.
local function ResourceRow(window, site, view, setting, res)
  local name = Resources[res].display_name
  local cycle = { values = setting.modes }

  return AddRow(window, site, {
    title_align = "left",
    broadcast = setting.broadcast,
    all = view.storage_row_hint,
    own_hints = true,
    update = function(self, view)
      -- A depot row (storage_row_hint) never reads sectionStorageRow, which only the station
      -- setting's check names: a game update renaming it leaves the depot rows drawing.
      local hint, hint_gamepad
      if view.storage_row_hint then
        hint, hint_gamepad = view:GetStorageRowHints()
      else
        hint, hint_gamepad = sectionStorageRow.RolloverHint, sectionStorageRow.RolloverHintGamepad
      end

      local style = view[setting.mode](view, res) == setting.modes[#setting.modes]
          and "InfopanelResourceNoAccept"
        or "InfopanelResourceAccept"

      self:SetIcon(view:GetResAcceptIcon(res))
      self:SetIconBack(SECTIONS .. "ip_sections_base.png")
      self.idSectionTitle:SetTextStyle(style)
      self:SetTitle(name)
      self:SetRolloverTitle(name)
      self:SetRolloverText(view:ResourceRolloverText(res))
      self:SetRolloverHint(WithTags(hint, view))
      self:SetRolloverHintGamepad(WithTags(hint_gamepad, view))
    end,
    change = function(step, _, all)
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

-- As the building's Heavy Workload row (sectionWorkshifts).
local function OvertimeRow(window, site, view, class, setting)
  AddRow(window, site, {
    title_align = "left",
    hint = T(594802000016, "<left_click> Toggle Heavy Workload"),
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
    change = function(step)
      local on = View(site).overtime

      -- Workplace:ToggleOvertime turns it on only where no law forbids it, and off always.
      if step > 0 and (on or not ActiveLaws.Policy_HeavyWorkload_Protection) then
        local value = not on

        return function(target)
          Params(target).overtime = value
        end
      end
    end,
  })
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
-- The Full Automation law, which switches every shift along, is the game's to apply on completion.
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

-- Writes the shift states, with each changed shift's slots as the building's OpenShift, CloseShift
-- and SetShiftRobots leave them: a closed or Robots shift closes all its colonist slots, an open
-- one none, and a new Robots shift opens all its Robot slots.
local function SetShiftState(site, shift, state, slots_key, max)
  local view = View(site)
  local states = {}
  for i = 1, view.max_shifts do
    states[i] = ShiftState(view, i)
  end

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
    if states[i] ~= before[i] then
      if slots then
        slots[i] = states[i] ~= "open" and max or 0
      end
      if robots[i] then
        robot_slots[i] = 0
      end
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
end

-- As the building's Work Shifts rows (UIWorkshiftUpdate), with their worker, trainee or Robot slots
-- (closed_workplaces, closed_visitor_slots, closed_robot_slots).
local function ShiftRows(window, site, view, class, setting)
  local workplace = IsKindOf(class, "Workplace") and view.max_workers > 0
  local training = IsKindOf(class, "TrainingBuilding") and view.max_visitors > 0
  local slots_key = workplace and "closed_workplaces" or training and "closed_visitor_slots"
  local max = workplace and view.max_workers or training and view.max_visitors or 0

  local function slot_props(is_open)
    return is_open and OPEN_SLOT or CLOSED_SLOT
  end

  for shift = 1, view.max_shifts do
    AddRow(window, site, {
      class = "sectionWorkshiftsRow",
      update = function(self, view)
        self.FoldWhenHidden = true

        self:SetRolloverHint(
          CanUseRobots(view, workplace)
              and T(594802000037, "<left_click> Cycle work shift: ON, OFF, Robots")
            or T(594802000038, "<left_click> Toggle work shift")
        )
        self:SetVisible(
          not NightBanned(view, shift, workplace, training) or CanUseRobots(view, workplace)
        )

        local state = ShiftState(view, shift)
        local single_shift = view.active_shift > 0

        -- The game's shift rows have no rollover: the row shows its Work Shifts title's.
        self:SetRolloverTitle(ShiftNames[shift])
        self:SetRolloverText(view:GetUIWorkshiftsRollover())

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

      -- A Ctrl+click cycles the shift on each site whose shift is in the clicked one's state, as
      -- the game's shift rows do (CycleWorkshiftState).
      change = function(step)
        if step > 0 then
          local state = ShiftState(View(site), shift)

          return function(target)
            local view = View(target)

            if ShiftState(view, shift) == state then
              SetShiftState(
                target,
                shift,
                NextState(view, shift, workplace, training),
                slots_key,
                max
              )
            end
          end
        end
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

  local guard = "rollover " .. (M.row_context or "row")
  local section = InfopanelSection:new({
    Title = game.Title,
    TitleRight = Untranslated(tostring(view[setting.key])),
    Icon = SECTIONS .. "facility.png",
    -- Built when shown, as the game's tags are: the sites in a hub's range change meanwhile.
    GetRolloverText = function()
      local ok, text = M.Guard(guard, function()
        local view = View(site)
        local range = view[setting.key]

        -- A drone hub's GetSelectionRadiusScale reads work_radius, which the site does not store.
        return WithTags(game.RolloverText, view, {
          SelectionRadiusScale = range,
          constructions = IsKindOf(class, "DroneControl") and SitesInRange(site, range),
        })
      end)
      return ok and text or ""
    end,
  }, window, site)

  local slider = InfopanelSlider:new({
    OnScroll = Guarded("scroll", function(self, scroll)
      Params(site)[setting.key] = scroll
      section:SetTitleRight(Untranslated(tostring(scroll)))
      XUpdateRolloverWindow(section)
    end),
    -- The game's handler steps the property named by BindTo, which this slider has none of.

    OnShortcut = Guarded("shortcut", function(self, shortcut, source)
      local step = shortcut == "RightShoulder" and 1 or shortcut == "LeftShoulder" and -1
      if not step then
        return XScrollThumb.OnShortcut(self, shortcut, source)
      end
      self:ScrollTo(Clamp(self.Scroll + step, min, max))
      return "break"
    end),
  }, InfopanelSection.__content(section, site), site)

  slider:SetScrollRange(min, max)
  slider:SetScroll(view[setting.key])
end

-- Clears the site's interaction_mode where no link mode runs on it: a save keeps the field and
-- drops the mode, which the game's link mode would then read as running.
local function DropStaleLinkMode(site)
  if site.interaction_mode and not GetUnitControlDlg(site) then
    site.interaction_mode = false
  end
end

-- The extender's Uplink section (sectionUplink) and its Link button (customDroneHubExtender) as one
-- row: the section's title and target, the button's icon, text, and action, which runs the game's
-- link mode with the site as its controlled unit.
-- The site answers the mode as a built extender does (the link methods, Hooks.lua). The row takes
-- no Ctrl+click, as the button does not.
local function UplinkRow(window, site, view, class, setting)
  AddRow(window, site, {
    title_align = "left",
    broadcast = false,
    hint = InfopanelButton.RolloverHint,
    hint_gamepad = InfopanelButton.RolloverHintGamepad,
    update = function(self, view)
      local target = M.UplinkTarget(view[setting.key])

      DropStaleLinkMode(site)
      view[setting.toggle .. "_Update"](site, self)
      SetButtonIcon(self, self.idIcon:GetImage())
      self:SetTitle(sectionUplink.Title)
      self:SetTitleRight(target and target:GetDisplayName() or T(836581396126)) -- No Uplink
      self:SetRolloverTitle(T(957705978986)) -- Uplink
      self:SetRolloverText(T(12867)) -- Link extender rollover
    end,
    change = function(step)
      if step > 0 then
        DropStaleLinkMode(site)
        View(site)[setting.toggle](site)
      end
    end,
  })
end

-- Picker rows open the game's items dialog with the site as its object (see SITE_METHODS); row
-- holds the hints and update, as for AddRow.
local function AddPickerRow(window, site, idx, row)
  row.title_align = "left"
  row.broadcast = false
  row.change = function(step, win)
    if step > 0 then
      OpenInfopanelItems(site, win, idx)
    end
  end

  AddRow(window, site, row)
end

-- On a site's dialog, a trait's rollover leaves out the double-click and the gamepad's X, which the
-- guard blocks there (Hooks.lua).
local function DropSelectHint(list)
  for _, item in ipairs(list) do
    if item.rollover then
      item.rollover.hint = nil
      item.rollover.gamepad_hint = T(7580) -- <DPadLeft> Change value <DPadRight>
    end
  end
end

-- The dialog's object lists its categories from copies of its properties, whose items drop the
-- select colonists line. Its lists fill on their first layout (XContentList:Measure), after this.
local function DropSelectHints(dlg)
  local context, props = dlg.context, {}

  for i, prop in ipairs(context:GetProperties()) do
    local items = prop.items

    props[i] = table.copy(prop)
    props[i].items = items
      and function(obj)
        local list = items(obj)

        -- The game lists a category page through this, unguarded (FilterTable).
        M.Guard("traits rollover", DropSelectHint, list)
        return list
      end
  end

  context.GetProperties = function()
    return props
  end
end

-- Set for all: the dialog's object names its reach in the header, and its APPLY, which the site's
-- ApplyTraitsFilter makes on every Dome site (Hooks.lua), is enabled while it would change any Dome
-- site's filter, the clicked one's included, a trait's state included (the game's rule compares the
-- traits alone). CLOSE asks under the game's rule, an edit not applied.
local function SetForAll(dlg, site)
  local context, setting = dlg.context, M.SETTINGS_BY_KEY.traits_filter

  -- Whether a Dome site's filter differs from the one APPLY writes: on a category page, the site's
  -- with that category's traits replaced (TraitsObject:ApplyDomeFilter).
  local function Differs(self, category_id)
    local result = self.filter
    if category_id then
      result = table.copy(site.traits_filter)
      for id, trait in pairs(TraitPresets) do
        if trait.group == category_id then
          result[id] = self.filter[id]
        end
      end
    end

    for _, target in ipairs(M.LabelSites(site, setting.broadcast)) do
      local view, class = View(target)
      if
        view
        and Matches(setting, view, class)
        and not table.equal_values(view.traits_filter, result)
      then
        return true
      end
    end

    return false
  end

  local function CanApplyToAll(self, category_id)
    local ok, differs = M.Guard("set for all", Differs, self, category_id)
    if ok then
      return differs
    end
    return TraitsObject.CanApplyFilter(self, category_id)
  end

  dlg:ActionById("apply").ActionName = T(594802000054, "APPLY TO ALL SITES")
  dlg:ActionsUpdated()

  context.WhenBuiltSetForAll = true
  context.GetDomeName = function() -- As TraitsObject:GetDomeName, on the dome's display name.
    return GetCargoSumTitle(T {
      594802000053,
      "Set for all <name> sites",
      name = T(542298613180), -- Dome
    })
  end
  context.CanApplyFilter = CanApplyToAll
  context.WaitAskToApplyTraitsFilter = function(self)
    self.CanApplyFilter = nil
    TraitsObject.WaitAskToApplyTraitsFilter(self)
    self.CanApplyFilter = CanApplyToAll
  end
  ObjModified(context) -- Redraws the header, which the dialog drew on open.
end

-- Community:OpenFilterTraits's steps, run here: called on the site, it would lift the quarantine on
-- the site object, not in its settings. The site is the dialog's dome (DomeTraits:Open selects and
-- frames it), holding for the dialog's life the dome fields the dialog reads: a copy of its filter
-- and no colonists. The dialog's APPLY calls site:ApplyTraitsFilter (Hooks.lua); under broadcast,
-- it sets the filter on every Dome site (SetForAll).
local function OpenTraitsFilter(site, broadcast)
  -- The camera the dialog's Close returns to: the one before any filter dialog opened.
  local camera = DomeTraitsCameraParams or { GetCamera() }
  DomeTraitsCameraParams = false
  CloseDialog("DomeTraits")

  site.traits_filter = table.copy(View(site).traits_filter)
  site.labels = { Colonist = {} }

  local dlg = OpenDialog("DomeTraits", nil, {
    dome = site,
    filter = site.traits_filter,
    colonists = site.labels.Colonist,
  })

  -- Opening the filter lifts the quarantine.
  Params(site).accept_colonists = true
  DomeTraitsCameraParams = camera

  if HintsEnabled ~= "off" then
    HintTrigger("HintFilters")
  end

  -- PREVIOUS/NEXT DOME cycle the built domes (CycleFilterTraits).
  for _, id in ipairs { "prev", "next" } do
    local action = dlg:ActionById(id)

    if action then
      dlg:RemoveAction(action)
    end
  end
  DropSelectHints(dlg)

  if broadcast then
    SetForAll(dlg, site)
  end
end

-- Every way the dialog closes ends in XDialog:Done, which sends DialogClose: the site drops the
-- dome fields, and its panel redraws with the quarantine lifted.
local function DropDomeFields(dlg)
  local site = dlg.context.dome

  if IsKindOf(site, "ConstructionSite") then
    site.traits_filter, site.labels = nil, nil
    ObjModified(site)
  end
end

function OnMsg.DialogClose(dlg)
  if IsKindOf(dlg, "DomeTraits") then
    M.Guard("traits filter close", DropDomeFields, dlg)
  end
end

-- As the dome's Filter by Traits button (sectionDome): a click opens the game's dialog on the site,
-- a Ctrl+click opens it to set the filter on every Dome site. A right click, Ctrl held or not, and
-- the gamepad's X clear the clicked site's filter.
local function TraitsFilterRow(window, site, view, class, setting)
  AddRow(window, site, {
    title_align = "left",
    broadcast = setting.broadcast,
    alt_alone = true,
    alt_x = true,
    hint = function(view)
      local activate = T { 10947, hint = "" } -- <left_click><hint> Activate
      return next(view.traits_filter)
          and T { 594802000051, "<hint><newline><right_click> Clear filter", hint = activate }
        or activate
    end,
    hint_gamepad = function(view)
      local open = T { 827604137453, hint = T(362) } -- <ButtonA> <hint>, Filter by Traits
      return next(view.traits_filter)
          and T { 594802000052, "<hint><newline><ButtonX> Clear filter", hint = open }
        or open
    end,
    change = function(step, win, all, broadcast)
      if step > 0 then
        OpenTraitsFilter(site, broadcast)
      elseif next(View(site).traits_filter) then
        return function(target)
          Params(target).traits_filter = nil
        end
      end
    end,
    update = function(self, view)
      local count = table.count(view.traits_filter)

      SetButtonIcon(self, IPBUTTONS .. "colonists_accept.png")
      self:SetTitle(T(362)) -- Filter by Traits
      self:SetTitleRight(
        count > 0 and T { 594802000049, "<count> set", count = count } or T(6761) -- None
      )
      self:SetRolloverTitle(T(362))
      self:SetRolloverText(T(363)) -- Filter by Traits rollover
    end,
  })
end

-- As the building's trait slots (sectionTraits).
local function TraitRows(window, site, view)
  for n = 1, view.max_traits do
    AddPickerRow(window, site, n, {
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

local CROP_SLOTS = 3 -- sectionCrop's slot count.

-- As the farm's crop slots (sectionCrop, UICropUpdate).
local function CropRows(window, site, view)
  for n = 1, CROP_SLOTS do
    AddPickerRow(window, site, n, {
      hint = WithTags(view:GetTextSelectNewCropRolloverHint(), view),
      hint_gamepad = WithTags(view:GetTextSelectNewCropRolloverHintGamepad(), view),
      update = function(self, view)
        local crop = view:GetCrop(n)

        self:SetIcon(crop and crop.icon or "UI/IconsRemaster/Buildings/crops_empty.tga")
        self.idIcon:SetColumns(2)
        self:SetTitle(crop and crop.DisplayName or view:GetTextSelectNewCrop())
        self:SetRolloverTitle(T(594802000026, "Crop When Built"))
        self:SetRolloverText(crop and crop.Desc or view:GetTextNoCropRollover())
      end,
    })
  end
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
local function RecipeRows(window, site, view)
  for slot, slot_def in ipairs(view.RecipeSlots) do
    local recipes = view:GetRecipes(slot_def.id)

    if recipes and next(recipes) then
      AddPickerRow(window, site, slot, {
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
          self:SetRolloverTitle(T(594802000028, "Recipe When Built"))
          -- 852150819594: Select a recipe to produce.
          self:SetRolloverText(recipe and RecipeRollover(view, recipe) or T(852150819594))
        end,
      })
    end
  end
end

-- As the university's Training row (customMartianUniversity).
local function SpecializationRow(window, site)
  AddPickerRow(window, site, 1, {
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
local function UpgradeRows(window, site, view)
  local guard = "rollover " .. (M.row_context or "row")

  for tier = 1, #(view.upgrades or empty_table) do
    local id = view:GetUpgradeID(tier)

    if UIColony:IsUpgradeUnlocked(id) then
      local row = AddRow(window, site, {
        title_align = "left",
        hint = T(981073571813), -- <left_click> Toggle
        update = function(self, view)
          local queued = Queued(view, id)
          local icon = view:GetUpgradeIcon(tier) or "UI/IconsRemaster/Upgrades/amplify_01"

          self:SetIcon(queued and (icon:gsub("_01", "_02")) or icon)
          self:SetIconBack(SECTIONS .. (queued and "ip_sections_on.png" or "ip_sections_base.png"))
          self:SetTitle(T { 11444, name = view:GetUpgradeDisplayName(tier) }) -- Upgrade: <name>
          self:SetTitleRight(YesNo(queued))
        end,
        change = function(step)
          if step > 0 then
            local queue = not Queued(View(site), id)

            return function(target)
              local queued = table.copy(View(target).queued_upgrades or empty_table)
              queued[id] = queue or nil
              Params(target).queued_upgrades = next(queued) and queued or nil
            end
          end
        end,
      })

      -- Installed once, as sectionUpgrades does. The game's hints start or cancel the upgrade's
      -- construction: the row keeps its own.
      M.Guard(guard, UISetupUpgradeButtonRollover, row, view, tier)
      row.GetRolloverHint, row.GetRolloverHintGamepad = nil, nil

      local game = row.GetRolloverText
      row.GetRolloverText = function(win)
        local ok, text = M.Guard(guard, function()
          return Queued(view, id) and QueuedRollover(view, tier, id) or game(win)
        end)
        return ok and text or ""
      end
    end
  end
end

M.CROP_SLOTS = CROP_SLOTS
M.WithTags = WithTags
M.NotifyRow = NotifyRow
M.PriorityRow = PriorityRow
M.ButtonRow = ButtonRow
M.PolicyRow = PolicyRow
M.StorageModeRow = StorageModeRow
M.ResourceRows = ResourceRows
M.OvertimeRow = OvertimeRow
M.ShiftRows = ShiftRows
M.ResidenceSection = ResidenceSection
M.RangeSection = RangeSection
M.UplinkRow = UplinkRow
M.TraitRows = TraitRows
M.TraitsFilterRow = TraitsFilterRow
M.CropRows = CropRows
M.RecipeRows = RecipeRows
M.SpecializationRow = SpecializationRow
M.UpgradeRows = UpgradeRows
