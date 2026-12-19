-- The dome traits filter on a site (tools/game.sh smoke): its row opens the game's DomeTraits
-- dialog on the site. Two Dome sites, quarantined, and a second built Dome:
--   dialog    the row opens the dialog on the site, without PREVIOUS/NEXT DOME (a built Dome's has
--             them), every colonist count at 0; while it is open the site carries traits_filter and
--             labels and nothing else new; opening lifts the quarantine on the clicked site only,
--             and its Immigration row shows it once the dialog closes.
--   apply     APPLY on a category page stores that category's edits only, and the row reads
--             "1 set"; CLOSE with an unapplied edit asks: Discard leaves the stored filter, Apply
--             stores it whole. The site completes into a Dome holding that filter.
--   gestures  Ctrl+click opens the same dialog; a right click and the gamepad's Y do nothing.
--   rollover  a trait's rollover has no "select colonists" line on a site's dialog, and has it on a
--             built Dome's.
--   guard     a double-click and the gamepad's X on a trait do nothing on a site's dialog, and open
--             the Command Center on a built Dome's.
--   closes    the site holds neither field after CLOSE, BACK then CLOSE (Escape twice from a
--             category page), and a CloseDialog from outside.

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

-- The site's Filter by Traits and Immigration rows, in a section built off screen.
local function Rows(site)
  local window, filter, immigration = XWindow:new({}, terminal.desktop), nil, nil

  sectionConstructionSite.WhenBuiltAddSections(window, site)

  local function walk(win)
    if IsKindOf(win, "InfopanelActiveSection") then
      if TGetID(win:GetTitle()) == 362 then
        filter = win
      elseif TGetID(win:GetRolloverTitle()) == 364 then
        immigration = win
      end
    end
    for _, child in ipairs(win) do
      walk(child)
    end
  end
  walk(window)

  return window, filter, immigration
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

local function Action(dlg, id)
  local action = dlg:ActionById(id)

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

local function Same(a, b)
  return table.is_subset(a, b) and table.is_subset(b, a)
end

local site = PlaceConstructionSite(UICity, "DomeMedium", point(200000, 760000), 0)
local other = PlaceConstructionSite(UICity, "DomeMedium", point(350000, 760000), 0)
M.Params(site).accept_colonists = false
M.Params(other).accept_colonists = false

local dome = PlaceConstructionSite(UICity, "DomeBasic", point(500000, 760000), 0):Complete(true)
Sleep(1000) -- Game time: the built Dome joins Community in its GameInit.

local ok, err = pcall(function()
  -- dialog
  local window, row, immigration = Rows(site)

  Expect(row, "dialog: no Filter by Traits row")
  local before = Fields(site)

  row:OnActivate(site, false)
  local dlg = Dialog()

  Expect(dlg and dlg.context.dome == site, "dialog: the row did not open the dialog on the site")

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
    "apply: a category page's APPLY stored " .. ValueToLuaCode(stored):gsub("%s+", " ")
  )
  window:delete()

  window, row, immigration = Rows(site)
  Expect(
    row and TGetID(row:GetTitleRight()) == 594802000049,
    "apply: the row does not read <count> set"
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
  window, row = Rows(site)
  row:OnActivate(site, false)
  dlg = Dialog()
  Page(dlg, "Negative")
  Press(dlg, "Coward", "DPadRight")
  Back(dlg)
  asked, closed = CloseAnswering(dlg, "ok")
  stored = Stored(site)
  Expect(asked and closed, "apply: CLOSE did not ask, or stayed open")
  Expect(
    Same(stored, { Enthusiast = Positive, Coward = Negative }),
    "apply: Apply on CLOSE stored " .. ValueToLuaCode(stored):gsub("%s+", " ")
  )

  -- gestures, and the close from outside.
  local held = IsMassUIModifierPressed
  IsMassUIModifierPressed = function()
    return true
  end
  local opened = pcall(row.OnActivate, row, site, false)
  IsMassUIModifierPressed = held
  dlg = Dialog()
  Expect(opened and dlg and dlg.context.dome == site, "gestures: Ctrl+click did not open it")

  CloseDialog("DomeTraits")
  Expect(not Holds(site), "closes: the site keeps the dialog's fields after a CloseDialog")

  row:OnAltActivate(site, false)
  row:OnAltActivate(site, true)
  Expect(
    Closed() and Same(Stored(site), stored),
    "gestures: a right click or the gamepad's Y acted"
  )
  window:delete()

  -- Escape twice from a category page: BACK, then CLOSE.
  window, row = Rows(site)
  row:OnActivate(site, false)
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
  Expect(
    Same(built.traits_filter, stored),
    "apply: the Dome holds " .. ValueToLuaCode(built.traits_filter):gsub("%s+", " ")
  )
  notes[#notes + 1] = "built Dome's traits_filter "
    .. ValueToLuaCode(built.traits_filter):gsub("%s+", " ")
  DoneObject(built)
end)

Expect(ok, "error: " .. tostring(err))
CloseCommandCenter()
CloseDialog("DomeTraits")
for _, obj in pairs { site, other, dome } do
  if IsValid(obj) then
    DoneObject(obj)
  end
end

return (#failures == 0 and "PASS filter" or "FAIL filter\n" .. table.concat(failures, "\n"))
  .. (#notes > 0 and "\n" .. table.concat(notes, "\n") or "")
