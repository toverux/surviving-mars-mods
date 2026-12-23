-- The traits filter on a Dome's or a Habitat's site (tools/game.sh smoke): its button opens the
-- game's DomeTraits dialog on the site. Three Dome sites and a Micro-G Habitat site, quarantined, a
-- Passage Hub site, which has no filter but joins their label, and a built Dome:
--   dialog    the button opens the dialog on the site, without PREVIOUS/NEXT DOME (a built Dome's
--             has them), every colonist count at 0; while it is open the site carries traits_filter
--             and labels and nothing else new; opening lifts the quarantine on the clicked site
--             only, and its Immigration row shows it once the dialog closes.
--   apply     APPLY on a category page stores that category's edits only, and the button tells 1
--             trait set; CLOSE with an unapplied edit asks: Discard leaves the stored filter, Apply
--             stores it whole. The site completes into a Dome holding that filter.
--   rollover  a trait's rollover has no "select colonists" line on a site's dialog, and has it on a
--             built Dome's.
--   guard     a double-click and the gamepad's X on a trait do nothing on a site's dialog, and open
--             the Command Center on a built Dome's.
--   closes    the site holds neither field after CLOSE, BACK then CLOSE (Escape twice from a
--             category page), and a CloseDialog from outside.
--   clear     a right click, a Ctrl+right click and the gamepad's X clear the clicked site's filter
--             alone, never touching its Immigration, and do nothing on an empty filter; the clear
--             hint lines show only while a filter is set. X goes through the button's own shortcut
--             handler, where a bare Y never clears.
--   all       Ctrl+click and the gamepad's Y open the dialog to set for all, its header and APPLY
--             naming it, the site carrying only the plain dialog's fields, the quarantine lifting
--             on the clicked site only; its APPLY is greyed with identical filters, enabled with
--             differing ones (a trait's state alone included) and no edit, and greyed once
--             applied; CLOSE asks only about an edit not applied; APPLY on the main page and on a
--             category page sets the filter it makes on every Dome site and on the Micro-G Habitat
--             site, never on the Passage Hub site or the built Dome. A plain dialog keeps the
--             game's APPLY and its rule.
--   habitat   the Micro-G Habitat site's button opens the same dialog on it, lifting its
--             quarantine; set for all from there, APPLY reaches the Dome sites.

local M = WhenBuilt
local Positive, Negative = TraitFilterState.Positive, TraitFilterState.Negative

local failures, notes = {}, {}
local function Expect(ok, text)
  if not ok then
    failures[#failures + 1] = text
  end
end

-- Polls cond in real time (the dialog pauses game time) for at most two seconds.
local function WaitFor(cond)
  for _ = 1, 40 do
    local found = cond()

    if found then
      return found
    end
    Sleep(50)
  end
  return cond()
end

local function Dialog()
  return GetDialog("DomeTraits")
end

local function Closed()
  return not Dialog()
end

-- The site's raw fields, whose names the dialog may add.
local function Fields(site)
  local fields = {}
  for key in pairs(site) do
    fields[key] = true
  end
  return fields
end

local function Holds(site)
  return rawget(site, "traits_filter") ~= nil or rawget(site, "labels") ~= nil
end

-- The site's Filter by Traits button and Immigration row, in a section built off screen.
local function Open(site)
  local window = WhenBuiltPanel.Open(site)

  return window,
    WhenBuiltPanel.Control(window, "traits_filter"),
    WhenBuiltPanel.Control(window, "accept_colonists")
end

-- The dialog's filter rows: the categories, or a category page's traits.
local function Controls(dlg)
  local found = {}
  local function walk(win)
    if IsKindOf(win, "PropDomeFilter") then
      found[#found + 1] = win
    end
    for _, child in ipairs(win) do
      walk(child)
    end
  end
  walk(dlg)
  return found
end

local function Control(dlg, field, value)
  for _, ctrl in ipairs(Controls(dlg)) do
    if ctrl.prop_meta[field] == value then
      return ctrl
    end
  end
end

-- Opens a category page as a click does.
local function Page(dlg, category)
  local ctrl = WaitFor(function()
    return Control(dlg, "id", category)
  end)

  Expect(ctrl, "no " .. category .. " category in the dialog")
  if ctrl then
    ctrl:OnMouseButtonDown(nil, "L")
  end
  return WaitFor(function()
    return Control(dlg, "value", category == "Positive" and "Enthusiast" or "Coward")
  end)
end

-- Returns to the categories as BACK does.
local function Back(dlg)
  dlg:OnShortcut("Escape", "keyboard")
  return WaitFor(function()
    return Control(dlg, "id", "Positive")
  end)
end

local function Press(dlg, trait, shortcut)
  local ctrl = Control(dlg, "value", trait)

  Expect(ctrl, "no " .. trait .. " row on its page")
  if ctrl then
    ctrl:OnShortcut(shortcut, "gamepad")
  end
end

-- Runs the dialog's action, waiting for one its bar spawns on its first layout (CLOSE).
local function Action(dlg, id)
  local action = WaitFor(function()
    return dlg:ActionById(id)
  end)

  if action then
    action:OnAction(dlg)
  end
  return action
end

-- CLOSE asks through WaitQuestion when an edit is not applied: answer stands in for the player.
local function CloseAnswering(dlg, answer)
  local wait, asked = WaitQuestion, false
  WaitQuestion = function()
    asked = true
    return answer
  end
  Action(dlg, "close")
  local closed = WaitFor(Closed)
  WaitQuestion = wait
  return asked, closed
end

local function Stored(site)
  return M.Get(site, "traits_filter") or empty_table
end

local Same = table.equal_values

-- The header as the dialog draws it.
local function Header(dlg)
  local text = ""
  local function walk(win)
    if IsKindOf(win, "XText") and win.TextStyle == "DomeName" then
      text = win.text
    end
    for _, child in ipairs(win) do
      walk(child)
    end
  end
  walk(dlg)
  return text
end

-- Whether the dialog's APPLY is enabled, on the page it shows.
local function Enabled(dlg)
  local apply = dlg:ActionById("apply")
  return apply and apply:ActionState(dlg) ~= "disabled"
end

local function Hints(button, obj)
  return TTranslate(button:GetRolloverHint(), obj), TTranslate(button:GetRolloverHintGamepad(), obj)
end

local function Show(filter)
  return (ValueToLuaCode(filter):gsub("%s+", " "))
end

local site = PlaceConstructionSite(UICity, "DomeMedium", point(200000, 760000), 0)
local other = PlaceConstructionSite(UICity, "DomeMedium", point(350000, 760000), 0)
local third = PlaceConstructionSite(UICity, "DomeBasic", point(350000, 860000), 0)
local micro = PlaceConstructionSite(UICity, "MicroGHabitat", point(200000, 860000), 0)
local hub = PlaceConstructionSite(UICity, "PassageHub", point(500000, 860000), 0)
for _, obj in ipairs { site, other, third, micro } do
  WhenBuiltPanel.Params(obj).accept_colonists = false
end

local dome = PlaceConstructionSite(UICity, "DomeBasic", point(500000, 760000), 0):Complete(true)
Sleep(1000) -- Game time: the built Dome joins Community in its GameInit.

-- Expects a set for all's APPLY to have left filter on every site it reaches, and nothing else.
local function ExpectApplied(filter, what)
  local reached = { ["Medium Dome"] = other, ["Basic Dome"] = third, Habitat = micro }

  for name, obj in sorted_pairs(reached) do
    Expect(
      Same(Stored(obj), filter),
      what .. " left the " .. name .. " site at " .. Show(Stored(obj))
    )
  end
  Expect(next(Stored(hub)) == nil, what .. " reached the Passage Hub site")
  Expect(next(dome.traits_filter) == nil, what .. " reached the built Dome")
end

-- IsMassUIModifierPressed reads Ctrl through terminal.IsKeyPressed: a keystroke elsewhere on the
-- machine can hold the real one.
local pressed = terminal.IsKeyPressed
terminal.IsKeyPressed = function(key)
  if key == const.vkControl then
    return false
  end
  return pressed(key)
end

local ok, err = pcall(function()
  -- dialog
  local window, button, immigration = Open(site)

  Expect(button, "dialog: no Filter by Traits button")
  Expect(
    WhenBuiltPanel.TraitsSet(button) == "0",
    "dialog: with no filter, the button's rollover does not tell 0 traits set"
  )

  local before = Fields(site)

  WhenBuiltPanel.Click(button)
  local dlg = Dialog()

  Expect(dlg and dlg.context.dome == site, "dialog: the button did not open the dialog on the site")

  local added = {}
  for key in pairs(Fields(site)) do
    if not before[key] then
      added[#added + 1] = key
    end
  end
  table.sort(added)
  Expect(
    table.concat(added, " ") == "labels traits_filter",
    "dialog: the open site carries " .. table.concat(added, " ")
  )
  Expect(
    not dlg:ActionById("prev") and not dlg:ActionById("next"),
    "dialog: PREVIOUS/NEXT DOME on a site"
  )

  local counts = TTranslate(dlg.context:GetDomeSubtitleValues(), dlg.context)

  Expect(not counts:find("[1-9]"), "dialog: colonist counts " .. counts)
  Expect(
    M.Get(site, "accept_colonists") == true and M.Get(other, "accept_colonists") == false,
    "dialog: the quarantine lift is not on the clicked site alone"
  )

  -- apply: an unapplied Flaws edit, then APPLY on the Perks page.
  Page(dlg, "Negative")
  Press(dlg, "Coward", "DPadRight")
  Expect(Back(dlg), "closes: BACK did not return to the categories")
  Expect(Holds(site) and Dialog() == dlg, "closes: BACK closed the dialog")

  Page(dlg, "Positive")
  Press(dlg, "Enthusiast", "DPadLeft")

  -- rollover
  local enthusiast = Control(dlg, "value", "Enthusiast")
  Expect(
    enthusiast
      and (enthusiast:GetRolloverHint() or "") == ""
      and TGetID(enthusiast:GetRolloverHintGamepad()) == 7580,
    "rollover: a site's trait rollover still offers to select colonists"
  )

  -- guard
  if enthusiast then
    enthusiast:OnMouseButtonDoubleClick(nil, "L")
    enthusiast:OnShortcut("ButtonX", "gamepad")
  end
  Sleep(100)
  Expect(Dialog() == dlg and not GetCommandCenterDialog(), "guard: a site's double-click acted")

  Action(dlg, "apply")
  local stored = Stored(site)
  Expect(
    Same(stored, { Enthusiast = Positive }),
    "apply: a category page's APPLY stored " .. Show(stored)
  )
  window:delete()

  window, button, immigration = Open(site)
  Expect(
    button and WhenBuiltPanel.TraitsSet(button) == "1",
    "apply: the button's rollover does not tell 1 trait set"
  )

  Back(dlg)
  local asked, closed = CloseAnswering(dlg, "cancel")

  Expect(asked and closed, "apply: CLOSE with an unapplied edit did not ask, or stayed open")
  Expect(Same(Stored(site), { Enthusiast = Positive }), "apply: Discard changed the filter")
  Expect(not Holds(site), "closes: the site keeps the dialog's fields after CLOSE")

  Sleep(100) -- ObjModified redraws on the next frame.
  Expect(
    immigration and TGetID(immigration:GetTitle()) == 8735, -- Accepts Colonists
    "dialog: the Immigration row does not show the lift after the dialog closed"
  )
  window:delete()

  -- CLOSE answering Apply stores the whole filter.
  window, button = Open(site)
  WhenBuiltPanel.Click(button)
  dlg = Dialog()
  Page(dlg, "Negative")
  Press(dlg, "Coward", "DPadRight")
  Back(dlg)
  asked, closed = CloseAnswering(dlg, "ok")
  stored = Stored(site)
  Expect(asked and closed, "apply: CLOSE did not ask, or stayed open")
  Expect(
    Same(stored, { Enthusiast = Positive, Coward = Negative }),
    "apply: Apply on CLOSE stored " .. Show(stored)
  )

  -- The close from outside.
  WhenBuiltPanel.Click(button)
  CloseDialog("DomeTraits")
  Expect(not Holds(site), "closes: the site keeps the dialog's fields after a CloseDialog")
  window:delete()

  -- Escape twice from a category page: BACK, then CLOSE.
  window, button = Open(site)
  WhenBuiltPanel.Click(button)
  dlg = Dialog()
  Page(dlg, "Positive")
  Back(dlg)
  dlg:OnShortcut("Escape", "keyboard")
  Expect(WaitFor(Closed), "closes: Escape on the categories did not close the dialog")
  Expect(not Holds(site), "closes: the site keeps the dialog's fields after BACK then CLOSE")
  window:delete()

  -- A built Dome's dialog: PREVIOUS/NEXT, the rollover line, and the double-click and X.
  for _, gesture in ipairs { "double-click", "X" } do
    dome:OpenFilterTraits("Positive")
    dlg = Dialog()
    Expect(
      dlg:ActionById("prev") and dlg:ActionById("next"),
      "dialog: no PREVIOUS/NEXT DOME on a built Dome"
    )

    local ctrl = WaitFor(function()
      return Control(dlg, "value", "Enthusiast")
    end)

    Expect(
      ctrl and TGetID(ctrl:GetRolloverHint()) == 7777,
      "rollover: a built Dome's trait rollover lost its select line"
    )
    if ctrl and gesture == "X" then
      ctrl:OnShortcut("ButtonX", "gamepad")
    elseif ctrl then
      ctrl:OnMouseButtonDoubleClick(nil, "L")
    end
    Expect(
      WaitFor(function()
        return GetCommandCenterDialog() and Closed()
      end),
      "guard: a built Dome's " .. gesture .. " did not open the Command Center"
    )
    CloseCommandCenter()
    CloseDialog("DomeTraits")
  end

  -- The site completes into a Dome holding the stored filter.
  local built = site:Complete(true)
  site = nil
  Sleep(1000) -- The apply waits for GameInit, in game time.
  Expect(Same(built.traits_filter, stored), "apply: the Dome holds " .. Show(built.traits_filter))
  notes[#notes + 1] = "built Dome's traits_filter " .. Show(built.traits_filter)
  DoneObject(built)

  -- clear, on the other site: a right click, then on an empty filter.
  local label = M.LabelSites(other, "DomeBuildings")
  Expect(
    #label == 4
      and table.find(label, other)
      and table.find(label, third)
      and table.find(label, micro)
      and table.find(label, hub),
    "all: the label is not the two Dome sites, the Micro-G Habitat site, and the Passage Hub site"
  )

  WhenBuiltPanel.Params(other).traits_filter = { Coward = Negative }
  WhenBuiltPanel.Params(third).traits_filter = { Coward = Negative }
  window, button = Open(other)

  local hint, hint_gamepad = Hints(button, other)
  Expect(
    hint:find("Clear filter", 1, true) and hint_gamepad:find("Clear filter", 1, true),
    "clear: no clear line with a filter set: " .. hint .. " / " .. hint_gamepad
  )
  notes[#notes + 1] = "hints, a filter set: " .. hint .. " / " .. hint_gamepad

  WhenBuiltPanel.Click(button, { right = true })
  Expect(
    next(Stored(other)) == nil and Same(Stored(third), { Coward = Negative }),
    "clear: a right click did not clear the clicked site's filter alone"
  )
  window:delete()

  window, button = Open(other)
  hint, hint_gamepad = Hints(button, other)
  Expect(
    not hint:find("Clear filter", 1, true) and not hint_gamepad:find("Clear filter", 1, true),
    "clear: a clear line with no filter set: " .. hint .. " / " .. hint_gamepad
  )
  notes[#notes + 1] = "hints, none set: " .. hint .. " / " .. hint_gamepad

  -- An edit writes a new copy_params (WhenBuiltPanel.Params).
  WhenBuiltPanel.Params(other).traits_filter = {}
  local params = other.copy_params
  WhenBuiltPanel.Click(button, { right = true })
  WhenBuiltPanel.Click(button, { button = "X" })
  Expect(other.copy_params == params, "clear: a clear acted on an empty filter")

  -- A Ctrl+right click, then the gamepad's X.
  WhenBuiltPanel.Params(other).traits_filter = { Coward = Negative }
  WhenBuiltPanel.Click(button, { ctrl = true, right = true })
  Expect(
    next(Stored(other)) == nil and Same(Stored(third), { Coward = Negative }),
    "clear: a Ctrl+right click cleared more than the clicked site's filter"
  )

  -- X by the button's own shortcut handler, as the game gives a strip button only Y.
  WhenBuiltPanel.Params(other).traits_filter = { Coward = Negative }
  Expect(
    button:OnShortcut("ButtonX", "gamepad") == "break" and next(Stored(other)) == nil,
    "clear: the button's shortcut handler did not take the gamepad's X to clear the filter"
  )
  Expect(M.Get(other, "accept_colonists") == false, "clear: a clear touched the site's Immigration")

  -- A Y sent with no press before it, which XButton would take for a right click.
  WhenBuiltPanel.Params(other).traits_filter = { Coward = Negative }
  Expect(
    button:OnShortcut("ButtonY", "gamepad") == "break"
      and Same(Stored(other), { Coward = Negative })
      and Dialog()
      and Dialog().context.WhenBuiltSetForAll,
    "clear: the gamepad's Y did not open the dialog to set for all, or cleared the filter"
  )
  CloseDialog("DomeTraits")
  WhenBuiltPanel.Params(other).accept_colonists = false

  -- all: identical filters grey APPLY TO ALL SITES, and the plain dialog keeps the game's APPLY.
  WhenBuiltPanel.Params(other).traits_filter = { Enthusiast = Positive }
  WhenBuiltPanel.Params(third).traits_filter = { Enthusiast = Positive }
  WhenBuiltPanel.Params(micro).traits_filter = { Enthusiast = Positive }
  before = Fields(other)
  WhenBuiltPanel.Click(button, { ctrl = true })
  dlg = Dialog()
  Expect(dlg and dlg.context.dome == other, "all: Ctrl+click did not open the dialog on the site")

  added = {}
  for key in pairs(Fields(other)) do
    if not before[key] then
      added[#added + 1] = key
    end
  end
  table.sort(added)
  Expect(
    table.concat(added, " ") == "labels traits_filter",
    "all: the open site carries " .. table.concat(added, " ")
  )
  notes[#notes + 1] = "set for all, the site's new fields: " .. table.concat(added, " ")

  Expect(
    WaitFor(function()
      return Header(dlg):find("Set for all Dome/Habitat sites", 1, true)
    end),
    "all: the header reads " .. Header(dlg)
  )
  Expect(
    TGetID(dlg:ActionById("apply").ActionName) == 594802000054,
    "all: APPLY does not read APPLY TO ALL SITES"
  )
  Expect(
    M.Get(other, "accept_colonists") == true
      and M.Get(third, "accept_colonists") == false
      and M.Get(micro, "accept_colonists") == false,
    "all: the quarantine lift is not on the clicked site alone"
  )
  Expect(not Enabled(dlg), "all: APPLY TO ALL SITES enabled with identical filters")
  WhenBuiltPanel.Params(third).traits_filter = { Enthusiast = Negative }
  Expect(Enabled(dlg), "all: APPLY TO ALL SITES greyed with a trait's state differing")
  WhenBuiltPanel.Params(third).traits_filter = { Enthusiast = Positive }
  WhenBuiltPanel.Params(micro).traits_filter = nil
  Expect(Enabled(dlg), "all: APPLY TO ALL SITES greyed with the Habitat site's filter differing")
  CloseDialog("DomeTraits")

  WhenBuiltPanel.Params(third).traits_filter = nil
  WhenBuiltPanel.Click(button)
  dlg = Dialog()
  Expect(
    TGetID(dlg:ActionById("apply").ActionName) == 5447 and not Enabled(dlg),
    "all: the plain dialog's APPLY is not the game's, greyed with no edit"
  )
  CloseDialog("DomeTraits")

  -- The gamepad's Y: enabled with differing filters and no edit, CLOSE not asking.
  WhenBuiltPanel.Click(button, { button = "Y" })
  dlg = Dialog()
  Expect(
    dlg and TGetID(dlg:ActionById("apply").ActionName) == 594802000054,
    "all: the gamepad's Y did not open the dialog to set for all"
  )
  Expect(Enabled(dlg), "all: APPLY TO ALL SITES greyed with differing filters and no edit")
  asked, closed = CloseAnswering(dlg, "cancel")
  Expect(not asked and closed, "all: CLOSE asked with no edit, or stayed open")

  -- APPLY on the main page.
  WhenBuiltPanel.Click(button, { button = "Y" })
  dlg = Dialog()
  Action(dlg, "apply")
  ExpectApplied({ Enthusiast = Positive }, "all: APPLY")
  Expect(not Enabled(dlg), "all: APPLY TO ALL SITES enabled once applied")

  -- APPLY on a category page: the site's filter with that page's traits, an edit on another page
  -- left out.
  WhenBuiltPanel.Params(third).traits_filter = { Coward = Negative, Enthusiast = Negative }
  local held = {}
  for _, obj in ipairs { other, third } do
    held[obj] = Show(Stored(obj))
  end

  -- Positive, Negative, then neutral: the game's CLOSE rule compares the traits alone.
  Page(dlg, "Positive")
  Press(dlg, "Enthusiast", "DPadRight")
  Press(dlg, "Enthusiast", "DPadRight")
  Expect(
    dlg.context.filter.Enthusiast == nil,
    "all: two DPadRight did not take Enthusiast to neutral: " .. Show(dlg.context.filter)
  )
  Back(dlg)
  Page(dlg, "Negative")
  Press(dlg, "Coward", "DPadRight")
  Expect(Enabled(dlg), "all: APPLY TO ALL SITES greyed on a category page with an edit")
  Action(dlg, "apply")

  local want = { Enthusiast = Positive, Coward = Negative }
  ExpectApplied(want, "all: a category page's APPLY")
  Expect(not Enabled(dlg), "all: APPLY TO ALL SITES enabled on a category page once applied")
  for _, obj in ipairs { other, third } do
    notes[#notes + 1] = string.format(
      "category APPLY TO ALL SITES, %s site: %s -> %s",
      obj == other and "clicked" or "other",
      held[obj],
      Show(Stored(obj))
    )
  end

  Back(dlg)
  asked, closed = CloseAnswering(dlg, "cancel")
  Expect(asked and closed, "all: CLOSE with an edit not applied did not ask, or stayed open")
  Expect(not Holds(other), "all: the site keeps the dialog's fields after CLOSE")
  window:delete()

  -- habitat: the plain dialog, then the one to set for all.
  for _, obj in ipairs { other, third } do
    WhenBuiltPanel.Params(obj).traits_filter = nil
  end
  WhenBuiltPanel.Params(other).accept_colonists = false
  window, button = Open(micro)
  Expect(button, "habitat: no Filter by Traits button on a Micro-G Habitat site")

  WhenBuiltPanel.Click(button)
  dlg = Dialog()
  Expect(dlg and dlg.context.dome == micro, "habitat: a click did not open the dialog on the site")
  Expect(M.Get(micro, "accept_colonists") == true, "habitat: the quarantine did not lift")
  CloseDialog("DomeTraits")
  Expect(not Holds(micro), "habitat: the site keeps the dialog's fields once closed")

  WhenBuiltPanel.Click(button, { ctrl = true })
  dlg = Dialog()
  Expect(
    WaitFor(function()
      return Header(dlg):find("Set for all Dome/Habitat sites", 1, true)
    end),
    "habitat: the header reads " .. Header(dlg)
  )
  Action(dlg, "apply")
  ExpectApplied(want, "habitat: APPLY")
  Expect(M.Get(other, "accept_colonists") == false, "habitat: APPLY lifted a Dome's quarantine")
  CloseDialog("DomeTraits")
  window:delete()
end)
terminal.IsKeyPressed = pressed

Expect(ok, "error: " .. tostring(err))
CloseCommandCenter()
CloseDialog("DomeTraits")
for _, obj in pairs { site, other, third, micro, hub, dome } do
  if IsValid(obj) then
    DoneObject(obj)
  end
end

return (#failures == 0 and "PASS filter" or "FAIL filter\n" .. table.concat(failures, "\n"))
  .. (#notes > 0 and "\n" .. table.concat(notes, "\n") or "")
