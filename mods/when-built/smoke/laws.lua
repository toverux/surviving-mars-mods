-- The cases where a law, a bonus, or a sponsor changed the building and its site showed otherwise:
-- each site, set as its case says under the conditions of contexts.lua, shows what the case wants,
-- and its building is the same, the mod recording no failure.
-- Then, each under the conditions changing it:
--   sites whose panel is open as a law passes: their slots are drawn, and clicked, as it leaves
--   them, and a click on one still drawn as before it does nothing;
--   what a site's shift rows say, beside its building's own;
--   clicks on a site's shifts and the same clicks on a built twin's own panel, which end alike
--   after each, the game's cycle and its Ctrl+click included.

local Panel = WhenBuiltPanel
local M = WhenBuilt

local failures = {}
local function Expect(ok, text)
  if not ok then
    failures[#failures + 1] = text
  end
end

local POS = point(150000, 470000)

---- Cases -----------------------------------------------------------------------

-- context, the conditions; template; set, what the site stores; click, the control then clicked
-- under them; want, what the site and its building show, shifts being each shift's state and open
-- slots, "lists <resource>" whether it has a row for the resource, and "offers <upgrade>" whether
-- the upgrade is left to install; repealed, what the site shows with the conditions gone.
-- inside: the site stands in the fixture's dome. dlc: skipped without it. mod: the mod the template
-- comes from, the case named as skipped without it.
local CASES = {
  {
    "a night shift under the night law",
    context = "N",
    template = "MachinePartsFactory",
    set = { closed_shifts = { false, false, false }, closed_workplaces = { 1, 2, 3 } },
    want = { shifts = "open 7/open 6/closed", ui_working = true },
    repealed = { shifts = "open 7/open 6/open 5" },
  },
  {
    "nights alone under the night law",
    context = "N",
    template = "MachinePartsFactory",
    set = { closed_shifts = { true, true, false }, closed_workplaces = { 8, 8, 0 } },
    want = { shifts = "closed/closed/closed", ui_working = false },
    repealed = { shifts = "closed/closed/open 8", ui_working = true },
  },
  {
    "a single-shift building on nights under the night law",
    context = "N",
    template = "MinistryEconomy",
    set = {
      active_shift = 3,
      closed_shifts = { true, true, false },
      closed_workplaces = { 6, 6, 2 },
    },
    want = { shifts = "open 6/closed/closed", active_shift = 1 },
    repealed = { shifts = "closed/closed/open 4", active_shift = 3 },
  },
  {
    "a single-shift building on nights, turned off under the night law",
    context = "N",
    template = "MinistryEconomy",
    set = {
      active_shift = 3,
      closed_shifts = { true, true, true },
      closed_workplaces = { 6, 6, 6 },
      ui_working = false,
    },
    want = { shifts = "closed/closed/closed", active_shift = 3, ui_working = false },
  },
  {
    "an untouched farm with no worker of its own, staffed and automated, under the night law",
    context = "NWA",
    template = "AutomatedFarm",
    set = {},
    want = { shifts = "open 2/open 2/open 0" },
  },
  {
    "an automated night shift under the night law",
    context = "NA",
    template = "MachinePartsFactory",
    set = { closed_shifts = { true, true, false }, closed_workplaces = { 8, 8, 0 } },
    want = { shifts = "closed/closed/open 0", ui_working = true },
  },
  {
    "an automated night shift under the night law and a workers bonus",
    context = "NWA",
    template = "MachinePartsFactory",
    set = {
      closed_shifts = { true, true, false },
      closed_workplaces = { 8, 8, 0 },
      ui_working = false,
    },
    want = { shifts = "closed/closed/open 0", ui_working = false },
  },
  {
    "an automated night shift under the night law and a workers bonus, nothing set",
    context = "NWA",
    template = "SecurityStation",
    set = {},
    want = { shifts = "open 5/open 5/open 0" },
  },
  {
    "an automated single-shift building on nights under the night law",
    context = "NA",
    template = "MinistryEconomy",
    set = {
      active_shift = 3,
      closed_shifts = { true, true, false },
      closed_workplaces = { 6, 6, 0 },
    },
    want = { shifts = "closed/closed/open 0", active_shift = 3 },
  },
  {
    "colonists beside Robots under Full Automation",
    context = "FU",
    template = "MachinePartsFactory",
    dlc = "alan",
    set = {
      closed_shifts = { false, false, true },
      robot_shifts = { false, true, false },
      closed_workplaces = { 0, 8, 8 },
    },
    want = { shifts = "open 8/closed/closed" },
    repealed = { shifts = "open 8/robots 8/closed" },
  },
  {
    "colonists on nights beside Robots under both laws",
    context = "NFU",
    template = "MachinePartsFactory",
    dlc = "alan",
    set = {
      closed_shifts = { true, false, false },
      robot_shifts = { false, true, false },
      closed_workplaces = { 8, 8, 0 },
    },
    want = { shifts = "closed/robots 8/closed" },
  },
  {
    "overtime under its ban",
    context = "H",
    template = "MachinePartsFactory",
    set = { overtime = true },
    want = { overtime = false },
    repealed = { overtime = true },
  },
  {
    "closed slots under Self-Service",
    context = "S",
    template = "CasinoComplex",
    set = { closed_workplaces = { 2, 0, 0 } },
    want = { shifts = "open 1/open 1/open 1", max_workers = 1 },
    repealed = { shifts = "open 1/open 3/open 3", max_workers = 3 },
  },
  {
    "fewer closed slots than Self-Service takes",
    context = "S",
    template = "CasinoComplex",
    set = { closed_workplaces = { 1, 0, 0 } },
    want = { shifts = "open 1/open 1/open 1" },
    repealed = { shifts = "open 2/open 3/open 3" },
  },
  {
    "closed slots of a building with more than its class's under Self-Service",
    context = "S",
    template = "HospitalCCP1",
    set = { closed_shifts = { false, false, false }, closed_workplaces = { 5, 4, 0 } },
    want = { shifts = "open 1/open 2/open 2", max_workers = 2 },
    repealed = { shifts = "open 1/open 2/open 6", max_workers = 6 },
  },
  {
    "a closed Robot slot, Self-Service taking the last worker",
    context = "S",
    template = "MedicalPostCCP1",
    dlc = "alan",
    set = {
      closed_shifts = { false, true, true },
      robot_shifts = { true, false, false },
      closed_workplaces = { 1, 1, 1 },
      closed_robot_slots = { 1, 0, 0 },
    },
    want = { shifts = "robots/closed/closed", max_workers = 0 },
    repealed = { shifts = "robots 0/closed/closed", max_workers = 1 },
  },
  {
    "a night shift without workers under Self-Service and the night law, nothing set",
    context = "NS",
    template = "BaristaCafe",
    dlc = "norman",
    set = {},
    want = { shifts = "open/open/open", max_workers = 0 },
    repealed = { shifts = "open 1/open 1/open 1", max_workers = 1 },
  },
  {
    "trainees on nights alone, turned on under the night law",
    context = "N",
    template = "MartianUniversity",
    set = { closed_shifts = { true, true, false }, closed_visitor_slots = { 5, 5, 0 } },
    click = "ui_working",
    want = { shifts = "closed/closed/closed", ui_working = true },
  },
  {
    "homes under Crowded Living",
    context = "R",
    template = "NaturalistHabitat",
    set = {},
    want = { capacity = 8 },
    repealed = { capacity = 5 },
  },
  {
    "homes of a building joining its label twice under Crowded Living",
    context = "R",
    template = "Apartments",
    set = { closed_residence_slots = 2 },
    want = { capacity = 27, closed_residence_slots = 2 },
    repealed = { capacity = 24 },
  },
  {
    "homes of a spire under Crowded Living",
    context = "R",
    template = "Arcology",
    inside = true,
    set = { closed_residence_slots = 2 },
    want = { capacity = 43, closed_residence_slots = 2 },
    repealed = { capacity = 40 },
  },
  {
    "an upgrade its building comes with",
    context = "",
    template = "Agridome",
    mod = "Red Horizon",
    set = {},
    want = { ["offers Agridome_ClimateControl"] = false },
  },
  {
    "a Sanatorium curing Renegades under their reform",
    context = "C",
    template = "Sanatorium",
    inside = true,
    set = { trait1 = "Renegade", trait2 = "Coward" },
    want = { trait1 = "Renegade", trait2 = "Coward" },
    repealed = { trait1 = "auto", trait2 = "Coward" },
  },
  {
    "a Sanatorium set to cure Renegades, their reform repealed",
    context = "",
    template = "Sanatorium",
    inside = true,
    set = { trait1 = "Renegade", trait2 = "Coward" },
    want = { trait1 = "auto", trait2 = "Coward" },
  },
  {
    "a Sanatorium set to cure Renegades, the upgrade for it queued",
    context = "",
    template = "Sanatorium",
    inside = true,
    upgrade = { "Sanatorium_JumboCave", unlocked = true },
    set = { trait1 = "Renegade", queued_upgrades = { Sanatorium_JumboCave = true } },
    want = { trait1 = "Renegade" },
  },
  {
    "a Sanatorium set to cure Renegades, the upgrade for it waiting for its research",
    context = "",
    template = "Sanatorium",
    inside = true,
    upgrade = { "Sanatorium_JumboCave", unlocked = false },
    set = { trait1 = "Renegade", queued_upgrades = { Sanatorium_JumboCave = true } },
    want = { trait1 = "auto" },
  },
  {
    "a station without the resource of the rule leaving it out",
    context = "T",
    template = "StationSmall",
    set = {},
    want = { ["lists Seeds"] = false },
    repealed = { ["lists Seeds"] = true },
  },
  {
    "trainees moving in as the building completes",
    context = "",
    template = "MartianUniversity",
    inside = true,
    set = { closed_shifts = { false, false, false }, closed_visitor_slots = { 4, 4, 4 } },
    want = { shifts = "open 1/open 1/open 1" },
  },
  {
    "a recipe a law offered, since repealed",
    context = "",
    template = "FoodPackagingPlant",
    dlc = "norman",
    set = { selected_recipes = { "FPP_FoodHerbs", "FPP_Meat" } },
    want = { selected_recipes = '{"FPP_FoodHerbs","FPP_Meat"}' },
  },
  {
    "a crop no longer offered",
    context = "",
    template = "FarmSmall",
    set = { selected_crop = { "WheatSmall", "GiantWheatSmall", false } },
    want = { selected_crop = '{"WheatSmall","GiantWheatSmall",false}' },
  },
}

-- What obj, a site or a building, shows for each key of want.
local function Read(obj, want)
  local site = IsKindOf(obj, "ConstructionSite") and obj
  local future, class

  if site then
    future, class = M.View(site)
  else
    future, class = obj, obj
  end

  local function Offers(upgrade)
    if not site then
      return not obj:HasUpgrade(upgrade)
    end

    local window = Panel.Open(site)
    local row = Panel.Control(window, "queued_upgrades", upgrade)
    window:delete()

    return row ~= nil
  end

  local shown = {}

  for key in pairs(want) do
    local setting = M.SETTINGS_BY_KEY[key]
    local listed, offered = key:match("^lists (%w+)$"), key:match("^offers ([%w_]+)$")

    if key == "shifts" then
      shown[key] = Panel.Shifts(future, class)
    elseif listed then
      shown[key] = (" " .. Panel.Resources(future, class) .. " "):find(" " .. listed .. " ") ~= nil
    elseif offered then
      shown[key] = Offers(offered)
    elseif setting and not site then
      shown[key] = M.Observed(obj, setting)
    else
      shown[key] = future[key]
    end

    if type(shown[key]) == "table" then
      shown[key] = TableToLuaCode(shown[key], " ")
    end
  end

  return shown
end

local function Compare(name, what, shown, want)
  for key, value in sorted_pairs(want) do
    Expect(
      shown[key] == value,
      name
        .. ": "
        .. what
        .. " "
        .. key
        .. " "
        .. tostring(shown[key])
        .. ", want "
        .. tostring(value)
    )
  end
end

-- The failures the mod's Guard caught so far, by context, as text.
local function Failures()
  return TableToLuaCode(M.failures, " ")
end

local function RunCase(case)
  local name, site = case[1], nil
  local pos = case.inside and UICity.labels.Dome[1]:GetPos() or POS
  local failed = Failures()

  Panel.Under("", function()
    site = PlaceConstructionSite(UICity, case.template, pos, 0)
    Panel.WaitPlaced { site }
    table.overwrite(Panel.Params(site), case.set)
  end)

  Panel.Under(case.context, function()
    if case.click then
      local window = Panel.Open(site)

      Panel.Click(Panel.Control(window, case.click))
      window:delete()
    end

    Compare(name, "the site shows", Read(site, case.want), case.want)
  end)

  -- The law gone again, before the site completes.
  if case.repealed then
    Compare(name, "once repealed, the site shows", Read(site, case.repealed), case.repealed)
  end

  Panel.Under(case.context, function()
    local bld = site:Complete(true)

    Panel.WaitBuilt { bld }
    Compare(name, "the building has", Read(bld, case.want), case.want)
    DoneObject(bld)
  end)

  Expect(Failures() == failed, name .. ": the mod failed: " .. Failures())
end

-- Unemployed trainees for the case taking them in.
local trainees = {}
for i = 1, 12 do
  trainees[i] = UICity.labels.Dome[1]:SpawnColonist(GenerateColonistData(UICity, "Youth"))
end

local skipped = ""
for _, case in ipairs(CASES) do
  if case.mod and not BuildingTemplates[case.template] then
    skipped = skipped .. ", without " .. case[1] .. " (" .. case.mod .. " not loaded)"
  elseif not case.dlc or IsDlcAvailable(case.dlc) then
    local unlocked, id = UIColony.unlocked_upgrades, case.upgrade and case.upgrade[1]
    local before = id and unlocked[id]

    if id then
      unlocked[id] = case.upgrade.unlocked
    end
    local ok, problem = pcall(RunCase, case)
    if id then
      unlocked[id] = before
    end

    Expect(ok, case[1] .. ": " .. tostring(problem))
  end
end

for _, colonist in ipairs(trainees) do
  DoneObject(colonist)
end

---- Clicks on slots drawn before the law passed ----------------------------------

-- context passes with the site's panel open: set, what the site stores, a case without it clicking
-- a site that stores nothing; slots, how many item of key then draws, the last one clicked, before
-- the panel is drawn again where stale; want, what the site, its building, and the site of the
-- building's copy then show; repealed, what the site shows with context gone again.
local function CheckOpenPanel(case)
  local name = case.template .. ', its panel open as "' .. case.context .. '" passes'
  local site = PlaceConstructionSite(UICity, case.template, POS, 0)
  Panel.WaitPlaced { site }

  if case.set then
    table.overwrite(Panel.Params(site), case.set)
  end

  local window = Panel.Open(site)

  Panel.Under(case.context, function()
    if not case.stale then
      ObjModified(site) -- As an open panel does every second.
      Sleep(50)
    end

    local people = GetChildrenOfKind(Panel.Control(window, case.key, case.item), "InfopanelPerson")
    Expect(#people == case.slots, name .. ": draws " .. #people .. " slots, want " .. case.slots)

    people[#people]:OnAltPress()
    Compare(name, "a slot clicked, the site shows", Read(site, case.want), case.want)
  end)
  Compare(name, "once repealed, the site shows", Read(site, case.repealed), case.repealed)

  Panel.Under(case.context, function()
    local bld = site:Complete(true)
    Panel.WaitBuilt { bld }
    Compare(name, "the building has", Read(bld, case.want), case.want)

    local params = { copy_params = bld:GetCopyParams() }
    DoneObject(bld)

    local copy = PlaceConstructionSite(UICity, case.template, POS, 0, params)
    Panel.WaitPlaced { copy }
    Compare(name, "a copy's site shows", Read(copy, case.want), case.want)
    DoneObject(copy)
  end)
  window:delete()
end

for _, case in ipairs {
  {
    context = "S",
    template = "CasinoComplex",
    key = "closed_shifts",
    item = 1,
    slots = 1,
    want = { shifts = "open 0/open 1/open 1" },
    repealed = { shifts = "open 2/open 3/open 3" },
  },
  {
    context = "R",
    template = "NaturalistHabitat",
    key = "closed_residence_slots",
    slots = 8,
    want = { capacity = 8, closed_residence_slots = 1 },
    repealed = { capacity = 5, closed_residence_slots = 0 },
  },
  -- The law keeps every slot of the automated night shift closed, so the click changes nothing.
  {
    context = "NA",
    template = "MachinePartsFactory",
    set = { closed_shifts = { false, false, false }, closed_workplaces = { 0, 0, 3 } },
    key = "closed_shifts",
    item = 3,
    slots = 8,
    want = { shifts = "open 8/open 8/open 0" },
    repealed = { shifts = "open 8/open 8/open 5" },
  },
  {
    context = "N",
    template = "MachinePartsFactory",
    set = { closed_shifts = { false, false, false }, closed_workplaces = { 0, 0, 0 } },
    stale = true,
    key = "closed_shifts",
    item = 3,
    slots = 8,
    want = { shifts = "open 8/open 8/closed" },
    repealed = { shifts = "open 8/open 8/open 8" },
  },
} do
  local ok, problem = pcall(CheckOpenPanel, case)
  Expect(ok, case.template .. ", its panel open: " .. tostring(problem))
end

---- What the shift rows say -------------------------------------------------------

-- A colonist, a Robots, and a closed shift, under each law their texts read.
local function CompareTexts(context)
  local site = PlaceConstructionSite(UICity, "MetalsExtractor", POS, 0)
  Panel.WaitPlaced { site }

  local params = Panel.Params(site)
  params.robot_shifts, params.closed_robot_slots = { false, true, false }, {}
  params.closed_shifts, params.closed_workplaces = { false, false, true }, { [2] = 4, [3] = 4 }

  Panel.Under(context, function()
    local shown = Panel.CrewTexts(function()
      return Panel.Open(site)
    end)

    local bld = site:Complete(true)
    Panel.WaitBuilt { bld }
    local other = Panel.OtherText(
      shown,
      Panel.CrewTexts(function()
        return Panel.OpenInfopanel(bld)
      end)
    )

    Expect(
      not other,
      'MetalsExtractor under "' .. context .. '": its site says, ' .. tostring(other)
    )
    DoneObject(bld)
  end)
end

for _, context in ipairs(IsDlcAvailable("alan") and { "U", "NU", "FU", "NFU" } or empty_table) do
  local ok, problem = pcall(CompareTexts, context)
  Expect(ok, 'MetalsExtractor under "' .. context .. '": ' .. tostring(problem))
end

---- Clicks beside a built twin --------------------------------------------------

-- Each click: a shift, negative with Ctrl held. They pass through every state, click twice in a row
-- on a shift whose click switched the others along, and once more after another shift's.
local CLICKS = { 1, 1, 1, 2, 2, 3, 3, 3, 1, 2, -2, -2, -1, 3, -3, -3, 1, -1, 2, 2, 1, 1 }

-- Two sites and two buildings of template, the second of each for a Ctrl+click to reach, started
-- with a shift more closed.
local function CompareClicks(context, template)
  local sites, blds = {}, {}
  for i = 1, 2 do
    sites[i] = PlaceConstructionSite(UICity, template, POS + point(i * 20000, 0), 0)
    blds[i] =
      PlaceConstructionSite(UICity, template, POS + point(i * 20000, 40000), 0):Complete(true)
  end
  Panel.WaitPlaced(sites)
  Panel.WaitBuilt(blds)

  local function Shown(i)
    local view, class = M.View(sites[i])

    return Panel.Shifts(view, class), Panel.Shifts(blds[i], blds[i])
  end

  local window = Panel.Open(sites[1])
  local panel = Panel.OpenInfopanel(blds[1])

  local done = {}
  for n, click in ipairs(CLICKS) do
    local shift, how = abs(click), { ctrl = click < 0 }
    done[n] = click

    Panel.Click(Panel.Control(window, "closed_shifts", shift), how)
    Panel.Click(GetChildrenOfKind(panel, "sectionWorkshiftsRow")[shift], how)
    Sleep(10) -- The laws' own rules run on a building's shift once it is notified.

    for i = 1, 2 do
      local site, bld = Shown(i)

      if site ~= bld then
        Expect(
          false,
          template
            .. ' under "'
            .. context
            .. '", after the clicks '
            .. table.concat(done, " ")
            .. (i == 2 and ", the other site" or ", the site")
            .. " shows "
            .. site
            .. ", the building "
            .. bld
        )
        goto done
      end
    end
  end
  ::done::
  window:delete()
  panel:delete()

  for i = 1, 2 do
    DoneObject(sites[i])
    DoneObject(blds[i])
  end
end

for template, contexts in sorted_pairs {
  MachinePartsFactory = { "", "N", "U", "NU", "FU", "NFU", "NFUA", "P", "NFP" },
  MartianUniversity = { "N" },
  MinistryEconomy = { "N", "FU", "NFUA" },
} do
  for _, context in ipairs(contexts) do
    local ok, problem = pcall(Panel.Under, context, function()
      CompareClicks(context, template)
    end)
    Expect(ok, template .. ' under "' .. context .. '": ' .. tostring(problem))
  end
end

return (#failures == 0 and "PASS" or "FAIL")
  .. " laws: "
  .. #CASES
  .. " cases, and clicks beside a built twin"
  .. skipped
  .. (#failures > 0 and "\n" .. table.concat(failures, "\n") or "")
