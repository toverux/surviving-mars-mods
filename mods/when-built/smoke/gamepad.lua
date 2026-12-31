-- The When Built strip under a gamepad, on a dome site's own infopanel, then on an extender site's,
-- each press sent as the game receives a controller's (terminal.Shortcut), its focus read after
-- each:
--   the way in    Down from the site's own strip reaches the When Built header, whose Right enters
--                 the strip and follows it to its last button, then to the Set as Default button at
--                 the end of its line, whose Left goes back the same way to the header, and whose
--                 buttons' Down leaves for the next section.
--   a button      focused, it is lit and its rollover opens beside it, as the site's own; A steps
--                 its setting on the site.
--   the site      Right on the map still enters the site's own strip and follows it; RT with the
--                 D-pad and with B still act on the site's construction, whatever button has the
--                 focus.
--   the filter    X on a dome site's Filter by Traits button clears the filter, and Y opens the
--                 dialog to set for all, the filter kept.
--   the uplink    on an extender's site, a link pick names its target on the open panel's pill.
--                 Down from the strip reaches the row of Build After, then the Uplink section,
--                 whose Right enters the pill, which follows the target once built, and whose Left
--                 goes back; a mouse click on the pill, given to the game's desktop at its place on
--                 the screen, selects the target, the strip and the link mode untouched.
--   build after   on a factory's site, A on the row starts the pick with the map in focus, where A
--                 takes the other site. Right from the row reaches the button naming it, whose
--                 rollover opens and whose Left goes back, and X on the row clears it. A on
--                 the button selects the other site and starts no pick.
--   the title     on a factory's site, the Work Shifts title takes the focus as the built factory's
--                 own does, each press on it going where the same press goes there, and A on it
--                 changes nothing.
--   the bells     on a factory's site, then on the built factory: Right from an upgrade's row
--                 reaches its bell, lit, its rollover open, where A asks for the notification with
--                 the upgrade left as it is, X does nothing, and Left goes back to the row. Down
--                 from the bell reaches the next upgrade's row. The bell of an upgrade not turned
--                 on does nothing. Under the mouse's pointer, the bell is lit and its row is not.
--   locked        on both too, the row of an upgrade not researched: A queues it, Right reaches its
--                 bell, where A asks, and A on the row again takes both off.

