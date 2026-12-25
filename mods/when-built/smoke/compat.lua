-- The mods beside When Built: the general rules that hold with any of them, then a case for each
-- entry of mod/Code/Compat.lua, whose mod `tools/game.sh mods on when-built` turns on. A case whose
-- mod is not loaded prints SKIP, and so does the step where all are: it proved the rules alone.
--   states   a station replacing the setter of its resources' states has no row for them, and
--            neither copies nor takes the game's.
--   owned    an upgrade the building will have as it is built has no row.
--   births   Nurseries Limit Births: a click reaches its policy between the game's Limited and
--            Forbidden, with a look, and the Dome and its copy are built with it. With the entry
--            off, the site of a Dome holding it reads as one with none set, with no failure.
--   depot    the Fix Pack's Elevator Depot: each row goes through the depot's own states, shown as
--            the built one shows them, the depot is built and copied with them, and the underground
--            half's site has none, nor its copy. A surface half shows, and keeps, the rows of a
--            lone underground one, not of a ruin, and Import set over them holds. With a name of
--            the pack's gone, the site has no row at all, with one log line naming the mod.
--   barrack  WW Outpost Barrack: a bonus of the nearest Dome shows on the site as on the building,
--            one on a label of the Dome it does not join on neither, and no farther Dome counts.
--            Its construction cursor, no placed object, is not asked for its nearest Dome: the
--            game's distance to it is an engine error in the log.
-- Any entry disabled fails the step.

local M = WhenBuilt
local Panel = WhenBuiltPanel

local lines, failed = {}, false

