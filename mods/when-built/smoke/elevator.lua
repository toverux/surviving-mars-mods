-- An elevator's two sites, one on each map, on a natural passage. Its ends share every setting but
-- the range their Drones serve, which each sets for itself: a click on either site shows on both,
-- the ranges stay apart, and each building ends as its site showed, once built and once rebuilt
-- after its destruction, which keeps what the built pair was set to. The pairs placed from one Copy
-- take its settings, each with resource states of its own.
-- The resource rows of the surface site are those of the built elevator's own panel, in each state,
-- and a Ctrl+click on one reaches the other elevator's sites. They are those of the depot the pair
-- shares, with the game rule that takes Seeds out of the game and without it.

local Panel = WhenBuiltPanel
local M = WhenBuilt

local failures = {}
local function Expect(ok, text)
  if not ok then
    failures[#failures + 1] = text
  end
end

local passages = MainMap:MapGet("map", "UndergroundPassageBase") or empty_table
local free = {}
for _, passage in ipairs(passages) do
  if not IsValid(passage.elevator) then
    free[#free + 1] = passage
  end
end
if #free < 2 then
  return "FAIL elevator: " .. #free .. " passages free on the map, want 2"
end

-- The two sites of an elevator, the surface one first.
local function Sites(site)
  local sites = {}

  for _, member in ipairs(site.construction_group) do
    if not IsKindOf(member, "ConstructionGroupLeader") then
      table.insert(sites, member:GetMap() == MainMap and 1 or #sites + 1, member)
    end
  end

  return sites
end

-- copy: the copy it is placed from, if any, handed over as the construction controller does.
local function Place(passage, copy)
  local params = { copy_params = copy }
  local site = Elevator:PlaceConstructionSite(MainCity, "Elevator", passage:GetPos(), 0, params)
  local sites = Sites(site)
  Panel.WaitPlaced(sites)

  return sites
end

-- Completes both ends through their group's leader, as the game does, and returns the buildings in
-- the order of the sites.
local function CompleteAll(sites)
  local spots, blds = {}, {}
  for i, site in ipairs(sites) do
    spots[i] = { map = site:GetMap(), pos = site:GetPos() }
  end

  sites[1].construction_group[1]:Complete(true)

  for i, spot in ipairs(spots) do
    blds[i] = spot.map:MapFindNearest(spot.pos, "map", "ElevatorBase")
  end
  Panel.WaitBuilt(blds)

  return blds
end

local function DoneAll(blds)
  for _, bld in ipairs(blds) do
    if IsValid(bld) then
      DoneObject(bld)
    end
  end
end

-- What the When Built section of a site, or a built elevator's panel, shows of a resource's row:
-- its icon, its title's style, and its texts, its capacity without the amount stored.
local function Look(row)
  return table.concat({
    row.idIcon:GetImage(),
    row.idSectionTitle:GetTextStyle(),
    Panel.Plain(row:GetTitle(), row.context),
    (TTranslate(row:GetTitleRight(), row.context):gsub("^0/", "")),
    Panel.Plain(row:GetRolloverTitle(), row.context),
    Panel.Plain(row:GetRolloverText(), row.context),
  }, " | ")
end

local function ShowRow(site, res, use)
  local window = Panel.Open(site)
  local row = Panel.Control(window, "resource_storage_states", res)
  local result = row and use(row)

  window:delete()
  return result
end

local function BuiltRow(bld, res)
  local panel = Panel.OpenInfopanel(bld)

  local look
  for _, row in ipairs(GetChildrenOfKind(panel, "sectionStorageRow")) do
    if row.context.res == res then
      look = Look(row)
    end
  end
  panel:delete()

  return look
end

local function State(site, res)
  return (M.View(site).resource_storage_states or empty_table)[res]
end

local function CompareEnds(when, shown, blds)
  for i, end_shown in ipairs(shown) do
    for key, value in sorted_pairs(end_shown) do
      local got = M.Observed(blds[i], M.SETTINGS_BY_KEY[key])
      Expect(
        got == value,
        when
          .. ", end "
          .. i
          .. ": "
          .. key
          .. " is "
          .. tostring(got)
          .. ", its site showed "
          .. tostring(value)
      )
    end
  end
end

local function Shown(sites)
  local shown = {}
  for i, site in ipairs(sites) do
    local view = M.View(site)

    shown[i] = {
      priority = view.priority,
      UIWorkRadius = view.UIWorkRadius,
      ui_working = view.ui_working,
      user_include_in_lrt = view.user_include_in_lrt,
    }
  end

  return shown
end

-- Built ------------------------------------------------------------------------

local sites = Place(free[1])

local function Slide(site, range)
  local window = Panel.Open(site)
  local slider = GetFirstChildOfKind(Panel.Control(window, "UIWorkRadius"), "InfopanelSlider", true)

  slider:ScrollTo(range)
  window:delete()
end

Slide(sites[1], 20)
Slide(sites[2], 12)

local function ClickPriority(site)
  local window = Panel.Open(site)

  Panel.Click(Panel.Control(window, "priority"))
  window:delete()
end

ClickPriority(sites[2])

local shown = Shown(sites)
Expect(
  shown[1].UIWorkRadius == 20 and shown[2].UIWorkRadius == 12,
  "the sites show the ranges "
    .. shown[1].UIWorkRadius
    .. " and "
    .. shown[2].UIWorkRadius
    .. ", want 20 and 12"
)
Expect(
  shown[1].priority == shown[2].priority and shown[1].priority ~= 1,
  "a click on the underground site's priority does not show on both"
)

-- Metals steps through every state and stays on To Underground, clicked on one site then the other.
local looks = {}
for step = 1, 4 do
  ShowRow(sites[step % 2 + 1], "Metals", Panel.Click)
  looks[State(sites[1], "Metals") or "bidirectional"] = ShowRow(sites[1], "Metals", Look)
  Expect(
    State(sites[1], "Metals") == State(sites[2], "Metals"),
    "the two sites show Metals in different states"
  )
end

-- The other elevator's sites take the state a Ctrl+click sets, and no other click's.
local others = Place(free[2])

ShowRow(sites[1], "Metals", function(row)
  Panel.Click(row, { ctrl = true })
end)
ShowRow(sites[2], "Metals", Panel.Click)

for _, site in ipairs(others) do
  Expect(
    State(site, "Metals") == "to_surface",
    "a Ctrl+click on Metals leaves another elevator's site as " .. tostring(State(site, "Metals"))
  )
end
DoneAll(others)
ShowRow(sites[1], "Concrete", function(row)
  Panel.Click(row, { right = true })
end)

local want = { Concrete = State(sites[1], "Concrete"), Metals = State(sites[1], "Metals") }
Expect(want.Metals == "to_underground", "Metals ends as " .. tostring(want.Metals))

local blds = CompleteAll(sites)
CompareEnds("built", shown, blds)

local depot = blds[1].shared_depot
for res, state in sorted_pairs(want) do
  Expect(
    depot.resource_storage_states[res] == state,
    "built: " .. res .. " is " .. tostring(depot.resource_storage_states[res]) .. ", want " .. state
  )
end

for _, state in ipairs { "bidirectional", "to_surface", "to_underground", "disabled" } do
  depot:SetAcceptResourceState("Metals", state)

  local got, own = looks[state], BuiltRow(blds[1], "Metals")
  Expect(
    got == own,
    state .. ": its site's row is " .. tostring(got) .. "\n  want " .. tostring(own)
  )
end

local copy = blds[1]:GetCopyParams()
Expect(
  (copy.resource_storage_states or empty_table).Metals == "disabled",
  "a copy of the built elevator does not hold its resource states"
)

-- Rebuilt ----------------------------------------------------------------------

local ranges = { blds[1].work_radius, blds[2].work_radius }
blds[1]:Destroy()
blds[1]:Rebuild()

sites = {}
for i, map in ipairs { MainMap, UndergroundMap } do
  for _, site in ipairs(map:MapGet("map", "ConstructionSite") or empty_table) do
    if site.building_class == "Elevator" and not IsKindOf(site, "ConstructionGroupLeader") then
      sites[i] = site
    end
  end
end

if #sites == 2 then
  Panel.WaitPlaced(sites)
  shown = Shown(sites)
  Expect(
    shown[1].UIWorkRadius == ranges[1] and shown[2].UIWorkRadius == ranges[2],
    "the rebuilt sites show the ranges "
      .. shown[1].UIWorkRadius
      .. " and "
      .. shown[2].UIWorkRadius
      .. ", want "
      .. ranges[1]
      .. " and "
      .. ranges[2]
  )
  Expect(
    State(sites[1], "Metals") == "disabled" and State(sites[2], "Metals") == "disabled",
    "the rebuilt sites do not show Metals as the elevator had it"
  )

  blds = CompleteAll(sites)
  CompareEnds("rebuilt", shown, blds)
else
  Expect(false, "the rebuild placed " .. #sites .. " sites")
end

DoneAll(blds)

-- Set on one end alone, and copied ------------------------------------------------

-- The range slid on one end leaves the other's the default, a click on both ends' priority after it
-- included.
for _, clicked in ipairs { false, true } do
  local when = clicked and "one end slid, then the priority clicked" or "one end slid"
  local pair = Place(free[2])
  local default = M.View(pair[2]).UIWorkRadius

  Slide(pair[1], 20)
  if clicked then
    ClickPriority(pair[1])
  end

  local shown = Shown(pair)
  Expect(
    shown[1].UIWorkRadius == 20 and shown[2].UIWorkRadius == default,
    when
      .. ": the sites show the ranges "
      .. shown[1].UIWorkRadius
      .. " and "
      .. shown[2].UIWorkRadius
      .. ", want 20 and "
      .. default
  )

  local built = CompleteAll(pair)
  CompareEnds(when, shown, built)
  DoneAll(built)
end

-- Two placed from the first pair's copy, as Shift places them, and left as placed.
copy.is_copy = true

local pair, sibling = Place(free[2], copy), Place(free[1], copy)
shown = Shown(pair)
Expect(
  shown[2].UIWorkRadius == ranges[1] and shown[2].priority == copy.priority,
  "copied: the underground site does not show the copy"
)
Expect(State(pair[2], "Metals") == "disabled", "copied: the sites do not show the copy's Metals")

local built, other = CompleteAll(pair), CompleteAll(sibling)
CompareEnds("copied", shown, built)
Expect(
  built[1].shared_depot.resource_storage_states.Metals == "disabled",
  "copied: the pair's depot takes Metals"
)

built[1].shared_depot:SetAcceptResourceState("Metals", "to_surface")
Expect(
  other[1].shared_depot.resource_storage_states.Metals == "disabled",
  "copied: a state set on one elevator once built reaches the other of the same copy"
)
DoneAll(built)
DoneAll(other)

-- Listed ------------------------------------------------------------------------

for _, context in ipairs { "", "T" } do
  Panel.Under(context, function()
    local pair = Place(free[2])
    local shown = Panel.Capacities(M.View(pair[1]), Elevator)
    local window = Panel.Open(pair[1])
    local lines = Panel.StorageLines(window)
    window:delete()

    local built = CompleteAll(pair)
    local got = Panel.Capacities(built[1], Elevator)
    local panel = Panel.OpenInfopanel(built[1])
    local other = Panel.OtherLine(lines, Panel.StorageLines(panel))
    panel:delete()

    Expect(not other, 'under "' .. context .. '", the site shows ' .. tostring(other))

    Expect(
      shown == got,
      'under "' .. context .. '", the site lists ' .. shown .. "\n  its building " .. got
    )
    Expect(
      (got:find("Seeds") == nil) == (context == "T"),
      'under "' .. context .. '", the building lists ' .. got
    )
    DoneAll(built)
  end)
end

for _, city in ipairs { MainMap.City, UndergroundMap.City } do
  Panel.DropOrphans(city)
end

return (#failures == 0 and "PASS" or "FAIL")
  .. " elevator: both ends as their sites showed"
  .. (#failures > 0 and "\n" .. table.concat(failures, "\n") or "")
