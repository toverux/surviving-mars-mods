-- Smoke test: the error paths, by breaking settings at run time and restoring them.
--   gone     validation disables a setting whose game method is gone: its row is absent, the other
--            rows build, one log line, no failure, and the section says features are off, above
--            the strip.
--   shifts   one shift setting disabled leaves the Work Shifts title over the other, both disabled
--            take it with them, with one log line each; a break in its icons or its rollover leaves
--            the title, one in the title itself the rows, one in a shift's rollover the rest of its
--            row, with one failure and one log line.
--   slots    with the count of slots disabled, the shifts and the homes still settle, their slots
--            taken as never changed, with no failure.
--   colonists  with a method of Colonist's gone, the settings closing slots are disabled, with one
--            log line each: a factory's site keeps its slots, which the game applies, and a
--            School's, whose slots the mod alone does, draws its shifts as ON or OFF.
--   traits   the game's check of a Sanatorium's traits gone costs a School's site nothing, and the
--            Sanatorium's that check alone.
--   power    with both shift settings disabled, a site's power button still turns it on, with no
--            failure.
--   button   a strip button whose builder or whose first draw raises an error is left out alone,
--            with one failure and one log line; one whose game class is gone is disabled.
--   picker   a harvest row whose draw raises an error past the game's own click handler keeps the
--            mod's: a click opens the picker on the site, the failure recorded, with one log line.
--   capacity a depot's capacity raising an error costs its site's resource rows and their group's
--            title that amount alone, the rows still taking clicks, with one log line.
--   prices   the Black Market's prices raising an error leave a trade pad site's rows, with one
--            failure and one log line.
--   bar      a break in the bar's look leaves the title on the section's own line, the buttons in
--            place, with one failure and one log line.
--   projects with the hook on a project's Complete or their notification gone, a project's section
--            keeps its title over the note that features are off, with no button and one log line,
--            its completion raising nothing, and a building's keeps Notify. A break in reading the
--            project leaves it to complete, with one failure and one log line.
--   empty    with every strip setting disabled, the section has no strip.
--   default  a break in reading or drawing a building's default leaves its button alone out, a site
--            placed starts with none, and the construction cursor shows as the game draws it.
--   uplink   the game's Uplink section class gone, or raising an error as it builds, costs an
--            extender's site that section and the row of Build After, whose button is that
--            section's, its Link button and the other controls in place, with one log line each.
--   after    with the game's Uplink section gone, a site waiting still starts. With a site's
--            SetUIWorking gone, Build After is disabled whole, with one log line: the site stays
--            off with what it waits for, and a copy of it keeps its other settings.
--   refused  validation disables a setting whose site method the mod could not add (another mod's
--            stands there): the uplink, one log line.
--   carried  with robot_shifts disabled, a site placed by Copy still carries its key: its Robots
--            shift draws open, with no failure, and a click closes it. A building's Robots shift
--            keeps its colonist slots closed.
--   failing  a setting raising an error is one failure and one log line, and the game's own result
--            comes back whole (GetCopyParams).
--   pose     a pose raising an error, or the lookup of the game's ghost, leaves the site's model as
--            it was and the setting set, each time a failure, with one log line; a model without
--            the state or the ball is left as it is, with no failure, and so is a site already
--            gone.
--   tag      a View getter raising an error in a text's tag leaves that tag empty, not the site's
--            value, and the rest of the text whole, with one failure and one log line.
--   ctrl     the game's Ctrl test failing: a button's click still sets the clicked site, with one
--            failure and one log line.
--   left     a hint still asked for once its site is gone, as the game's rollover thread may do,
--            raises no error, with no failure.
--   bad      a stored value the setting does not take reads as unset and is not applied: a dome's
--            policies, a traits filter of another shape.
--   valid    a setting's check of its value raising an error costs a finished building that value
--            alone, the ones after it applied, with one failure and one log line.
--   stale    a traits filter's trait the game no longer has is dropped on completion, named in the
--            log line, the rest applied.
--   guard    the traits double-click guard failing does nothing, with one failure and one log line,
--            on a built Dome's dialog too; with no guard installed the traits filter is disabled.
--   shared   sites holding one table, as a Copy's do in an older save, get their own on the first
--            write.
--   copy     a depot site's Copy check failing leaves the game's refusal, with one failure and one
--            log line.
--   queued   a save made as a site was about to complete runs the wrapper it holds, which calls the
--            hook with the building and its settings alone: they are applied, with no failure, and
--            an extender's site with no uplink stays without one.
--   upgrades a queued id the template lacks is skipped and named in the log line while the others
--            start, an upgrade locked again before completion waits, and a queue of another shape
--            is ignored, logged, on a finished building dropped.
--   bells    with the upgrades' notification gone, or a bell's draw raising an error, an upgrade's
--            row on a site and on a finished building is as the game or the mod draws it with no
--            bell, still taking clicks, the other features on. A building that was asked for its
--            upgrade completes it, listing nothing. A broken draw is one log line.
--   locked   with what unlocks an upgrade unreadable, or a break in reading, building or drawing
--            the rows of locked upgrades, a site and a finished building show those of the
--            unlocked alone, with one log line. A break in the panel's height leaves the rows.
--   started  with the notification of upgrades started gone, one waiting starts all the same. A
--            break in its round of the buildings leaves its click to the game, with one log line.
--   stuck    with the notification of stuck sites gone, or a site method it reads, an hour lists
--            nothing and raises nothing, with one log line. One site raising an error costs the
--            others nothing, with one log line, and one whose resources cannot be read is listed.

local M = WhenBuilt

