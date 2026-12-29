-- When Built: the panel rows. Row builders take (window, site, view, class, setting) and draw like
-- the building's own infopanel controls, named beside each. A clickable row draws its setting's
-- control (Controls.lua).

local M = WhenBuilt
local Matches, View, WithTags, Set, Edit = M.Matches, M.View, M.WithTags, M.Set, M.Edit
local NextValue = M.NextValue
local ShiftState, ShiftSlots = M.ShiftState, M.ShiftSlots
local CanUseRobots, NightBanned = M.CanUseRobots, M.NightBanned
local Text, GuardContext = M.Text, M.GuardContext
local NewControl, CycleControl = M.NewControl, M.CycleControl
local Queued = M.Queued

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
  "RolloverHintGamepad",
  T(4220), -- <ButtonX> Close this work slot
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
  "RolloverHintGamepad",
  T(4224), -- <ButtonX> Open this work slot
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
  "RolloverHintGamepad",
  T(8992), -- <ButtonX> Close this residential slot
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
  "RolloverHintGamepad",
  T(8993), -- <ButtonX> Open this residential slot
}

local function YesNo(value)
  return value and T(1138) or T(1139) -- Yes, No
end

local function Guarded(phase, fn)
  return M.Guarded(GuardContext(phase), fn)
end

