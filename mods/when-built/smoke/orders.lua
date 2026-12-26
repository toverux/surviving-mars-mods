-- A Vehicle Bay's orders, run four times (tools/game.sh smoke). The techs that let a bay build its
-- orders stay researched after it, for the panels and sweep steps.
--   1  with none of them researched, a site shows no order. Then researches them, and places the
--      sites and a built bay.
--   2  compares the site's order buttons, Rover row and Construction section with the built bay's
--      own, with each tech alone and all of them, empty and with orders. Clicks as a player does:
--      one more, one less, five with Shift or the gamepad's X, one on each site with Ctrl or its Y,
--      a Rover through the picker. A copy of the site holds its orders. A Ctrl+click reaches the
--      underground's sites from the surface and back. A stored value a bay does not take reads as
--      unset. An order the colony cannot build is refused, and noted. Then completes the sites.
--   3  the bays hold the orders in the order they were clicked, and the Rover; a built bay's copy
--      and its rebuild hold none.
--   4  a site of the rebuild, completed, orders nothing.

local M, Panel = WhenBuilt, WhenBuiltPanel

local QUEUE, ROVER = "construction_queue", "rover_construction_class"
local TECHS = { "DronePrinting", "ThePositronicBrain", "RoverPrinting" }
local TRANSPORT = "RCTransportBuilding"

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

local function Place(x)
  return PlaceConstructionSite(UICity, "DroneFactory", point(x, 470000), 0)
end

-- Runs fn with the colony holding, of TECHS, those of the set alone.
local function WithTechs(techs, fn)
  local researched = UIColony.IsTechResearched

  UIColony.IsTechResearched = function(colony, tech)
    if table.find(TECHS, tech) then
      return techs[tech] or false
    end

    return researched(colony, tech)
  end

  local ok, err = pcall(fn)

  rawset(UIColony, "IsTechResearched", nil)
  Expect(ok, "with techs: " .. tostring(err))
end

-- An order queue as text, each order by its first letter.
local function Queue(obj)
  local text = ""

  local bay = IsKindOf(obj, "ConstructionSite") and M.View(obj) or obj
  for _, id in ipairs(bay[QUEUE]) do
    text = text .. id:sub(1, 1)
  end

  return text
end

local function ExpectQueue(what, obj, want)
  Expect(Queue(obj) == want, what .. ": the queue is " .. Queue(obj) .. ", want " .. want)
end

local state = rawget(_G, "WhenBuiltOrders")

if not state then
  local site = Place(150000)

  WithTechs({}, function()
    local window = Panel.Open(site)

    Expect(
      not Panel.Control(window, QUEUE) and not Panel.Control(window, ROVER),
      "with no tech researched, a site shows an order"
    )
    window:delete()
  end)

  for _, tech in ipairs(TECHS) do
    if not UIColony:IsTechResearched(tech) then
      UIColony:SetTechResearched(tech)
    end
  end

  rawset(_G, "WhenBuiltOrders", {
    run = 2,
    a = site,
    b = Place(210000),
    bay = Place(270000):Complete(true),
  })
  return Result("orders: placed")
end

---- What a panel shows of the orders -------------------------------------------

-- By their titles' ids, which are the game's.
local BUTTONS = { [8645] = "Drone", [6738] = "Android" }
local CONSTRUCTION, STATUS = 408, 410
local ROVER_HINT = 999012345007

