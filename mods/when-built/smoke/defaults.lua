-- For every template a setting more specific than Building has: an untouched site's View must match
-- the building it completes into, after GameInit. Run twice (tools/game.sh smoke): the first run
-- places and completes, the second compares, setting by setting (WhenBuilt.SETTINGS, read on the
-- building as the mod reads it) plus the fields rows read. Each site completes with the table the
-- mod creates on a first click, with nothing set: untouched rows must change nothing, also through
-- the game's own ApplyCopyParams. Spires go inside the first dome (their GameInit needs it).
-- A setting's per-resource getters (answers) are compared on every resource the building has a
-- request for, which a station's desired amount, read from them, proves too.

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

      local bld = site:Complete(true)
      pending[#pending + 1] =
        { id = id, handle = bld.handle, expected = expected, answers = answers }
    end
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
