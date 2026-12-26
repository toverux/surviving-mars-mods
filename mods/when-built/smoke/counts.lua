-- The Shuttles a Shuttle Hub's site orders and the Trains a Station's does, run four times
-- (tools/game.sh smoke), a case per kind of building, the DLC's stations included.
--   1  places the sites, two of each kind, and a built building of each.
--   2  compares the site's order button and its section with the built building's own, with nothing
--      ordered and with orders: all but the Station's right click and what selects a Train, and the
--      progress bars. Clicks as a player does: one more, one less, five on a hub with Ctrl or the
--      gamepad's X, none reaching another site. A hub's orders stop at its maximum less the
--      Shuttles it starts with, a bonus to that maximum included, and its button says so. A copy of
--      the site holds its orders, a stored value of another shape reads as none, and a building
--      whose panel has no section of its own offers none. Then completes the sites.
--   3  the buildings hold the orders, and ask for what they cost; a hub completed under the bonus,
--      its site storing more than even that maximum takes, holds those that fit, with a log line
--      saying so. A built one's copy and its rebuild hold none.
--   4  a site of the rebuild, completed, orders nothing.

local M, Panel = WhenBuilt, WhenBuiltPanel

local SHUTTLES, TRAINS = "queued_shuttles_for_construction", "trains_in_construction"

-- What a kind of building orders:
--   key       the setting.
--   order     the building's method ordering it.
--   button    the title's id of its button, and section, that of its section.
--   five      whether its button orders five.
--   shown     whether its section shows with nothing ordered.
--   request   request(bld), what it asks of the first resource its orders cost, and cost, what
--             each one does.
local HUB = {
  key = SHUTTLES,
  order = "QueueConstructShuttle",
  button = 821612835210,
  section = 726161435938,
  five = true,
  request = function(bld)
    return bld.shuttle_construction_resource_requests.Polymers
  end,
  cost = 5000,
}
local STATION = {
  key = TRAINS,
  order = "ConstructTrain",
  button = 14474,
  section = 14557,
  shown = true,
  request = function(bld)
    return bld.train_construction_request_metal
  end,
  cost = g_Consts.TrainMetalCost,
}