local failures = {}
local function Expect(ok, text)
  if not ok then
    failures[#failures + 1] = text
  end
end

local site = PlaceConstructionSite(UICity, "DomeBasic", point(200000, 760000), 0)
local factory = PlaceConstructionSite(UICity, "MachinePartsFactory", point(200000, 700000), 0)
local factory_built =
  PlaceConstructionSite(UICity, "MachinePartsFactory", point(260000, 700000), 0):Complete(true)
local target = PlaceConstructionSite(UICity, "DroneHub", point(300000, 760000), 0)
local extender = PlaceConstructionSite(UICity, "DroneHubExtender", point(306000, 760000), 0)

local desktop = terminal.desktop

GetInGameInterface():SetMode("selection")

local panel, section

-- Selects obj: panel is then its infopanel, and section the When Built one in it, if any.
local function Show(obj)
  SelectObj(obj)
  Sleep(500)

  panel, section = GetDialog("Infopanel"), nil

  local function walk(win)
    if IsKindOf(win, "InfopanelSection") and rawget(win, "idStrip") then
      section = win
    end
    for _, child in ipairs(win) do
      walk(child)
    end
  end

  if panel then
    walk(panel)
  end
end

Show(site)

local function Focus()
  return desktop:GetKeyboardFocus()
end

-- Presses and releases a button, with what a trigger adds to its name. Returns the focused window.
-- A press outside the panel could reach a menu: only the map may take one, to enter the panel.
local function Press(button, from_map)
  local focus = Focus()
  if
    not (focus and (focus:IsWithin(panel) or from_map and focus == GetInGameInterfaceModeDlg()))
  then
    Expect(false, button .. ": not pressed, the focus being out of the panel")
    return focus
  end

  if terminal.Shortcut("+" .. button, "gamepad", 0) ~= "break" then
    terminal.Shortcut(button, "gamepad", 0)
  end
  Sleep(50)
  terminal.Shortcut("-" .. button, "gamepad", 0)
  Sleep(150)

  return Focus()
end

local function Name(win)
  if not win then
    return "nothing"
  end

  local title = win.GetRolloverTitle and win:GetRolloverTitle() or ""

  return win.class .. " " .. TTranslate(title, win.context)
end

-- The look a focused strip button of the game has: its lit column, its halo, its rollover on its
-- left.
local function Lit(button)
  return button.IconColumn == 2
    and button.idRollover:GetVisible()
    and RolloverControl == button
    and RolloverWin
    and RolloverWin.box:maxx() <= button.box:minx() + 1
end

local function Close()
  CloseDialog("DomeTraits")
  SelectObj(false)
  for _, obj in ipairs { site, target, extender, factory, factory_built } do
    DoneObject(obj)
  end
end

local filter = section and WhenBuiltPanel.Control(panel, "traits_filter")

if not filter then
  Close()
  return "FAIL gamepad\nno When Built strip, or Filter by Traits button, on a dome site's infopanel"
end

local function Expected(press, want)
  local got = Press(press)

  Expect(got == want, press .. " focused " .. Name(got) .. ", want " .. Name(want))
  return got
end

local own, strip = panel.idMainButtons, section.idStrip

-- The site's own strip.
GetInGameInterfaceModeDlg():SetFocus()
local first = Press("DPadRight", true)
Expect(first == own[1], "Right on the map focused " .. Name(first) .. ", not the site's own strip")
Expect(Lit(own[1]), "the site's own focused button is not lit, or has no rollover on its left")
Expected("DPadRight", own[2])
Expected("DPadLeft", own[1])

local progress = Press("DPadDown")
Expect(progress ~= section, "no section between the site's own strip and the When Built header")

-- The way in, along the strip, and out.
Expected("DPadDown", section)
local buttons = table.icopy(strip)
buttons[#buttons + 1] = WhenBuiltPanel.DefaultButton(section)
Expect(#buttons == #strip + 1, "no Set as Default button on the dome site's section")

for _, button in ipairs(buttons) do
  Expected("DPadRight", button)
  Expect(Lit(button), Name(button) .. ": focused, it is not lit, or has no rollover on its left")
end
Expected("DPadRight", buttons[#buttons])
for i = #buttons - 1, 1, -1 do
  Expected("DPadLeft", buttons[i])
end
Expected("DPadLeft", section)
Expected("DPadRight", strip[1])

-- A, on Notify: on, then off.
Press("ButtonA")
Expect(WhenBuilt.View(site).notify, "A on the Notify button did not turn it on")
Press("ButtonA")
Expect(not WhenBuilt.View(site).notify, "a second A on the Notify button did not turn it off")

-- The site's shortcuts, from the strip.
local set = WhenBuilt.View(site).priority
local before = site.priority

Press("RightTrigger-DPadDown")
Expect(site.priority == before - 1, "RT and Down did not lower the site's construction priority")
Press("RightTrigger-DPadUp")
Expect(site.priority == before, "RT and Up did not raise the site's construction priority")

local working = site.ui_working
Press("RightTrigger-ButtonB")
Expect(site.ui_working ~= working, "RT and B did not switch the site's construction")
Press("RightTrigger-ButtonB")

Expect(
  WhenBuilt.View(site).priority == set and WhenBuilt.Get(site, "ui_working") == nil,
  "a shortcut of the site changed what the building gets"
)

local next_section = Press("DPadDown")
Expect(
  IsKindOf(next_section, "XSection")
    and next_section ~= section
    and next_section.box:miny() >= section.box:maxy(),
  "Down from the strip focused " .. Name(next_section) .. ", not the section under it"
)

local set_filter = { Coward = TraitFilterState.Negative }

WhenBuiltPanel.Params(site).traits_filter = set_filter
filter:SetFocus()
Press("ButtonY")

local dlg = GetDialog("DomeTraits")
Expect(
  dlg and dlg.context.WhenBuiltSetForAll,
  "Y on the Filter by Traits button did not open the dialog to set for all"
)
Expect(
  next(WhenBuilt.View(site).traits_filter),
  "Y on the Filter by Traits button cleared the filter"
)
CloseDialog("DomeTraits")
Sleep(300)

Expect(filter.window_state ~= "destroying", "the panel did not outlive the traits dialog")
filter:SetFocus()
Expect(Press("ButtonX") == filter, "X on the Filter by Traits button took its focus away")
Expect(
  not next(WhenBuilt.View(site).traits_filter),
  "X on the Filter by Traits button did not clear the filter"
)

-- The extender's site.
Show(extender)

local link = section and WhenBuiltPanel.Control(panel, "uplink_handle")
local uplink = section and WhenBuiltPanel.Control(panel, "uplink_handle", "target")
local pill = section and WhenBuiltPanel.UplinkPill(panel)

if not (section and link and pill) then
  Expect(false, "no strip, Link button or Uplink section on an extender site's infopanel")
else
  Expect(not pill.context, "the pill of an unlinked extender's site has a target")

  -- An open panel redraws itself every second: stopped, only what the mod announces redraws it.
  panel:DeleteThread("update")
  extender:InteractWithObject(target)
  Sleep(300)
  Expect(pill.context == target, "the target picked, the open panel's pill does not name it")

  section:SetFocus()
  Expected("DPadRight", section.idStrip[1])
  Expected("DPadRight", link)
  Expect(Lit(link), "the Link button: focused, it is not lit, or has no rollover on its left")
  Expected("DPadDown", WhenBuiltPanel.BuildAfterRow(panel))
  Expected("DPadDown", uplink)
  Expected("DPadRight", pill)

  -- The target completing under the focused pill.
  local hub = target:Complete(true)
  Sleep(300)
  Expect(
    pill.context == hub and Focus() == pill,
    "the target completing, the pill lost it, or lost the focus"
  )
  target = hub

  Expected("DPadLeft", uplink)
  Expected("DPadUp", WhenBuiltPanel.BuildAfterRow(panel))
  Expected("DPadUp", section)

  Press("ButtonA") -- On the header: nothing to act on.
  Expect(not extender.interaction_mode, "A on the header started the link mode")

  local reached = false
  for _, button in ipairs(section.idStrip) do
    local press = button.OnPress
    button.OnPress = function(...)
      reached = true
      return press(...)
    end
  end

  local centre = pill.box:Center()
  desktop:MouseEvent("OnMouseButtonDown", centre, "L", "gamepad")
  desktop:MouseEvent("OnMouseButtonUp", centre, "L", "gamepad")
  Expect(SelectedObj == target, "a click on the pill did not select the target")
  Expect(
    not reached and not extender.interaction_mode,
    "a click on the pill reached the strip, or started the link mode"
  )
end

-- Build After.
local other = PlaceConstructionSite(UICity, "PolymerPlant", point(200000, 670000), 0)

-- Shows the factory's site, and answers its row and the button in it.
local function ShowRow()
  Show(factory)
  local row = panel and WhenBuiltPanel.BuildAfterRow(panel)

  return row, row and GetFirstChildOfKind(row, "XTextButton", true)
end

local row, named = ShowRow()
Expect(row and named, "Build After: no row on a site's infopanel")

if row and named then
  local dlg = GetInGameInterfaceModeDlg()

  row:SetFocus()
  Press("ButtonA")
  Expect(WhenBuilt.IsPick(dlg.interaction_mode), "Build After: A started no pick")
  Expect(Focus() == dlg, "Build After: picking, the focus is on " .. Name(Focus()))

  -- As the cursor over the other site leaves it.
  dlg:UpdateInteractionObj(other, other:GetPos())
  dlg:InteractWithPos(other:GetPos(), "keep_control")
  Expect(factory.WhenBuiltAfter == other.handle, "Build After: A over a site did not take it")
  Expect(not dlg.interaction_mode, "Build After: the pick goes on once a site is taken")

  row, named = ShowRow()
  row:SetFocus()
  Expected("DPadRight", named)
  Expect(RolloverControl == named and RolloverWin, "Build After: the button has no rollover")
  Expected("DPadLeft", row)

  Press("ButtonX")
  Expect(factory.ui_working and not factory.WhenBuiltAfter, "Build After: X did not clear")

  WhenBuiltPanel.Click(row)
  dlg:UpdateInteractionObj(other, other:GetPos())
  dlg:InteractWithPos(other:GetPos())
  row, named = ShowRow()
  row:SetFocus()
  Expected("DPadRight", named)
  Press("ButtonA")
  Expect(SelectedObj == other, "Build After: A on the button did not select the other site")
  Expect(not dlg.interaction_mode, "Build After: the button started a pick")
end
SelectObj()
DoneObject(other)

-- The Work Shifts title, on the built factory's panel, then on its site's: where each press lands.
local PRESSES = {
  { "DPadUp", "row" }, -- From the row under it.
  { "DPadRight" },
  { "DPadLeft" },
  { "ButtonA" },
  { "ButtonX" },
  { "ButtonY" },
  { "DPadDown" },
}

local function TitlePath(obj)
  Show(obj)

  local found = panel and WhenBuiltPanel.ShiftsTitles(panel)[1]
  if not found then
    return "no title"
  end

  local path = {}
  for _, press in ipairs(PRESSES) do
    found[press[2] or "title"]:SetFocus()

    local focus = Press(press[1])

    path[#path + 1] = press[1]
      .. " "
      .. (focus == found.title and "title" or focus == found.row and "row" or Name(focus))
  end

  found.title:SetFocus()
  Sleep(150)
  path[#path + 1] = "rollover "
    .. tostring(RolloverControl == found.title and RolloverWin ~= false)
    .. " "
    .. TTranslate(found.title:GetRolloverHintGamepad() or "", obj)
  return table.concat(path, ", ")
end

local built_path, before = TitlePath(factory_built), ValueToLuaCode(WhenBuilt.Stored(factory))
local site_path = TitlePath(factory)

Expect(
  site_path == built_path and site_path:find("DPadUp title", 1, true),
  "the Work Shifts title: " .. site_path .. "; on the built factory: " .. built_path
)
Expect(
  ValueToLuaCode(WhenBuilt.Stored(factory)) == before,
  "a press on the Work Shifts title changed what the building gets"
)

-- The bells.
local AI, AMPLIFY = "MachinePartsFactory_FactoryAI", "MachinePartsFactory_Amplify"
local AUTOMATION = "MachinePartsFactory_Automation"
UIColony:UnlockUpgrade(AI)
UIColony:UnlockUpgrade(AMPLIFY)
UIColony:LockUpgrade(AUTOMATION)
WhenBuiltPanel.SetLevel("All")
WhenBuilt.Set(factory, "queued_upgrades", { [AI] = true })
factory_built:ConstructUpgrade(AI)

for _, obj in ipairs { factory, factory_built } do
  local name = obj == factory and "a site's bell: " or "a building's bell: "
  Show(obj)

  local bell, dimmed = WhenBuiltPanel.Bell(panel, AI), WhenBuiltPanel.Bell(panel, AMPLIFY)
  Expect(bell and dimmed, name .. "missing")

  if bell and dimmed then
    local row = bell.parent
    local function Asked(id)
      local source = obj == factory and WhenBuilt.View(obj) or obj
      return (source.notify_upgrades or empty_table)[id] or false
    end
    local function Coming()
      return obj == factory and WhenBuilt.View(obj).queued_upgrades[AI]
        or obj == factory_built and obj:IsUpgradeBeingConstructed(AI)
    end

    -- The pointer enters a bell before its row.
    desktop:SetLastMouseTarget(false)
    desktop:SetLastMouseTarget(bell, bell.box:Center())
    Expect(
      bell.idShine:GetVisible() and not row.idRolloverBack:GetVisible(),
      name .. "under the pointer, it is not lit, or its row is"
    )
    desktop:SetLastMouseTarget(row, row.box:Center())
    Expect(row.idRolloverBack:GetVisible(), name .. "left for its row, the row is not lit")
    desktop:SetLastMouseTarget(false)

    row:SetFocus()
    Expected("DPadRight", bell)
    Expect(
      bell.idShine:GetVisible() and RolloverControl == bell and RolloverWin,
      name .. "focused, it is not lit, or has no rollover"
    )
    Expect(not row.idRolloverBack:GetVisible(), name .. "focused, its row is still lit")
    Press("ButtonA")
    Expect(Asked(AI) and Coming(), name .. "A did not ask, or changed the upgrade")
    Press("ButtonA")
    Expect(not Asked(AI) and Coming(), name .. "a second A still asks, or changed the upgrade")
    Press("ButtonX")
    Expect(not Asked(AI), name .. "X, which it does not hint, asks")
    Expected("DPadLeft", row)
    Expected("DPadRight", bell)

    local below = Press("DPadDown")
    Expect(
      below and below.parent == row.parent and below ~= row and below.box:miny() >= row.box:maxy(),
      name .. "Down focused " .. Name(below) .. ", not the next upgrade's row"
    )

    dimmed.parent:SetFocus()
    Press("DPadRight")
    if Focus() == dimmed then
      Press("ButtonA")
    end
    Expect(not Asked(AMPLIFY), name .. "disabled, it asked")
  end

  -- An upgrade not researched.
  local locked = WhenBuiltPanel.UpgradeRow(panel, obj, AUTOMATION)
  name = obj == factory and "a site's locked upgrade: " or "a building's locked upgrade: "
  Expect(locked and rawget(locked, "WhenBuiltLocked"), name .. "no row")

  if locked then
    local function Is(queued, asked, press)
      local source = WhenBuilt.Source(obj)
      local got_queued = WhenBuilt.Queued(source, AUTOMATION)
      local got_asked = (source.notify_upgrades or empty_table)[AUTOMATION] or false

      Expect(
        got_queued == queued and got_asked == asked,
        name .. press .. ", queued " .. tostring(got_queued) .. ", asked " .. tostring(got_asked)
      )
    end

    locked:SetFocus()
    Press("ButtonA")
    Is(true, false, "A")
    Expected("DPadRight", WhenBuiltPanel.Bell(locked, AUTOMATION))
    Press("ButtonA")
    Is(true, true, "A on its bell")
    Expected("DPadLeft", locked)
    Press("ButtonA")
    Is(false, false, "A again")
  end
end
WhenBuiltPanel.SetLevel("Known Techs")

Close()

return #failures == 0 and "PASS gamepad" or "FAIL gamepad\n" .. table.concat(failures, "\n")
