-- The sites of placers, whose building places a rocket or a rover and deletes itself (Places,
-- Core.lua), run three times (tools/game.sh smoke).
--   1  places the sites. A lander's and a supply rocket's show the rocket's settings in its panel's
--      order, a rover's Notify alone. A click on Refuel, on the upgrade and on its bell steps each,
--      a right click on Refuel, which the game's row does not take, none. Selects the lander's
--      site, beside which it builds a depot.
--   2  its range preview shows, at the range set, and goes with the selection. A Ctrl+click on
--      Refuel, which the game's row does not take, reaches no other site, now that the sites joined
--      their labels. Completes them all, the placer of one moved before it places its rocket, and
--      runs game time until the rockets work: one shows no Refuel row before.
--   3  each rocket holds what its site did, an untouched one what a new site shows, its Refuel row
--      looking as a site's set the same, and the notification names the lander and the rover. The
--      lander serves the depot, in the range set, and its upgrade completed, asked for on the site,
--      is notified by the rocket's name. The moved one's settings are lost with one log line.
--      Deletes everything.

local M = WhenBuilt

local LANDER, ROCKET, ROVER =
  "UniversalLanderRocketBuilding", "UniversalRocketBuilding", "RCRoverBuilding"
local UPGRADE = "LanderRocket_ExtendedCargoModule"
local SHOWN = {
  [LANDER] = "notify priority refuel_disabled UIWorkRadius queued_upgrades",
  [ROCKET] = "notify priority refuel_disabled UIWorkRadius",
  [ROVER] = "notify",
}