local CASES = {
  { id = "ShuttleHub", kind = HUB },
  { id = "JumperShuttleHub", kind = HUB },
  { id = "StationSmall", kind = STATION },
  { id = "StationBig", kind = STATION },
  { id = "FreightStation", kind = STATION },
  { id = "PassengerStation", kind = STATION },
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

local function Place(case, x, y, params)
  if case.id ~= "FreightStation" then
    return PlaceConstructionSite(UICity, case.id, point(x, y), 0, params)
  end

  return FreightStation:PlaceConstructionSite(
    UICity,
    case.id,
    point(HexToWorld(WorldToHex(point(x, y)))),
    0,
    params or {}
  )
end

-- Completes a site. A freight line's group builds one station.
local function Build(site)
  local leader = site.merge_leader
  if not leader then
    return site:Complete(true)
  end

  leader:Complete(true)
  return leader.merge_parent
end

local function Orders(obj, key)
  return (IsKindOf(obj, "ConstructionSite") and M.View(obj) or obj)[key]
end

local state = rawget(_G, "WhenBuiltCounts")

if not state then
  state = { run = 2 }

  for i, case in ipairs(CASES) do
    if BuildingTemplates[case.id] then
      local y = 200000 + 60000 * i

      state[case.id] = {
        a = Place(case, 120000, y),
        b = Place(case, 200000, y),
        built = Build(Place(case, 280000, y)),
      }
    end
  end

  rawset(_G, "WhenBuiltCounts", state)
  return Result("counts: placed")
end

---- What a panel shows of the orders -------------------------------------------

local function Texts(win, getters)
  local texts = {}
  for _, getter in ipairs(getters) do
    texts[#texts + 1] = TTranslate(win[getter] and win[getter](win) or "", win.context)
  end

  return table.concat(texts, " | ")
end

-- The lines describing the order button and the section of window, a site's section or the built
-- building's panel. The hints of a Station's button are the site's own, and those of its section
-- select a Train.
local function Read(window, kind)
  local lines = {}

  local function walk(win)
    if IsKindOf(win, "InfopanelButton") and TGetID(win:GetRolloverTitle() or "") == kind.button then
      local hints = kind == HUB and { "GetRolloverHint", "GetRolloverHintGamepad" } or {}

      lines[#lines + 1] = "button "
        .. win:GetIcon()
        .. " "
        .. Texts(win, { "GetRolloverText", table.unpack(hints) })
    elseif
      IsKindOf(win, "InfopanelSection")
      and TGetID(win:GetTitle() or "") == kind.section
      and win:GetVisible()
    then
      lines[#lines + 1] = "section "
        .. win.idIcon:GetImage()
        .. " "
        .. tostring(win.TitleHAlign)
        .. " "
        .. Texts(win, { "GetTitle", "GetTitleRight", "GetRolloverTitle", "GetRolloverText" })

      for _, text in ipairs(GetChildrenOfKind(win.idContent, "InfopanelText")) do
        if text:GetVisible() and text.parent:GetVisible() then
          lines[#lines + 1] = TTranslate(text:GetText() or "", text.context)
        end
      end
    end

    for _, child in ipairs(win) do
      walk(child)
    end
  end
  walk(window)

  return lines
end

-- Compares what site and the built building show, expecting count lines.
local function Compare(what, site, built, kind, count)
  local window, panel = Panel.Open(site), Panel.OpenInfopanel(built)

  -- A Station's lines, which the game's panel fills in on a later frame.
  for _, content in ipairs(GetChildrenOfKind(panel, "XContentTemplate")) do
    if content.context == built then
      content:RespawnContent()
    end
  end

  local got, want = Read(window, kind), Read(panel, kind)

  window:delete()
  panel:delete()

  Expect(#want == count, what .. ": the panel has " .. #want .. " lines, want " .. count)

  local other = Panel.OtherText(got, want)
  Expect(not other, what .. " " .. tostring(other))
end

-- Clicks the site's order button, how as Panel.Click takes it. Returns its text and its hints.
local function Click(site, key, how)
  local window = Panel.Open(site)
  local button = Panel.Control(window, key)
  local texts = {}

  Expect(button, site.building_class .. ": no order button")
  if button then
    for i, getter in ipairs { "GetRolloverText", "GetRolloverHint", "GetRolloverHintGamepad" } do
      texts[i] = TTranslate(button[getter](button), site)
    end
    Panel.Click(button, how)
  end
  window:delete()

  return table.unpack(texts)
end

-- Raises by 6, or no longer, the maximum of the class's hubs, as the game's tech does.
local function SetBonus(class, on)
  UIColony:SetLabelModifier(class, "WhenBuiltCounts", on and {
    prop = "max_shuttles",
    amount = 6,
    percent = 0,
    id = "WhenBuiltCounts",
  } or nil)
end

local runs = {}

local function RunCase(case, sites)
  local id, kind, a, b, built = case.id, case.kind, sites.a, sites.b, sites.built
  local key = kind.key

  local function Press(what, how, want)
    Click(a, key, how)
    Expect(
      Orders(a, key) == want,
      id .. ": " .. what .. " leaves " .. Orders(a, key) .. ", want " .. want
    )
    Expect(Orders(b, key) == 0, id .. ": " .. what .. " reached the other site")
  end

  -- Nothing ordered: the button, and a Station's section title.
  Compare(id .. ", empty", a, built, kind, kind.shown and 2 or 1)

  Press("a right click on none", { right = true }, 0)
  Press("a click", nil, 1)
  Press("the gamepad's A", { button = "A" }, 2)
  Press("a right click", { right = true }, 1)
  Press("the gamepad's Y", { button = "Y" }, 0)
  Expect(M.Get(a, key) == nil, id .. ": no order stays stored")

  if kind.five then
    -- Six at most, three of them there from the start.
    Expect(M.ShuttleRoom(M.View(a)) == 3, id .. ": room for " .. M.ShuttleRoom(M.View(a)))
    Press("a Ctrl+click", { ctrl = true }, 3)

    local text = Click(a, key)
    Expect(
      text == TTranslate(T(174054841334), a),
      id .. ": the button does not say that no more can be constructed: " .. text
    )
    Expect(Orders(a, key) == 3, id .. ": a click passed the maximum")

    local class = M.View(a).class
    SetBonus(class, true)
    local ok, err = pcall(function()
      Press("the gamepad's X, under a bonus", { button = "X" }, 8)
      Press("a Ctrl+click, under a bonus", { ctrl = true }, 9)
      Press("a Ctrl+right click", { ctrl = true, right = true }, 4)
    end)
    SetBonus(class, false)
    Expect(ok, id .. ": " .. tostring(err))

    -- The bonus gone, a click brings the orders back to what fits.
    Press("a right click past the maximum", { right = true }, 3)
    Press("a right click", { right = true }, 2)
  else
    Press("a Ctrl+click", { ctrl = true }, 1)
    Press("a Ctrl+right click", { ctrl = true, right = true }, 0)
    Press("the gamepad's X", { button = "X" }, 0)
    Press("a Shift+click", { shift = true }, 1)

    local _, hint, gamepad = Click(a, key)
    for _, text in ipairs { hint, gamepad } do
      Expect(
        text:find("Construct Train", 1, true)
          and text:find("Cancel construction$")
          and not text:find("Decommission", 1, true),
        id .. ": the button's hint is " .. text
      )
    end
    Expect(Orders(a, key) == 2, id .. ": two clicks order " .. Orders(a, key))
  end

  -- With two ordered: the button, the section, and its lines.
  built[kind.order](built, 2)
  Compare(id .. ", with orders", a, built, kind, kind.shown and 4 or 3)
  built[kind.order](built, -2)

  -- Values a building does not take.
  local stored = M.Get(a, key)
  for _, bad in ipairs { "2", true, -1, 1.5, { 2 } } do
    Panel.Params(a)[key] = bad
    Expect(Orders(a, key) == 0, id .. ": a stored " .. ValueToLuaCode(bad) .. " is read")
  end
  Panel.Params(a)[key] = stored
end

runs[2] = function()
  for _, case in ipairs(CASES) do
    if state[case.id] then
      RunCase(case, state[case.id])
    end
  end

  -- A copy of a site, whose orders are its own from then on.
  local source = state.ShuttleHub.a
  local copy = Place(
    CASES[1],
    420000,
    260000,
    { copy_params = table.set_defaults({ is_copy = true }, source:GetCopyParams()) }
  )
  Expect(Orders(copy, SHUTTLES) == 2, "a copy of the site orders " .. Orders(copy, SHUTTLES))
  Click(copy, SHUTTLES)
  Expect(Orders(source, SHUTTLES) == 2, "a click on the copy reached its source")
  DoneObject(copy)

  -- A building whose panel has no section of its own, as a mod's can be.
  local site, panel = state.StationSmall.b, XDefs.customStation
  XDefs.customStation = nil
  local ok, window = pcall(Panel.Open, site)
  XDefs.customStation = panel
  Expect(ok and not Panel.Control(window, TRAINS), "a panel with no train button gives orders")
  if ok then
    window:delete()
  end

  -- More than the hub takes once built, under a bonus which run 3 ends. A maximum dropped since the
  -- order comes to the same: QueueConstructShuttle caps it on the built hub, whatever the site had.
  SetBonus("ShuttleHub", true)
  Panel.Params(state.ShuttleHub.b)[SHUTTLES] = 12
  state.logged = #ModMessageLog

  for _, case in ipairs(CASES) do
    local sites = state[case.id]
    if sites then
      sites.a, sites.b = Build(sites.a), Build(sites.b)
    end
  end
end

runs[3] = function()
  SetBonus("ShuttleHub", false)

  for _, case in ipairs(CASES) do
    local id, key, sites = case.id, case.kind.key, state[case.id]

    if sites then
      local bld = sites.a
      local request = case.kind.request(bld)

      Expect(Orders(bld, key) == 2, id .. ": built with " .. Orders(bld, key) .. ", want 2")
      Expect(
        request:GetActualAmount() == 2 * case.kind.cost,
        id .. ": asks for " .. request:GetActualAmount() .. ", want " .. 2 * case.kind.cost
      )

      local want = id == "ShuttleHub" and 9 or 0
      Expect(
        Orders(sites.b, key) == want,
        id .. ": the other is built with " .. Orders(sites.b, key) .. ", want " .. want
      )
      Expect(bld:GetCopyParams()[key] == nil, id .. ": the copy of a built one holds its orders")
    end
  end

  Expect(
    SmrPlay.Logged(SHUTTLES .. "=12 refused, is 9", state.logged) == 1,
    "the hub ordering more than fits logs no line saying so"
  )
  Expect(
    #state.ShuttleHub.a.shuttle_infos == 3,
    "the hub starts with " .. #state.ShuttleHub.a.shuttle_infos .. " Shuttles"
  )

  for _, id in ipairs { "ShuttleHub", "StationSmall" } do
    local sites = state[id]

    sites.a:Destroy()

    local params = sites.a.orig_state and sites.a.orig_state[3] or empty_table
    Expect(
      params[SHUTTLES] == nil and params[TRAINS] == nil,
      id .. ": the rebuild holds the built one's orders"
    )

    local site = sites.a:Rebuild()
    Expect(IsKindOf(site, "ConstructionSite"), id .. ": its ruin gives no site")
    sites.a = IsValid(site) and site:Complete(true) or sites.a
  end
end

runs[4] = function()
  Expect(Orders(state.ShuttleHub.a, SHUTTLES) == 0, "the rebuilt hub orders Shuttles")
  Expect(Orders(state.StationSmall.a, TRAINS) == 0, "the rebuilt station orders Trains")

  for _, case in ipairs(CASES) do
    for _, obj in pairs(state[case.id] or empty_table) do
      DoneObject(obj)
    end
  end
end

local run = state.run
local ok, err = pcall(runs[run])

Expect(ok, "run " .. run .. ": " .. tostring(err))

if run == 4 then
  rawset(_G, "WhenBuiltCounts", nil)
else
  state.run = run + 1
end

return Result("counts " .. run)