local function Expect(ok, what)
  if not ok then
    failed = true
    lines[#lines + 1] = "FAIL " .. what
  end
end

local placed = {}

-- A site at x, y, or from params, with its GameInit done; the step deletes it.
local function Site(id, x, y, params, city)
  local site = PlaceConstructionSite(city or UICity, id, point(x, y), 0, params)

  Panel.WaitPlaced { site }
  placed[#placed + 1] = site
  return site
end

local function Build(site)
  local bld = site:Complete(true)

  Panel.WaitBuilt { bld }
  placed[#placed + 1] = bld
  return bld
end

-- fn on the site's section, its result returned.
local function OnPanel(site, fn)
  local window = Panel.Open(site)
  local results = table.pack(pcall(fn, window))

  window:delete()
  if not results[1] then
    error(results[2], 0)
  end
  return table.unpack(results, 2, results.n)
end

local function HasRow(site, key, item)
  return OnPanel(site, function(window)
    return Panel.Control(window, key, item) ~= nil
  end)
end

local function Failures()
  local count = 0
  for _, times in pairs(M.failures) do
    count = count + times
  end
  return count
end

---- The rules ---------------------------------------------------------------------

local function States()
  local site = Site("StationSmall", 200000, 300000)
  Expect(HasRow(site, "transport_states"), "states: a station has no resource row")

  M.Set(site, "transport_states", { Metals = "disabled" })
  local refusing = Build(site)
  local params = refusing:GetCopyParams()
  Expect((params.transport_states or empty_table).Metals, "states: a station's copy lacks them")

  local marked = Site("StationSmall", 260000, 300000, { copy_params = params })
  StationSmall.WhenBuiltOwnTransportStates = true
  local ok, shown, copied, bld = pcall(function()
    local shown = HasRow(marked, "transport_states")

    return shown, refusing:GetCopyParams().transport_states, Build(marked)
  end)
  StationSmall.WhenBuiltOwnTransportStates = nil
  if not ok then
    error(shown, 0)
  end

  Expect(not shown, "states: a station with a setter of its own has the game's rows")
  Expect(not copied, "states: it copies the game's states")
  Expect(bld:IsResourceEnabled("Metals"), "states: it takes the game's states")
end

local function Owned()
  local site = Site("MachinePartsFactory", 200000, 350000)
  local id = BuildingTemplates.MachinePartsFactory.upgrades[1].id
  local unlocked = UIColony:IsUpgradeUnlocked(id)
  if not unlocked then
    UIColony:UnlockUpgrade(id)
  end
  Expect(HasRow(site, "queued_upgrades", id), "owned: an upgrade has no row")

  local has = rawget(MachinePartsFactory, "HasUpgrade")
  rawset(MachinePartsFactory, "HasUpgrade", function(_, upgrade)
    return upgrade == id
  end)
  local ok, shown = pcall(HasRow, site, "queued_upgrades", id)
  rawset(MachinePartsFactory, "HasUpgrade", has)
  Expect(ok and not shown, "owned: an upgrade the building comes with has a row")
end

---- The entries -------------------------------------------------------------------

local function Births()
  local NURSERIES = BirthPolicy.NurseryLimited
  local site = Site("DomeBasic", 200000, 480000)

  local order = OnPanel(site, function(window)
    local row, order = Panel.Control(window, "birth_policy"), {}

    for i = 1, 4 do
      Panel.Click(row)
      order[i] = M.View(site).birth_policy
      if order[i] == NURSERIES then
        local title = Panel.Plain(row:GetTitle(), site)
        local text = Panel.Plain(row:GetRolloverText(), site)

        Expect(title == "Births limited to Nurseries", "births: the row reads " .. title)
        Expect(text:find("Nursery capacity: 0", 1, true), "births: its rollover reads " .. text)
        Expect(UIL.MeasureImage(row.idIconBack:GetImage()) > 0, "births: no image behind its icon")
      end
    end
    return order
  end)
  Expect(
    table.iequal(
      order,
      { BirthPolicy.Limited, NURSERIES, BirthPolicy.Forbidden, BirthPolicy.Enabled }
    ),
    "births: clicks go through " .. TableToLuaCode(order, " ")
  )

  M.Set(site, "birth_policy", NURSERIES)
  local dome = Build(site)
  Expect(dome.birth_policy == NURSERIES, "births: built with " .. tostring(dome.birth_policy))

  local copy = Site("DomeBasic", 420000, 480000, { copy_params = dome:GetCopyParams() })
  Expect(M.View(copy).birth_policy == NURSERIES, "births: a copy's site shows another policy")

  -- The entry off.
  local setting = table.find_value(M.ALL, "key", "birth_policy")
  local look, failures = setting.looks[NURSERIES], Failures()
  setting.looks[NURSERIES] = nil
  table.remove_entry(setting.values, NURSERIES)

  local ok, shown = pcall(function()
    return HasRow(copy, "birth_policy") and M.View(copy).birth_policy
  end)
  setting.looks[NURSERIES] = look
  table.insert(setting.values, NURSERIES)
  Expect(ok and shown == BirthPolicy.Enabled, "births: unsupported, reads " .. tostring(shown))
  Expect(Failures() == failures, "births: unsupported, a failure")

  Expect(Build(copy).birth_policy == NURSERIES, "births: a copy is built with another policy")
end

local ROWS = "WhenBuiltElevatorDepotRows"

local function Depot()
  local ID = "SMROptInElevatorDepotDev"
  local pack = SMRElevatorDepot

  -- What a row, or its title, icon, and rollover on the site, says of res.
  local function Row(window, res)
    local row = Panel.Control(window, ROWS, res)
    return row, Panel.Plain(row:GetTitle(), row.context), row.idIcon:GetImage()
  end

  local function Click(site, res, times)
    OnPanel(site, function(window)
      for _ = 1, times do
        Panel.Click(Panel.Control(window, ROWS, res))
      end
    end)
  end

  local site = Site(ID, 200000, 300000)
  Expect(not HasRow(site, "transport_states"), "depot: it has a station's rows")
  Click(site, "Metals", 1)
  Click(site, "Concrete", 2)

  local shown = OnPanel(site, function(window)
    local shown = {}
    for _, res in ipairs { "Metals", "Concrete", "Polymers" } do
      local row, title, icon = Row(window, res)
      shown[res] = { title = title, icon = icon, text = Panel.Plain(row:GetRolloverText(), site) }
      shown[res].hint = Panel.Plain(row:GetRolloverHint(), site):trim_spaces()
      shown[res].gamepad = Panel.Plain(row:GetRolloverHintGamepad(), site):trim_spaces()
    end
    return shown
  end)
  local want = { Metals = "Not accepted", Concrete = "Export", Polymers = "Import" }
  -- The next state alone, as on the built one: no Ctrl+click, which reaches nothing.
  local hints = { Metals = "Export", Concrete = "Import", Polymers = "Not accepted" }
  local states = { Metals = "disabled", Concrete = "to_surface", Polymers = "to_underground" }

  local bld = Build(site)
  for res, word in sorted_pairs(want) do
    local title = Panel.Plain(Resources[res].display_name, site) .. " · " .. word

    Expect(
      shown[res].title == title,
      "depot: a row reads " .. shown[res].title .. ", want " .. title
    )
    Expect(shown[res].icon == bld:GetResAcceptIcon(res), "depot: " .. res .. " has another icon")
    local built = Panel.Plain(bld:ResourceRolloverText(res), bld)
    Expect(shown[res].text == built, "depot: rollover " .. shown[res].text .. ", built " .. built)
    for _, hint in ipairs { shown[res].hint, shown[res].gamepad } do
      Expect(hint == hints[res], "depot: " .. res .. " hints " .. hint .. ", want " .. hints[res])
    end
    Expect(
      pack.State(bld, res) == states[res],
      "depot: built with " .. res .. " " .. pack.State(bld, res)
    )
  end
  Expect(not bld:IsResourceEnabled("Metals"), "depot: a refused resource is still accepted")

  local copy = Site(ID, 260000, 300000, { copy_params = bld:GetCopyParams() })
  local rows = M.View(copy)[ROWS]
  Expect(
    rows.Metals == "disabled" and rows.Concrete == "to_surface",
    "depot: a copy's site shows " .. TableToLuaCode(rows, " ")
  )
  DoneObject(copy)
  DoneObject(bld)

  -- The pair, its underground half first.
  local under = Site(ID, 200000, 300000, nil, UndergroundMap.City)
  Expect(not HasRow(under, ROWS), "depot: the underground half's site has rows to click")
  Expect(not HasRow(under, "transport_states"), "depot: the underground half has a station's rows")
  under = Build(under)
  rawset(under, pack.ROWS, { Metals = "disabled", Concrete = "to_surface" })

  site = Site(ID, 200000, 300000)
  rows = M.View(site)[ROWS]
  Expect(
    rows.Metals == "disabled" and rows.Concrete == "to_surface",
    "depot: beside an underground half, a site shows " .. TableToLuaCode(rows, " ")
  )
  under.destroyed = true
  rows = M.View(site)[ROWS]
  under.destroyed = nil
  Expect(not next(rows), "depot: beside a ruin, a site shows " .. TableToLuaCode(rows, " "))
  Click(site, "Metals", 2)
  Expect(M.View(site)[ROWS].Metals == "to_underground", "depot: Metals not back to Import")
  bld = Build(site)
  Expect(pack.TwinOf(bld) == under, "depot: the halves are no pair")
  for _, half in ipairs { bld, under } do
    Expect(pack.State(half, "Metals") == "to_underground", "depot: Import set over a row is lost")
    Expect(pack.State(half, "Concrete") == "to_surface", "depot: an untouched row is lost")
  end
  Expect(bld:GetCopyParams()[ROWS] and not under:GetCopyParams()[ROWS], "depot: the copies' rows")

  -- A name of the pack's gone.
  site = Site(ID, 260000, 300000)
  local set_row, failures, first = pack.SetRow, Failures(), #ModMessageLog
  pack.SetRow = nil
  local ok, rowless, why = pcall(function()
    M.Validate()

    return not HasRow(site, ROWS) and not HasRow(site, "transport_states"), M.disabled[1]
  end)
  pack.SetRow = set_row
  M.Validate()
  local logged = SmrPlay.Logged(
    "disabled support for Relaunched Fix Pack: Opt-In Modules (Elevator Depot)",
    first
  )
  if not ok then
    error(rowless, 0)
  end

  Expect(rowless, "depot: with SetRow gone, the site still has resource rows")
  Expect(#M.disabled == 0 and why and logged == 1, "depot: SetRow gone is not one log line")
  Expect(Failures() == failures, "depot: SetRow gone is a failure")
end

local function Barrack()
  local near, far =
    Build(Site("DomeBasic", 200000, 480000)), Build(Site("DomeBasic", 480000, 480000))
  -- Not between them, where the fixture has a Dome.
  local site = Site("BT_OutdomeBarrack", 130000, 480000)
  local plain = M.View(site).capacity

  -- { dome, label, amount }: only the first reaches the building.
  local bonuses =
    { { near, "Residence", 4 }, { near, "BT_OutdomeBarrack", 16 }, { far, "Residence", 64 } }
  local function SetAll(on)
    for i, bonus in ipairs(bonuses) do
      local id = "WhenBuiltCompat" .. i
      bonus[1]:SetLabelModifier(
        bonus[2],
        id,
        on and Modifier:new { prop = "capacity", amount = bonus[3], percent = 0, id = id } or nil
      )
    end
  end

  local controller = GetConstructionController("construction")
  local joined, asked = M.JOINED_DOMES.DomeLessResidence, 0

  M.JOINED_DOMES.DomeLessResidence = function(...)
    asked = asked + 1
    return joined(...)
  end
  controller:Activate("BT_OutdomeBarrack", {})
  controller:Deactivate()
  M.JOINED_DOMES.DomeLessResidence = joined
  Expect(asked == 0, "barrack: its cursor is asked for its nearest Dome")

  SetAll(true)
  local ok, shown, built = pcall(function()
    local shown = M.View(site).capacity

    return shown, Build(site).capacity
  end)
  SetAll(false)
  if not ok then
    error(shown, 0)
  end

  Expect(built == plain + 4, "barrack: built with " .. built .. " slots, want " .. plain + 4)
  Expect(
    shown == built,
    "barrack: its site shows " .. shown .. " slots, the building has " .. built
  )
end

---- The run ------------------------------------------------------------------------

local function Run(name, case)
  local ok, problem = pcall(case)

  Expect(ok, name .. ": " .. tostring(problem))
  for i = #placed, 1, -1 do
    if IsValid(placed[i]) then
      DoneObject(placed[i])
    end
  end
  placed = {}
end

-- The mod-related problem popup is off meanwhile, as in smoke/faults.lua.
local reporting = config.DisableErrorReporting
config.DisableErrorReporting = true

Run("states", States)
Run("owned", Owned)

local CASES = {
  { "Nurseries Limit Births", "births", Births },
  { "Relaunched Fix Pack: Opt-In Modules (Elevator Depot)", "depot", Depot },
  { "WW Outpost Barrack", "barrack", Barrack },
}
local ran, known = 0, 0

for title, state in sorted_pairs(M.compat) do
  known = known + 1

  local case = table.find_value(CASES, 1, title)
  if not case then
    Expect(false, title .. " has no case here")
  elseif state == "absent" then
    lines[#lines + 1] = "SKIP " .. case[2] .. ": " .. title .. " is not loaded"
  elseif state ~= "applied" then
    Expect(false, case[2] .. ": disabled, " .. state)
  else
    Run(case[2], case[3])
    ran = ran + 1
  end
end
Expect(known == #CASES, "compat: " .. #CASES .. " cases for " .. known .. " entries")

config.DisableErrorReporting = reporting
Panel.DropOrphans(UICity)

return (failed and "FAIL compat" or ran == 0 and "SKIP compat, but for its rules" or "PASS compat")
  .. ": "
  .. ran
  .. " of "
  .. #CASES
  .. " mods"
  .. (#lines > 0 and "\n" .. table.concat(lines, "\n") or "")
