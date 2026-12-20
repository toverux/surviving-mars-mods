-- A Drone Hub Extender's uplink set on its site (run three times by tools/game.sh smoke): phase 1
-- builds the targets, phase 2 links and completes the sites once the targets' GameInit has set
-- their radius, phase 3 checks the extenders once the mod has linked them and deletes everything.
-- Built hubs and extenders are the targets:
--   pick     a click on the site's Uplink row runs the game's link mode with the site as the
--            controlled unit, the row's icon turning from the link to the cancel: a hub, an
--            extender, and a ruined hub in range take the game's hover texts, one out of range is
--            refused with its, a pick writes uplink_handle and ends the mode, the row then names
--            the hub, and a second click cancels the mode.
--   deleted  a target deleted before completion: the row reads No Uplink and the extender completes
--            unlinked.
--   ruin     a target destroyed before completion: the extender links to the ruin.
--   shrunk   a target whose radius shrank after the pick: the extender links and shows the game's
--            out-of-range warning.
--   arrows   selecting a site linked to an extender linked to a hub draws the game's arrows on
--            both, up the chain.
--   copy     two sites placed from one Copy of a linked site, as the Copy button places them:
--            placing the first drops the link from the table both share, the first then takes a
--            pick through the link mode and links at completion, and the second completes unlinked.
--   rebuild  a linked extender destroyed: its rebuild site keeps the link and the rebuilt extender
--            links again.

local M = WhenBuilt

local UPLINK_TITLE = 932386690225 -- Uplink
local CONNECT_HUB, CONNECT_EXTENDER, OUT_OF_RANGE = 13055, 13054, 13052
local NO_UPLINK = 836581396126

