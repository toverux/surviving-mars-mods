-- Random clicks on the sites of every kind of building, under the laws, bonuses, sponsor, and dome
-- that change what a building ends up as: each must end as its site showed it. The smoke runs it
-- through smoke/sweep-half.lua, the templates of REPRESENTATIVE under every context, the others
-- under one each.
-- The clicks come from the seed and the template alone, so a mismatch prints the call that replays
-- it, on the fixture once controls.lua, contexts.lua, and this file ran:
--   SM_TIMEOUT_MS=180000 bun tools/sm.ts \
--     'return WhenBuiltPanel.Sweep { context = "NF", seed = 2, only = "Diner" }'
-- only takes a list too, and without it every template is swept; city takes another map's, such as
-- UndergroundMap.City, or WhenBuiltWide.asteroid once smoke/wide.lua ran; untouched = true leaves
-- the sites as placed; plain = true adds the templates with no setting of their own, but an On/Off,
-- a priority, or upgrades.
-- A control a change adds to a panel shifts that template's clicks: a FAIL on a setting the change
-- leaves alone can be an older mismatch the clicks now reach, which other seeds show with the
-- change taken out.

local Panel = WhenBuiltPanel
local M = WhenBuilt

local SEED = 1

-- How far apart sites stand, and the largest radius, in hexes, of a building that leaves its
-- neighbours alone there.
local CELL, CELL_RADIUS = 14 * const.HexWidth, 6

---- Contexts --------------------------------------------------------------------

-- The conditions of contexts.lua, and M, a Machine Dome, where only Robots work: where the sites
-- stand rather than a condition.
local LETTERS = Panel.CONDITIONS .. "M"

-- Those that hide what the others do to a colonist's shift.
local HIDING = "APM"

-- Every pair of letters is here both together, apart, and absent, and so is every pair of those not
-- in HIDING in contexts without any of HIDING (CoverageProblem). A, F, M, P, and W are also here
-- alone, and N with A and with M each without the other: the night law treats an automated shift
-- and a Robots one in their own ways.
-- smoke/storage.lua holds D alone, and smoke/laws.lua the others.
-- One per line, as smoke/wide.sh reads them.
local CONTEXTS = {
  "NFSR",
  "FRWT",
  "FHD",
  "SRWCD",
  "NUTCD",
  "NHSWUT",
  "FHRWUC",
  "NFHSRUTAM",
  "FHSWUTAP",
  "NSWTCAPMD",
  "FAP",
  "FRUPM",
  "NWA",
  "NM",
  "A",
  "F",
  "M",
  "P",
  "W",
}

Panel.CONTEXTS = CONTEXTS

-- Every condition at once but those hiding others.
Panel.EVERY = LETTERS:gsub("[" .. HIDING .. "]", "")

local function CoverageProblem()
  local seen = {}

  for _, context in ipairs(CONTEXTS) do
    local plain = not context:find("[" .. HIDING .. "]")

    for i = 1, #LETTERS do
      for j = i + 1, #LETTERS do
        local a, b = LETTERS:sub(i, i), LETTERS:sub(j, j)
        local key = a .. b .. tostring(context:find(a) ~= nil) .. tostring(context:find(b) ~= nil)

        seen[key], seen[key .. "plain"] = true, seen[key .. "plain"] or plain
      end
    end
  end

  for i = 1, #LETTERS do
    for j = i + 1, #LETTERS do
      local a, b = LETTERS:sub(i, i), LETTERS:sub(j, j)
      local hiding = HIDING:find(a) or HIDING:find(b)

      for _, state in ipairs { "truetrue", "truefalse", "falsetrue", "falsefalse" } do
        if not seen[a .. b .. state] or not hiding and not seen[a .. b .. state .. "plain"] then
          return "no context has " .. a .. " and " .. b .. " as " .. state
        end
      end
    end
  end
end

---- Templates -------------------------------------------------------------------

-- One of each kind of shift, slot, and home.
local REPRESENTATIVE = {
  "Apartments",
  "Diner",
  "FarmSmall",
  "MachinePartsFactory",
  "MartianUniversity",
  "MetalsExtractor",
  "MinistryEconomy",
  "NaturalistHabitat",
  "School",
  "StationSmall",
}

-- Whether the player places a template from the build menu, through a site of its own. Tunnels and
-- tracks have another way in: one end of a track tunnel alone, removed near other tracks, sends the
-- game's code round until its memory is full.
local function PlacedAlone(template)
  return template.build_category ~= "Hidden"
    and not template.hide_from_build_menu
    and template.construction_mode == "construction"