-- Adds a clickable row showing control. look.update(self, view) draws all but the hints from the
-- View; look.class is the window class (default: the game's active section), look.title_align the
-- title's (default: center), look.build(row) sets up what no update redoes. Returns the row, and
-- whether it drew.
local function AddRow(parent, control, look)
  local class = g_Classes[look.class or "InfopanelActiveSection"]

  local row = class:new({
    WhenBuiltItem = control.item,
    TitleHAlign = look.title_align or "center",
    OnContextUpdate = function(self)
      return control:Draw(self, look.update)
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

  return row, row:OnContextUpdate(control.site)
end

-- Takes the windows from index first on out of parent.
local function DeleteFrom(parent, first)
  for i = #parent, first, -1 do
    parent[i]:delete()
  end
end

-- fn(view, ...), a window's GetRolloverText, under Guard and on the site's View of the moment: a
-- failure leaves the rollover empty. So does a site that is gone, as the game's rollover thread
-- asks a hovered window before the panel closes.
local function GuardedText(context, site, fn)
  return function(...)
    if not IsValid(site) then
      return ""
    end

    local ok, text = M.Guard(context, function(...)
      return fn(View(site), ...)
    end, ...)
    return ok and text or ""
  end
end

local function Image(name)
  return name:find("/", 1, true) and name or SECTIONS .. name
end

-- A row drawn like the policy rows of a Dome (sectionDome) or a Habitat (sectionMicroGHabitat):
-- setting.looks[value] = { icon, back, title, color, text }, value being what setting.shows
-- returns, or the setting's value; setting.title and the look's text its rollover. An image is one
-- of the game's sections, by its name, or any other by its path. A title or text may be a function
-- of the View and the class. Under setting.overridden, the row has no hints.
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
      self:SetIcon(Image(look[1]))
      self:SetIconBack(Image(look[2]))
      self:SetTitle(Text(look[3], view, class))
      self:SetRolloverImageColor(look[4], true)
      self:SetRolloverTitle(Text(setting.title, view, class))
      self:SetRolloverText(Text(look[5], view, class))
    end,
  })
end

-- What answers GetMaxStorage(res) as the finished building will: its depot, given the resources it
-- lists and, where its room for cubes sets their capacity, their share of it, which the building
-- works out as it is built. A freight station stores what its lines do together. Nil where its
-- panel hides the capacity.
local function MaxStorage(view, class, setting)
  local depot = M.DepotOf(setting, view)
  if depot.hide_storage_amounts then
    return
  end

  local resources = setting.resources(view, class)
  local storage = setmetatable({
    storable_resources = resources,
    resource = resources[1], -- As MechanizedDepot:GameInit sets it.
  }, { __index = depot })

  if IsKindOf(class, "MultiResourceDepotBase") and not storage.max_storage_per_resource then
    storage:RecalculateCapacityColumns()
  end

  -- As FreightStationBase:AddPart sets it, ahead of the bonuses.
  if view.lines > 1 then
    local amount = class.max_storage_per_resource * view.lines
    storage.max_storage_per_resource = view:ModifyValue(amount, "max_storage_per_resource")
  end

  return storage
end

-- Draws at the right of a section what the building's panel shows there after the amount stored:
-- the capacity of resources, one with its icon, or a list of them in total with none, as a group's
-- title has it (FormatResourceGroupStorageAmount). It takes the style of the section's title, which
-- is to be set first. It is left out where the building has no answer, and a failure leaves it out
-- alone.
local function DrawCapacity(section, view, setting, resources)
  local context = "draw capacity " .. setting.key .. " (" .. view.class .. ")"

  M.Guard(context, function()
    section:SetTitleRight("")
    section.idSectionTitleRight:SetTextStyle(section.idSectionTitle:GetTextStyle())

    local storage = MaxStorage(view, g_Classes[view.class], setting)
    if not storage then
      return
    end

    local grouped = type(resources) == "table"
    local max

    for _, res in ipairs(grouped and resources or { resources }) do
      local amount = storage:GetMaxStorage(res)
      max = amount and (max or 0) + amount or max
    end

    if max then
      local icon = grouped and "" or resources
      section:SetTitleRight(FormatResourceValueMaxResource(empty_table, max, false, icon, grouped))
    end
  end)
end

-- Draws a resource's row as the building's (sectionStorageRow), by the functions of depot, the View
-- or the stand-in for the depot it holds.
local function DrawStorageRow(row, depot, res, accepted)
  local name = Resources[res].display_name

  row:SetIcon(depot:GetResAcceptIcon(res))
  row:SetIconBack(SECTIONS .. "ip_sections_base.png")
  row.idSectionTitle:SetTextStyle(
    accepted and "InfopanelResourceAccept" or "InfopanelResourceNoAccept"
  )
  row:SetTitle(name)
  row:SetRolloverTitle(name)
  row:SetRolloverText(depot:ResourceRolloverText(res))
end

-- As the depot's storage row, stepping the one mode it has.
local function StorageModeRow(window, site, view, class, setting)
  local res = setting.resources(view, class)[1]

  local control = CycleControl(site, setting, {
    hint = T(
      594802000015,
      "<left_click> Select next storage mode <right_click> Select previous storage mode"
    ),
  })

  AddRow(window, control, {
    title_align = "stretch",
    update = function(self, view)
      DrawStorageRow(self, view, res, view[setting.key] ~= setting.values[#setting.values])
      DrawCapacity(self, view, setting, res)
    end,
  })
end

-- As the building's resource row (sectionStorageRow), cycling the resource through setting.modes;
-- Shift+click and the gamepad's X set every resource where the building's row does.
local function ResourceRow(window, site, view, setting, res)
  local cycle = { values = setting.modes }

  local function Mode(view)
    return M.ResourceMode(setting, view, res)
  end

  -- The mouse's hint, then the gamepad's. A depot row never reads sectionStorageRow, which only the
  -- station setting's check names: a game update renaming it leaves the depot rows drawing.
  local function Hints(view)
    if setting.row_hints then
      return setting.row_hints(NextValue(cycle, Mode(view), 1))
    end

    local hint, hint_gamepad
    if view.storage_row_hint then
      hint, hint_gamepad = view:GetStorageRowHints()
    else
      hint, hint_gamepad = sectionStorageRow.RolloverHint, sectionStorageRow.RolloverHintGamepad
    end

    return WithTags(hint, view), WithTags(hint_gamepad, view)
  end

  local control = NewControl(site, setting, {
    item = res,
    all = view.storage_row_hint,
    own_hints = true,
    hint = Hints,
    hint_gamepad = function(view)
      return select(2, Hints(view))
    end,
    change = function(step, broadcast, all)
      local view = View(site)
      local mode = NextValue(cycle, Mode(view), step)

      return function(target)
        local view, class = View(target)
        if view and Matches(setting, view, class) then
          Edit(target, function(params)
            setting.write(params, view, all and setting.resources(view, class) or { res }, mode)
          end)
        end
      end
    end,
  })

  return AddRow(window, control, {
    title_align = "stretch",
    update = function(self, view)
      local mode = Mode(view)

      DrawStorageRow(self, M.DepotOf(setting, view), res, mode ~= setting.modes[#setting.modes])
      if setting.row_title then
        self:SetTitle(setting.row_title(Resources[res].display_name, mode))
      end
      DrawCapacity(self, view, setting, res)
    end,
  })
end

-- A resource group's title, as sectionResourceGroupStorage draws it: a plain one where the groups
-- stay expanded, else a row opening or closing its group, one group open at a time
-- (contextResourceAcceptToggles), the last one opened remembered as the game remembers it. Returns
-- the title.
local function ResourceGroupTitle(window, site, group, groups)
  local resource = Resources[group.id]
  local title = resource and resource.display_name or T(12018) -- Other Resources

  if not groups then
    local section = InfopanelSection:new({ Title = title, Icon = "" }, window, site)

    section.idSectionTitle:SetTextStyle("SectionTitleR")
    return section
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

  return section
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
      local title = ResourceGroupTitle(window, site, group, not fixed and groups)

      title.OnContextUpdate = Guarded("draw", function(self)
        DrawCapacity(self, View(site), setting, group.items)
      end)
      title:OnContextUpdate(site)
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
      GetRolloverText = GuardedText("draw Work Shifts rollover", site, function(view)
        return view:GetUIWorkshiftsRollover()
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
      -- Workplace:ToggleOvertime turns it on only where no law forbids it, which shows it off.
      if not ActiveLaws.Policy_HeavyWorkload_Protection then
        local value = not View(site).overtime

        return function(target)
          Set(target, "overtime", value)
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

-- Draws count slot icons in list, those there kept while a law or a bonus leaves their number as it
-- is: click(person, i) is what a right click on icon i does.
local function FitSlots(list, count, click)
  if #list == count then
    return
  end

  list:DeleteChildren()

  for i = 1, count do
    local person = XTemplateSpawn("InfopanelPerson", list)

    person.OnPress = empty_func
    person.OnAltPress = Guarded("click slot", function()
      click(person, i)
    end)
  end

  list:ResolveRelativeFocusOrder()
end

-- Worker, trainee, or Robot slot icons in a sectionWorkshiftsRow's idWorkers strip
-- (UIWorkshiftUpdate): the first open ones, then closed ones, closed counted in view[key][shift].
local function UpdateSlots(row, site, view, shift, slots)
  local strip = row.idWorkers

  FitSlots(strip, slots.max, function(person, i)
    M.ClickSlot(site, shift, rawget(person, "slots_key"), i)
    ObjModified(site)
  end)
  strip:SetVisible(slots.max > 0 and not slots.hidden)

  local open = slots.max - ((view[slots.key] or empty_table)[shift] or 0)
  for i, person in ipairs(strip) do
    rawset(person, "slots_key", slots.key)
    SetObjPropertyList(person, slots.props(i <= open))
  end
end

-- A shift row's rollover, as UIWorkshiftUpdate's GetRolloverText builds it, without the lines of a
-- running building (a missing crew, the shift's performance).
local function ShiftRollover(view, class, shift)
  local robots = CanUseRobots(view, class)
  local night_banned = NightBanned(view, class, shift)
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
  local guard = GuardContext("rollover")

  local function slot_props(is_open)
    return is_open and OPEN_SLOT or CLOSED_SLOT
  end

  AddShiftsTitle(window, site)

  for shift = 1, view.max_shifts do
    local control = NewControl(site, setting, {
      item = shift,
      hint = function(view)
        return CanUseRobots(view, class)
            and T(594802000037, "<left_click> Cycle work shift: ON, OFF, Robots")
          or T(594802000038, "<left_click> Toggle work shift")
      end,
      change = function()
        return M.CycleShift(site, shift)
      end,
    })

    AddRow(window, control, {
      class = "sectionWorkshiftsRow",
      build = function(row)
        row.GetRolloverText = GuardedText(guard, site, function(view)
          return ShiftRollover(view, class, shift)
        end)
      end,
      update = function(self, view)
        self.FoldWhenHidden = true
        self:SetVisible(not NightBanned(view, class, shift) or CanUseRobots(view, class))

        local state = ShiftState(view, shift)
        local slots_key, max = ShiftSlots(view, class)
        -- A training building's closed slots are the mod's alone to apply: with their setting off,
        -- its shifts draw as those of a building without slots.
        if slots_key == "closed_visitor_slots" and not M.SETTINGS_BY_KEY[slots_key] then
          max = 0
        end

        local staffed = max > 0
        local single_shift = view.active_shift > 0

        self:SetRolloverTitle(ShiftNames[shift])

        if state == "closed" then
          self:SetIcon(SECTIONS .. "workshifts_stop.tga")
          self:SetTitle(
            staffed and slots_key == "closed_workplaces" and single_shift and T(130) -- N/A
              or staffed and T(7359) -- Stopped Work Shift
              or T {
                6771, -- OFF
                red = TLookupTag("<infopanel_red>"),
                ["/red"] = TLookupTag("</infopanel_red>"),
              }
          )
        else
          self:SetIcon(SECTIONS .. "workshifts_active.tga")
          self:SetTitle(staffed and "" or T {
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
          max = max,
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

  section.OnContextUpdate = Guarded("draw", function(self)
    local view = View(site)
    local capacity = view.capacity
    local open = capacity - view[setting.key]

    self:SetTitleRight(Untranslated(open .. " / " .. capacity))
    FitSlots(list, capacity, function(_, i)
      M.ClickHome(site, i)
      ObjModified(site)
    end)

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
    GetRolloverText = GuardedText(guard, site, function(view)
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
      Set(site, setting.key, range)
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

-- The View answering as a working building with nothing growing yet, so that a harvest slot shows
-- no growth and no "not working" line.
local function AsPlanted(view)
  return setmetatable({
    working = true,
    GetNextHarvestIndex = empty_func,
  }, { __index = view })
end

-- A row per harvest slot, drawn by the game's own function for the building's: draw(row, view, n).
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

        self.GetRolloverText = nil -- The last draw's, which a draw that raises would wrap again.
        M.Guard(draw, picker.draw, self, AsPlanted(view), n)

        -- The game's opens the items dialog on the building it drew.
        self.OnActivate = activate

        local game = self.GetRolloverText
        self.GetRolloverText = GuardedText(rollover, site, function(view)
          -- UICropUpdate's reads its row's context, the others' what they drew: up to a second old,
          -- the time between two of the panel's own redraws.
          return game { context = AsPlanted(view) }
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
    DeleteFrom(window, first)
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

-- As a Vehicle Bay's Rover row (customDroneFactory), its Required lines under the title once a
-- Rover is chosen. The game's progress bar is left out, as nothing is delivered to a site's bay.
local function RoverRow(window, site, view, class, setting)
  local required

  AddPickerRow(window, site, setting, 1, {
    title_align = "left",
    hint = T(999012345007), -- <left_click> Select a Rover to construct
    hint_gamepad = T(999012345008), -- <ButtonA> Select a Rover to construct
    build = function(row)
      row.idIcon:SetColumns(2)
      row.idContent:SetLayoutMethod("VList")
      required = InfopanelText:new({}, InfopanelActiveSection.__content(row, site), site)
    end,
    update = function(self, view)
      local bay = M.RoverBay(view)
      local title, chosen = bay:GetUIRoverConstructionTitle(), bay:IsConstructingRover()

      self:SetIcon(bay:GetUIRoverConstructionIcon())
      self:SetTitle(title)
      self:SetRolloverTitle(chosen and title or "")
      -- Required<right><UIRoverConstructionResourcesText>
      required:SetText(chosen and WithTags(T(999012345009), bay) or "")
    end,
  })
end

-- The Construction section's lines for each order, by the order's id (M.ORDERS).
local ORDER_LINES = {
  Drone = {
    T(8646), -- Available Drone Prefabs
    T(8539), -- Scheduled Drone Prefabs
  },
  Android = {
    T(6742), -- Scheduled Biorobots
  },
}

-- Adds a section of the game's lines on what the building is to construct. look: title, icon and
-- texts, the lines; bind(view), what they are read on (default: the View); update(section, bld,
-- lines), which draws the rest, lines being their windows.
local function AddOrderLines(window, site, look)
  local section = InfopanelSection:new({
    Title = look.title,
    TitleHAlign = look.title_align,
    Icon = SECTIONS .. look.icon,
  }, window, site)

  local content, lines = InfopanelSection.__content(section, site), {}
  for i = 1, #look.texts do
    lines[i] = InfopanelText:new({ FoldWhenHidden = true }, content, site)
  end

  section.OnContextUpdate = Guarded("draw", function()
    local view = View(site)
    local bld = look.bind and look.bind(view) or view

    for i, line in ipairs(lines) do
      line:SetText(WithTags(look.texts[i], bld))
    end

    if look.update then
      look.update(section, bld, lines)
    end
  end)
  section:OnContextUpdate(site)
end

-- As a Vehicle Bay's Construction section (customDroneFactory), without its status and its progress
-- bar, as a site's bay constructs nothing.
local function OrderSection(window, site, view, class, setting)
  local texts = {}

  for _, order in ipairs(M.ResearchedOrders(view)) do
    table.iappend(texts, ORDER_LINES[order.id])
  end
  texts[#texts + 1] = T(693516738839) -- Required <resource(ConstructResource)>

  AddOrderLines(window, site, {
    title = T(408), -- Construction
    icon = "construction.png",
    texts = texts,
    bind = M.QueueBay,
  })
end

-- As a hub's Shuttle construction section (customShuttleHub), there while Shuttles are ordered,
-- without its progress bar, as a site's hub constructs nothing.
local function ShuttleSection(window, site, view, class, setting)
  AddOrderLines(window, site, {
    title = T(726161435938), -- Shuttle construction
    title_align = "stretch",
    icon = "shuttle_2.png",
    texts = { T(106779987443) }, -- <ShuttleConstructionCostsStr>
    bind = M.StockedHub,
    update = function(section, hub)
      section:SetTitleRight(WithTags(T(352752600844), hub)) -- <queued_shuttles_for_construction>
      section:SetVisible(hub[setting.key] > 0)
    end,
  })
end

-- As a Station's Trains section (customStation), its lines there while Trains are ordered, without
-- its progress bar and its click, as a site's station constructs nothing and has no Train to
-- select.
local function TrainSection(window, site, view, class, setting)
  AddOrderLines(window, site, {
    title = T(14557), -- Trains
    icon = "Trains.png",
    texts = {
      T(14481), -- Under construction <trains_in_construction>
      T(14482), -- Required, its Metals and its Electronics
    },
    update = function(section, station, lines)
      section:SetTitleRight(WithTags(T(471127731149), station)) -- <ServicingTrainsCount>
      section:SetRolloverText(WithTags(T(14478), station)) -- <TrainsSectionRollover>

      for _, line in ipairs(lines) do
        line:SetVisible(station[setting.key] > 0)
      end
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
      Set(site, setting.key, amount)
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

-- Whether an upgrade comes with its building, which installs it itself: it costs nothing and stays
-- on, so the player has no say in it.
local function ComesInstalled(upgrade)
  return not upgrade.can_disable
    and upgrade.upgrade_time == 0
    and not next(upgrade.upgrade_cost or empty_table)
end

-- The control of an upgrade's row, queueing it on a site, or on a finished building until its
-- research. CanQueueLocked (Locked.lua) says which finished buildings a click reaches.
local function UpgradeControl(obj, id)
  return NewControl(obj, M.SETTINGS_BY_KEY.queued_upgrades, {
    item = id,
    built = M.IsBuilt(obj),
    hint = T(981073571813), -- <left_click> Toggle
    change = function()
      local queue = not Queued(M.Source(obj), id)

      return function(target)
        if not M.IsBuilt(target) or M.CanQueueLocked(target, id) then
          M.Queue(target, id, queue)
        end
      end
    end,
  })
end

-- A name too long for what the bell, or the padlock, leaves it ends in an ellipsis, the rollover's
-- title giving it whole.
local function ShortenTitle(row)
  row.idSectionTitleRight:SetDock("right")
  row.idSectionTitle:SetWordWrap(false)
  row.idSectionTitle:SetShorten(true)
end

-- Draws an upgrade's row but for what it says at its right, back being its icon's background. An
-- upgrade to come has its lit icon.
local function DrawUpgrade(row, view, tier, coming, back)
  local icon = view:GetUpgradeIcon(tier) or "UI/IconsRemaster/Upgrades/amplify_01"

  row:SetIcon(coming and (icon:gsub("_01", "_02")) or icon)
  row:SetIconBack(SECTIONS .. back)
  row:SetTitle(T { 11444, name = view:GetUpgradeDisplayName(tier) }) -- Upgrade: <name>
end

local function UnlockedRow(window, site, view, tier, id)
  local guard = GuardContext("rollover")

  local row = AddRow(window, UpgradeControl(site, id), {
    title_align = "left",
    update = function(self, view)
      local queued = Queued(view, id)

      DrawUpgrade(
        self,
        view,
        tier,
        queued,
        queued and "ip_sections_on.png" or "ip_sections_base.png"
      )
      self:SetTitleRight(YesNo(queued))
    end,
  })

  -- Installed once, as sectionUpgrades does. The game's hints start or cancel the upgrade's
  -- construction: the row keeps its own.
  M.Guard(guard, UISetupUpgradeButtonRollover, row, view, tier)
  row.GetRolloverHint, row.GetRolloverHintGamepad = nil, nil

  local game = row.GetRolloverText
  row.GetRolloverText = GuardedText(guard, site, function(view, win)
    return Queued(view, id) and QueuedRollover(view, tier, id) or game(win)
  end)

  if M.AddBell(row, site, id) then
    ShortenTitle(row)
  end
end

-- As the building's upgrade sections (sectionUpgrades): one row per upgrade the colony has unlocked
-- and the player installs, a queued one drawn as under construction on the lit background, each
-- with its bell (Upgrades.lua). Those it has not unlocked stand among them (Locked.lua), in the
-- template's order.
local function UpgradeRows(window, site, view, class, setting)
  local locked = M.LockedUpgrades(site, view)

  for tier, upgrade in ipairs(view.upgrades or empty_table) do
    local id = upgrade.id

    if locked[tier] then
      M.LockedRow(window, site, locked[tier])
    elseif
      -- One the building will have without being asked, as every one of its kind shares it, is left
      -- out too.
      UIColony:IsUpgradeUnlocked(id)
      and not ComesInstalled(upgrade)
      and not view:HasUpgrade(id)
    then
      UnlockedRow(window, site, view, tier, id)
    end
  end

  M.GrowPanel(window)
end

M.HARVEST_SLOTS = HARVEST_SLOTS
M.ComesInstalled = ComesInstalled
M.PolicyRow = PolicyRow
M.StorageModeRow = StorageModeRow
M.MaxStorage = MaxStorage
M.ResourceRows = ResourceRows
M.OvertimeRow = OvertimeRow
M.ShiftRows = ShiftRows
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
M.RoverRow = RoverRow
M.OrderSection = OrderSection
M.ShuttleSection = ShuttleSection
M.TrainSection = TrainSection
M.RefuelRow = RefuelRow
M.UpgradeRows = UpgradeRows
M.AddRow, M.DeleteFrom, M.YesNo = AddRow, DeleteFrom, YesNo
M.UpgradeControl, M.DrawUpgrade, M.ShortenTitle = UpgradeControl, DrawUpgrade, ShortenTitle