local failures = {}
local function Expect(ok, text)
  if not ok then
    failures[#failures + 1] = text
  end
end

local function Result(text)
  return (#failures == 0 and "PASS " or "FAIL ")
    .. text
    .. (#failures > 0 and "\n" .. table.concat(failures, "\n") or "")
end

-- Every rocket, rover, and landing site of the map: what the sites leave behind, beside what stood
-- there before.
local function Units()
  local map = UICity:GetMap()
  local units = {}

  for _, class in ipairs { "UniversalRocketBase", "BaseRover", "RocketLandingSite" } do
    table.iappend(units, map:MapGet("map", class) or empty_table)
  end

  return units
end

-- What a Refuel row shows.
local function Look(row)
  return table.concat({
    row.idIcon:GetImage(),
    TTranslate(row:GetTitle(), row.context),
    TTranslate(row:GetTitleRight(), row.context),
    TTranslate(row:GetRolloverTitle(), row.context),
    TTranslate(row:GetRolloverText(), row.context),
    TTranslate(row:GetRolloverHint(), row.context),
    TTranslate(row:GetRolloverHintGamepad(), row.context),
  }, " | ")
end

-- Runs fn on the site's control of the setting key, its section open.
local function OnControl(site, key, fn)
  local window = WhenBuiltPanel.Open(site)
  local control = WhenBuiltPanel.Control(window, key)
  local result = control and fn(control)

  window:delete()
  return result
end

local function Click(site, key, how)
  OnControl(site, key, function(control)
    WhenBuiltPanel.Click(control, how)
  end)
end

local function Value(site, key)
  return M.View(site)[key]
end

local state = rawget(_G, "WhenBuiltRocket")

if not state then
  UIColony:UnlockUpgrade(UPGRADE)

  state = { run = 2, before = Units(), sites = {}, places = {} }

  local sites = state.sites
  local places =
    { lander = LANDER, moved = LANDER, rocket = ROCKET, rover = ROVER, untouched = LANDER }
  local x = 120000

  for name, id in sorted_pairs(places) do
    state.places[name] = point(x, 440000)
    sites[name] = PlaceConstructionSite(UICity, id, state.places[name], 0)
    x = x + 40000

    local window = WhenBuiltPanel.Open(sites[name])
    local keys = {}

    for _, control in ipairs(WhenBuiltPanel.Controls(window)) do
      keys[#keys + 1] = control.WhenBuiltSetting
    end
    window:delete()

    local shown = table.concat(keys, " ")
    Expect(shown == SHOWN[id], id .. ": a site shows " .. shown .. ", want " .. SHOWN[id])
  end

  Click(sites.lander, "refuel_disabled")
  Expect(Value(sites.lander, "refuel_disabled"), "a click does not turn Refuel off")

  Click(sites.lander, "refuel_disabled")
  Expect(not Value(sites.lander, "refuel_disabled"), "a second click does not turn Refuel on")

  Click(sites.lander, "refuel_disabled", { right = true })
  Expect(not Value(sites.lander, "refuel_disabled"), "a right click turns Refuel off")

  Click(sites.lander, "queued_upgrades")
  Expect(
    (Value(sites.lander, "queued_upgrades") or empty_table)[UPGRADE],
    "a click does not queue the upgrade"
  )

  OnControl(sites.lander, "queued_upgrades", function(row)
    WhenBuiltPanel.Click(WhenBuiltPanel.Bell(row, UPGRADE))
  end)

  for name, set in pairs {
    lander = { notify = true, priority = 3, refuel_disabled = true, UIWorkRadius = 12 },
    moved = { notify = true },
    rocket = { priority = 1, refuel_disabled = true, UIWorkRadius = 20 },
    rover = { notify = true },
    untouched = {},
  } do
    for key, value in pairs(set) do
      WhenBuiltPanel.Params(sites[name])[key] = value
    end
    WhenBuiltPanel.Params(sites[name]) -- As a first click leaves it, nothing set.
  end

  -- Within the lander's 12 hexes, and built before it: the lander alone can then link the two.
  state.depot = PlaceBuildingIn("UniversalStorageDepot", MainMap, { city = UICity })
  state.depot:SetPos(state.places.lander + point(0, -8000))

  GetInGameInterface():SetMode("selection")
  SelectObj(sites.lander)
  rawset(_G, "WhenBuiltRocket", state)

  return Result("rocket: sites placed and set")
end

if state.run == 2 then
  state.run = 3

  local range = GetHexRange(state.sites.lander, "GetSelectionRadiusScale")
  local discs = range and range:CalcDiscs()

  Expect(range, "selecting a lander's site shows no range")
  Expect(
    not range or discs and discs[1] and discs[1]:z() == 12,
    "a lander's site previews another range than the one set"
  )

  SelectObj(false)
  Expect(
    not GetHexRange(state.sites.lander, "GetSelectionRadiusScale"),
    "a lander's site keeps its range once no longer selected"
  )

  -- Once on, once off again, the value it was set to.
  Click(state.sites.lander, "refuel_disabled", { ctrl = true })
  Click(state.sites.lander, "refuel_disabled", { ctrl = true })
  Expect(Value(state.sites.lander, "refuel_disabled"), "a Ctrl+click does not toggle Refuel")
  Expect(
    not Value(state.sites.untouched, "refuel_disabled"),
    "a Ctrl+click on Refuel reaches another site"
  )

  state.logged = #ModMessageLog

  for _, site in sorted_pairs(state.sites) do
    local bld = site:Complete(true)

    if site == state.sites.moved then
      bld:SetPos(point(320000, 400000))
    end
  end

  -- Bounded, for a rocket that never works: the next run then fails on its row.
  CreateGameTimeThread(function()
    for _ = 1, 100 do
      Sleep(100)

      local waiting = table.ifilter(Units(), function(unit)
        return IsKindOf(unit, "UniversalRocketBase") and not unit.working
      end)
      if #waiting == 0 then
        break
      end
    end

    SetGameSpeed("pause")
  end)
  SetGameSpeed(4)

  return Result("rocket: sites completed")
end

rawset(_G, "WhenBuiltRocket", nil)
Expect(GetTimeFactor() == 0, "the rockets do not all work yet")

local made = {}
for _, unit in ipairs(Units()) do
  if not table.find(state.before, unit) then
    made[#made + 1] = unit
  end
end

-- The one of class standing where the site of that name did, the sites being 400 m apart.
local function Made(class, name)
  for _, unit in ipairs(made) do
    if IsKindOf(unit, class) and unit:GetDist2D(state.places[name]) < 15000 then
      return unit
    end
  end
end

local lander, rocket, rover, untouched =
  Made("UniversalLanderRocket", "lander"),
  Made("UniversalRocketBase", "rocket"),
  Made("BaseRover", "rover"),
  Made("UniversalLanderRocket", "untouched")

-- What a new site shows, read now: a rocket's fuel changes with the techs of the colony, which gets
-- its commander's once game time runs.
local site = PlaceConstructionSite(UICity, LANDER, point(320000, 440000), 0)
local defaults, looks = {}, {}

for _, key in ipairs { "priority", "UIWorkRadius", "refuel_disabled", "FuelResourceAmount" } do
  defaults[key] = Value(site, key)
end

looks.untouched = OnControl(site, "refuel_disabled", Look)
WhenBuiltPanel.Params(site).refuel_disabled = true
looks.lander = OnControl(site, "refuel_disabled", Look)
DoneObject(site)

local function ExpectHeld(name, bld, held)
  if not bld then
    failures[#failures + 1] = name .. ": not built"
    return
  end

  for key, want in sorted_pairs(held) do
    Expect(
      bld[key] == want,
      name .. ": " .. key .. " is " .. tostring(bld[key]) .. ", want " .. tostring(want)
    )
  end
end

ExpectHeld(
  "lander",
  lander,
  { priority = 3, refuel_disabled = true, UIWorkRadius = 12, work_radius = 12 }
)
ExpectHeld(
  "supply rocket",
  rocket,
  { priority = 1, refuel_disabled = true, UIWorkRadius = 20, work_radius = 20 }
)
ExpectHeld("untouched lander", untouched, defaults)

Expect(
  lander and table.find(lander.connected_task_requesters, state.depot),
  "lander: does not serve the depot in its range"
)
Expect(lander and lander:IsUpgradeBeingConstructed(UPGRADE), "lander: its upgrade did not start")
Expect(
  untouched and not untouched:IsUpgradeBeingConstructed(UPGRADE),
  "untouched lander: an upgrade started"
)

-- The Refuel row on the panel of the built rocket.
for name, bld in sorted_pairs { lander = lander, untouched = untouched } do
  local panel = WhenBuiltPanel.OpenInfopanel(bld)
  local want = "no row"
  for _, row in ipairs(GetChildrenOfKind(panel, "InfopanelActiveSection")) do
    if TGetID(row:GetRolloverTitle()) == 320283130922 then
      want = Look(row)
    end
  end
  panel:delete()

  local got = looks[name]
  Expect(got == want, name .. ": its site's Refuel row is " .. tostring(got) .. "\n  want " .. want)
end

local notification = FindNotification(M.NOTIFICATION)
local objects = notification and notification.objects or empty_table

Expect(lander and table.find(objects, lander), "lander: not in the notification")
Expect(rover and table.find(objects, rover), "rover: not in the notification")
Expect(
  SmrPlay.Logged("built: no UniversalLanderRocket where it places one", state.logged) == 1,
  "moved lander: its lost settings have no log line, or several"
)

-- Last, as the upgrade changes the rocket's fuel.
if lander then
  RemoveNotification(M.UPGRADE_NOTIFICATION)
  lander:ApplyUpgrade(UPGRADE)

  local listed = FindNotification(M.UPGRADE_NOTIFICATION)
  local item = listed and listed:GetItems()[1]
  local text = item and TTranslate(item.ItemText, item)
  local name = TTranslate(lander:GetDisplayName(), lander)

  Expect(
    text and text:find(name .. ": ", 1, true) == 1 and item.obj == lander,
    "lander: its upgrade completed, the notification lists " .. tostring(text)
  )
  RemoveNotification(M.UPGRADE_NOTIFICATION)
end

made[#made + 1] = state.depot
for _, unit in ipairs(made) do
  if IsValid(unit) then
    DoneObject(unit)
  end
end

return Result("rocket: rockets and rovers as their sites were set")