end

-- The templates a setting more specific than Building has, and under plain every other placed
-- alone, but placers (rocket.lua's), and in_dome, for a Machine Dome, those it takes: workplaces
-- but the ones it forbids and spires.
local function Templates(in_dome, plain)
  local ids = {}

  for id, template in sorted_pairs(BuildingTemplates) do
    local class = Panel.TemplateClass(id)
    local fits = not in_dome
      or not template.dome_forbidden
        and template.dome_spot ~= "Spire"
        and IsKindOf(class, "Workplace")

    if
      class
      and fits
      and not template.instant_build
      and (IsKindOfClasses(class, Panel.CLASSES) or plain and PlacedAlone(template))
      and not IsKindOfClasses(class, "UniversalRocketBase", "RocketBuildingBase")
    then
      ids[#ids + 1] = id
    end
  end

  return ids
end

---- Clicks ----------------------------------------------------------------------

-- Settings whose click opens a dialog, or acts on more than the site: the sweep reads them only as
-- placed, and those a law touches have cases of their own.
local DIALOGS = {
  export_resource = true,
  harvest_type = true,
  import_resource = true,
  notify = true,
  rover_construction_class = true,
  selected_crop = true,
  selected_recipes = true,
  specialization = true,
  traits_filter = true,
  trait1 = true,
  uplink_handle = true,
}

-- A generator of numbers from 0 to n - 1, always the same for a seed and a template.
local function Generator(seed, id)
  local state = seed
  for i = 1, #id do
    state = (state * 31 + id:byte(i)) % 2147483648
  end

  return function(n)
    state = (state * 1103515245 + 12345) % 2147483648
    return state * n // 2147483648
  end
end

-- Clicks the controls of window, a site's, at random, slots and sliders included, and adds what it
-- did to done.
local function ClickAtRandom(window, random, done)
  for _, win in ipairs(Panel.Controls(window)) do
    local key, item = win.WhenBuiltSetting, rawget(win, "WhenBuiltItem")
    local name = key .. (item and "." .. tostring(item) or "")
    local clickable = IsKindOf(win, "XButton") or IsKindOf(win, "InfopanelActiveSection")

    if DIALOGS[key] or win.window_state == "destroying" or not win:GetVisible() then
      goto next
    end

    for _ = 1, clickable and random(4) or 0 do
      local right = random(4) == 0

      if win.enabled ~= false then
        Panel.Click(win, { right = right })
        done[#done + 1] = name .. (right and " right" or "")
      end
    end

    local people = GetChildrenOfKind(win, "InfopanelPerson")
    if #people > 0 and random(2) == 0 then
      local slot = random(#people) + 1

      people[slot]:OnAltPress()
      done[#done + 1] = name .. " slot " .. slot
    end

    local slider = GetFirstChildOfKind(win, "InfopanelSlider", true)
    if slider and random(2) == 0 then
      local value = slider.Min + random(slider.Max - slider.Min + 1)

      slider:ScrollTo(value)
      done[#done + 1] = name .. " to " .. value
    end

    ::next::
  end
end

---- What a site shows, and its building -----------------------------------------

-- Read as one by Panel.Shifts, a building keeping the slots of a shift that has none in its own
-- way.
local SHIFTS = {
  active_shift = true,
  closed_robot_slots = true,
  closed_shifts = true,
  closed_visitor_slots = true,
  closed_workplaces = true,
  robot_shifts = true,
}

-- The value as text, the same for none, 0, and a table left empty, which the game reads alike.
-- default: the setting's default_state, left out.
local function Text(value, default)
  if type(value) == "table" then
    value = table.copy(value)
    value[Panel.REFUSED] = nil

    for res, state in pairs(value) do
      if state == default then
        value[res] = nil
      end
    end
    value = next(value) ~= nil and value or false
  end

  return type(value) == "table" and TableToLuaCode(value, " ") or tostring(value or 0)
end

-- What obj shows, by name: read is how a setting's value is read on it.
local function Shown(obj, class, settings, read)
  local shown = {
    shifts = Panel.Shifts(obj, class),
    -- An elevator's are its depot's, which only a pair has: smoke/elevator.lua compares them.
    resources = not IsKindOf(class, "ElevatorBase") and Panel.Capacities(obj, class) or nil,
  }

  for _, setting in ipairs(settings) do
    shown[setting.key] = Text(read(setting), setting.default_state)
  end
  for _, field in ipairs(Panel.FIELDS) do
    shown[field] = obj[field] ~= nil and Text(obj[field]) or nil
  end

  return shown
end

local function Settings(view, class)
  local settings = {}

  for _, setting in ipairs(M.SETTINGS) do
    local compared = Panel.Compared(setting) and not SHIFTS[setting.key]

    if compared and M.Matches(setting, view, class) then
      settings[#settings + 1] = setting
    end
  end

  return settings
end

---- The sweep -------------------------------------------------------------------

-- The city as the call replaying a mismatch names it: smoke/wide.lua keeps each map's.
local function CityName(city)
  for name, wide in sorted_pairs(rawget(_G, "WhenBuiltWide") or empty_table) do
    if wide == city then
      return "WhenBuiltWide." .. name
    end
  end

  return city == UndergroundMap.City and "UndergroundMap.City" or "UICity"
end

-- Whether the templates of a context stand in a Machine Dome: without its DLC, one with M holds its
-- other conditions outside.
local function InMachineDome(context)
  return context:find("M") ~= nil
    and Panel.Has(BuildingTemplates.MachineDomeMicro, "MachineDomeMicro", "alan") ~= nil
end

local function NeedsDome(id)
  return BuildingTemplates[id].dome_required
end

-- The templates ids in groups, each built then removed at once. Outside, a site has a cell of its
-- own, and one too large for it, or a dome, the whole map: with two on the same hexes, as no player
-- can place them, the game's code can go round until its memory is full, as a dome's and a track
-- tunnel's do. Those that need a dome are one group, all on its center, where one of those kinds
-- raises.
local function Groups(ids, inside, city)
  local groups, domed, cells = {}, {}, nil
  local side = city:GetMap():GetMapSize() // CELL - 1

  for _, id in ipairs(ids) do
    local class = Panel.TemplateClass(id)
    local radius = HexShapeRadius(GetEntityOutlineShape(BuildingTemplates[id].entity))

    if NeedsDome(id) and not inside then
      if IsKindOfClasses(class, "Dome", "TunnelBase", "TrackBase") then
        error(id .. " now needs a dome: give it a group of its own (Groups, smoke/sweep.lua)")
      end

      domed[#domed + 1] = id
    elseif IsKindOf(class, "Dome") or not inside and radius > CELL_RADIUS then
      groups[#groups + 1] = { id }
    else
      if not cells or not inside and #cells == side * side then
        cells = {}
        groups[#groups + 1] = cells
      end
      cells[#cells + 1] = id
    end
  end

  if #domed > 0 then
    groups[#groups + 1] = domed
  end

  return groups
end

-- Sweeps a group of templates, seed false leaving their sites untouched, and returns how many it
-- built and a line for each mismatch.
local function Sweep(context, seed, ids, city)
  local inside = InMachineDome(context)
  local width, height = city:GetMap():GetMapSize()
  local middle = point(width / 2, height / 2)
  local lines, sites, cases = {}, {}, {}

  local function Dome(id)
    return PlaceConstructionSite(city, id, middle, 0):Complete(true)
  end

  local domed = not inside and NeedsDome(ids[1])
  local dome = domed and city.labels.Dome and city.labels.Dome[1]
  local placed = inside and Dome("MachineDomeMicro") or domed and not dome and Dome("DomeBasic")

  local function Fail(id, text, clicks)
    lines[#lines + 1] = string.format(
      '%s under "%s": %s\n  clicks: %s\n  replay: WhenBuiltPanel.Sweep '
        .. '{ context = "%s", %s, city = %s, only = "%s" }',
      id,
      context,
      text,
      #clicks > 0 and table.concat(clicks, ", ") or "none",
      context,
      seed and "seed = " .. seed or "untouched = true",
      CityName(city),
      id
    )
  end

  -- A square of cells around the map's middle, where the wide run looks.
  local side = 1
  while side * side < #ids do
    side = side + 1
  end

  for i, id in ipairs(ids) do
    local column, row = (i - 1) % side - side // 2, (i - 1) // side - side // 2
    local pos = inside and middle
      or domed and (dome or placed):GetPos()
      or middle + point(column * CELL, row * CELL)

    sites[i] = PlaceConstructionSite(city, id, pos, 0)
  end

  Panel.WaitPlaced(sites)
  -- Until the sites are drawn: the clicks hold the game on that frame.
  WaitNextFrame(2)

  local blds = {}
  for i, id in ipairs(ids) do
    local site, class = sites[i], Panel.TemplateClass(id)
    local clicks, window = {}, nil

    local ok, problem = pcall(function()
      if seed then
        window = Panel.Open(site)
        ClickAtRandom(window, Generator(seed, id), clicks)
        window:delete()
      end

      local view = M.View(site)
      local settings = Settings(view, class)
      local want = Shown(view, class, settings, function(setting)
        return view[setting.key]
      end)

      local bld = site:Complete(true)
      blds[#blds + 1] = bld
      cases[#cases + 1] =
        { id = id, bld = bld, class = class, settings = settings, want = want, clicks = clicks }
    end)

    if not ok then
      Fail(id, tostring(problem), clicks)

      if window and window.window_state ~= "destroying" then
        window:delete()
      end
      if IsValid(site) then
        DoneObject(site)
      end
    end
  end

  Panel.WaitBuilt(blds)

  for _, case in ipairs(cases) do
    local bld = case.bld
    local ok, problem = pcall(function()
      local copied = IsValid(bld) and bld:GetCopyParams()
      local got = copied
        and Shown(bld, case.class, case.settings, function(setting)
          local value = M.Observed(bld, setting)
          if value == nil then
            -- An elevator's depot holds its resources' states, which only its copy gives.
            return copied[setting.key]
          end

          return value
        end)
      local bad = {}

      for key, want in sorted_pairs(case.want) do
        if got and got[key] ~= want then
          bad[#bad + 1] = key .. " is " .. tostring(got[key]) .. ", its site showed " .. want
        end
      end
      for _, upgrade in ipairs(got and bld.upgrades or empty_table) do
        if M.ComesInstalled(upgrade) and not bld:HasUpgrade(upgrade.id) then
          bad[#bad + 1] = upgrade.id .. " is not installed, and its site has no row for it"
        end
      end

      return not got and "the building is gone" or #bad > 0 and table.concat(bad, "; ")
    end)

    if problem then
      Fail(case.id, tostring(problem), case.clicks)
    end
    if IsValid(bld) then
      DoneObject(bld)
    end
  end

  if placed then
    DoneObject(placed)
  end
  Panel.DropOrphans(city)

  return #cases, lines
end

-- Sweeps one context: { context, seed, only = a template or a list, city, untouched, plain }, each
-- optional.
function Panel.Sweep(options)
  local context, city = options.context or "", options.city or UICity
  local inside = InMachineDome(context)
  local seed = not options.untouched and (options.seed or SEED)
  local ids = options.only or Templates(inside, options.plain)

  if type(ids) == "string" then
    ids = { ids }
  end

  return Panel.Under(context:gsub("M", ""), function()
    local built, lines = 0, {}

    for _, group in ipairs(Groups(ids, inside, city)) do
      local count, more = Sweep(context, seed, group, city)

      built = built + count
      table.iappend(lines, more)
    end

    return (#lines == 0 and "PASS" or "FAIL")
      .. " sweep of "
      .. built
      .. ' buildings under "'
      .. context
      .. '", '
      .. (seed and "seed " .. seed or "untouched")
      .. (#lines > 0 and "\n" .. table.concat(lines, "\n", 1, Min(#lines, 10)) or "")
  end)
end

-- The templates of each context of CONTEXTS: REPRESENTATIVE's, and each other one in the first
-- context it can stand in from its own turn on.
local function Shares()
  local shares, fits = {}, {}
  for i, context in ipairs(CONTEXTS) do
    shares[i], fits[i] = {}, table.invert(Templates(InMachineDome(context)))
  end

  for n, id in ipairs(Templates(false)) do
    for turn = n, n + #CONTEXTS - 1 do
      local i = turn % #CONTEXTS + 1

      if fits[i][id] then
        table.insert(shares[i], id)

        if not table.find(REPRESENTATIVE, id) then
          break
        end
      end
    end
  end

  return shares
end

-- Sweeps the contexts first to last of CONTEXTS, each over its share of the templates.
function Panel.SweepShares(first, last)
  local lines, shares = {}, Shares()

  for i = first, last do
    lines[#lines + 1] = Panel.Sweep { context = CONTEXTS[i], only = shares[i] }
  end

  return table.concat(lines, "\n")
end

local problem = CoverageProblem()

return problem and "FAIL sweep: " .. problem or "sweep: ready"
