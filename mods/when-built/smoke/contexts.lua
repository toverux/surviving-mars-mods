-- The laws, bonuses, game rules, and sponsor changing what a building ends up as, which the steps
-- hold while a site completes, and what several steps read of a site and of its building. Run after
-- controls.lua, whose WhenBuiltPanel it adds to.

local Panel = WhenBuiltPanel

-- Whether the game has what a condition needs: a missing DLC skips it, a name an update changed
-- raises, where the steps would otherwise pass with nothing tested.
function Panel.Has(found, name, dlc)
  if not found and (not dlc or IsDlcAvailable(dlc)) then
    error(
      "the game no longer has "
        .. name
        .. ": see CONDITIONS in smoke/contexts.lua, InMachineDome in smoke/sweep.lua"
    )
  end

  return found
end

-- Passes a law, or repeals it as the game does, and returns whether that changed anything.
function Panel.SetLaw(id, on)
  local active = ActiveLaws[id]
  if not active == not on then
    return false
  end

  if on then
    LawDefs[id]:Activate()
  else
    active:Deactivate("no default")
  end

  return true
end

local function Law(id, dlc)
  return function()
    if Panel.Has(LawDefs[id], id, dlc) and Panel.SetLaw(id, true) then
      return function()
        Panel.SetLaw(id, false)
      end
    end
  end
end

local function Bonus(label, prop, amount)
  return function()
    local id = "WhenBuiltSmoke_" .. prop

    UIColony:SetLabelModifier(label, id, { prop = prop, amount = amount, percent = 0, id = id })
    return function()
      UIColony:SetLabelModifier(label, id, nil)
    end
  end
end

-- Replaces a global, for a state the fixture cannot reach, by what of(value) answers.
local function Override(name, of, dlc)
  return function()
    local game = rawget(_G, name)
    if not Panel.Has(game, name, dlc) then
      return
    end

    _G[name] = of(game)
    return function()
      _G[name] = game
    end
  end
end