-- The lines describing the order controls of window, a site's section or the built bay's panel. A
-- button's hint goes without its last line, which tells what a Ctrl+click reaches: the mod's own on
-- a site.
local function Read(window)
  local lines = {}

  local function Texts(win, getters)
    local texts = {}
    for _, getter in ipairs(getters) do
      texts[#texts + 1] = TTranslate(win[getter](win) or "", win.context)
    end

    return texts
  end

  local function AddSection(win)
    lines[#lines + 1] = table.concat({
      win.class,
      win.idIcon:GetImage(),
      tostring(win.idIcon:GetColumns()),
      table.concat(
        Texts(win, {
          "GetTitle",
          "GetRolloverTitle",
          "GetRolloverText",
          "GetRolloverHint",
          "GetRolloverHintGamepad",
        }),
        " | "
      ),
    }, " ")

    for _, text in ipairs(GetChildrenOfKind(win.idContent, "InfopanelText")) do
      local line = TTranslate(text:GetText() or "", text.context)

      if TGetID(text:GetText() or "") ~= STATUS and line ~= "" then
        lines[#lines + 1] = line
      end
    end
  end

  local function walk(win)
    local order = win.GetRolloverTitle and BUTTONS[TGetID(win:GetRolloverTitle() or "") or 0]

    if order and IsKindOf(win, "InfopanelButton") then
      local texts = Texts(win, { "GetRolloverText", "GetRolloverHint", "GetRolloverHintGamepad" })

      for i = 2, 3 do
        texts[i] = texts[i]:match("^(.*)<newline>")
      end
      lines[#lines + 1] = order .. " " .. win:GetIcon() .. " " .. table.concat(texts, " | ")
    elseif
      IsKindOf(win, "InfopanelActiveSection")
        and TGetID(win:GetRolloverHint() or "") == ROVER_HINT
      or IsKindOf(win, "InfopanelSection") and TGetID(win:GetTitle() or "") == CONSTRUCTION
    then
      AddSection(win)
    end
    for _, child in ipairs(win) do
      walk(child)
    end
  end
  walk(window)

  return lines
end

-- Compares what site and the built bay show, expecting count lines.
local function Compare(what, site, count)
  local window, panel = Panel.Open(site), Panel.OpenInfopanel(state.bay)
  local got, want = Read(window), Read(panel)

  window:delete()
  panel:delete()

  Expect(#want == count, what .. ": the bay's panel has " .. #want .. " lines, want " .. count)
  Expect(#got == #want, what .. ": " .. #got .. " lines, want " .. #want)
  for i = 1, Min(#got, #want) do
    if got[i] ~= want[i] then
      Expect(false, what .. ": " .. got[i] .. "\n  want " .. want[i])
      return -- One each: the bridge cuts a long reply.
    end
  end
end

-- Clicks the site's button of an order, how as Panel.Click takes it. Returns its hints.
local function Click(site, id, how)
  local window = Panel.Open(site)
  local button = Panel.Control(window, QUEUE, id)
  local hint = button and TTranslate(button:GetRolloverHint(), site) or ""
  local hint_gamepad = button and TTranslate(button:GetRolloverHintGamepad(), site) or ""

  Expect(button, "no " .. id .. " button")
  if button then
    Panel.Click(button, how)
  end
  window:delete()

  return hint, hint_gamepad
end

-- Picks a Rover, "" for None, on obj's picker.
local function Pick(obj, id)
  local list = XWindow:new({}, terminal.desktop)
  local item =
    table.find_value(obj:GetInfopanelSelectorItems({ object = obj, idx = 1 }, list), "name", id)

  Expect(item, "the picker offers no " .. (id == "" and "None" or id))
  if item then
    item.action({ object = obj, idx = 1 }, 1, true)
  end
  list:delete()
end

local runs = {}

runs[2] = function()
  local a, b, bay = state.a, state.b, state.bay

  Compare("empty", a, 8)
  local counts = { DronePrinting = 5, ThePositronicBrain = 4, RoverPrinting = 1 }
  for tech, count in sorted_pairs(counts) do
    WithTechs({ [tech] = true }, function()
      Compare("empty, " .. tech .. " alone", a, count)
    end)
  end

  -- The clicks.
  Click(a, "Drone")
  Click(a, "Android")
  ExpectQueue("a click on each", a, "DA")
  Click(a, "Drone", { shift = true })
  ExpectQueue("a Shift+click", a, "DADDDDD")
  Click(a, "Android", { button = "X" })
  ExpectQueue("the gamepad's X", a, "DADDDDDAAAAA")
  Click(a, "Drone", { right = true })
  ExpectQueue("a right click", a, "DADDDDAAAAA")
  Click(a, "Android", { right = true, shift = true })
  ExpectQueue("a Shift+right click", a, "DADDDD")
  Click(a, "Drone", { button = "RB" })
  ExpectQueue("the gamepad's RB", a, "DADDD")
  Click(b, "Drone")
  Click(a, "Drone", { right = true, ctrl = true })
  ExpectQueue("a Ctrl+right click", a, "DADD")
  ExpectQueue("a Ctrl+right click, on the other", b, "D")
  Click(b, "Drone", { right = true })
  Click(a, "Android", { right = true, shift = true })
  ExpectQueue("more canceled than ordered", a, "DDD")
  Click(a, "Drone", { right = true, shift = true })
  ExpectQueue("every order canceled", a, "")
  Expect(M.Get(a, QUEUE) == nil, "an empty queue stays stored")
  ExpectQueue("the clicks on one site, on the other", b, "")

  Click(b, "Android")

  local hint, hint_gamepad = Click(a, "Drone", { ctrl = true })

  ExpectQueue("a Ctrl+click, on the clicked site", a, "D")
  ExpectQueue("a Ctrl+click, on the other", b, "AD")
  Click(a, "Android", { button = "Y" })
  ExpectQueue("the gamepad's Y, on the clicked site", a, "DA")
  ExpectQueue("the gamepad's Y, on the other", b, "ADA")
  Click(a, "Android", { ctrl = true, shift = true })
  ExpectQueue("a Ctrl+Shift+click", b, "ADAA")
  ExpectQueue("a Ctrl+click, on the built bay", bay, "")

  for _, text in ipairs { hint, hint_gamepad } do
    Expect(
      text:find("Queue one on each Vehicle Bay site$")
        and not text:find("one in each", 1, true)
        and select(2, text:gsub("<newline>", "")) == 3,
      "an order's hint is " .. text
    )
  end

  -- The Rover.
  Pick(a, TRANSPORT)
  Expect(M.View(a)[ROVER] == TRANSPORT, "the Rover picked is " .. tostring(M.View(a)[ROVER]))
  Expect(M.Get(b, ROVER) == nil, "a Rover picked on one site reached the other")
  Pick(a, "")
  Expect(M.Get(a, ROVER) == nil, "None picked leaves " .. tostring(M.Get(a, ROVER)))
  Pick(a, TRANSPORT)

  -- The same on the built bay: a line more for the Rover's Required.
  bay:ConstructDrone(1)
  bay:ConstructAndroid(2)
  bay:SetRoverConstruction(TRANSPORT)
  Compare("with orders", a, 9)
  bay:ConstructDrone(-1)
  bay:ConstructAndroid(-2)
  bay:SetRoverConstruction(false)

  -- A copy of the site, whose orders are its own from then on.
  local copy = PlaceConstructionSite(
    UICity,
    "DroneFactory",
    point(330000, 470000),
    0,
    { copy_params = table.set_defaults({ is_copy = true }, a:GetCopyParams()) }
  )
  ExpectQueue("a copy of the site", copy, "DAA")
  Expect(M.View(copy)[ROVER] == TRANSPORT, "a copy of the site lost its Rover")
  Click(copy, "Drone")
  ExpectQueue("a click on the copy, on its source", a, "DAA")

  -- Values a bay does not take.
  for _, bad in ipairs { "Drone", 5, true, { "WhenBuiltGone" }, { 5 } } do
    local params = Panel.Params(copy)

    params[QUEUE], params[ROVER] = bad, bad
    Expect(
      Queue(copy) == "" and not M.View(copy)[ROVER],
      "a stored " .. ValueToLuaCode(bad) .. " does not read as unset"
    )
  end
  DoneObject(copy)

  -- Both maps: the fixture has no underground, and a stand-in takes its place.
  local label = "DroneFactory" .. g_ConstructionSiteLabelSuffix
  local setting, underground = M.SETTINGS_BY_KEY[QUEUE], UndergroundMap
  local there = {}
  local city = { labels = { [label] = { there } } }

  UndergroundMap = { City = city }

  local ok, sites, back = pcall(function()
    return M.LabelSites(a, setting.broadcast), M.LabelSites({ city = city }, setting.broadcast)
  end)

  UndergroundMap = underground

  Expect(ok, "both maps: " .. tostring(sites))

  local reached = { surface = ok and sites or {}, underground = ok and back or {} }
  for name, list in sorted_pairs(reached) do
    Expect(
      table.find(list, there) and table.find(list, a) and table.find(list, b),
      "a Ctrl+click on the " .. name .. " does not reach both maps' sites"
    )
  end

  -- The colony cannot build a Drone: the bay refuses it, and takes the rest.
  WithTechs({ ThePositronicBrain = true }, function()
    local note = M.PlaceOrders(bay, { "Drone", "Android", "Drone" })

    Expect(note == "refused 2", "two orders refused are noted " .. tostring(note))
    ExpectQueue("two orders refused", bay, "A")
  end)
  bay:ConstructAndroid(-1)

  state.a, state.b = a:Complete(true), b:Complete(true)
end

local function NoOrders(what, params)
  Expect(
    type(params) == "table" and params[QUEUE] == nil and params[ROVER] == nil,
    what .. " of a built bay holds its orders"
  )
end

runs[3] = function()
  local a, b = state.a, state.b

  ExpectQueue("the first bay", a, "DAA")
  ExpectQueue("the second bay", b, "ADAA")
  Expect(
    a.drones_in_construction == 1 and a.androids_in_construction == 2,
    "the first bay counts "
      .. a.drones_in_construction
      .. " Drones and "
      .. a.androids_in_construction
      .. " Biorobots"
  )
  Expect(
    a.drone_construction_request:GetTargetAmount() == a:GetConstructResourceTotal()
      or a.drone_construction_request:GetActualAmount() == a:GetConstructResourceTotal(),
    "the first bay does not ask for what its orders cost"
  )
  Expect(a[ROVER] == TRANSPORT, "the first bay's Rover is " .. tostring(a[ROVER]))
  Expect(not b[ROVER], "the second bay constructs a " .. tostring(b[ROVER]))

  NoOrders("the copy", a:GetCopyParams())
  a:Destroy()
  NoOrders("the rebuild", a.orig_state and a.orig_state[3])

  local site = a:Rebuild()

  Expect(IsKindOf(site, "ConstructionSite"), "the bay's ruin gives no site")
  state.a = IsValid(site) and site:Complete(true) or a
end

runs[4] = function()
  ExpectQueue("the rebuilt bay", state.a, "")
  Expect(not state.a[ROVER], "the rebuilt bay constructs a Rover")

  for _, obj in ipairs { state.a, state.b, state.bay } do
    DoneObject(obj)
  end
end

local run = state.run
local ok, err = pcall(runs[run])

Expect(ok, "run " .. run .. ": " .. tostring(err))

if run == 4 then
  rawset(_G, "WhenBuiltOrders", nil)
else
  state.run = run + 1
end

return Result("orders " .. run)
