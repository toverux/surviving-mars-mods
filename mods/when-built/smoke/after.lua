-- Build After (BuildAfter.lua), run three times by tools/game.sh smoke: phase 1 places the sites
-- that must have run their GameInit (one joins its building's label there, and has its model),
-- phase 2 acts, phase 3 reads the arrows, a selection being announced on the next tick.
--   pick     the row's click runs the game's link mode, the row saying what to do and its button
--            hidden: a finished building and the site itself are refused with their texts, another
--            site is taken with its name. A pick turns the site off, names the other on the row,
--            whose button selects it, and ends the mode, as does a second click, or a right one,
--            which change nothing.
--   loop     a site waiting for this one, through a third, is refused.
--   done     the other site completed, the site is on and waits no more, off by hand before or not.
--   canceled a site canceled leaves those waiting on it what it waited for, then lets them build.
--   by hand  the site turned on by its button waits no more, and stays off once turned off again.
--            The row's right click, and the gamepad's X, turn it on.
--   group    a group waits as one, an elevator's two ends, and is waited for whole, named by the
--            end on the site's own map, built as it waits for a third site too.
--   line     a line of cables is waited for whole, and a passage, hovered as the building it makes.
--   project  a landscaping project waits, and is waited for.
--   all      Ctrl+click, and the gamepad's Y, say so on the row and at the cursor, and the pick
--            reaches every site of the building but the one picked and those it waits for. So does
--            a pick for the site alone, Ctrl+clicked, and only that one's hint offers it. A
--            Ctrl+right click turns on those waiting alone, not one turned off by hand.
--   copy     the sites placed from a copy of a waiting one wait too, an elevator's as well, until
--            the other is gone, and nothing of it is left in their settings. One joining the group
--            it would wait for does not wait.
--   default  the building's default holds nothing of it.
--   stuck    a waiting site counts no wait for a delivery.
--   nanites  Construction Nanites leave a waiting site, and build it once it is on, and Landscaping
--            Nanites a waiting project.
--   load     read from a save: a site whose other is gone is on, one turned on without the mod is
--            forgotten, one still waiting is on once the other completes.
--   arrows   selecting a site draws the arrow over each it waits for, out of the clip plane a site
--            hides it by, and over its model.

local M, Panel = WhenBuilt, WhenBuiltPanel
local FACTORY, PLANT = "MachinePartsFactory", "PolymerPlant"

local failures = {}
local function Expect(ok, text)
  if not ok then
    failures[#failures + 1] = text
  end
end

local function Is(value, want, text)
  Expect(value == want, text .. ": " .. tostring(value) .. ", want " .. tostring(want))
end

local state = rawget(_G, "WhenBuiltAfterSmoke")

if state and state.acted then
  rawset(_G, "WhenBuiltAfterSmoke", nil)

  -- arrows
  for i = 2, 3 do
    local site = state.chain[i]
    local arrow = SelectionArrowsOwners[site]

    Expect(arrow, "arrows: none over the site " .. i .. " of the chain")
    if arrow then
      Expect(arrow:GetClipPlane() ~= 0, "arrows: site " .. i .. " hides its arrow")
      Expect(arrow:GetAttachOffset():z() > 0, "arrows: the arrow stands in the model of site " .. i)
    end
  end
  Is(SelectionArrowsOwners[state.chain[1]] and true, nil, "arrows: over the site itself")

  SelectObj()
  DoneObjects(state.chain)

  return (#failures == 0 and "PASS" or "FAIL")
    .. " build after"
    .. (#failures > 0 and "\n" .. table.concat(failures, "\n") or "")
end

local placed = {}
local column = 0

-- Ground of its own for the next site.
local function Ground()
  column = column + 1

  return point(200000 + column % 8 * 40000, 360000 + column // 8 * 35000)
end

local function Place(id, params)
  local site = PlaceConstructionSite(UICity, id, Ground(), 0, params)
  placed[#placed + 1] = site

  return site
end

local function Clear()
  SelectObj()
  for _, obj in ipairs(placed) do
    if IsValid(obj) then
      DoneObject(obj)
    end
  end
  placed, column = {}, 24
end

local function Open(site)
  local window = Panel.Open(site)

  return Panel.BuildAfterRow(window), window
end

-- Clicks the row of the site's panel, how as Panel.Click takes it.
local function Click(site, how)
  local row, window = Open(site)

  Expect(row, "the site has no row")
  if row then
    Panel.Click(row, how)
  end
  window:delete()
end

local function Hover(target)
  local dlg = GetInGameInterfaceModeDlg()
  dlg:UpdateInteractionObj(target, target:GetPos())

  return dlg.interaction_obj == target, Panel.Plain(dlg.interaction_hint or "")
end

-- Picks target for the site as a player does, how the click on the row.
local function Pick(site, target, how)
  SelectObj(site)
  Click(site, how)
  Hover(target)
  GetInGameInterfaceModeDlg():InteractWithPos(target:GetPos())
end

local function Leader(site)
  return site:GetConstructionGroupLeader()
end

-- Expects the site off and waiting for target, or on and waiting for none.
local function Waits(site, target, text)
  Is(Leader(site).ui_working, not target, text .. ", on")
  Is(Leader(site).WhenBuiltAfter, target and Leader(target).handle or nil, text .. ", waits for")
end

local function Name(site)
  return TTranslate(site:GetDisplayName(), site)
end

if not state then
  state = { chain = { Place(FACTORY), Place(PLANT), Place("StirlingGenerator") }, all = {} }
  for i = 1, 2 do
    column = 8 * i
    state.all[i] = {
      Place("FusionReactor"),
      Place("FusionReactor"),
      Place("FusionReactor"),
      Place("FusionReactor"),
      Place(PLANT),
      Place(PLANT),
    }
  end
  rawset(_G, "WhenBuiltAfterSmoke", state)

  return "build after: placed"
end
state.acted = true
column = 24

local cases = {}

function cases.pick()
  local site, other = Place(FACTORY), Place(PLANT)
  local built = UICity.labels.Dome[1]

  SelectObj(site)
  local row, window = Open(site)
  local pill = GetFirstChildOfKind(row, "XTextButton", true)

  Is(Panel.Plain(row:GetTitle()), "Build After Another Site", "pick: the row reads")
  Is(pill.parent:GetVisible(), false, "pick: with no site, the button shows")

  Panel.Click(row)
  row:OnContextUpdate(site)
  local dlg = GetInGameInterfaceModeDlg()
  Expect(M.IsPick(dlg.interaction_mode) and dlg.unit == site, "pick: the link mode does not run")
  Is(Panel.Plain(row:GetTitle()), "Select a Construction Site", "pick: in the mode, the row reads")
  Is(rawget(site, "interaction_mode"), nil, "pick: the mode the site keeps")

  for _, case in ipairs {
    { built, false, "Already built" },
    { site, false, "A site cannot wait for itself" },
    { other, true, "Build after " .. Name(other) },
  } do
    local taken, hint = Hover(case[1])
    Is(taken, case[2], "pick: takes " .. case[1].class)
    Is(hint, case[3], "pick: the cursor over " .. case[1].class)
  end

  dlg:InteractWithPos(other:GetPos())
  row:OnContextUpdate(site)
  Waits(site, other, "pick: the site")
  Expect(not dlg.interaction_mode, "pick: the mode still runs")
  Is(Panel.Plain(row:GetTitle()), "Build After", "pick: named, the row reads")
  Is(pill.parent:GetVisible(), true, "pick: the button shows")
  Is(Panel.Plain(pill:GetText()), Name(other), "pick: the button reads")
  Expect(
    Panel.Plain(row:GetRolloverText(), site):find("Waiting for:" .. Name(other), 1, true),
    "pick: the rollover reads " .. Panel.Plain(row:GetRolloverText(), site)
  )

  Panel.Click(row)
  row:OnContextUpdate(site)
  Is(pill.parent:GetVisible(), false, "pick: picking again, the button shows")
  Panel.Click(row)
  Expect(not dlg.interaction_mode, "pick: a second click does not end the mode")
  Waits(site, other, "pick: canceled, the site")
  Panel.Click(row)
  Panel.Click(row, { right = true })
  Expect(not dlg.interaction_mode, "pick: a right click does not end the mode")
  Waits(site, other, "pick: canceled by a right click, the site")

  window:delete()
end

function cases.loop()
  local a, b, c = Place(FACTORY), Place(PLANT), Place("DroneHub")
  Pick(a, b)
  Pick(b, c)

  SelectObj(c)
  Click(c)
  local taken, hint = Hover(a)
  Is(taken, false, "loop: takes a site waiting for it")
  Is(hint, "These sites would wait for each other", "loop: the cursor")
  Click(c)
  Waits(c, nil, "loop: the site")
end

function cases.done()
  local on, off, other = Place(FACTORY), Place(FACTORY), Place(PLANT)
  off:SetUIWorking(false)
  Pick(on, other)
  Pick(off, other)

  placed[#placed + 1] = other:Complete(true)
  Waits(on, nil, "done: the site")
  Is(on.working, true, "done: the site works")
  Waits(off, nil, "done: the site off before")
end

function cases.canceled()
  local a, b, c = Place(FACTORY), Place(PLANT), Place("DroneHub")
  Pick(a, b)
  Pick(b, c)

  b:Cancel()
  Waits(a, c, "canceled: the site")
  c:Cancel()
  Waits(a, nil, "canceled: the last one gone, the site")
end

function cases.hand()
  local site, other = Place(FACTORY), Place(PLANT)
  Pick(site, other)
  site:ToggleWorking()
  Waits(site, nil, "by hand: the site")
  site:ToggleWorking()
  Is(M.IsDeferred(site), false, "by hand: off again, it waits")
  placed[#placed + 1] = other:Complete(true)
  Is(site.ui_working, false, "by hand: off again, turned on")
  site:SetUIWorking(true)

  local another = Place(PLANT)
  for _, how in ipairs { { right = true }, { button = "X" } } do
    Pick(site, another)
    Waits(site, another, "clear: the site")
    Click(site, how)
    Waits(site, nil, "cleared: the site")
  end
end

local function Lift(params)
  local site = Elevator:PlaceConstructionSite(UICity, "Elevator", Ground(), 0, params or {})
  table.iappend(placed, site.construction_group)

  return site
end

function cases.group()
  local site, lift, other = Place(FACTORY), Lift(), Place(PLANT)
  local ends = table.ifilter(lift.construction_group, function(member)
    return not IsKindOf(member, "ConstructionGroupLeader")
  end)

  Pick(ends[1], other)
  for i, member in ipairs(ends) do
    Waits(member, other, "group: end " .. i)
    Is(member.ui_working, false, "group: end " .. i .. ", on")
  end

  placed[#placed + 1] = other:Complete(true)
  Waits(ends[1], nil, "group: once done, the first end")
  Is(ends[2].ui_working, true, "group: once done, the other end, on")

  Pick(ends[1], Place(PLANT))
  Pick(site, ends[1])
  Waits(site, lift, "group: the site after an elevator")

  local row, window = Open(site)
  Is(GetFirstChildOfKind(row, "XTextButton", true).context, ends[1], "group: the button's")
  window:delete()
  -- The elevator built goes too: it would keep its passage from the steps after this one.
  local spots = table.map(ends, function(member)
    return { map = member:GetMap(), pos = member:GetPos() }
  end)
  Leader(lift):Complete(true)
  Waits(site, nil, "group: the site once the elevator is built")
  for _, spot in ipairs(spots) do
    placed[#placed + 1] = spot.map:MapFindNearest(spot.pos, "map", "ElevatorBase")
  end
end

function cases.line()
  local site = Place(FACTORY)
  local q, r = Panel.PlaceLine(PlaceCableLine, { x = 120000, y = 290000 }, true)
  local piece = q and HexGetCable(GetObjectHexGrid(UICity), q, r)

  Expect(piece, "line: no ground takes the line")
  if not piece then
    return
  end

  Pick(site, piece)
  Waits(site, piece, "line: the site")
  Leader(piece):Complete(true)
  Waits(site, nil, "line: the site once the line is built")
  for step = 0, 2 do
    placed[#placed + 1] = HexGetCable(GetObjectHexGrid(UICity), q + step, r)
  end

  q, r = Panel.PlaceLine(function(city, q, r, dir, steps, test, unbuilt)
    return PlacePassageLine(city, q, r, dir, steps, test, unbuilt, nil, nil, nil, nil, nil, {}, {})
  end, { x = 120000, y = 290000 }, true)
  local span = q and HexGridGetObject(GetObjectHexGrid(UICity), q, r, "PassageConstructionSite")

  Expect(span, "line: no ground takes the passage")
  if not span then
    return
  end

  Pick(site, SelectionPropagate(span))
  Waits(site, span, "line: the site after a passage")
  span:Cancel()
  Waits(site, nil, "line: the site once the passage is canceled")
end

function cases.project()
  local site, other = Place(FACTORY), Place(PLANT)
  local project = Panel.MarkProject("LandscapeTerrace", nil, {})

  Expect(project, "project: no ground takes it")
  if not project then
    return
  end

  Pick(project, other)
  Waits(project, other, "project: it")
  placed[#placed + 1] = other:Complete(true)
  Waits(project, nil, "project: once done, it")
  Pick(site, project)
  Waits(site, project, "project: the site after it")
  project:Complete(true)
  Waits(site, nil, "project: the site once it is done")
end

function cases.all()
  for i, how in ipairs { { ctrl = true }, { button = "Y" } } do
    local a, b, c, off, plant, other = table.unpack(state.all[i])
    local name = Name(a)

    Pick(plant, c)
    SelectObj(a)
    local row, window = Open(a)
    local function Offers()
      row:OnContextUpdate(a)
      return Panel.Plain(row:GetRolloverHint(), a):find("Set for all", 1, true) ~= nil
    end

    Panel.Click(row)
    Is(Offers(), true, "all: picking for the site alone, the hint offers all")
    Panel.Click(row, how)
    Is(Offers(), false, "all: picking for all, the hint offers all")
    Is(
      Panel.Plain(row:GetTitle()),
      "Select a Site for All " .. TTranslate(BuildingTemplates.FusionReactor.display_name_pl),
      "all: the row reads"
    )
    window:delete()

    local _, hint = Hover(plant)
    Is(hint, "Build all " .. name .. " sites after " .. Name(plant), "all: the cursor")
    GetInGameInterfaceModeDlg():InteractWithPos(plant:GetPos())
    Waits(a, plant, "all: the site clicked")
    Waits(b, plant, "all: another")
    Waits(c, nil, "all: the one it waits for")
    Waits(other, nil, "all: another building's")

    off:SetUIWorking(true)
    off:SetUIWorking(false)
    if how.ctrl then
      Click(a, { ctrl = true, right = true })
      Waits(a, nil, "all: cleared, the site")
      Waits(b, nil, "all: cleared, another")
      Is(off.ui_working, false, "all: cleared, one turned off by hand is on")
    end
    DoneObjects(state.all[i])
  end
end

function cases.copy()
  local site, other = Place(FACTORY), Place(PLANT)
  Pick(site, other)

  local function Copy(from)
    local params = from:GetCopyParams()
    params.is_copy = true
    return params
  end

  local params = Copy(site)
  local copies =
    { Place(FACTORY, { copy_params = params }), Place(FACTORY, { copy_params = params }) }
  for i, copy in ipairs(copies) do
    Waits(copy, other, "copy: " .. i)
    Is((copy.copy_params or empty_table).WhenBuiltAfter, nil, "copy: its settings hold")
  end

  local joined = Place(FACTORY)
  M.DeferCopy(joined, joined.handle)
  Waits(joined, nil, "copy: in the group it would wait for")

  local lift = Lift()
  Pick(lift, other)
  Waits(Lift { copy_params = Copy(lift) }, other, "copy: an elevator")

  placed[#placed + 1] = other:Complete(true)
  for i, copy in ipairs(copies) do
    Waits(copy, nil, "copy: once done, " .. i)
  end
  Waits(Place(FACTORY, { copy_params = params }), nil, "copy: placed once done")
end

function cases.default()
  local site, other = Place(FACTORY), Place(PLANT)
  Pick(site, other)

  local window = Panel.Open(site)
  Panel.Click(Panel.DefaultButton(window))
  window:delete()
  Waits(Place(FACTORY), nil, "default: a new site")
  UIColony.WhenBuiltDefaults[FACTORY] = nil
end

function cases.stuck()
  local site, other = Place(FACTORY), Place(PLANT)
  Pick(site, other)
  M.CheckSites()
  Is((site.WhenBuiltWait or empty_table).since, nil, "stuck: a waiting site's wait")
end

function cases.nanites()
  local site, other = Place(FACTORY), Place(PLANT)
  Pick(site, other)
  site:GatherConstructionResources()
  site.construct_request:SetAmount(500000)
  site.construction_started = true

  local researched = g_ConstructionNanitesResearched
  g_ConstructionNanitesResearched = true
  local ok, err = pcall(function()
    -- The nanites work once the site's last turn is an hour old.
    site.auto_construct_ts = GameTime() - const.HourDuration
    site:BuildingUpdate(0, 1, 1)
    Is(site.construct_request:GetActualAmount(), 500000, "nanites: waiting, its work left")
    site:SetUIWorking(true)
    site:BuildingUpdate(0, 1, 1)
    Expect(site.construct_request:GetActualAmount() < 500000, "nanites: on, they do nothing")
  end)
  g_ConstructionNanitesResearched = researched
  Expect(ok, "nanites: " .. tostring(err))

  local project = Panel.MarkProject("LandscapeTerrace", nil, {})
  Pick(project, other)
  UIColony.IsTechResearched = function(colony, id)
    return id == "LandscapingNanites" or Colony.IsTechResearched(colony, id)
  end
  ok, err = pcall(function()
    local function Turn()
      project.auto_construct_ts_ls = GameTime() - const.HourDuration
      project:BuildingUpdate(0, 1, 1)
      return project.state
    end

    Is(Turn(), "init", "nanites: a waiting project")
    project:SetUIWorking(true)
    Expect(Turn() ~= "init", "nanites: on, they leave the project")
  end)
  UIColony.IsTechResearched = nil
  project:Cancel()
  Expect(ok, "nanites: a project: " .. tostring(err))
end

function cases.load()
  local gone, on, waiting, other = Place(FACTORY), Place(FACTORY), Place(FACTORY), Place(PLANT)
  gone:SetUIWorking(false)
  gone.WhenBuiltAfter = 1
  on.WhenBuiltAfter = other.handle
  waiting:SetUIWorking(false)
  waiting.WhenBuiltAfter = other.handle

  M.ReadDeferred()
  Waits(gone, nil, "load: its other gone, the site")
  Waits(on, nil, "load: turned on without the mod, the site")
  Waits(waiting, other, "load: the site still waiting")
  placed[#placed + 1] = other:Complete(true)
  Waits(waiting, nil, "load: once done, the site")
end

for name, case in sorted_pairs(cases) do
  local ok, err = pcall(case)
  Expect(ok, name .. ": error: " .. tostring(err))
  Clear()
end

-- arrows, read on the next tick.
Pick(state.chain[1], state.chain[2])
Pick(state.chain[2], state.chain[3])

local row, window = Open(state.chain[1])
GetFirstChildOfKind(row, "XTextButton", true):Press()
Is(SelectedObj, state.chain[2], "the row's button selects")
window:delete()
SelectObj(state.chain[1])

return #failures == 0 and "build after: acted"
  or "FAIL build after\n" .. table.concat(failures, "\n")