-- Robots researched, and the kinds of work of categories, which its other techs open to them.
local function Robots(categories)
  local starts = {
    Override("g_RobotWorkCategoriesUnlocked", function(game)
      return setmetatable(table.copy(categories), { __index = game })
    end, "alan"),
    Override("IsTechResearched", function(game)
      return function(tech, ...)
        return tech == "Robots" or game(tech, ...)
      end
    end),
  }

  return function()
    local ends = {}
    for _, start in ipairs(starts) do
      ends[#ends + 1] = start()
    end

    return function()
      for _, stop in ipairs(ends) do
        stop()
      end
    end
  end
end

-- What can hold in a game, by letter: each function starts it and returns what ends it, or nil
-- where the game has it not (a DLC missing).
local CONDITIONS = {
  N = Law("Policy_NightWork_Protection"),
  F = Law("Policy_RobotUse_FullAutomation", "alan"),
  H = Law("Policy_HeavyWorkload_Protection"),
  S = Law("Policy_Services_SelfService"),
  R = Law("Policy_ExtraResidentialSpace"),
  C = Law("Policy_Renegades_Reform"),
  -- On a label the building joins before the one of A: the law of N meets it staffed, and not yet
  -- automated.
  W = Bonus("Building", "max_workers", 2),
  A = Bonus("Workplace", "automation", 1),
  -- As the stations' own upgrade does, on every kind of depot with an amount per resource.
  D = function()
    local ends = {}

    for id, template in sorted_pairs(BuildingTemplates) do
      if (tonumber(template.max_storage_per_resource) or 0) > 0 then
        ends[#ends + 1] = Bonus(id, "max_storage_per_resource", 7000)()
      end
    end
    Panel.Has(#ends > 0, "max_storage_per_resource")

    return function()
      for _, stop in ipairs(ends) do
        stop()
      end
    end
  end,
  -- Every kind of work that can open to Robots, Security through the Skynet commander.
  U = Robots {
    Factory = true,
    Farm = true,
    Medical = true,
    Recon = true,
    Security = true,
    Service = true,
  },
  -- The rule taking Seeds out of the game.
  T = Override("IsGameRuleActive", function(game)
    return function(rule)
      return rule == "NoTerraforming" or game(rule)
    end
  end),
  -- The Post-work Collective, whose colonists leave extractors, farms, factories, and services to
  -- the Robots it starts with.
  P = function()
    if not Panel.Has(MissionSponsors.PostWorkCollective, "PostWorkCollective", "alan") then
      return
    end

    local sponsor = Game.idMissionSponsor
    local stop = Robots { Farm = true, Factory = true, Service = true }()

    Game.idMissionSponsor = "PostWorkCollective"
    return function()
      Game.idMissionSponsor = sponsor
      stop()
    end
  end,
}

-- The letters of every condition.
Panel.CONDITIONS = table.concat(table.keys(CONDITIONS, true))

-- Runs fn with the conditions of context holding, and ends them whatever it does.
function Panel.Under(context, fn)
  local ends = {}

  local ok, result = pcall(function()
    for letter in context:gmatch(".") do
      local start = CONDITIONS[letter]
        or error('no condition "' .. letter .. '" in smoke/contexts.lua', 0)

      ends[#ends + 1] = start()
    end

    return fn()
  end)

  -- One failing to end leaves the others to.
  for i = #ends, 1, -1 do
    local ended, problem = pcall(ends[i])
    if ok and not ended then
      ok, result = false, problem
    end
  end

  if not ok then
    error(result, 0)
  end

  return result
end

-- The classes the settings more specific than Building are for.
Panel.CLASSES = {}
for _, setting in ipairs(WhenBuilt.SETTINGS) do
  for _, name in ipairs(type(setting.class) == "table" and setting.class or { setting.class }) do
    if name ~= "Building" then
      table.insert_unique(Panel.CLASSES, name)
    end
  end
end

-- What the rows read of a View that is no setting.
Panel.FIELDS = { "active_shift", "capacity", "max_visitors", "max_workers" }

-- The class of what a template builds.
function Panel.TemplateClass(id)
  local template = BuildingTemplates[id]

  return g_Classes[template.template_class ~= "" and template.template_class or id]
end

function Panel.OpenInfopanel(bld)
  local panel = XTemplateSpawn(bld:GetInfopanelTemplate(), terminal.desktop, bld)

  panel:Open()
  return panel
end

-- A deleted drone hub leaves its drones behind: hundreds of them stall the game once saved.
function Panel.DropOrphans(city)
  for _, drone in ipairs(table.icopy(city.labels.OrphanDrone or empty_table)) do
    DoneObject(drone)
  end
end

-- Each shift's state and open slots, obj being a View or a building. Which slots a shift has is
-- worked out here, not asked of the mod's ShiftSlots, so that a mistake there shows.
function Panel.Shifts(obj, class)
  if not IsKindOf(class, "ShiftsBuilding") then
    return
  end

  local colonists = IsKindOf(class, "Workplace") and "closed_workplaces"
    or IsKindOf(class, "TrainingBuilding") and "closed_visitor_slots"
  local max = colonists
      and (colonists == "closed_workplaces" and obj.max_workers or obj.max_visitors)
    or 0
  local shown = {}

  for shift = 1, obj.max_shifts do
    local state = obj:GetWorkshiftState(shift)
    local key = state == "robots" and "closed_robot_slots" or state == "open" and colonists

    shown[shift] = state
      .. (key and max > 0 and " " .. max - ((obj[key] or empty_table)[shift] or 0) or "")
  end

  return table.concat(shown, "/")
end

-- The resource no comparison covers: FTF Light, loaded in the test game, refuses it on every new
-- universal depot and station.
Panel.REFUSED = "Food"

-- Whether a site and its building are compared on the setting: one neither shown nor applied serves
-- the mod alone.
function Panel.Compared(setting)
  return setting.apply ~= false or setting.button or setting.row
end

-- The resources whose rows a View lists, or those a building stores, less the refused one, or nil
-- for neither.
function Panel.Resources(obj, class)
  local resources = IsValid(obj) and (obj.shared_depot or obj).storable_resources

  for _, setting in ipairs(IsValid(obj) and empty_table or WhenBuilt.SETTINGS) do
    if setting.resources and WhenBuilt.Matches(setting, obj, class) then
      resources = setting.resources(obj, class)
    end
  end
  if not resources then
    return
  end

  local names = table.ifilter(resources, function(res)
    return res ~= Panel.REFUSED
  end)
  table.sort(names)

  return table.concat(names, " ")
end

-- How much a building stores of each of those resources, obj being the View its site shows it by,
-- or the building.
function Panel.Capacities(obj, class)
  local resources = Panel.Resources(obj, class)
  if not resources then
    return
  end

  local storage = IsValid(obj) and (obj.shared_depot or obj)

  for _, setting in ipairs(storage and empty_table or WhenBuilt.SETTINGS) do
    if setting.resources and WhenBuilt.Matches(setting, obj, class) then
      storage = WhenBuilt.MaxStorage(obj, class, setting)
    end
  end

  return (
    resources:gsub("%S+", function(res)
      return res .. ":" .. storage:GetMaxStorage(res)
    end)
  )
end

-- The lines of window about resources, a site's When Built section or a building's infopanel: by
-- the name of a resource or of its group, its capacity as shown, and the styles of both texts. The
-- refused resource has its capacity alone: its building refuses it, its site does not.
function Panel.StorageLines(window)
  local lines, refused = {}, TTranslate(Resources[Panel.REFUSED].display_name)

  local function walk(win, inside)
    local setting = WhenBuilt.SETTINGS_BY_KEY[rawget(win, "WhenBuiltSetting") or false]

    inside = inside
      or IsKindOf(win, "contextResourceAcceptToggles")
      or setting and setting.resources ~= nil

    if inside and IsKindOfClasses(win, "InfopanelSection", "InfopanelActiveSection") then
      local name = Panel.Plain(win:GetTitle(), win.context)
      local right = TTranslate(win:GetTitleRight() or "", win.context):gsub("^0/", "")

      -- Another mod can add the resource's state to its name.
      if name:find(refused, 1, true) then
        lines[refused] = right
      else
        lines[name] = right
          .. " "
          .. win.idSectionTitle:GetTextStyle()
          .. " "
          .. win.idSectionTitleRight:GetTextStyle()
      end
    end

    for _, child in ipairs(win) do
      walk(child, inside)
    end
  end
  walk(window)

  return lines
end

-- The first difference between the lines a site shows and those its building does, or nil.
function Panel.OtherLine(shown, want)
  local names = table.copy(shown)
  table.overwrite(names, want)

  for name in sorted_pairs(names) do
    if shown[name] ~= want[name] then
      return name .. ": " .. tostring(shown[name]) .. ", its building " .. tostring(want[name])
    end
  end
end

-- Waits until done(obj) holds for each of objs, for two seconds at most.
local function WaitAll(objs, done)
  local start = RealTime()

  for _, obj in ipairs(objs) do
    while IsValid(obj) and not done(obj) and RealTime() - start < 2000 do
      Sleep(20)
    end
  end
end

local SLOT_TEXTS = {
  "GetRolloverTitle",
  "GetRolloverText",
  "GetRolloverHint",
  "GetRolloverHintGamepad",
}

-- What the window open returns, a site's When Built section or a building's infopanel, says of its
-- shifts and slots: each Work Shifts title's rollover and its icons, a dimmed one marked, then each
-- shift row's rollover title and text, up to its status, then the rollovers of the free slots, a
-- home's included, each once.
function Panel.CrewTexts(open)
  local window = open()
  local shown = {}

  for _, found in ipairs(Panel.ShiftsTitles(window)) do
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

  for _, slot in ipairs(GetChildrenOfKind(window, "InfopanelPerson")) do
    if slot.parent:GetVisible() and not IsKindOf(slot.context, "Unit") then
      local texts = {}

      for i, getter in ipairs(SLOT_TEXTS) do
        texts[i] = TTranslate(slot[getter](slot) or "", slot.context)
      end
      table.insert_unique(shown, "a slot: " .. table.concat(texts, "\n"))
    end
  end
  window:delete()

  return shown
end

-- The first text of got, a list as CrewTexts gives, that is not want's, or nil.
function Panel.OtherText(got, want)
  for i = 1, Max(#got, #want) do
    if got[i] ~= want[i] then
      return "at " .. i .. ": " .. tostring(got[i]) .. ", want " .. tostring(want[i])
    end
  end
end

-- Waits until the sites know their dome, which they do once their GameInit ran.
function Panel.WaitPlaced(sites)
  WaitAll(sites, function(site)
    return not GameInitThreads[site]
  end)
  Sleep(50)
end

-- Waits until the mod applied its settings to the buildings, which it does after their GameInit.
function Panel.WaitBuilt(blds)
  WaitAll(blds, function(bld)
    return not GameInitThreads[bld]
  end)
  Sleep(200)
end

return "contexts: ready"