local lines, failed = {}, false
local function Expect(ok, what)
  if not ok then
    failed = true
    lines[#lines + 1] = what
  end
end

-- What a site's When Built section shows: true for each setting with a control on it, by key, and
-- the id of its note, by note.
local function Shown(site)
  local window = WhenBuiltPanel.Open(site)
  local section = window[1]
  local shown = { strip = section.idStrip ~= nil }

  for _, control in ipairs(WhenBuiltPanel.Controls(window)) do
    shown[control.WhenBuiltSetting] = true
  end

  local note = GetFirstChildOfKind(window, "InfopanelText", true)

  shown.note = note and TGetID(note:GetText())
  shown.note_first = note
    and shown.strip
    and table.find(note.parent, note) < table.find(note.parent, section.idStrip.parent)
  window:delete()

  return shown
end

-- The validations below replace what startup's left in M.disabled, which dev/health.lua reads.
for _, entry in ipairs(M.disabled) do
  Expect(false, "disabled at startup: " .. entry.what .. ": " .. entry.why)
end

-- What fn returns while validation disables, for the reason why, each setting that off picks.
local function WithDisabled(off, why, fn)
  local checks = {}
  for _, setting in ipairs(M.ALL) do
    if off(setting) then
      checks[setting] = setting.check or false
      setting.check = function()
        return why
      end
    end
  end
  M.Validate()

  local result = fn()

  for setting, check in pairs(checks) do
    setting.check = check or nil
  end
  M.Validate()

  return result
end

-- gone
local overtime = table.find_value(M.ALL, "key", "overtime")
local toggle = overtime.toggle
overtime.toggle = "WhenBuiltNoSuchMethod"
M.Validate()

local site = PlaceConstructionSite(UICity, "MachinePartsFactory", point(100000, 470000), 0)
local shown = Shown(site)
DoneObject(site)

overtime.toggle = toggle
M.Validate()

Expect(#M.disabled == 0, "gone: still disabled after restoring")
Expect(
  SmrPlay.Logged("disabled setting overtime: no Workplace:WhenBuiltNoSuchMethod") > 0,
  "gone: no log line"
)
Expect(not shown.overtime, "gone: its row is still there")
Expect(shown.priority and shown.closed_shifts, "gone: the other rows are missing")
Expect(
  shown.note == 594802000042, -- Features off: <count>
  "gone: the section does not say features are off"
)
Expect(shown.note_first, "gone: the note is not between the title and the strip")
Expect(not next(M.failures), "gone: recorded a failure")

-- shifts
local SHIFTS = { "overtime", "closed_shifts" }

-- A factory site's Work Shifts titles, whether one stands over the first shift setting, and which
-- shift settings show, the title's and the Night Shift's rollovers read.
local function ShiftsShown()
  local site = PlaceConstructionSite(UICity, "MachinePartsFactory", point(100000, 470000), 0)
  local window = WhenBuiltPanel.Open(site)
  local titles = WhenBuiltPanel.ShiftsTitles(window)
  local shown = {
    titles = #titles,
    over = titles[1] and titles[1].row == WhenBuiltPanel.FirstShift(window),
    upgrades = WhenBuiltPanel.Control(window, "queued_upgrades") ~= nil,
  }
  for _, key in ipairs(SHIFTS) do
    shown[key] = WhenBuiltPanel.Control(window, key) ~= nil
  end

  -- As hovering them does.
  local night = WhenBuiltPanel.Control(window, "closed_shifts", 3)
  if titles[1] then
    titles[1].title:GetRolloverText()
  end
  if night then
    night:GetRolloverText()
  end

  window:delete()
  DoneObject(site)

  return shown
end

UIColony:UnlockUpgrade("MachinePartsFactory_FactoryAI")
for _, off in ipairs { { "overtime" }, { "closed_shifts" }, SHIFTS } do
  local name = "shifts: without " .. table.concat(off, " and ")
  local why = "injected " .. table.concat(off, "+")
  local shown = WithDisabled(function(setting)
    return table.find(off, setting.key)
  end, why, ShiftsShown)
  local want = #off == #SHIFTS and 0 or 1

  Expect(shown.titles == want, name .. ", " .. shown.titles .. " Work Shifts titles")
  Expect(want == 0 or shown.over, name .. ", the title is not over the other's row")
  Expect(shown.upgrades, name .. ", other rows went with it")

  for _, key in ipairs(SHIFTS) do
    local on = not table.find(off, key)
    local logged = SmrPlay.Logged("disabled setting " .. key .. ": " .. why)

    Expect(shown[key] == on, name .. ", " .. key .. " shows: " .. tostring(shown[key]))
    Expect(on or logged == 1, name .. ", not one log line for " .. key)
  end
end
Expect(#M.disabled == 0, "shifts: still disabled after restoring")
Expect(not next(M.failures), "shifts: recorded a failure")

-- slots: a factory's nights chosen under the night law, and a home with a slot closed, on the site.
local uncounted = WithDisabled(
  function(setting)
    return setting.key == "counted_slots"
  end,
  "injected counted_slots",
  function()
    return WhenBuiltPanel.Under("N", function()
      local shown = {}

      for id, params in sorted_pairs {
        Apartments = { closed_residence_slots = 1 },
        MachinePartsFactory = { closed_shifts = {}, closed_workplaces = { 2 } },
      } do
        local site = PlaceConstructionSite(UICity, id, point(100000, 470000), 0)
        M.Edit(site, function(stored)
          table.overwrite(stored, params)
        end)

        local view, class = M.View(site)
        shown[#shown + 1] = WhenBuiltPanel.Shifts(view, class)
          or tostring(view.closed_residence_slots)
        DoneObject(site)
      end

      return table.concat(shown, ", ")
    end)
  end
)
Expect(uncounted == "1, open 6/open 8/closed", "slots: the sites show " .. uncounted)
Expect(#M.disabled == 0, "slots: still disabled after restoring")
Expect(not next(M.failures), "slots: recorded a failure")

-- colonists
local restore = SmrPlay.Without(Colonist, "UpdateWorkplace")()
M.Validate()

local ok, shifts = pcall(function()
  local shifts = {}

  for id, pos in sorted_pairs {
    MachinePartsFactory = point(100000, 470000),
    School = UICity.labels.Dome[1]:GetPos(),
  } do
    local site = PlaceConstructionSite(UICity, id, pos, 0)
    local window = WhenBuiltPanel.Open(site)
    local row = GetChildrenOfKind(window, "sectionWorkshiftsRow")[1]
    local slot = GetFirstChildOfKind(row, "InfopanelPerson", true)

    shifts[#shifts + 1] = string.format(
      "%s %s%s",
      id,
      WhenBuiltPanel.Plain(row:GetTitle(), row.context),
      slot and slot.parent:GetVisible() and "slots" or ""
    )
    window:delete()
    DoneObject(site)
  end

  return table.concat(shifts, ", ")
end)
restore()
M.Validate()

Expect(
  ok and shifts == "MachinePartsFactory slots, School ON",
  "colonists: the first shifts show " .. tostring(shifts)
)
for _, key in ipairs { "closed_workplaces", "closed_visitor_slots" } do
  Expect(
    SmrPlay.Logged("disabled setting " .. key .. ": no Colonist:UpdateWorkplace") == 1,
    "colonists: not one log line for " .. key
  )
end
Expect(#M.disabled == 0, "colonists: still disabled after restoring")
Expect(not next(M.failures), "colonists: recorded a failure")

-- traits: SanatoriumBase:ValidateTraits is copied into each class under it, so taken from those.
-- What stands in for it is no method to a need that would name it, and raises an error as a missing
-- one does, its text one that verify's log step lets through.
if UICity.labels.Dome then
  local validate, holders = SanatoriumBase.ValidateTraits, {}
  local missing = setmetatable({}, {
    __call = function()
      error("injected")
    end,
  })
  for _, class in pairs(g_Classes) do
    if rawget(class, "ValidateTraits") == validate then
      class.ValidateTraits, holders[#holders + 1] = missing, class
    end
  end
  M.Validate()

  local dome = UICity.labels.Dome[1]
  local ok, school, sanatorium = pcall(function()
    local shown = {}

    for i, id in ipairs { "School", "Sanatorium" } do
      local site = PlaceConstructionSite(UICity, id, dome:GetPos(), 0)
      shown[i] = Shown(site).trait1
      DoneObject(site)
    end

    return shown[1], shown[2]
  end)

  for _, class in ipairs(holders) do
    class.ValidateTraits = validate
  end
  M.Validate()

  local context = "settle trait1 (Sanatorium)"
  Expect(ok and school and sanatorium, "traits: a site lost its trait rows: " .. tostring(school))
  Expect((M.failures[context] or 0) > 0, "traits: the Sanatorium recorded no failure")
  M.failures[context] = nil
  Expect(not next(M.failures), "traits: recorded another failure")
end

-- power
WithDisabled(
  function(setting)
    return setting.key == "closed_shifts" or setting.key == "robot_shifts"
  end,
  "injected",
  function()
    local site = PlaceConstructionSite(UICity, "MachinePartsFactory", point(100000, 470000), 0)
    WhenBuiltPanel.Params(site).ui_working = false

    local window = WhenBuiltPanel.Open(site)
    WhenBuiltPanel.Click(WhenBuiltPanel.Control(window, "ui_working"))
    window:delete()

    Expect(M.Get(site, "ui_working"), "power: the site did not turn on")
    DoneObject(site)
  end
)
Expect(not next(M.failures), "power: recorded a failure")

-- By Guard context: what breaks, and the titles left.
local breaks = {
  ["build Work Shifts title"] = { g_Classes.MachinePartsFactory, "ShowUIWorkshiftsTitle", 0 },
  ["draw Work Shifts title"] = M.SETTINGS_BY_KEY.robot_shifts -- Its icons are Robots'.
      and { _G, "UIWorkshiftsTitleUpdate", 1 }
    or nil,
  ["draw Work Shifts rollover"] = {
    g_Classes.MachinePartsFactory,
    "GetUIWorkshiftsRollover",
    1,
  },
  ["rollover closed_shifts (MachinePartsFactory)"] = { StatsImpacts.NightShift, "Condition", 1 },
}
for context, broken in sorted_pairs(breaks) do
  local holder, name, want = table.unpack(broken)
  local game = rawget(holder, name)

  holder[name] = function()
    error("injected")
  end
  local ok, shown = pcall(ShiftsShown)
  holder[name] = game

  Expect(ok, "shifts: " .. context .. " failing: " .. tostring(shown))
  if ok then
    Expect(shown.titles == want, context .. " failing, " .. shown.titles .. " titles")
    Expect(shown.overtime and shown.closed_shifts, context .. " failing, a shift row is missing")
  end
  Expect(M.failures[context], "shifts: " .. context .. " not recorded")
  Expect(SmrPlay.Logged(context .. " failed") == 1, "shifts: not one log line for " .. context)
  M.failures[context] = nil

  local other = next(M.failures)
  Expect(not other, "shifts: " .. context .. " failing took more with it: " .. tostring(other))
end

-- button
local function ShownOnFactory()
  local site = PlaceConstructionSite(UICity, "MachinePartsFactory", point(100000, 470000), 0)
  local shown = Shown(site)
  DoneObject(site)

  return shown
end

local working = M.SETTINGS_BY_KEY.ui_working
local builder = working.button
working.button = function()
  error("injected")
end
local broken = { build = ShownOnFactory() }
working.button = builder

local factory = g_Classes.MachinePartsFactory
local update = rawget(factory, "ToggleWorking_Update")
factory.ToggleWorking_Update = function()
  error("injected")
end
broken.draw = ShownOnFactory()
factory.ToggleWorking_Update = update

for phase, shown in sorted_pairs(broken) do
  local context = phase .. " ui_working (MachinePartsFactory)"

  Expect(not shown.ui_working, "button: a button failing to " .. phase .. " is still there")
  Expect(
    shown.notify and shown.priority and shown.specialist_enforce_mode and shown.closed_shifts,
    "button: a button failing to " .. phase .. " took others with it"
  )
  Expect(M.failures[context] == 1, "button: " .. context .. " not recorded once")
  Expect(SmrPlay.Logged(context .. " failed") == 1, "button: not one log line for " .. context)
  M.failures[context] = nil
end

local specialists = table.find_value(M.ALL, "key", "specialist_enforce_mode")
local class = specialists.game_button.class
specialists.game_button.class = "WhenBuiltNoSuchClass"
M.Validate()
local shown = ShownOnFactory()
specialists.game_button.class = class
M.Validate()

Expect(not shown.specialist_enforce_mode, "button: one whose class is gone is still there")
Expect(shown.priority and shown.ui_working, "button: a class gone took others with it")
Expect(
  SmrPlay.Logged("disabled setting specialist_enforce_mode: ") == 1,
  "button: not one log line for a class gone"
)

-- picker
local farm = g_Classes.Farm
local production = rawget(farm, "GetUICropProductionText")
local site = PlaceConstructionSite(UICity, "Farm", point(100000, 470000), 0)
site:SetCrop(1, "Wheat")

farm.GetUICropProductionText = function()
  error("injected")
end
local built, window = pcall(WhenBuiltPanel.Open, site)
farm.GetUICropProductionText = production

Expect(built, "picker: the section did not build: " .. tostring(window))
if built then
  local row = WhenBuiltPanel.Control(window, "selected_crop", 1)
  local open, opened = OpenInfopanelItems, nil

  OpenInfopanelItems = function(object, _, slot)
    opened = object == site and slot
  end
  local ok, err = pcall(WhenBuiltPanel.Click, row)
  OpenInfopanelItems = open

  Expect(ok, "picker: " .. tostring(err))
  Expect(
    opened == 1,
    "picker: a click on a row that failed to draw does not open the site's picker"
  )
  window:delete()
end
DoneObject(site)

local context = "draw selected_crop (Farm)"
Expect(M.failures[context], "picker: not recorded") -- Twice: a row draws as it is built and opened.
Expect(SmrPlay.Logged(context .. " failed") == 1, "picker: not one log line")
M.failures[context] = nil

-- prices
local law, sponsor = "Policy_BlackMarketTrading", MissionSponsors[next(RivalAIs)]
local context, bought = "build Black Market", sponsor.black_market_resource
local site = PlaceConstructionSite(UICity, "TradePad", point(100000, 470000), 0)

WhenBuiltPanel.SetLaw(law, true)
sponsor.black_market_resource = setmetatable({}, {
  __concat = function()
    error("injected")
  end,
})
local built, window = pcall(WhenBuiltPanel.Open, site)
sponsor.black_market_resource = bought
WhenBuiltPanel.SetLaw(law, false)

Expect(built, "prices: the section did not build: " .. tostring(window))
if built then
  Expect(
    not WhenBuiltPanel.Control(window, "export_resource", "prices"),
    "prices: failing, they are still there"
  )
  Expect(
    WhenBuiltPanel.Control(window, "export_resource", 1)
      and WhenBuiltPanel.Control(window, "import_resource")
      and WhenBuiltPanel.Control(window, "TradeAmount"),
    "prices: failing, they took a row with them"
  )
  window:delete()
end
DoneObject(site)
Expect(M.failures[context] == 1, "prices: not one failure recorded")
Expect(SmrPlay.Logged(context .. " failed") == 1, "prices: not one log line")
M.failures[context] = nil

-- bar
local class = InfopanelTitle
local site = PlaceConstructionSite(UICity, "MachinePartsFactory", point(100000, 470000), 0)

InfopanelTitle = setmetatable({}, {
  __index = function()
    error("injected")
  end,
})
local opened, window = pcall(WhenBuiltPanel.Open, site)
InfopanelTitle = class

Expect(opened, "bar: the section did not build")
if opened then
  local section = window[1]

  Expect(
    section.idSectionTitle.parent == section.idSectionTitleRight.parent,
    "bar: a broken bar took the title off the section's own line"
  )
  Expect(WhenBuiltPanel.Control(window, "priority"), "bar: a broken bar took the buttons with it")
  window:delete()
end
DoneObject(site)

Expect(M.failures["header bar"] == 1, "bar: not recorded once")
Expect(SmrPlay.Logged("header bar failed") == 1, "bar: not one log line")
M.failures["header bar"] = nil

-- projects
local project = WhenBuiltPanel.MarkProject("LandscapeTerrace", nil, {})
local plant = PlaceConstructionSite(UICity, "MachinePartsFactory", point(100000, 470000), 0)
WhenBuiltPanel.Params(project).notify = true

local function ProjectsOff(case, line)
  local logged = SmrPlay.Logged(line)
  M.Validate()
  local shown, building = Shown(project), Shown(plant)

  Expect(not shown.notify and not shown.strip, "projects: " .. case .. ", the button is there")
  Expect(shown.note == 594802000042, "projects: " .. case .. ", no note that features are off")
  Expect(building.notify and building.priority, "projects: " .. case .. ", a building lost its own")
  Expect(#M.disabled == 1, "projects: " .. case .. ", disabled " .. #M.disabled .. " features")
  Expect(
    SmrPlay.Logged(line) == logged + 1,
    "projects: " .. case .. ", " .. SmrPlay.Logged(line) - logged .. " log lines"
  )
end

local hook = M.PROJECT_HOOK
M.PROJECT_HOOK = nil
M.hook_problems[1] = { what = "hook of projects", why = "injected" }
ProjectsOff("no hook", "disabled hook of projects: injected")
M.PROJECT_HOOK, M.hook_problems[1] = hook, nil

local preset = NotificationPresets[M.PROJECT_NOTIFICATION]
NotificationPresets[M.PROJECT_NOTIFICATION] = nil
ProjectsOff("no preset", "disabled notification of projects: no notification preset")

project:Complete(true)
Expect(not IsValid(project), "projects: no preset, one did not complete")
NotificationPresets[M.PROJECT_NOTIFICATION] = preset
M.Validate()
Expect(#M.disabled == 0, "projects: still disabled after restoring")
Expect(not FindNotification(M.PROJECT_NOTIFICATION), "projects: no preset, one notified")
Expect(not next(M.failures), "projects: recorded a failure")

project = WhenBuiltPanel.MarkProject("LandscapeTerrace", nil, {})
WhenBuiltPanel.Params(project).notify = true
local get = M.Get
M.Get = function()
  error("injected project")
end
project:Complete(true)
M.Get = get

Expect(not IsValid(project), "projects: a break in reading one kept it from completing")
Expect(#table.keys(M.failures) == 1, "projects: " .. #table.keys(M.failures) .. " failures")
Expect(not FindNotification(M.PROJECT_NOTIFICATION), "projects: one it could not read notified")
M.failures = {}
DoneObject(plant)

-- empty
local shown = WithDisabled(function(setting)
  return setting.button
end, "injected", ShownOnFactory)

Expect(not shown.strip, "empty: the strip is still there")
Expect(shown.note and shown.closed_shifts, "empty: the note or the rows are missing")
Expect(#M.disabled == 0, "empty: still disabled after restoring")
Expect(not next(M.failures), "empty: recorded a failure")

-- default
local function Injected()
  error("injected default")
end

UIColony.WhenBuiltDefaults = { MachinePartsFactory = { priority = 3 } }

local params = M.DefaultParams
M.DefaultParams = Injected
local bare = PlaceConstructionSite(UICity, "MachinePartsFactory", point(100000, 470000), 0)

local controller = GetConstructionController("construction")
local drawn = pcall(controller.Activate, controller, "DroneHub")
controller:Deactivate()
M.DefaultParams = params

local new_button = M.NewButton
M.NewButton = function(parent, control, ...)
  if control.setting.key == "default" then
    Injected()
  end

  return new_button(parent, control, ...)
end
local window = WhenBuiltPanel.Open(bare)
M.NewButton = new_button

Expect(IsValid(bare) and not bare.copy_params, "default: a break kept a site from starting bare")
Expect(drawn, "default: a break reached the game's construction cursor")
Expect(not WhenBuiltPanel.DefaultButton(window), "default: a button that broke is there")
Expect(WhenBuiltPanel.Control(window, "notify"), "default: its break took the strip")
Expect(WhenBuiltPanel.Control(window, "closed_shifts"), "default: its break took the rows")
Expect(#table.keys(M.failures) == 4, "default: " .. #table.keys(M.failures) .. " failures, want 4")

window:delete()
DoneObject(bare)
UIColony.WhenBuiltDefaults = nil
M.failures = {}

-- uplink
local function ShownOnExtender()
  local site = PlaceConstructionSite(UICity, "DroneHubExtender", point(100000, 470000), 0)
  local window = WhenBuiltPanel.Open(site)
  local shown = {
    count = #window,
    section = WhenBuiltPanel.UplinkPill(window) ~= nil,
    after = WhenBuiltPanel.BuildAfterRow(window) ~= nil,
  }
  for _, control in ipairs(WhenBuiltPanel.Controls(window)) do
    shown[control.WhenBuiltSetting] = true
  end

  local link = WhenBuiltPanel.Control(window, "uplink_handle")
  if link then
    SelectObj(site)
    WhenBuiltPanel.Click(link)
    shown.mode = site.interaction_mode
    WhenBuiltPanel.Click(link)
    SelectObj()
  end
  window:delete()
  DoneObject(site)

  return shown
end

local uplink = g_Classes.sectionUplink
local whole = ShownOnExtender()

Expect(whole.section, "uplink: no section in the working game")
Expect(whole.after, "uplink: no row of Build After in the working game")

g_Classes.sectionUplink = nil
M.Validate()
local gone_ok, gone = pcall(ShownOnExtender)
g_Classes.sectionUplink = uplink
M.Validate()

local init = uplink.Init
uplink.Init = function(...)
  init(...)
  error("injected")
end
local raising_ok, raising = pcall(ShownOnExtender)
uplink.Init = init

Expect(gone_ok, "uplink: with the section's class gone: " .. tostring(gone))
Expect(raising_ok, "uplink: with the section's class raising: " .. tostring(raising))

broken = { gone = gone_ok and gone or nil, raising = raising_ok and raising or nil }
for how, shown in sorted_pairs(broken) do
  local name = "uplink: with the section's class " .. how

  Expect(
    not shown.section and not shown.after and shown.count == whole.count - 2,
    name .. ", a part of it or of Build After is there"
  )
  Expect(shown.mode == "set_uplink", name .. ", the Link button does not start the link mode")
  Expect(
    shown.notify and shown.priority and shown.ui_working,
    name .. ", other controls went with it"
  )
end

for key, what in pairs {
  uplink_handle = "section of uplink_handle",
  build_after = "row of Build After",
} do
  local context = "build " .. key .. " (DroneHubExtender)"
  Expect(
    SmrPlay.Logged("disabled " .. what .. ": no class sectionUplink") == 1,
    "uplink: not one log line for the class gone, " .. key
  )
  Expect(M.failures[context] == 1, "uplink: raising, not recorded once, " .. key)
  Expect(SmrPlay.Logged(context .. " failed") == 1, "uplink: raising, not one log line, " .. key)
  M.failures[context] = nil
end
Expect(#M.disabled == 0, "uplink: still disabled after restoring")

-- after
local waiting = {}
for i, id in ipairs { "MachinePartsFactory", "PolymerPlant", "PolymerPlant" } do
  waiting[i] = PlaceConstructionSite(UICity, id, point(55000 + 45000 * i, 470000), 0)
end
WhenBuiltPanel.Params(waiting[1]).notify = true

local function PickFirst(other)
  M.PickSite(waiting[1], other, "WhenBuiltAfter")
end

PickFirst(waiting[2])
g_Classes.sectionUplink = nil
local canceled, problem = pcall(function()
  M.Validate()
  waiting[2]:Cancel()
end)
g_Classes.sectionUplink = uplink
M.Validate()
Expect(canceled, "after: the row out: " .. tostring(problem))
Expect(waiting[1].ui_working, "after: the row out, a site waiting did not start")

PickFirst(waiting[3])
local restore = SmrPlay.Without(ConstructionSite, "SetUIWorking")()
local ok, copied = pcall(function()
  M.Validate()
  waiting[3]:Cancel()

  return waiting[1]:GetCopyParams()
end)
local held = waiting[1].WhenBuiltAfter
restore()
Expect(ok and copied.notify, "after: disabled, a copy lost its settings: " .. tostring(copied))
Expect(held and not waiting[1].ui_working, "after: disabled, the site forgot its wait")
Expect(
  SmrPlay.Logged("disabled turning on the sites of Build After: no ConstructionSite:SetUIWorking")
    == 1,
  "after: not one log line"
)
M.Validate()
Expect(#M.disabled == 0, "after: still disabled after restoring")
Expect(not next(M.failures), "after: disabled, recorded a failure")
DoneObject(waiting[1])

-- refused
local refused = M.site_refused
M.site_refused = { CanBeControlled = true }
M.Validate()
Expect(not M.SETTINGS_BY_KEY.uplink_handle, "refused: the uplink setting is still on")
Expect(
  SmrPlay.Logged("disabled setting uplink_handle: no site method CanBeControlled") > 0,
  "refused: no log line"
)

M.site_refused = refused
M.Validate()
Expect(#M.disabled == 0, "refused: still disabled after restoring")

-- carried
local robots = table.find_value(M.ALL, "key", "robot_shifts")
if robots and IsDlcAvailable(robots.dlc) then
  robots.check = function()
    return "injected"
  end
  M.Validate()

  local site = PlaceConstructionSite(UICity, "MachinePartsFactory", point(100000, 470000), 0)
  local params = WhenBuiltPanel.Params(site)
  params.robot_shifts, params.closed_shifts = { true, false, false }, { false, false, false }

  local window = WhenBuiltPanel.Open(site)
  local shift = WhenBuiltPanel.Control(window, "closed_shifts", 1)
  local drawn = shift and shift.idIcon:GetImage()

  if shift then
    shift:OnActivate(site, false)
  end
  local closed = M.View(site).closed_shifts[1]

  window:delete()
  DoneObject(site)

  local factory =
    PlaceConstructionSite(UICity, "MachinePartsFactory", point(100000, 470000), 0):Complete(true)
  WhenBuiltPanel.WaitBuilt { factory }
  factory:SetShiftRobots(1, true)
  M.CloseShiftSlots(factory, "workers", factory.max_workers, { 0 })
  local slots = factory.max_workers - factory.closed_workplaces[1]
  DoneObject(factory)

  robots.check = nil
  M.Validate()

  Expect(
    drawn == "UI/IconsRemaster/Sections/workshifts_active.tga",
    "carried: shift 1 drew " .. tostring(drawn)
  )
  Expect(closed, "carried: a click left shift 1 open")
  Expect(slots == 0, "carried: a built Robots shift has " .. slots .. " colonist slots open")
  Expect(not next(M.failures), "carried: recorded a failure")
end

-- failing
local range = table.find_value(M.ALL, "key", "UIRange")
local gather = range.gather
range.gather = function()
  error("injected")
end

local bld =
  PlaceConstructionSite(UICity, "TriboelectricScrubber", point(100000, 470000), 0):Complete(true)
local params = bld:GetCopyParams()

range.gather = gather
DoneObject(bld)

local context = "gather UIRange (TriboelectricScrubber)"
Expect(
  params and params.priority and params.UIRange == nil,
  "failing: GetCopyParams did not return the game's table"
)
Expect(M.failures[context] == 1, "failing: not recorded once")
Expect(SmrPlay.Logged(context .. " failed") > 0, "failing: no log line")
M.failures[context] = nil

-- pose
local opened = table.find_value(M.ALL, "key", "opened")
local pose = opened.pose
opened.pose = function()
  error("injected")
end

local posed = PlaceConstructionSite(UICity, "StirlingGenerator", point(100000, 470000), 0)
M.Set(posed, "opened", true)

opened.pose = pose

context = "pose opened (StirlingGenerator)"
Expect(posed:GetStateText() == "idle", "pose: the model moved")
Expect(M.View(posed).opened == true, "pose: the setting is not set")
Expect(M.failures[context] == 2, "pose: not recorded as the site was placed and set")
Expect(SmrPlay.Logged(context .. " failed") == 1, "pose: not one log line")
M.failures[context] = nil

local proxy = GetConstructionProxy
GetConstructionProxy = function()
  error("injected")
end

-- Its site is set open, which the model does not show yet.
local set, problem = pcall(M.Set, posed, "priority", 3)

GetConstructionProxy = proxy

context = "pose site"
Expect(set, "pose: the failing lookup reached the click: " .. tostring(problem))
Expect(M.Get(posed, "priority") == 3, "pose: the failing lookup cost the setting")
Expect(posed:GetStateText() == "idle", "pose: the failing lookup moved the model")
Expect(M.failures[context] == 1, "pose: the failing lookup is not recorded")
Expect(SmrPlay.Logged(context .. " failed") == 1, "pose: the failing lookup is not one log line")
M.failures[context] = nil

M.PoseSite(posed)
M.PoseState(posed, "working") -- A state of other models, for which the game shows idle.
Expect(posed:GetStateText() == "idleOpened", "pose: a model without the state moved")

posed:ChangeEntity("TriboelectricScrubberSphere") -- Neither the state nor the ball's spots.
M.PoseSite(posed)
M.PoseBall(posed, 8, TriboelectricScrubber)
Expect(not next(M.failures), "pose: a model without the state or the ball recorded a failure")
DoneObject(posed)
M.PoseSite(posed) -- An engine error in the log otherwise, which fails verify.

-- tag
local priority = rawget(factory, "GetUIPriority")

factory.GetUIPriority = function()
  error("injected")
end

local site = PlaceConstructionSite(UICity, "MachinePartsFactory", point(100000, 470000), 0)
local view = M.View(site)
local text = TTranslate(M.WithTags(T(370449987367), view), site) -- Priority rollover

factory.GetUIPriority = priority

context = "tag UIPriority (MachinePartsFactory)"
Expect(text:find("</color>", 1, true), "tag: the rollover was cut short")
Expect(
  not text:find(TTranslate(site:GetUIPriority(), site), 1, true),
  "tag: the site's own value filled the tag"
)
Expect(M.failures[context] == 1, "tag: not recorded once")
Expect(SmrPlay.Logged(context .. " failed") > 0, "tag: no log line")
M.failures[context] = nil
DoneObject(site)

-- ctrl
local site = PlaceConstructionSite(UICity, "MachinePartsFactory", point(100000, 470000), 0)
local window = WhenBuiltPanel.Open(site)
local button = WhenBuiltPanel.Control(window, "priority")

Expect(button, "ctrl: no priority button")

-- The game's Ctrl test is swapped only around a click that cannot raise: every button reads it.
if button then
  local held = IsMassUIModifierPressed
  IsMassUIModifierPressed = function()
    error("injected")
  end
  pcall(WhenBuiltPanel.Click, button)
  IsMassUIModifierPressed = held

  Expect(M.Get(site, "priority"), "ctrl: the click did not set the clicked site")
  Expect(M.failures.broadcast == 1, "ctrl: not recorded once")
  Expect(SmrPlay.Logged("broadcast failed") > 0, "ctrl: no log line")
  M.failures.broadcast = nil
end

window:delete()
DoneObject(site)

-- bad
local dome = PlaceConstructionSite(UICity, "DomeBasic", point(100000, 470000), 0)
dome.copy_params = {
  traits_filter = { Enthusiast = 5 },
  birth_policy = "garbage",
  accept_colonists = 7,
  closed_workplaces = {},
  forbidden_resources = {},
}
local view = M.View(dome)
Expect(
  view.birth_policy == BirthPolicy.Enabled
    and view.accept_colonists == true
    and not next(view.traits_filter),
  "bad: the View reads stored garbage"
)

Shown(dome)

local built = dome:Complete(true)
Sleep(1000) -- The apply waits for GameInit, in game time.
Expect(
  built.birth_policy == BirthPolicy.Enabled
    and built.accept_colonists == true
    and not next(built.traits_filter),
  "bad: garbage applied"
)
Expect(SmrPlay.Logged('birth_policy="garbage" ignored') > 0, "bad: no log line")
Expect(
  SmrPlay.Logged("traits_filter={ Enthusiast = 5, } ignored") > 0,
  "bad: no log line for the traits filter"
)
DoneObject(built)
Expect(not next(M.failures), "bad: recorded a failure")

-- valid
local import = M.SETTINGS_BY_KEY.import_resource
local valid = import.valid
local site = PlaceConstructionSite(UICity, "TradePad", point(100000, 470000), 0)

site.copy_params = {
  export_resource = "Metals",
  import_resource = "Concrete",
  TradeAmount = 15000,
  closed_workplaces = {},
  forbidden_resources = {},
}
import.valid = function()
  error("injected")
end

local pad = site:Complete(true)
Sleep(1000)

import.valid = valid

local context = "valid import_resource (TradePad)"
Expect(
  pad.export_resource == "Metals" and not pad.import_resource and pad.TradeAmount == 15000,
  string.format(
    "valid: the pad holds %s > %s, %d",
    tostring(pad.export_resource),
    tostring(pad.import_resource),
    pad.TradeAmount
  )
)
Expect(M.failures[context] == 1, "valid: not recorded once")
Expect(SmrPlay.Logged(context .. " failed") == 1, "valid: not one log line")
M.failures[context] = nil
DoneObject(pad)

-- stale
local Positive, Negative = TraitFilterState.Positive, TraitFilterState.Negative
local site = PlaceConstructionSite(UICity, "DomeBasic", point(100000, 470000), 0)

site.copy_params = {
  traits_filter = { Enthusiast = Positive, WhenBuiltNoSuchTrait = Negative },
  closed_workplaces = {},
  forbidden_resources = {},
}

local built = site:Complete(true)
Sleep(1000)
Expect(
  built.traits_filter.Enthusiast == Positive and built.traits_filter.WhenBuiltNoSuchTrait == nil,
  "stale: holds " .. ValueToLuaCode(built.traits_filter):gsub("%s+", " ")
)
Expect(SmrPlay.Logged("applied, dropped WhenBuiltNoSuchTrait") > 0, "stale: the drop is not named")
DoneObject(built)
Expect(not next(M.failures), "stale: recorded a failure")

-- guard: failing, on a built Dome's dialog, where the game's double-click would close it.
local dome = PlaceConstructionSite(UICity, "DomeBasic", point(100000, 470000), 0):Complete(true)
local guard = PropDomeFilter[M.TRAITS_GUARD]

dome:OpenFilterTraits("Positive")
local dialog, trait = GetDialog("DomeTraits"), nil
for _ = 1, 40 do
  local function walk(win)
    if IsKindOf(win, "PropDomeFilter") and win.prop_meta.value == "Enthusiast" then
      trait = win
    end
    for _, child in ipairs(win) do
      walk(child)
    end
  end
  walk(dialog)
  if trait then
    break
  end
  Sleep(50)
end

PropDomeFilter[M.TRAITS_GUARD] = function()
  error("injected")
end
local done = trait and pcall(trait.OnMouseButtonDoubleClick, trait, nil, "L")
PropDomeFilter[M.TRAITS_GUARD] = guard
Sleep(100)

Expect(trait and done, "guard: no trait to double-click")
Expect(
  GetDialog("DomeTraits") == dialog and not GetCommandCenterDialog(),
  "guard: a failing guard let the double-click through"
)
Expect(M.failures["traits double-click"] == 1, "guard: not recorded once")
Expect(SmrPlay.Logged("traits double-click failed") > 0, "guard: no log line")
M.failures["traits double-click"] = nil
CloseCommandCenter()
CloseDialog("DomeTraits")
DoneObject(dome)

-- guard: not installed.
local key = M.TRAITS_GUARD
M.TRAITS_GUARD = nil
M.Validate()

local site = PlaceConstructionSite(UICity, "DomeBasic", point(100000, 470000), 0)
local shown = Shown(site)
DoneObject(site)

local disabled = table.find_value(M.disabled, "what", "setting traits_filter")
M.TRAITS_GUARD = key
M.Validate()

Expect(
  disabled and disabled.why == "no guard on a trait's double-click",
  "guard: the traits filter is not disabled without its guard"
)
Expect(not shown.traits_filter, "guard: its button is still there")
Expect(#M.disabled == 0, "guard: still disabled after restoring")

-- shared
local shared = { priority = 2, closed_workplaces = {}, forbidden_resources = {} }
local a = PlaceConstructionSite(UICity, "MachinePartsFactory", point(100000, 470000), 0)
local b = PlaceConstructionSite(UICity, "MachinePartsFactory", point(145000, 470000), 0)
a.copy_params, b.copy_params = shared, shared

WhenBuiltPanel.Params(a).priority = 3
Expect(
  a.copy_params.priority == 3 and b.copy_params.priority == 2,
  "shared: a write reached the other site"
)
DoneObject(a)
DoneObject(b)

-- copy
local depot = g_Classes.UniversalStorageDepot
local can_copy = rawget(depot, "CanCopy")

depot.CanCopy = function()
  error("injected")
end

local site = PlaceConstructionSite(UICity, "UniversalStorageDepot", point(100000, 470000), 0)
local copies = site:CanCopy()

depot.CanCopy = can_copy
DoneObject(site)

context = "copy (UniversalStorageDepot)"
Expect(copies == false, "copy: a failing hook answered " .. tostring(copies))
Expect(M.failures[context] == 1, "copy: not recorded once")
Expect(SmrPlay.Logged(context .. " failed") > 0, "copy: no log line")
M.failures[context] = nil

-- capacity
local get_max = rawget(g_Classes.SmrDevDepot, "GetMaxStorage")
g_Classes.SmrDevDepot.GetMaxStorage = function()
  error("injected")
end

local site = PlaceConstructionSite(UICity, "SmrDevDepot", point(100000, 470000), 0)
local ok, problem = pcall(function()
  local window = WhenBuiltPanel.Open(site)
  local row = WhenBuiltPanel.Control(window, "storage_modes", "Metals")
  local before = row.idIcon:GetImage()

  WhenBuiltPanel.Click(row)
  row:OnContextUpdate(site)

  Expect(row.idIcon:GetImage() ~= before, "capacity: a click no longer changes the row")
  for name, line in sorted_pairs(WhenBuiltPanel.StorageLines(window)) do
    Expect(not line:find("%d"), "capacity: " .. name .. " shows " .. line)
  end
  window:delete()
end)

g_Classes.SmrDevDepot.GetMaxStorage = get_max
DoneObject(site)

context = "draw capacity storage_modes (SmrDevDepot)"
Expect(ok, "capacity: " .. tostring(problem))
Expect(M.failures[context], "capacity: not recorded")
Expect(SmrPlay.Logged(context .. " failed") == 1, "capacity: not one log line")
M.failures[context] = nil
Expect(not next(M.failures), "capacity: recorded another failure")

-- left
-- A range's hint measures how far the other sites are.
local neighbour = PlaceConstructionSite(UICity, "MachinePartsFactory", point(130000, 470000), 0)
Sleep(100)

for _, id in ipairs { "MachinePartsFactory", "School", "SmrDevDepot", "DroneHub", "TradePad" } do
  local site = PlaceConstructionSite(UICity, id, point(100000, 470000), 0)
  local window = WhenBuiltPanel.Open(site)

  DoneObject(site)

  local function walk(win)
    if win.GetRolloverText then
      local ok, problem = pcall(win.GetRolloverText, win)
      Expect(ok, "left: " .. id .. "'s " .. win.class .. " hint: " .. tostring(problem))
    end

    for _, child in ipairs(win) do
      walk(child)
    end
  end
  walk(window)

  window:delete()
end
DoneObject(neighbour)
Expect(not next(M.failures), "left: recorded " .. table.concat(table.keys(M.failures, true), ", "))
M.failures = {}

-- queued
local extender = PlaceConstructionSite(UICity, "DroneHubExtender", point(130000, 470000), 0)
local hub = PlaceConstructionSite(UICity, "DroneHub", point(100000, 470000), 0):Complete(true)

local ok, problem = pcall(ConstructionSite.WhenBuiltApplyExtras, hub, { UIWorkRadius = 20 })
WhenBuiltPanel.WaitBuilt { hub }
Expect(ok, "queued: " .. tostring(problem))
Expect(hub.UIWorkRadius == 20, "queued: the hub's range is " .. tostring(hub.UIWorkRadius))
Expect(M.Get(extender, "uplink_handle") == nil, "queued: an extender's site is linked to the hub")
DoneObject(extender)
DoneObject(hub)
Expect(not next(M.failures), "queued: recorded a failure")

-- upgrades
local AI, AUTOMATION = "MachinePartsFactory_FactoryAI", "MachinePartsFactory_Automation"
UIColony:UnlockUpgrade(AI)
UIColony:LockUpgrade(AUTOMATION)

local function Queued(queued, x)
  local site = PlaceConstructionSite(UICity, "MachinePartsFactory", point(x, 470000), 0)
  site.copy_params = { queued_upgrades = queued, closed_workplaces = {}, forbidden_resources = {} }

  return site:Complete(true)
end

-- Expects a failure since the last call, and one log line for each kind.
local logged = #ModMessageLog
local function ExpectOneLine(case)
  Expect(next(M.failures), case .. ": no failure")
  for context, count in sorted_pairs(M.failures) do
    Expect(
      SmrPlay.Logged(context .. " failed", logged) == 1,
      case .. ": " .. context .. ", " .. count .. " failures, not one log line"
    )
  end
  M.failures, logged = {}, #ModMessageLog
end

local known = Queued({ [AI] = true, [AUTOMATION] = true, WhenBuiltNoSuchUpgrade = true }, 100000)
local shaped = Queued({ [AI] = "yes" }, 145000)
Sleep(1000)

Expect(known:IsUpgradeBeingConstructed(AI), "upgrades: a known id did not start")
Expect(not known:IsUpgradeBeingConstructed(AUTOMATION), "upgrades: a locked id started")
Expect(
  SmrPlay.Logged("skipped WhenBuiltNoSuchUpgrade, waiting for research " .. AUTOMATION) > 0,
  "upgrades: the unknown id and the one waiting are not named"
)
shaped.queued_upgrades = "yes"
UIColony:UnlockUpgrade(AUTOMATION)
WhenBuiltPanel.WaitFor(function()
  return known:IsUpgradeBeingConstructed(AUTOMATION) and not rawget(shaped, "queued_upgrades")
end)
Expect(known:IsUpgradeBeingConstructed(AUTOMATION), "upgrades: one waiting did not start")
Expect(rawget(shaped, "queued_upgrades") == nil, "upgrades: a field of another shape stays")
RemoveNotification(M.STARTED_NOTIFICATION)
Expect(not shaped:IsUpgradeBeingConstructed(AI), "upgrades: a queue of another shape applied")
Expect(SmrPlay.Logged(AI .. ' = "yes", } ignored') > 0, "upgrades: no log line for the other shape")
DoneObject(known)
DoneObject(shaped)
Expect(not next(M.failures), "upgrades: recorded a failure")

-- bells
local bells = {
  site = PlaceConstructionSite(UICity, "MachinePartsFactory", point(100000, 470000), 0),
  built = PlaceConstructionSite(UICity, "MachinePartsFactory", point(145000, 470000), 0):Complete(
    true
  ),
}
WhenBuiltPanel.WaitBuilt { bells.built }
bells.built:ConstructUpgrade(AI)

local function ExpectPlain(case)
  for name, obj in sorted_pairs(bells) do
    local window = name == "site" and WhenBuiltPanel.Open(obj) or WhenBuiltPanel.OpenUpgrades(obj)
    local row = name == "site" and WhenBuiltPanel.Control(window, "queued_upgrades", AI)

    for _, win in ipairs(name == "built" and window[1] or empty_table) do
      if IsKindOf(win, "InfopanelActiveSection") and obj:GetUpgradeID(win.context.i) == AI then
        row = win
      end
    end

    Expect(not WhenBuiltPanel.Bell(window, AI), "bells: " .. case .. ", a bell on the " .. name)
    Expect(
      row and row.idContent.Margins == box(2, 0, 20, 0),
      "bells: " .. case .. ", no upgrade row as the game's on the " .. name
    )

    if name == "site" and row then
      local before = (M.View(obj).queued_upgrades or empty_table)[AI]

      WhenBuiltPanel.Click(row)
      Expect(
        (M.View(obj).queued_upgrades or empty_table)[AI] ~= before,
        "bells: " .. case .. ", the row takes no click"
      )
    end
    window:delete()
  end
end

local bells_preset = NotificationPresets[M.UPGRADE_NOTIFICATION]
NotificationPresets[M.UPGRADE_NOTIFICATION] = nil
M.Validate()
ExpectPlain("no preset")
Expect(#M.disabled == 1, "bells: no preset, disabled " .. #M.disabled .. " features")
bells.built.notify_upgrades = { [AI] = true }
bells.built:ApplyUpgrade(AI)
Expect(bells.built:HasUpgrade(AI), "bells: no preset, an upgrade did not complete")
Expect(not bells.built.notify_upgrades, "bells: no preset, an upgrade completed is still asked for")
NotificationPresets[M.UPGRADE_NOTIFICATION] = bells_preset
M.Validate()
Expect(#M.disabled == 0, "bells: still disabled after restoring")
Expect(not next(M.failures), "bells: no preset, recorded a failure")
Expect(not FindNotification(M.UPGRADE_NOTIFICATION), "bells: no preset, it notified")

DoneObject(bells.built)
bells.built =
  PlaceConstructionSite(UICity, "MachinePartsFactory", point(190000, 470000), 0):Complete(true)
WhenBuiltPanel.WaitBuilt { bells.built }
bells.built:ConstructUpgrade(AI)

local set_title = rawget(XTextButton, "SetRolloverTitle")
local game_title = XTextButton.SetRolloverTitle
XTextButton.SetRolloverTitle = function(win, ...)
  if rawget(win, "WhenBuiltBell") then
    error("injected bell")
  end

  return game_title(win, ...)
end
local plain_ok, plain = pcall(ExpectPlain, "a draw broken")
XTextButton.SetRolloverTitle = set_title

Expect(plain_ok, "bells: a draw broken: " .. tostring(plain))
ExpectOneLine("bells: a draw broken")

-- locked
local locked_id = "MachinePartsFactory_Automation"
UIColony:LockUpgrade(locked_id)
WhenBuiltPanel.SetLevel("All")

-- Expects both to show the unlocked upgrades and, where locked, the locked one.
local function ExpectLocked(case, locked)
  for name, obj in sorted_pairs(bells) do
    local window = WhenBuiltPanel.OpenUpgradeRows(obj)

    Expect(
      WhenBuiltPanel.UpgradeRow(window, obj, AI),
      "locked: " .. case .. ", no row of an unlocked one on the " .. name
    )
    Expect(
      (WhenBuiltPanel.UpgradeRow(window, obj, locked_id) ~= nil) == locked,
      "locked: " .. case .. ", a row of a locked one, or none, on the " .. name
    )
    window:delete()
  end
end

-- Runs fn with owner[name] replaced, and puts it back.
local function Replaced(owner, name, value, fn)
  local own = rawget(owner, name)

  rawset(owner, name, value)
  local ok, problem = pcall(fn)
  rawset(owner, name, own)

  Expect(ok, "locked: " .. name .. ": " .. tostring(problem))
end

ExpectLocked("whole", true)

Replaced(Effect_UnlockUpgrade, "Upgrade", false, function()
  M.Validate()
  ExpectLocked("no techs", false)
  Expect(#M.disabled == 1, "locked: no techs, disabled " .. #M.disabled .. " features")
end)
M.Validate()
Expect(#M.disabled == 0, "locked: still disabled after restoring")
Expect(not next(M.failures), "locked: no techs, recorded a failure")

Replaced(UIColony, "TechAvailableCondition", function()
  error("injected techs")
end, function()
  ExpectLocked("techs raising", false)
end)
ExpectOneLine("locked: techs raising")

Replaced(XImage, "new", function(...)
  local props = select(2, ...)
  if props and props.Id == "idPadlock" then
    error("injected padlock")
  end

  return XWindow.new(...)
end, function()
  ExpectLocked("its build raising", false)
end)
ExpectOneLine("locked: its build raising")

local set_back = InfopanelActiveSection.SetIconBack
Replaced(InfopanelActiveSection, "SetIconBack", function(row, ...)
  if rawget(row, "WhenBuiltLocked") then
    error("injected icon")
  end

  return set_back(row, ...)
end, function()
  ExpectLocked("its draw raising", false)
end)
ExpectOneLine("locked: its draw raising")

local set_margins = ipBuilding.SetMargins
Replaced(ipBuilding, "SetMargins", function(panel, ...)
  if rawget(panel, "WhenBuiltMargins") then
    error("injected margins")
  end

  return set_margins(panel, ...)
end, function()
  GetInGameInterface():SetMode("selection")
  SelectObj(bells.built)
  WhenBuiltPanel.WaitFor(function()
    return next(M.failures) ~= nil
  end)

  local panel = GetDialog("Infopanel")
  Expect(
    panel and WhenBuiltPanel.UpgradeRow(panel, bells.built, locked_id),
    "locked: its height raising, no row"
  )
  SelectObj(false)
end)
ExpectOneLine("locked: its height raising")
WhenBuiltPanel.SetLevel("Known Techs")

-- started
local started_preset = NotificationPresets[M.STARTED_NOTIFICATION]
RemoveNotification(M.STARTED_NOTIFICATION)
NotificationPresets[M.STARTED_NOTIFICATION] = nil
M.Validate()
Expect(#M.disabled == 1, "started: no preset, disabled " .. #M.disabled .. " features")
M.Queue(bells.built, locked_id, true)
UIColony:UnlockUpgrade(locked_id)
WhenBuiltPanel.WaitFor(function()
  return bells.built:IsUpgradeBeingConstructed(locked_id)
end)
Expect(bells.built:IsUpgradeBeingConstructed(locked_id), "started: no preset, it did not start")
NotificationPresets[M.STARTED_NOTIFICATION] = started_preset
M.Validate()
Expect(#M.disabled == 0, "started: still disabled after restoring")
Expect(not next(M.failures), "started: no preset, recorded a failure")
Expect(not FindNotification(M.STARTED_NOTIFICATION), "started: no preset, it notified")

bells.built:StopUpgradeConstruction(locked_id)
UIColony:LockUpgrade(locked_id)
M.Queue(bells.built, locked_id, true)
UIColony:UnlockUpgrade(locked_id)
WhenBuiltPanel.WaitFor(function()
  return WhenBuiltPanel.NotificationWindow(M.STARTED_NOTIFICATION)
end)

local started = WhenBuiltPanel.NotificationWindow(M.STARTED_NOTIFICATION)
Expect(started, "started: not on screen")
if started then
  local cycle = M.CycleStarted

  M.CycleStarted = function()
    error("injected cycle")
  end
  SelectObj(false)
  local ok, problem = pcall(started.CycleItems, started, 1)
  M.CycleStarted = cycle

  Expect(ok, "started: its round raising: " .. tostring(problem))
  WhenBuiltPanel.WaitFor(function()
    return SelectedObj == bells.built
  end)
  Expect(SelectedObj == bells.built, "started: its round raising, the game's own views nothing")
  ExpectOneLine("started: its round raising")
end

SelectObj(false)
RemoveNotification(M.STARTED_NOTIFICATION)
DoneObject(bells.site)
DoneObject(bells.built)

-- stuck
local starved = {}
for i = 1, 2 do
  starved[i] =
    PlaceConstructionSite(UICity, "MachinePartsFactory", point(55000 + 45000 * i, 470000), 0)
  starved[i]:GatherConstructionResources()
  starved[i].IsOutsideCommandRange = empty_func -- No drone hub stands here.
end

local function StuckCount()
  local notification = FindNotification(M.STUCK_NOTIFICATION)
  return notification and notification:GetObjectCount() or 0
end

-- Runs the hour's check on both sites, each past any wait, and returns how many it lists.
local function StuckListed()
  RemoveNotification(M.STUCK_NOTIFICATION)
  for _, site in ipairs(starved) do
    site.WhenBuiltWait = { delivered = 0, since = GameTime() - 11 * const.DayDuration }
  end
  Msg("NewHour", 1)

  return StuckCount()
end

Expect(StuckListed() == 2, "stuck: working, it does not list both sites")

local stuck_preset = NotificationPresets[M.STUCK_NOTIFICATION]
RemoveNotification(M.STUCK_NOTIFICATION)
NotificationPresets[M.STUCK_NOTIFICATION] = nil
M.Validate()
Expect(#M.disabled == 1, "stuck: no preset, disabled " .. #M.disabled .. " features")
Expect(StuckListed() == 0, "stuck: no preset, it notified")
NotificationPresets[M.STUCK_NOTIFICATION] = stuck_preset
Expect(
  SmrPlay.Logged("disabled notification of stuck sites: no notification preset") == 1,
  "stuck: no preset, not one log line"
)

local restore = SmrPlay.Without(ConstructionSite, "IsHalted")()
M.Validate()
local method_listed = StuckListed()
restore()
M.Validate()
Expect(method_listed == 0, "stuck: a site method gone, it notified")
Expect(
  SmrPlay.Logged("disabled notification of stuck sites: no ConstructionSite:IsHalted") == 1,
  "stuck: a site method gone, not one log line"
)
Expect(#M.disabled == 0, "stuck: still disabled after restoring")
Expect(not next(M.failures), "stuck: disabled, recorded a failure")

-- The first is listed by the time it raises, and the second is not.
starved[2].WhenBuiltWait = nil
Msg("NewHour", 1)
Expect(StuckCount() == 1, "stuck: one waiting, not listed alone")
starved[2].WhenBuiltWait.since = GameTime() - 11 * const.DayDuration
starved[1].IsHalted = function()
  error("injected halt")
end
Msg("NewHour", 1)
local others = FindNotification(M.STUCK_NOTIFICATION)
Expect(
  StuckCount() == 1 and others.objects[starved[2]],
  "stuck: a site raising kept the other off the list"
)
starved[1].IsHalted = nil
ExpectOneLine("stuck: a site raising")

Expect(StuckListed() == 2, "stuck: restored, it does not list both sites")
starved[1].GetConstructionGroupLeader = function()
  error("injected resources")
end
local stuck = FindNotification(M.STUCK_NOTIFICATION)
local item = stuck and stuck:GetObjectItem(starved[1])
starved[1].GetConstructionGroupLeader = nil
local row = item and TTranslate(item.ItemText, item)
Expect(
  row == TTranslate(starved[1]:GetDisplayName()) .. "<newline>",
  "stuck: its resources unread, its row says " .. tostring(row)
)
ExpectOneLine("stuck: its resources unread")

for _, site in ipairs(starved) do
  DoneObject(site)
end
RemoveNotification(M.STUCK_NOTIFICATION)

return (failed and "FAIL faults\n" .. table.concat(lines, "\n")) or "PASS faults"
