-- The When Built strip under a gamepad, on a dome site's own infopanel, each press sent as the game
-- receives a controller's (terminal.Shortcut), its focus read after each:
--   the way in    Down from the site's own strip reaches the When Built header, whose Right enters
--                 the strip and follows it to its last button, whose Left goes back to the header,
--                 and whose buttons' Down leaves for the next section.
--   a button      focused, it is lit and its rollover opens beside it, as the site's own; A steps
--                 its setting on the site.
--   the site      Right on the map still enters the site's own strip and follows it; RT with the
--                 D-pad and with B still act on the site's construction, whatever button has the
--                 focus.

local failures = {}
local function Expect(ok, text)
  if not ok then
    failures[#failures + 1] = text
  end
end

local site = PlaceConstructionSite(UICity, "DomeBasic", point(200000, 760000), 0)

-- With the game's window in the background, the desktop drops every focus's effects.
local desktop = terminal.desktop
local background = desktop.inactive
if background then
  desktop:OnSystemActivate()
end

GetInGameInterface():SetMode("selection")
SelectObj(site)
Sleep(500)

local panel = GetDialog("Infopanel")
local section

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
  SelectObj(false)
  DoneObject(site)
  if background then
    desktop:OnSystemInactivate()
  end
end

if not section then
  Close()
  return "FAIL gamepad\nno When Built strip on a dome site's infopanel"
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
for _, button in ipairs(strip) do
  Expected("DPadRight", button)
  Expect(Lit(button), Name(button) .. ": focused, it is not lit, or has no rollover on its left")
end
Expected("DPadRight", strip[#strip])
for i = #strip - 1, 1, -1 do
  Expected("DPadLeft", strip[i])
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

Close()

return #failures == 0 and "PASS gamepad" or "FAIL gamepad\n" .. table.concat(failures, "\n")
