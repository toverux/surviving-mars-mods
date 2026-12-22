-- For every template a setting more specific than Building has: an untouched site's View must match
-- the building it completes into, after GameInit. Run twice (tools/game.sh smoke): the first run
-- places and completes, the second compares, setting by setting (WhenBuilt.SETTINGS, read on the
-- building as the mod reads it) plus the fields rows read. Each site completes with the table the
-- mod creates on a first click, with nothing set: untouched rows must change nothing, also through
-- the game's own ApplyCopyParams. Spires go inside the first dome (their GameInit needs it).
-- The site's Work Shifts title and shift rollovers are compared with those of the building's own
-- infopanel, and again with a colonist, a Robots, and a closed shift, under each law their texts
-- read. The sites of placers are rocket.lua's: the building they complete into deletes itself.
-- A setting's per-resource getters (answers) are compared on every resource the building has a
-- request for, which a station's desired amount, read from them, proves too.
-- Factories stand where only Robots work too: untouched, with a Robot slot closed, and copied from
-- where colonists work.

local M = WhenBuilt

-- Read by rows, not settings.
local VIEW_FIELDS = { "active_shift", "max_workers", "max_visitors", "capacity" }

local function Checked(class)
  local settings = {}

  for _, setting in ipairs(M.SETTINGS) do
    if (setting.apply ~= false or setting.button or setting.row) and M.Has(class, setting) then
      settings[#settings + 1] = setting
    end
  end

  return settings
end

local CLASSES = {}
for _, setting in ipairs(M.SETTINGS) do
  for _, name in ipairs(type(setting.class) == "table" and setting.class or { setting.class }) do
    if name ~= "Building" then
      table.insert_unique(CLASSES, name)
    end
  end
end

local function Copy(value)
  return type(value) == "table" and table.copy(value) or value
end

-- FTF Light, loaded in the test game, refuses Food on every new universal depot and station.
local function Refused(bld, res)
  return res == "Food"
    and IsKindOfClasses(bld, "UniversalStorageDepotBase", "MultiResourceDepotBase")
end

-- What the window open returns, a site's When Built section or a building's infopanel, shows of the
-- shifts: each Work Shifts title's rollover and its icons, a dimmed one marked, then each shift
-- row's rollover title and text, up to its status.
local function ReadShifts(open)
  local window = open()
  local shown = {}

  for _, found in ipairs(WhenBuiltPanel.ShiftsTitles(window)) do
    local title = found.title
    local text = "title: " .. TTranslate(title:GetRolloverText(), title.context)

    for _, icon in ipairs(rawget(title, "idWorkerIcons") or empty_table) do
      if icon:GetVisible() then
        text = text .. "\n" .. icon:GetImage() .. (icon:GetTransparency() > 0 and " dimmed" or "")
      end
    end
    shown[#shown + 1] = text
  end

  for _, row in ipairs(GetChildrenOfKind(window, "sectionWorkshiftsRow")) do
    local text = TTranslate(row:GetRolloverText(), row.context)
    local _, status = text:find(TTranslate(T { 7364, status = "" }, row.context), 1, true)

    shown[#shown + 1] = TTranslate(row:GetRolloverTitle(), row.context)
      .. "\n"
      .. (status and text:sub(1, status) or "no status in: " .. text)
  end
  window:delete()

  return shown
end

-- The laws a shift's rollover reads, alone and together.
local NIGHT, FULL = "Policy_NightWork_Protection", "Policy_RobotUse_FullAutomation"
local LAWS = { {}, { NIGHT }, { FULL }, { NIGHT, FULL } }

-- ReadShifts under laws, with Robots read as researched, which the title's icons need and the
-- fixture lacks.
local function Shifts(open, laws)
  local active = { [NIGHT] = ActiveLaws[NIGHT], [FULL] = ActiveLaws[FULL] }
  local researched = IsTechResearched

  for _, law in ipairs(laws or empty_table) do
    ActiveLaws[law] = LawDefs[law]
  end
  _G.IsTechResearched = function(tech, ...)
    return tech == "Robots" or researched(tech, ...)
  end

  local ok, shown = pcall(ReadShifts, open)

  _G.IsTechResearched = researched
  for _, law in ipairs(laws or empty_table) do
    ActiveLaws[law] = active[law]
  end
  if not ok then
    error(shown, 0)
  end

  return shown
end

-- What open's window shows of the shifts under each of LAWS, as one list.
local function ShiftsUnderLaws(open)
  local shown = {}

  for _, laws in ipairs(LAWS) do
    table.iappend(shown, Shifts(open, laws))
  end

  return shown
end

local function OpenInfopanel(bld)
  local panel = XTemplateSpawn(bld:GetInfopanelTemplate(), terminal.desktop, bld)

  panel:Open()
  return panel
end

-- fn's result with every workplace read as one only Robots can work, its Robots unlocked: the
-- fixture has no Machine Dome.
local function RobotsOnly(fn)
  local locked, unlocked = IsSponsorColonistLocked, RobotWorkCategoryUnlocked
  local function yes()
    return true
  end

  _G.IsSponsorColonistLocked, _G.RobotWorkCategoryUnlocked = yes, yes
  local ok, result = pcall(fn)
  _G.IsSponsorColonistLocked, _G.RobotWorkCategoryUnlocked = locked, unlocked

  if not ok then
    error(result, 0)
  end
  return result
end

local pending = rawget(_G, "WhenBuiltDefaults")
if not pending then
  pending = {}

  local i = 0
  for id, template in sorted_pairs(BuildingTemplates) do
    local class = g_Classes[template.template_class ~= "" and template.template_class or id]
    if class and not template.instant_build and IsKindOfClasses(class, CLASSES) then
      i = i + 1

      local dome = template.dome_spot == "Spire" and UICity.labels.Dome[1]
      local pos = dome and dome:GetPos()
        or point(100000 + (i % 12) * 40000, 520000 + (i // 12) * 40000)
      local site = PlaceConstructionSite(UICity, id, pos, 0)
      WhenBuilt.Params(site)

      local view = WhenBuilt.View(site)
      local expected = {}
      for _, setting in ipairs(Checked(class)) do
        expected[setting.key] = Copy(view[setting.key])
      end
      for _, field in ipairs(VIEW_FIELDS) do
        expected[field] = Copy(view[field])
      end

      local answers = {}

      for _, setting in ipairs(Checked(class)) do
        if setting.answers and M.Matches(setting, view, class) then
          for _, res in ipairs(setting.resources(view, class)) do
            for getter in sorted_pairs(setting.answers) do
              answers[#answers + 1] = { getter, res, view[getter](view, res) }
            end
          end
        end
      end

      local shifts = IsKindOf(class, "ShiftsBuilding")
        and Shifts(function()
          return WhenBuiltPanel.Open(site)
        end)

      local bld = site:Complete(true)
      pending[#pending + 1] = {
        id = id,
        handle = bld.handle,
        expected = expected,
        answers = answers,
        shifts = shifts,
      }
    end
  end

  if M.SETTINGS_BY_KEY.robot_shifts then
    local site = PlaceConstructionSite(UICity, "MetalsExtractor", point(100000, 470000), 0)
    local params = M.Params(site)

    params.robot_shifts, params.closed_robot_slots = { false, true, false }, {}
    params.closed_shifts, params.closed_workplaces = { false, false, true }, { [2] = 4, [3] = 4 }

    local shifts = ShiftsUnderLaws(function()
      return WhenBuiltPanel.Open(site)
    end)

    pending[#pending + 1] = {
      id = "MetalsExtractor mixing shifts",
      handle = site:Complete(true).handle,
      expected = {},
      answers = {},
      shifts = shifts,
      laws = true,
    }
  end

  -- Sites where only Robots work. A case's copy(x) returns the copy to place its site from, its
  -- setup(site) readies the site placed; closed counts the closed Robot slots each shift then has.
  local function Factory(pos_x, params)
    return PlaceConstructionSite(UICity, "MachinePartsFactory", point(pos_x, 470000), 0, params)
  end

  -- Clicks the site's second shift until it is in state.
  local function ClickShift(site, state)
    for _ = 1, 3 do
      if M.View(site):GetWorkshiftState(2) == state then
        return
      end

      local window = WhenBuiltPanel.Open(site)
      WhenBuiltPanel.Click(WhenBuiltPanel.Control(window, "closed_shifts", 2))
      window:delete()
    end
    error("clicks never made the shift " .. state, 0)
  end

  local function CloseRobotSlot(site)
    local window = WhenBuiltPanel.Open(site)
    local slots = WhenBuiltPanel.Control(window, "closed_shifts", 2).idWorkers

    slots[#slots]:OnAltPress()
    window:delete()
  end

  local robots_only = {
    { "untouched", closed = { 0, 0, 0 } },
    { "a slot closed", closed = { 0, 1, 0 }, setup = CloseRobotSlot },
    {
      "copied from a building's colonist shift, a Robot slot closed before",
      closed = { 0, 0, 0 },
      copy = function(x)
        local bld = Factory(x):Complete(true)

        bld:SetShiftRobots(2, true)
        bld.closed_robot_slots[2] = 1
        bld:SetShiftRobots(2, false)
        local params = bld:GetCopyParams()
        DoneObject(bld)
        return params
      end,
    },
    {
      "copied from a site's colonist shift, a Robot slot closed before",
      closed = { 0, 0 }, -- None for a shift never a Robots one.
      closed_shift = 3, -- Colonists' default, stored by the clicks.
      copy = function(x)
        local site = Factory(x)
        local unlocked = RobotWorkCategoryUnlocked

        _G.RobotWorkCategoryUnlocked = function()
          return true
        end
        local ok, problem = pcall(function()
          ClickShift(site, "robots")
          CloseRobotSlot(site)
          ClickShift(site, "open")
        end)
        _G.RobotWorkCategoryUnlocked = unlocked
        if not ok then
          error(problem, 0)
        end

        local params = site:GetCopyParams()
        DoneObject(site)
        return params
      end,
    },
  }

  for i, case in ipairs(M.SETTINGS_BY_KEY.robot_shifts and robots_only or empty_table) do
    local x = 100000 + i * 45000
    local copy = case.copy and case.copy(x)

    pending[#pending + 1] = RobotsOnly(function()
      local site = Factory(x, copy and { copy_params = copy })
      if case.setup then
        case.setup(site)
      end

      local view = M.View(site)
      local expected = {
        robot_shifts = Copy(view.robot_shifts),
        closed_shifts = Copy(view.closed_shifts),
        closed_robot_slots = case.closed,
        ui_working = view.ui_working,
      }
      for shift = 1, 3 do
        if (expected.robot_shifts[shift] or false) ~= (shift ~= case.closed_shift) then
          error(case[1] .. ": a Robots-only site shows the wrong state on shift " .. shift, 0)
        end

        local closed = view.closed_robot_slots[shift] or 0
        if closed ~= (case.closed[shift] or 0) then
          error(case[1] .. ": shift " .. shift .. " shows " .. closed .. " Robot slots closed", 0)
        end
      end

      local shifts = Shifts(function()
        return WhenBuiltPanel.Open(site)
      end)

      local bld = site:Complete(true)
      -- For its GameInit, which runs once RobotsOnly has returned.
      bld.IsRobotsOnly = function()
        return true
      end
      bld.CanUseRobots = bld.IsRobotsOnly

      return {
        id = "MachinePartsFactory for Robots only, " .. case[1],
        handle = bld.handle,
        expected = expected,
        answers = {},
        shifts = shifts,
        robots_only = true,
      }
    end)
  end

  rawset(_G, "WhenBuiltDefaults", pending)

  return "placed " .. #pending
end

rawset(_G, "WhenBuiltDefaults", nil)

local function Same(a, b)
  if type(a) == "table" and type(b) == "table" then
    for k = 1, 3 do
      if (a[k] or false) ~= (b[k] or false) then
        return false
      end
    end
    return true
  end
  return a == b
end

local function Show(value)
  return type(value) == "table" and TableToLuaCode(value, " ") or tostring(value)
end

local lines = {}
for _, case in ipairs(pending) do
  local bld = HandleToObject[case.handle]

  local bad = {}
  for key, want in sorted_pairs(case.expected) do
    local setting = M.SETTINGS_BY_KEY[key]
    local got = setting and M.Observed(bld, setting) or bld[key]
    if got ~= nil and not Same(want, got) then
      bad[#bad + 1] = string.format("%s=%s (view %s)", key, Show(got), Show(want))
    end
  end

  for _, answer in ipairs(case.answers) do
    local getter, res, want = table.unpack(answer)

    if (bld.demand or empty_table)[res] and not Refused(bld, res) then
      local got = bld[getter](bld, res)

      if got ~= want then
        bad[#bad + 1] =
          string.format("%s(%s)=%s (view %s)", getter, res, tostring(got), tostring(want))
      end
    end
  end

  if case.shifts then
    local function BuiltShifts()
      return (case.laws and ShiftsUnderLaws or Shifts)(function()
        return OpenInfopanel(bld)
      end)
    end
    local want = case.robots_only and RobotsOnly(BuiltShifts) or BuiltShifts()

    for i = 1, Max(#want, #case.shifts) do
      if case.shifts[i] ~= want[i] then
        bad[#bad + 1] = "its site shows, at "
          .. i
          .. ": "
          .. tostring(case.shifts[i])
          .. ", want "
          .. tostring(want[i])
        break -- One each: a text of every building at once is too long for the bridge's reply.
      end
    end
  end

  if #bad > 0 then
    lines[#lines + 1] = case.id .. ": " .. table.concat(bad, ", ")
  end
  DoneObject(bld)
end

-- A deleted drone hub leaves its drones behind; hundreds of them stall the game once saved.
for _, drone in ipairs(table.icopy(UICity.labels.OrphanDrone or empty_table)) do
  DoneObject(drone)
end

return (#lines == 0 and "PASS" or "FAIL")
  .. " defaults of "
  .. #pending
  .. " buildings"
  .. (#lines > 0 and "\n" .. table.concat(lines, "\n") or "")
