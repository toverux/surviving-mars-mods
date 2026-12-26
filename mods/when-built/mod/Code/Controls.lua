-- When Built: a setting's control on a site, whatever window shows it: what its clicks change, how
-- far its Set for all reaches, and its hints. A window (a strip button, Header.lua, or a row,
-- Rows.lua) hands its gestures and its updates to its control. Everything runs under Guard, named
-- after M.control_context, the setting AddSections is building (Hooks.lua).

local M = WhenBuilt
local Matches, View, Set, NextValue = M.Matches, M.View, M.Set, M.NextValue

local function GuardContext(phase)
  return phase .. " " .. (M.control_context or "control")
end

local function Text(text, ...)
  if type(text) == "function" then
    return text(...)
  end
  return text
end

-- Game names a control reads beside its setting, under one Guard context: a break costs only the
-- Ctrl line or the Ctrl+click, with one log line, and the control keeps working.
local function CtrlHeld()
  local ok, held = M.Guard("broadcast", IsMassUIModifierPressed)
  return ok and held
end

local function BuiltOnlyOnce(site)
  local ok, once = M.Guard("broadcast", site.CanBuildOnlyOnce, site)
  return ok and once
end

local function ShiftHeld()
  local ok, held = M.Guard("all resources", terminal.IsKeyPressed, const.vkShift)
  return ok and held
end

-- Whether the key that makes a click pass all is held.
local function AllHeld(control)
  if control.all == "ctrl" then
    return CtrlHeld()
  end

  return control.all and ShiftHeld()
end

local Control = {}
Control.__index = Control