local failures = {}
local function Expect(ok, text)
  if not ok then
    failures[#failures + 1] = text
  end
end

local function Done(obj)
  if IsValid(obj) then
    for _, drone in ipairs(table.copy(obj.drones or empty_table)) do
      DoneObject(drone)
    end
    DoneObject(obj)
  end
end

local function Built(class, x, y)
  return PlaceConstructionSite(UICity, class, point(x, y), 0):Complete(true)
end

-- The site's Uplink row, in a section built off screen.
local function Row(site)
  local window, rows = XWindow:new({}, terminal.desktop), {}

  sectionConstructionSite.WhenBuiltAddSections(window, site)

  local function walk(win)
    if IsKindOf(win, "InfopanelActiveSection") then
      rows[TGetID(win:GetTitle())] = win
    end
    for _, child in ipairs(win) do
      walk(child)
    end
  end
  walk(window)

  return window, rows[UPLINK_TITLE]
end

-- A pick through the game's link mode, run by the site's Uplink row.
local function Pick(site, target)
  SelectObj(site)

  local window, row = Row(site)
  local ok, err = pcall(function()
    local dlg = GetInGameInterfaceModeDlg()
    row:OnActivate(site, false)
    dlg:UpdateInteractionObj(target, target:GetPos())
    dlg:InteractWithPos(target:GetPos())
  end)

  window:delete()
  SelectObj()

  return ok, err
end

local state = rawget(_G, "WhenBuiltUplink")
if not state then
  state = {}
  for name, at in pairs {
    hub = { "DroneHub", 200000, 360000 },
    near = { "DroneHubExtender", 215000, 370000 },
    far = { "DroneHubExtender", 800000, 360000 },
    wreck = { "DroneHub", 180000, 400000 },
    gone = { "DroneHub", 350000, 360000 },
    ruin_hub = { "DroneHub", 450000, 360000 },
    shrunk_hub = { "DroneHub", 550000, 360000 },
    destroyed = { "DroneHubExtender", 200000, 340000 },
  } do
    state[name] = Built(table.unpack(at))
  end
  rawset(_G, "WhenBuiltUplink", state)

  return "uplink: built"
end

if not state.acted then
  state.acted = true

  local function Site(x)
    return PlaceConstructionSite(UICity, "DroneHubExtender", point(x, 380000), 0)
  end

  -- pick
  local hub, near, far = state.hub, state.near, state.far
  local site = Site(200000)
  state.wreck:Destroy()

  local windows = {}
  local function Drawn(site)
    local window, row = Row(site)
    windows[#windows + 1] = window
    return row
  end

  local ok, err = pcall(function()
    SelectObj(site)
    local dlg = GetInGameInterfaceModeDlg()
    local row = Drawn(site)
    Expect(row, "pick: the site has no Uplink row")
    Expect(
      row.idIcon:GetImage():find("link_drone_hub_extender", 1, true),
      "pick: the Uplink row shows " .. tostring(row.idIcon:GetImage())
    )

    local hint_id = function()
      return dlg.interaction_hint and TGetID(dlg.interaction_hint)
    end

    row:OnActivate(site, false)
    Expect(
      dlg.unit == site and dlg.interaction_mode == "set_uplink",
      "pick: the Uplink row did not run the game's link mode with the site as its unit"
    )
    row:OnContextUpdate(site)
    Expect(
      row.idIcon:GetImage():find("cancel", 1, true),
      "pick: the Uplink row in the mode shows " .. tostring(row.idIcon:GetImage())
    )

    for _, case in ipairs {
      { hub, hub, CONNECT_HUB, "the hub in range" },
      { near, near, CONNECT_EXTENDER, "the extender in range" },
      { state.wreck, state.wreck, CONNECT_HUB, "the ruined hub in range" },
      { far, false, OUT_OF_RANGE, "the extender out of range" },
    } do
      dlg:UpdateInteractionObj(case[1], case[1]:GetPos())
      Expect(
        dlg.interaction_obj == case[2] and hint_id() == case[3],
        string.format(
          "pick: %s reads %s, hint %s",
          case[4],
          dlg.interaction_obj and dlg.interaction_obj.class or "refused",
          tostring(hint_id())
        )
      )
    end

    dlg:UpdateInteractionObj(hub, hub:GetPos())
    dlg:InteractWithPos(hub:GetPos())
    Expect(
      M.Get(site, "uplink_handle") == hub.handle,
      "pick: uplink_handle is " .. tostring(M.Get(site, "uplink_handle"))
    )
    Expect(not dlg.interaction_mode, "pick: the mode still runs after the pick")

    row = Drawn(site)
    Expect(
      row and TTranslate(row:GetTitleRight(), site) == TTranslate(hub:GetDisplayName()),
      "pick: the Uplink row does not name the hub"
    )

    row:OnActivate(site, false)
    row:OnActivate(site, false)
    Expect(
      not dlg.interaction_mode and not site.interaction_mode,
      "pick: a second click did not cancel the mode"
    )
  end)
  Expect(ok, "pick: error: " .. tostring(err))
  SelectObj()
  state.pick = site:Complete(true)

  -- deleted
  site = Site(350000)
  M.Params(site).uplink_handle = state.gone.handle
  Done(state.gone)

  local row = Drawn(site)
  Expect(
    row and TGetID(row:GetTitleRight()) == NO_UPLINK,
    "deleted: the Uplink row does not read No Uplink"
  )
  for _, window in ipairs(windows) do
    window:delete()
  end
  state.deleted = site:Complete(true)

  -- ruin
  site = Site(450000)
  M.Params(site).uplink_handle = state.ruin_hub.handle
  state.ruin_hub:Destroy()
  state.ruin = site:Complete(true)

  -- shrunk
  site = Site(550000)
  M.Params(site).uplink_handle = state.shrunk_hub.handle
  state.shrunk_hub:SetWorkRadius(10)
  state.shrunk = site:Complete(true)

  -- copy
  local source = Site(650000)
  M.Params(source).uplink_handle = hub.handle

  local copy = source:GetCopyParams()
  copy.is_copy = true -- As the Copy button marks it (Infopanel.lua).

  local first = PlaceConstructionSite(UICity, "DroneHubExtender", point(215000, 345000), 0, {
    copy_params = copy,
  })
  Expect(
    first.copy_params == copy and copy.uplink_handle == nil,
    "copy: placing the first site left the link in the copy's table"
  )

  local second = PlaceConstructionSite(UICity, "DroneHubExtender", point(230000, 345000), 0, {
    copy_params = copy,
  })
  ok, err = Pick(first, hub)
  Expect(ok, "copy: error: " .. tostring(err))
  Expect(
    M.Get(first, "uplink_handle") == hub.handle,
    "copy: the pick on the copied site wrote " .. tostring(M.Get(first, "uplink_handle"))
  )
  Expect(M.Get(first, "is_copy"), "copy: the picked site no longer holds is_copy")
  Expect(not M.Get(second, "uplink_handle"), "copy: the pick reached the other copied site")
  Done(source)
  state.copied = first:Complete(true)
  state.copied_other = second:Complete(true)

  -- rebuild
  state.destroyed:SetUplink(hub)
  state.destroyed:Destroy()

  local rebuild = state.destroyed:Rebuild()
  Expect(
    M.Get(rebuild, "uplink_handle") == hub.handle,
    "rebuild: the rebuild site holds " .. tostring(M.Get(rebuild, "uplink_handle"))
  )
  state.rebuilt = rebuild:Complete(true)

  -- arrows, read once the selection's change is announced, on the next tick.
  state.near:SetUplink(state.hub)
  state.arrows = Site(230000)
  M.Params(state.arrows).uplink_handle = state.near.handle
  SelectObj(state.arrows)

  return #failures == 0 and "uplink: acted" or "FAIL uplink\n" .. table.concat(failures, "\n")
end

rawset(_G, "WhenBuiltUplink", nil)

Expect(
  SelectionArrowsOwners[state.near] and SelectionArrowsOwners[state.hub],
  "arrows: selecting the site did not draw arrows up its chain"
)
SelectObj()

Expect(state.pick.uplink == state.hub, "pick: the extender is not linked to the picked hub")
Expect(not state.deleted.uplink, "deleted: the extender is linked")
Expect(state.ruin.uplink == state.ruin_hub, "ruin: the extender is not linked to the ruin")
Expect(state.shrunk.uplink == state.shrunk_hub, "shrunk: the extender is not linked")
Expect(state.copied.uplink == state.hub, "copy: the picked copied site's extender is not linked")
Expect(not state.copied_other.uplink, "copy: the other copied site's extender is linked")
Expect(state.rebuilt.uplink == state.hub, "rebuild: the rebuilt extender is not linked")
Expect(
  select(2, state.shrunk:GetUIWarning()) == "UplinkOutOfRange",
  "shrunk: the extender does not show the out-of-range warning"
)

for _, obj in pairs(state) do
  if type(obj) == "table" then
    Done(obj)
  end
end

return #failures == 0 and "PASS uplink" or "FAIL uplink\n" .. table.concat(failures, "\n")
