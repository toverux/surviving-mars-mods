-- A Drone Hub Extender's uplink set on its site (run four times by tools/game.sh smoke): phase 1
-- builds the targets and the extenders waiting on a site, phase 2 links and completes the sites
-- once the targets' GameInit has set their radius and the waiting extenders' link has applied,
-- phase 3 checks the extenders once the mod has linked them, phase 4 what phase 3 completed, then
-- deletes everything.
--   pick     a click on the site's Link button, whose hints hold no Set for all, runs the game's
--            link mode with the site as the controlled unit, the button's icon turning from the
--            link to the cancel: a hub, an extender, and a ruined hub in range take the game's
--            hover texts, one out of range is refused with its, a pick writes uplink_handle and
--            ends the mode, the open panel's Uplink section going from No Uplink to the hub's name,
--            and a second click cancels the mode.
--   deleted  a target deleted before completion: the section reads No Uplink and the extender
--            completes unlinked.
--   ruin     a target destroyed before completion: the extender links to the ruin.
--   shrunk   a target whose radius shrank after the pick: the extender links and shows the game's
--            out-of-range warning.
--   arrows   selecting a site linked to an extender site linked to a built extender linked to a hub
--            draws the game's arrows on all three, up the chain.
--   copy     two sites placed from one Copy of a linked site, as the Copy button places them: each
--            has a table of its own, without the link. The first then takes a pick through the link
--            mode and links at completion, and the second completes unlinked.
--   rebuild  a linked extender destroyed: its rebuild site keeps the link and the rebuilt extender
--            links again.
--   sites    a hub site and an extender site taken as targets through the link mode, the hub site's
--            range the radius set on it, the site itself refused: once each target completes first,
--            every site that waited on it holds the new building's handle, which its open Uplink
--            section follows, and its extender links.
--   loop     a site linked to the picking site, directly or through another site, is refused.
--   chain    a hub site and three extender sites linked in a chain, completed from the hub outward,
--            end fully linked.
--   canceled a target site canceled: the section reads No Uplink and the extender completes
--            unlinked, and a built extender waiting on it ends its wait.
--   waiting  an extender completing while its target is a site waits on it, in its uplink_handle
--            field, which the gather reads; it links once the target completes, the wait ended.
--   hand     a waiting extender the player links by hand keeps that link when its target completes.
--   mixed    a hub site and three extender sites linked in a chain, completed in mixed order (the
--            second, the third, the first, then the hub in the first's tick), end fully linked.
--   pending loop  a built extender waiting on the picking site, or a site linked to one, is
--                 refused.
--   hand first    an extender the player links by hand before its link applies keeps that link.
--   apply loop    a built target the player links to the new extender before its link applies: the
--                 link is refused with one log line.
--   waiter loop   a completed target the player links to the extender waiting on it before the wait
--                 ends: the link is refused with one log line.
--   rebuilt  a waiting extender destroyed: its rebuild site and the rebuilt extender wait on the
--            same target site, and the rebuilt extender links once the target completes. A waiting
--            extender destroyed before its target completes: its rebuild site holds the target's
--            building.
--   arrows   the chain also runs through a waiting extender, and selecting the waiting extender
--            draws the arrows up its chain from the site it waits on.

local M = WhenBuilt

local CONNECT_HUB, CONNECT_EXTENDER, OUT_OF_RANGE = 13055, 13054, 13052
local CANNOT_SELF, LOOP = 13051, 13053
local NO_UPLINK = 836581396126

local failures = {}
local function Expect(ok, text)
  if not ok then
    failures[#failures + 1] = text
  end
end

local function Done(obj)
  if type(obj) == "table" and IsValid(obj) then
    for _, drone in ipairs(table.copy(obj.drones or empty_table)) do
      DoneObject(drone)
    end
    DoneObject(obj)
  end
end

local function At(class, x, y)
  return PlaceConstructionSite(UICity, class, point(x, y), 0)
end

local function Built(class, x, y)
  return At(class, x, y):Complete(true)
end

-- An extender completed from a site linked to target, which waits on it if target is a site.
local function WaitingOn(target, x, y)
  local site = At("DroneHubExtender", x, y)
  WhenBuiltPanel.Params(site).uplink_handle = target.handle

  return site:Complete(true)
end

-- The site's Link button and the one naming its target in the Uplink section, in a panel built off
-- screen.
local function Controls(site)
  local window = WhenBuiltPanel.Open(site)

  return window, WhenBuiltPanel.Control(window, "uplink_handle"), WhenBuiltPanel.UplinkPill(window)
end

local function Reads(pill, site)
  return pill and WhenBuiltPanel.Plain(pill:GetText(), site)
end

-- Redraws the site's open controls as ObjModified does on the next frame: time passing within a
-- phase would run what the next one reads, and end the link mode.
local function Redraw(site)
  XContextUpdate(site, "modified")
end

local function Names(pill, target)
  return pill and pill.context == target and Reads(pill) == TTranslate(target:GetDisplayName())
end

local function NoUplink(pill)
  return pill and not pill.context and Reads(pill) == TTranslate(T(NO_UPLINK))
end

-- The game's link mode run by the site's Link button: each case's target hovered, expected accepted
-- or refused with the game's hint, then pick picked, if any, or the mode canceled.
local function LinkMode(name, site, cases, pick)
  SelectObj(site)

  local window, link = Controls(site)
  local ok, err = pcall(function()
    local dlg = GetInGameInterfaceModeDlg()
    WhenBuiltPanel.Click(link)

    for _, case in ipairs(cases) do
      local target, accepted, hint, what = table.unpack(case)
      dlg:UpdateInteractionObj(target, target:GetPos())

      local got = dlg.interaction_hint and TGetID(dlg.interaction_hint)
      Expect(
        dlg.interaction_obj == (accepted and target) and got == hint,
        string.format(
          "%s: %s reads %s, hint %s",
          name,
          what,
          dlg.interaction_obj and "accepted" or "refused",
          tostring(got)
        )
      )
    end

    if pick then
      dlg:UpdateInteractionObj(pick, pick:GetPos())
      dlg:InteractWithPos(pick:GetPos())
    else
      WhenBuiltPanel.Click(link)
    end
  end)
  Expect(ok, name .. ": error: " .. tostring(err))

  window:delete()
  SelectObj()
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

  -- The sites a target site's completion finds, placed ahead: a site joins the label it is found in
  -- once its GameInit has run.
  state.sites = {
    hub = At("DroneHub", 250000, 430000),
    to_hub = At("DroneHubExtender", 256000, 430000),
    beyond = At("DroneHubExtender", 262000, 430000),
    waiter = At("DroneHubExtender", 250000, 436000),
    ext = At("DroneHubExtender", 300000, 430000),
    to_ext = At("DroneHubExtender", 306000, 430000),
    canceled = At("DroneHub", 500000, 430000),
    to_canceled = At("DroneHubExtender", 506000, 430000),
  }
  state.chain = { At("DroneHub", 400000, 430000) }
  for i = 1, 3 do
    state.chain[i + 1] = At("DroneHubExtender", 400000 + 6000 * i, 430000)
  end

  -- The extenders waiting on a site, completed now so their link has applied by the next phase.
  local pending = {
    target = At("DroneHub", 200000, 480000),
    hand_target = At("DroneHub", 250000, 480000),
    loop_site = At("DroneHubExtender", 300000, 480000),
    loop_through = At("DroneHubExtender", 294000, 480000),
    waiter_loop_site = At("DroneHubExtender", 400000, 480000),
    rebuilt_target = At("DroneHub", 450000, 480000),
    ruin_target = At("DroneHub", 450000, 520000),
    canceled_target = At("DroneHub", 500000, 480000),
    arrows_target = At("DroneHubExtender", 550000, 480000),
    apply_target = Built("DroneHubExtender", 350000, 520000),
    apply_site = At("DroneHubExtender", 356000, 520000),
    hand_first = At("DroneHubExtender", 362000, 520000),
  }
  pending.waiter = WaitingOn(pending.target, 206000, 480000)
  pending.hand = WaitingOn(pending.hand_target, 256000, 480000)
  pending.loop_waiter = WaitingOn(pending.loop_site, 306000, 480000)
  pending.waiter_loop = WaitingOn(pending.waiter_loop_site, 406000, 480000)
  pending.rebuilt_waiter = WaitingOn(pending.rebuilt_target, 456000, 480000)
  pending.ruin_waiter = WaitingOn(pending.ruin_target, 456000, 520000)
  pending.canceled_waiter = WaitingOn(pending.canceled_target, 506000, 480000)
  pending.arrows_waiter = WaitingOn(pending.arrows_target, 556000, 480000)
  WhenBuiltPanel.Params(pending.loop_through).uplink_handle = pending.loop_waiter.handle
  WhenBuiltPanel.Params(pending.apply_site).uplink_handle = pending.apply_target.handle
  WhenBuiltPanel.Params(pending.hand_first).uplink_handle = state.hub.handle
  WhenBuiltPanel.Params(pending.arrows_target).uplink_handle = state.near.handle
  state.pending = pending

  -- The second extender completes now, so the third, placed after, links to its building.
  local mixed = { At("DroneHub", 600000, 520000) }
  for i = 1, 3 do
    mixed[i + 1] = At("DroneHubExtender", 600000 + 6000 * i, 520000)
    WhenBuiltPanel.Params(mixed[i + 1]).uplink_handle = mixed[i].handle
    mixed[i + 1] = i == 2 and mixed[i + 1]:Complete(true) or mixed[i + 1]
  end
  state.mixed = mixed

  rawset(_G, "WhenBuiltUplink", state)

  return "uplink: built"
end

local pending = state.pending

if not state.acted then
  state.acted = true

  local function Site(x)
    return At("DroneHubExtender", x, 380000)
  end

  -- pick
  local hub, near, far = state.hub, state.near, state.far
  local site = Site(200000)
  state.wreck:Destroy()

  local windows = {}
  local function Drawn(site)
    local window, link, pill = Controls(site)
    windows[#windows + 1] = window
    return pill, link
  end

  local ok, err = pcall(function()
    SelectObj(site)
    local dlg = GetInGameInterfaceModeDlg()
    local pill, link = Drawn(site)
    Expect(link and pill, "pick: the site has no Link button or no Uplink section")
    Expect(
      link:GetIcon():find("link_drone_hub_extender", 1, true),
      "pick: the Link button shows " .. tostring(link:GetIcon())
    )
    for _, getter in ipairs { "GetRolloverHint", "GetRolloverHintGamepad" } do
      local hint = TTranslate(link[getter](link), site)
      Expect(
        hint ~= "" and not hint:find("<newline>", 1, true),
        "pick: the Link button's hint is " .. hint
      )
    end
    Expect(NoUplink(pill), "pick: unlinked, the Uplink section reads " .. tostring(Reads(pill)))

    local hint_id = function()
      return dlg.interaction_hint and TGetID(dlg.interaction_hint)
    end

    WhenBuiltPanel.Click(link)
    Expect(
      dlg.unit == site and dlg.interaction_mode == "set_uplink",
      "pick: the Link button did not run the game's link mode with the site as its unit"
    )
    Redraw(site)
    Expect(
      link:GetIcon():find("cancel", 1, true),
      "pick: the Link button in the mode shows " .. tostring(link:GetIcon())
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

    Redraw(site)
    Expect(
      Names(pill, hub),
      "pick: the Uplink section open at the pick reads " .. tostring(Reads(pill))
    )
    Expect(
      link:GetIcon():find("link_drone_hub_extender", 1, true),
      "pick: the Link button still shows the mode after the pick"
    )

    WhenBuiltPanel.Click(link)
    WhenBuiltPanel.Click(link)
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
  WhenBuiltPanel.Params(site).uplink_handle = state.gone.handle
  Done(state.gone)

  Expect(NoUplink(Drawn(site)), "deleted: the Uplink section does not read No Uplink")
  state.deleted = site:Complete(true)

  -- ruin
  site = Site(450000)
  WhenBuiltPanel.Params(site).uplink_handle = state.ruin_hub.handle
  state.ruin_hub:Destroy()
  state.ruin = site:Complete(true)

  -- shrunk
  site = Site(550000)
  WhenBuiltPanel.Params(site).uplink_handle = state.shrunk_hub.handle
  state.shrunk_hub:SetWorkRadius(10)
  state.shrunk = site:Complete(true)

  -- copy
  local source = Site(650000)
  WhenBuiltPanel.Params(source).uplink_handle = hub.handle

  local copy = source:GetCopyParams()
  copy.is_copy = true -- As the Copy button marks it (Infopanel.lua).

  local first = PlaceConstructionSite(UICity, "DroneHubExtender", point(215000, 345000), 0, {
    copy_params = copy,
  })
  Expect(not M.Get(first, "uplink_handle"), "copy: the first copied site holds the link")

  local second = PlaceConstructionSite(UICity, "DroneHubExtender", point(230000, 345000), 0, {
    copy_params = copy,
  })
  Expect(
    first.copy_params ~= copy and first.copy_params ~= second.copy_params,
    "copy: the copied sites share a table"
  )

  LinkMode("copy", first, {}, hub)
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

  -- sites
  local sites = state.sites
  local hub_site, to_hub, beyond, waiter, ext_site, to_ext =
    sites.hub, sites.to_hub, sites.beyond, sites.waiter, sites.ext, sites.to_ext
  WhenBuiltPanel.Params(hub_site).UIWorkRadius = 8

  LinkMode("sites", to_hub, {
    { hub_site, true, CONNECT_HUB, "the hub site in the radius set on it" },
    { to_hub, false, CANNOT_SELF, "the site itself" },
  }, hub_site)
  LinkMode("sites", beyond, {
    { hub_site, false, OUT_OF_RANGE, "the hub site beyond the radius set on it" },
  })
  LinkMode("sites", to_ext, { { ext_site, true, CONNECT_EXTENDER, "the extender site" } }, ext_site)
  WhenBuiltPanel.Params(waiter).uplink_handle = hub_site.handle

  local pill = Drawn(to_hub)
  Expect(Names(pill, hub_site), "sites: the Uplink section does not name the hub site")

  local site_handles = { hub = hub_site.handle, ext = ext_site.handle }
  state.site_hub, state.site_ext = hub_site:Complete(true), ext_site:Complete(true)

  Redraw(to_hub)
  Expect(Names(pill, state.site_hub), "sites: the open Uplink section lost its completed target")

  for _, case in ipairs {
    { to_hub, state.site_hub, site_handles.hub, "the site linked to the hub site" },
    { waiter, state.site_hub, site_handles.hub, "the other site waiting on the hub site" },
    { to_ext, state.site_ext, site_handles.ext, "the site linked to the extender site" },
  } do
    local site, bld, old, what = table.unpack(case)
    local held = M.Get(site, "uplink_handle")
    Expect(
      IsValid(bld) and bld.handle ~= old and held == bld.handle,
      string.format("sites: %s holds %s once the target completed", what, tostring(held))
    )
  end

  Done(beyond)
  state.to_hub, state.waiter, state.to_ext =
    to_hub:Complete(true), waiter:Complete(true), to_ext:Complete(true)

  -- loop
  local l1, l2, l3 =
    At("DroneHubExtender", 350000, 430000),
    At("DroneHubExtender", 356000, 430000),
    At("DroneHubExtender", 362000, 430000)
  WhenBuiltPanel.Params(l1).uplink_handle = l2.handle
  WhenBuiltPanel.Params(l3).uplink_handle = l1.handle
  LinkMode("loop", l2, {
    { l1, false, LOOP, "a site linked to it" },
    { l3, false, LOOP, "a site linked to it through another" },
  })
  Done(l1)
  Done(l2)
  Done(l3)

  -- chain
  local chain = state.chain
  for i = 2, #chain do
    WhenBuiltPanel.Params(chain[i]).uplink_handle = chain[i - 1].handle
  end
  for i, site in ipairs(chain) do
    chain[i] = site:Complete(true)
  end

  -- canceled
  local canceled = sites.canceled
  site = sites.to_canceled
  WhenBuiltPanel.Params(site).uplink_handle = canceled.handle
  canceled:Cancel()
  Expect(not IsValid(canceled), "canceled: the target site is still there")

  Expect(NoUplink(Drawn(site)), "canceled: the Uplink section does not read No Uplink")
  state.canceled = site:Complete(true)

  for _, window in ipairs(windows) do
    window:delete()
  end

  -- waiting
  local waiter = pending.waiter
  Expect(
    waiter.uplink_handle == pending.target.handle and not waiter.uplink,
    "waiting: the extender holds uplink_handle " .. tostring(waiter.uplink_handle)
  )
  Expect(
    M.Observed(waiter, M.SETTINGS_BY_KEY.uplink_handle) == pending.target.handle,
    "waiting: the gather does not read the target's site"
  )
  state.waited = pending.target:Complete(true)

  -- hand
  pending.hand:SetUplink(state.hub)
  pending.hand_target:Complete(true)

  -- pending loop
  LinkMode("pending loop", pending.loop_site, {
    { pending.loop_waiter, false, LOOP, "a built extender waiting on it" },
    { pending.loop_through, false, LOOP, "a site linked to a built extender waiting on it" },
  })

  -- hand first, apply loop, then waiter loop: the player's link made before the mod's.
  state.logged = #ModMessageLog
  state.hand_first = pending.hand_first:Complete(true)
  state.hand_first:SetUplink(state.near)

  state.apply_loop = pending.apply_site:Complete(true)
  pending.apply_target:SetUplink(state.apply_loop)

  state.waiter_loop = pending.waiter_loop_site:Complete(true)
  state.waiter_loop:SetUplink(pending.waiter_loop)

  -- rebuilt
  pending.rebuilt_waiter:Destroy()
  local rebuild = pending.rebuilt_waiter:Rebuild()
  Expect(
    M.Get(rebuild, "uplink_handle") == pending.rebuilt_target.handle,
    "rebuilt: the rebuild site holds " .. tostring(M.Get(rebuild, "uplink_handle"))
  )
  state.rebuilt_waiter = rebuild:Complete(true)

  pending.ruin_waiter:Destroy()
  state.ruin_target = pending.ruin_target:Complete(true)
  rebuild = pending.ruin_waiter:Rebuild()
  Expect(
    M.Get(rebuild, "uplink_handle") == state.ruin_target.handle,
    "rebuilt: the rebuild site of a ruin whose target completed holds "
      .. tostring(M.Get(rebuild, "uplink_handle"))
  )
  Done(rebuild)

  -- canceled
  pending.canceled_target:Cancel()
  Expect(
    not pending.canceled_waiter.uplink_handle,
    "canceled: the built extender still waits on the canceled site"
  )

  -- mixed
  local mixed = state.mixed
  for _, i in ipairs { 4, 2, 1 } do
    mixed[i] = mixed[i]:Complete(true)
  end

  -- arrows, read once the selection's change is announced, on the next tick.
  state.near:SetUplink(state.hub)
  state.arrows_mid = Site(245000)
  WhenBuiltPanel.Params(state.arrows_mid).uplink_handle = pending.arrows_waiter.handle
  state.arrows = Site(230000)
  WhenBuiltPanel.Params(state.arrows).uplink_handle = state.arrows_mid.handle
  SelectObj(state.arrows)

  return #failures == 0 and "uplink: acted" or "FAIL uplink\n" .. table.concat(failures, "\n")
end

-- Each object of the chain from the selected arrows' owner, reading its arrow. A site hides an
-- arrow left under its clip plane: a plane of the arrow's own takes it out.
local function Arrowed(objs)
  for _, obj in ipairs(objs) do
    local arrow = SelectionArrowsOwners[obj]
    if not arrow or obj:GetClipPlane() ~= 0 and arrow:GetClipPlane() == 0 then
      return false
    end
  end

  return true
end

if not state.checked then
  state.checked = true

  Expect(
    Arrowed {
      state.arrows_mid,
      pending.arrows_waiter,
      pending.arrows_target,
      state.near,
      state.hub,
    },
    "arrows: selecting the site did not draw arrows in sight up its chain"
  )
  SelectObj()

  Expect(state.pick.uplink == state.hub, "pick: the extender is not linked to the picked hub")
  Expect(not state.deleted.uplink, "deleted: the extender is linked")
  Expect(state.ruin.uplink == state.ruin_hub, "ruin: the extender is not linked to the ruin")
  Expect(state.shrunk.uplink == state.shrunk_hub, "shrunk: the extender is not linked")
  Expect(state.copied.uplink == state.hub, "copy: the picked copied site's extender is not linked")
  Expect(not state.copied_other.uplink, "copy: the other copied site's extender is linked")
  Expect(state.rebuilt.uplink == state.hub, "rebuild: the rebuilt extender is not linked")
  Expect(state.to_hub.uplink == state.site_hub, "sites: the extender is not linked to the hub")
  Expect(
    state.waiter.uplink == state.site_hub,
    "sites: the other extender is not linked to the hub"
  )
  Expect(state.to_ext.uplink == state.site_ext, "sites: the extender is not linked to the extender")
  for i = 2, 4 do
    Expect(
      state.chain[i].uplink == state.chain[i - 1],
      string.format("chain: extender %d is not linked to the one before it", i - 1)
    )
  end
  Expect(not state.canceled.uplink, "canceled: the extender is linked")
  Expect(
    select(2, state.shrunk:GetUIWarning()) == "UplinkOutOfRange",
    "shrunk: the extender does not show the out-of-range warning"
  )

  Expect(
    pending.waiter.uplink == state.waited and not pending.waiter.uplink_handle,
    "waiting: the extender is not linked to its completed target, or still waits"
  )
  Expect(
    pending.hand.uplink == state.hub and not pending.hand.uplink_handle,
    "hand: the extender lost the link set by hand, or still waits"
  )
  Expect(
    state.hand_first.uplink == state.near,
    "hand first: the link applied over the one the player made before it"
  )
  Expect(
    not state.apply_loop.uplink and pending.apply_target.uplink == state.apply_loop,
    "apply loop: the extender linked to its target, which the player linked to it"
  )
  Expect(
    SmrPlay.Logged(
      string.format(
        "%d built: uplink_handle=%d applied, link would loop",
        state.apply_loop.handle,
        pending.apply_target.handle
      ),
      state.logged
    ) == 1,
    "apply loop: no log line for the refused link"
  )
  Expect(
    not pending.waiter_loop.uplink
      and not pending.waiter_loop.uplink_handle
      and state.waiter_loop.uplink == pending.waiter_loop,
    "waiter loop: the waiting extender linked to its target, which the player linked to it"
  )
  Expect(
    SmrPlay.Logged(
      string.format(
        "%d waiting on %s %d: link would loop",
        pending.waiter_loop.handle,
        state.waiter_loop.class,
        state.waiter_loop.handle
      ),
      state.logged
    ) == 1,
    "waiter loop: no log line for the refused link"
  )
  for i = 2, 4 do
    Expect(
      state.mixed[i].uplink == state.mixed[i - 1],
      string.format("mixed: extender %d is not linked to the one before it", i - 1)
    )
  end
  Expect(
    state.rebuilt_waiter.uplink_handle == pending.rebuilt_target.handle
      and not state.rebuilt_waiter.uplink,
    "rebuilt: the rebuilt extender does not wait on its target's site"
  )

  state.rebuilt_target = pending.rebuilt_target:Complete(true)
  SelectObj(pending.arrows_waiter)

  return #failures == 0 and "uplink: checked" or "FAIL uplink\n" .. table.concat(failures, "\n")
end

rawset(_G, "WhenBuiltUplink", nil)

Expect(
  Arrowed { pending.arrows_target, state.near, state.hub },
  "arrows: selecting the waiting extender did not draw arrows up its chain"
)
SelectObj()
Expect(
  state.rebuilt_waiter.uplink == state.rebuilt_target,
  "rebuilt: the rebuilt extender is not linked to its completed target"
)

for _, objs in ipairs { state, pending, state.mixed, state.chain } do
  for _, obj in pairs(objs) do
    Done(obj)
  end
end

return #failures == 0 and "PASS uplink" or "FAIL uplink\n" .. table.concat(failures, "\n")
