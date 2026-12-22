-- The harvest rows of a farm (selected_crop), a plant building and a ranch (harvest_type), run
-- twice (tools/game.sh smoke). The first run picks a harvest per slot on a site of each, reads its
-- rows and its picker, and completes it; the second compares them with the building's own panel and
-- picker, and the building's slots with the picks. A modifier on what the buildings produce and
-- use, and raised soil under the plants, move every figure away from its template's.
-- The Open Farm stands where some of its hexes are ones no unit can walk on, which it never plants.
-- The building is read as a working one with nothing growing, as a site's rows show it.
-- Also: a pick with broadcast lands in that slot of every site of the building, the other slots
-- staying, None included, and a pick the game no longer has reads as the game's default.

local M = WhenBuilt

local NONE = "None"
local CASES = {
  Farm = { "Wheat", "Corn", "Potatoes" },
  HydroponicFarm = { "Rice", false, "Rice" },
  ForestationPlant = { "Grass", NONE, "Lichen" },
  OpenFarm = { NONE, "Herbs", "Potato" },
  InsidePasture = { "Turkey", "Goose", NONE },
  OpenPasture = { "Cow", NONE, "Pig" },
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

-- The modifiers a building gets from its city's label of its class.
local PROPS = { "production_per_day1", "water_consumption", "crop_growth_time" }

local function Modify(on)
  for id in pairs(CASES) do
    for _, prop in ipairs(PROPS) do
      UICity:SetLabelModifier(
        id,
        "WhenBuiltSmoke" .. prop,
        on and Modifier:new { prop = prop, amount = 0, percent = 50, id = "WhenBuiltSmoke" .. prop }
          or nil
      )
    end
  end
end

-- What the harvest rows in window show, each as one text.
local function ReadRows(window)
  local shown = {}

  local function walk(win)
    local output = rawget(win, "idCropProduction")
    if output then
      local context = win.context

      shown[#shown + 1] = table.concat({
        win.idIcon:GetImage(),
        TTranslate(win:GetTitle() or "", context),
        output:GetVisible() and TTranslate(output:GetText(), output.context) or "no output",
        TTranslate(win:GetRolloverTitle() or "", context),
        TTranslate(rawget(win, "RolloverDescription") or "", context),
        TTranslate(win:GetRolloverText() or "", context),
        TTranslate(win:GetRolloverHint() or "", context),
        TTranslate(win:GetRolloverHintGamepad() or "", context),
      }, " | ")
    end
    for _, child in ipairs(win) do
      walk(child)
    end
  end
  walk(window)

  return shown
end

-- What obj's picker offers, each item as one text.
local function ReadItems(obj)
  local list = XWindow:new({}, terminal.desktop)
  local shown = {}

  for _, item in ipairs(obj:GetInfopanelSelectorItems({ object = obj, idx = 1 }, list)) do
    shown[#shown + 1] = table.concat({
      TTranslate(item.display_name or "", obj),
      TTranslate(rawget(item, "stats") or "", obj),
      tostring(item.enabled),
    }, " | ")
  end
  list:delete()

  return shown
end

local function Compare(id, what, got, want)
  Expect(#got == #want, id .. ": " .. #got .. " " .. what .. ", want " .. #want)
  for i = 1, Min(#got, #want) do
    if got[i] ~= want[i] then
      Expect(false, id .. ": " .. what .. " " .. i .. ": " .. got[i] .. "\n  want " .. want[i])
      return -- One each: the bridge cuts a long reply.
    end
  end
end

local function Slots(site)
  local view, class = M.View(site)
  return view[IsKindOf(class, "FarmBase") and "selected_crop" or "harvest_type"]
end

local function Pick(site, slot, id, broadcast)
  if IsKindOf(select(2, M.View(site)), "FarmBase") then
    site:SetCrop(slot, id, broadcast)
  else
    site:SetHarvestType(id, slot, broadcast)
  end
end

local function CleanUp(pending)
  Modify(false)
  SoilGrid:copy(pending.soil)
end

local pending = rawget(_G, "WhenBuiltHarvest")
if not pending then
  pending = { pair = {}, soil = SoilGrid:clone() }

  local ok, err = pcall(function()
    for n = 1, 2 do
      local pos = point(460000 + n * 60000, 370000)
      pending.pair[n] = PlaceConstructionSite(UICity, "OpenPasture", pos, 0)
    end
    Pick(pending.pair[2], 1, "Cow")

    Modify(true)

    local i = 0
    for id, picks in sorted_pairs(CASES) do
      i = i + 1

      local site = PlaceConstructionSite(UICity, id, point(100000 + i * 60000, 370000), 0)
      local view = M.View(site)

      for _, hex in ipairs(view.GetPlantHexes and view:GetPlantHexes() or empty_table) do
        SoilAdd(hex:x(), hex:y(), 60 * const.SoilGridScale)
      end
      for slot, pick in ipairs(picks) do
        Pick(site, slot, pick)
      end
      pending[i] = { id = id, site = site }
    end

    -- Once every site has raised its soil: two plant buildings' ranges can overlap.
    for _, case in ipairs(pending) do
      local window = WhenBuiltPanel.Open(case.site)

      case.rows, case.items = ReadRows(window), ReadItems(case.site)
      window:delete()
      case.handle = case.site:Complete(true).handle
    end
  end)

  if not ok then
    CleanUp(pending)
    error(err, 0)
  end

  rawset(_G, "WhenBuiltHarvest", pending)
  return "placed " .. #pending
end

rawset(_G, "WhenBuiltHarvest", nil)

-- A site joins its label a tick after its placement, which a broadcast goes by.
local a, b = pending.pair[1], pending.pair[2]

Pick(a, 2, "Pig", true)
Expect(Slots(a)[2] == "Pig" and Slots(b)[2] == "Pig", "a broadcast pick is not on both sites")
Expect(Slots(b)[1] == "Cow", "a broadcast pick changed another slot of the other site")
Pick(a, 1, NONE, true)
Expect(Slots(a)[1] == NONE and Slots(b)[1] == NONE, "a broadcast None is not on both sites")
Pick(a, 1, "Goat")
Expect(Slots(b)[1] == NONE, "a pick without broadcast reached the other site")

M.Params(b).harvest_type = { "WhenBuiltGone", "Pig", NONE }
Expect(Slots(b)[1] == "Goat" and Slots(b)[2] == NONE, "a breed the game lacks is still picked")

DoneObject(a)
DoneObject(b)

for _, case in ipairs(pending) do
  local id, bld = case.id, HandleToObject[case.handle]
  local field = IsKindOf(bld, "FarmBase") and "selected_crop" or "harvest_type"

  for slot, pick in ipairs(CASES[id]) do
    local got = bld[field][slot]
    Expect(got == pick, id .. ": slot " .. slot .. " is " .. tostring(got))
  end

  local working, crop = bld.working, bld.current_crop

  bld.working, bld.GetNextHarvestIndex = true, empty_func
  if field == "selected_crop" then
    bld.current_crop = false
  end

  local ok, err = pcall(function()
    local panel = XTemplateSpawn(bld:GetInfopanelTemplate(), terminal.desktop, bld)
    panel:Open()

    local rows = ReadRows(panel)
    panel:delete()
    Compare(id, "rows", case.rows, rows)
    Compare(id, "picker items", case.items, ReadItems(bld))
  end)

  Expect(ok, id .. ": " .. tostring(err))
  bld.working, bld.GetNextHarvestIndex = working, nil
  if field == "selected_crop" then
    bld.current_crop = crop
  end
  DoneObject(bld)
end

CleanUp(pending)

return Result("harvest rows of " .. #pending .. " buildings")