-- The setting's control on site, def its behaviour:
--   change          change(step, broadcast, all, win): the edit to make, a function of the site, or
--                   nil when the click made it all. step is 1, or -1 on a right click; broadcast:
--                   Ctrl or the gamepad's Y held, the edit then made on every site of the building
--                   (M.Broadcast), as the game's controls do; win is the window clicked, which only
--                   a dialog opening beside it needs.
--   broadcast       what a Ctrl+click reaches, as the SETTINGS field (default: the setting's).
--                   false: neither the Ctrl+click nor its hint, for a picker, whose items do it.
--   all             Shift+click and the gamepad's X pass all to change, as on the game's storage
--                   rows, and so does a Shift+right click where alt is set. "ctrl": Ctrl does in
--                   Shift's place, on a control with no broadcast.
--   alt             it takes a right click.
--   alt_alone       a right click edits the clicked site alone, Ctrl held or not.
--   alt_x           the gamepad's X makes the right click.
--   alt_y           the gamepad's Y makes the right click, on a control with no broadcast.
--   alt_rb          the gamepad's RB makes the right click.
--   each            its Ctrl+click changes each site from what it holds, rather than setting them
--                   all to one value, and its hint says so.
--   hint            its hint for the mouse without the Set for all line, which follows it, a text
--                   or a function of the View and of the window drawn, whose hints the update may
--                   have written. Blank, the control shows no hint at all.
--   hint_gamepad    the same for the gamepad (default: Change).
--   own_hints       its hints are the game's own, Set for all lines included.
--   item            which of the setting's controls it is, where it has several: a resource, an
--                   upgrade, a shift, a slot.
--   built           site is a finished building, which the functions given a View get in its place,
--                   and a Ctrl+click reaches the finished buildings.
local function NewControl(site, setting, def)
  local control = setmetatable(def, Control)

  control.site, control.setting = site, setting
  control.click_context, control.draw_context = GuardContext("click"), GuardContext("draw")

  if control.broadcast == nil then
    control.broadcast = setting.broadcast
  end

  local label = control.broadcast

  -- The game drops these lines on a building built only once, but not on the policy rows.
  control.sets_for_all = label ~= false
    and not control.own_hints
    and (label or not BuiltOnlyOnce(site))
  control.name = setting.broadcast_name
    or control.built and site.display_name_pl
    or BuildingTemplates[site.building_class].display_name

  return control
end

local function Click(self, step, broadcast, all, win)
  broadcast = self.broadcast ~= false and broadcast

  local edit = self.change(step, broadcast, all, win)
  if edit then
    M.Broadcast(self.site, broadcast, edit, self.broadcast)
  end
end

function Control:Click(...)
  M.Guard(self.click_context, Click, self, ...)
end

-- A left click, or the gamepad's A.
function Control:Press(gamepad, win)
  self:Click(1, not gamepad and CtrlHeld(), not gamepad and AllHeld(self), win)
end

-- A right click, or the gamepad's Y, its Ctrl+click or, under alt_y, its right click.
function Control:AltPress(gamepad, win)
  if gamepad then
    if self.broadcast ~= false then
      self:Click(1, true, false, win)
    elseif self.alt_y then
      self:Click(-1, false, false, win)
    end
  elseif self.alt then
    self:Click(-1, not self.alt_alone and CtrlHeld(), AllHeld(self), win)
  end
end

-- The gamepad's X or RB: "break" where the control takes it, as a window's OnShortcut answers.
function Control:Shortcut(shortcut, win)
  if shortcut == "ButtonX" and (self.all or self.alt_x) then
    self:Click(self.all and 1 or -1, false, self.all, win)
  elseif shortcut == "RightShoulder" and self.alt_rb then
    self:Click(-1, false, false, win)
  else
    return
  end

  return "break"
end

-- The hints with the line saying what a Ctrl+click, or the gamepad's Y, does on every site, or on
-- every finished building.
local function WithSitesLine(self, hint, hint_gamepad)
  if self.each then
    return T {
      594802000060,
      "<hint><newline><em>Ctrl + <left_click></em> Queue one on each <name> site",
      hint = hint,
      name = self.name,
    },
      T {
        594802000061,
        "<hint><newline><ButtonY> Queue one on each <name> site",
        hint = hint_gamepad,
        name = self.name,
      }
  end

  if self.built then
    return T {
      594802000068,
      "<hint><newline><em>Ctrl + <left_click></em> Set for all <name>",
      hint = hint,
      name = self.name,
    },
      T {
        594802000069,
        "<hint><newline><ButtonY> Set for all <name>",
        hint = hint_gamepad,
        name = self.name,
      }
  end

  return T {
    594802000044,
    "<hint><newline><em>Ctrl + <left_click></em> Set for all <name> sites",
    hint = hint,
    name = self.name,
  },
    T {
      594802000050,
      "<hint><newline><ButtonY> Set for all <name> sites",
      hint = hint_gamepad,
      name = self.name,
    }
end

local function Draw(self, win, update)
  local view = self.built and self.site or View(self.site)

  update(win, view)

  -- After update, which can draw a toggle by the game's own code, hints included.
  local hint, hint_gamepad = Text(self.hint, view, win), Text(self.hint_gamepad, view, win)

  if hint == "" then
    hint_gamepad = ""
  else
    hint_gamepad = hint_gamepad or T(594802000047, "<ButtonA> Change")

    if self.sets_for_all then
      hint, hint_gamepad = WithSitesLine(self, hint, hint_gamepad)
    end
  end

  win:SetRolloverHint(hint)
  win:SetRolloverHintGamepad(hint_gamepad)
end

-- Draws win, a window with rollover hints, by update(win, view), view a fresh View, then sets its
-- hints. Returns whether it drew.
function Control:Draw(win, update)
  local ok = M.Guard(self.draw_context, Draw, self, win, update)
  return ok
end

-- A control stepping its setting through its values, back on a right click. A Ctrl+click sets the
-- clicked site's new value on the other sites the setting applies to.
local function CycleControl(site, setting, def)
  local control = NewControl(site, setting, def)

  control.alt = true

  function control.change(step)
    local value = NextValue(setting, View(site)[setting.key], step)

    return function(target)
      local view, class = View(target)
      if view and Matches(setting, view, class) then
        Set(target, setting.key, value)

        if setting.follow then
          setting.follow(target, value)
        end
      end
    end
  end

  return control
end

M.GuardContext, M.Text = GuardContext, Text
M.NewControl, M.CycleControl = NewControl, CycleControl
