-- When Built: the header of a site's When Built section: its title on a bar as the panel's main
-- header has, over a strip of the game's own buttons. Button builders take (strip, site, view,
-- class, setting), as row builders do (Rows.lua), and draw their setting's control (Controls.lua)
-- as the building's own button, named beside each.

local M = WhenBuilt
local View, WithTags, Text = M.View, M.WithTags, M.Text
local NewControl, CycleControl = M.NewControl, M.CycleControl

local COMMON = "UI/CommonRemaster/"
local IPBUTTONS = "UI/IconsRemaster/IPButtons/"

---- The bar --------------------------------------------------------------------

-- Turns the section's title line into a lookalike of the main header's title bar (Infopanel), with
-- that header's images. The bar runs from the section background's left edge, behind the icon, to
-- the panel's right one.
local function DrawBar(section)
  local title = section.idSectionTitle
  local top = section.idContent.Padding:miny()

  -- The game's parts come first: one that is gone raises before anything has moved.
  local style = InfopanelTitle.TextStyle
  local icon = section.idIcon.parent
  local back = section.idBackground

  -- The main header's frame carries its shading, a shadow under the bar and along the bottom edge.
  -- It is mirrored: its cut corner goes past the screen's edge, and the left corners are square.
  back:SetImage(COMMON .. "rollover_background_2.png")
  back:SetFrameBox(box(35, 45, 35, 35))
  back:SetFlipX(true)
  back:SetMargins(box(-8, -8, -40, -10))

  -- It starts at the section's top edge, where the content's own padding would show the lighter
  -- background above it.
  local pads = XWindow:new({ Margins = box(-32, -top, -29, 0) }, title.parent)
  local left = XWindow:new({ Dock = "left" }, pads)

  XFrame:new({
    Margins = box(0, 0, -8, 0),
    Dock = "box",
    Transparency = 128,
    Image = COMMON .. "rollover_title_left.png",
    FrameBox = box(10, 0, 20, 20),
  }, left)

  title:SetParent(left)
  title:SetTextStyle(style)
  title:SetMargins(box(32, 0, 10, 0))
  title:SetPadding(box(2, 8, 2, 8))
  title:SetMaxHeight(XText.MaxHeight)

  local right = XWindow:new({ Margins = box(8, 0, -8, 0), Clip = "self" }, pads)

  XImage:new({
    Margins = box(0, -13, 0, 10),
    MaxHeight = 26,
    Background = 16777215,
    Transparency = 128,
    Image = COMMON .. "rollover_title_right.png",
    ImageFit = "stretch",
  }, right)
  XWindow:new({
    Margins = box(0, 0, 0, 13),
    VAlign = "bottom",
    MinHeight = 1,
    MaxHeight = 1,
    Background = 4294966511,
    Transparency = 220,
  }, right)

  -- As high as a strip button, centred on the bar, and grown from its right edge, which keeps the
  -- title in the text column of the rows under it. Its image has the same scale (art/icons.py).
  icon:SetMaxWidth(68)
  icon:SetMaxHeight(58)
  icon:SetMargins(box(-42, -4, 0, 0))
end

-- Adds the When Built section to window, its title on the bar, or on the section's own line where
-- a game update breaks the bar. A project's has no rollover, which speaks of a building.
local function AddHeader(window, site)
  local section = InfopanelSection:new({
    Title = T(594802000003, "When Built"),
    Icon = M.IMAGES .. "when_built.png",
    ShowRightTitle = false,
  }, window, site)

  if not M.IsProject(site) then
    section:SetRolloverTitle(T(594802000004, "When Built"))
    section:SetRolloverText(
      T(
        594802000005,
        "Settings the building gets when construction completes. The site's own priority and on/off buttons affect construction only."
      )
    )
  end

  M.Guard("header bar", DrawBar, section)
  return section
end

-- The margins of the strip's line, spaced as the main header's strip is from its bar and its bottom
-- edge.
local function LineMargins(right)
  return box(2, 13, right, 10)
end

-- Adds the strip to the section, on a line of its own.
local function AddStrip(section, site)
  local line = XWindow:new({ Margins = LineMargins(0) }, InfopanelSection.__content(section, site))

  return XWindow:new({
    Id = "idStrip",
    HAlign = "left",
    LayoutMethod = "HList",
    LayoutHSpacing = 2,
  }, line)
end

-- Where the button of the building's default goes, once the strip has its others: the window to add
-- it to, and its properties. It acts on the section as a whole, so it stands apart at the right end
-- of the strip's line, or is the strip's next button where too many leave no gap.
local function DefaultPlace(section, strip)
  local props = {
    HAlign = "right",
    VAlign = "center",
    -- The hint opens beside the panel, where the button's own place would have it cover the panel.
    ResolveRolloverAnchor = function(_, ...)
      return section:ResolveRolloverAnchor(...)
    end,
  }

  if #strip < 6 then
    return strip.parent, props
  end

  -- The line runs into the section's right margin: a strip wider than its room would make the game
  -- scale the whole panel down.
  strip.parent:SetMargins(LineMargins(-12))
  props.HAlign = "left"

  return strip, props
end

---- The strip's buttons --------------------------------------------------------

-- Adds to parent a button of the game's showing control. look.update(self, view) draws all but the
-- hints from the View; look.class is the window class (default: the strip's), look.props its other
-- properties, look.build(button) sets up what no update redoes. A button whose first draw fails is
-- left out. Returns the button.
local function NewButton(parent, control, look)
  local class = g_Classes[look.class or "InfopanelButton"]
  local props = look.props or {}

  props.WhenBuiltItem = control.item
  props.FoldWhenHidden = true
  props.AltPress = control.alt or control.broadcast ~= false
  -- The gamepad's Y, as InfopanelButton sets on opening, XButton's own being X.
  props.AltPressButton = "ButtonY"
  props.AltPressButtonUp = "-ButtonY"
  props.AltPressButtonDown = "+ButtonY"

  function props.OnContextUpdate(self)
    control:Draw(self, look.update)
  end

  function props.OnPress(self, gamepad)
    control:Press(gamepad, self)
  end

  function props.OnAltPress(self, gamepad)
    control:AltPress(gamepad, self)
  end

  function props.OnShortcut(self, shortcut, source, ...)
    if shortcut == "ButtonY" and source == "gamepad" then
      -- XButton would press it without the gamepad flag, as a right click.
      self:Press(true, false, true)
      return "break"
    end

    return self.enabled and control:Shortcut(shortcut, self)
      or class.OnShortcut(self, shortcut, source, ...)
  end

  -- InfopanelButton's own new would send the button to the panel's main strip.
  local button = XTextButton.new(class, props, parent, control.site)

  if look.build then
    look.build(button)
  end

  if control:Draw(button, look.update) then
    return button
  end

  button:delete()
end

-- Adds the game's strip button to strip, showing control.
local function AddButton(strip, control, update)
  return NewButton(strip, control, { update = update })
end

-- A rollover's line saying whether what its button turns on is: Current status:<spec>, ON or OFF.
local function StatusLine(on)
  return T { 214232600393, spec = on and T(6772) or T(6771) }
end

-- The mod's own button, as the game's toggles: the bell on their green hex when on.
local function NotifyButton(strip, site, view, class, setting)
  local project = M.IsProject(site)
  if project and not M.projects_notify then
    return
  end

  local control = CycleControl(site, setting, {
    hint = T(981073571813), -- <left_click> Toggle
    hint_gamepad = T(557369093639), -- <ButtonA> Toggle
  })

  AddButton(strip, control, function(self, view)
    local on = view.notify

    self:SetIcon(M.IMAGES .. (on and "notify_on.png" or "notify.png"))
    -- Kept as the button's own colour: InfopanelButton:Open, after the open-time update, sets the
    -- halo back to that one, or to blue.
    self:Setbutton_color(on and "green" or "blue")
    self:SetRolloverTitle(
      project and T(594802000057, "Notify When Done") or T(594802000008, "Notify When Built")
    )
    self:SetRolloverText(table.concat({
      project and T(
        594802000058,
        "Show a notification when the project completes. Click it to view the area."
      ) or T(
        594802000009,
        "Show a notification when construction completes. Click it to view the building."
      ),
      StatusLine(on),
    }, "<newline><newline>"))
  end)
end

-- As the Filter by Traits button of a Dome (sectionDome) or a Habitat (sectionMicroGHabitat), its
-- rollover ending with the count of traits set, which the game's leaves to the dialog.
local function TraitsFilterButton(strip, site, view, class, setting)
  AddButton(strip, M.TraitsFilterControl(site, setting), function(self, view)
    self:SetIcon(IPBUTTONS .. "colonists_accept.png")
    self:SetRolloverTitle(T(362)) -- Filter by Traits
    self:SetRolloverText(table.concat({
      -- Filter by Traits rollover, a Habitat's or a Dome's.
      IsKindOf(class, "MicroGHabitatBase") and T(13561) or T(363),
      T {
        594802000056,
        "Traits set:<right><em><count></em>",
        count = table.count(view.traits_filter),
      },
    }, "<newline><newline>"))
  end)
end

-- Clears the site's interaction_mode where no link mode runs on it: a save keeps the field and
-- drops the mode, and so does a change to another interface mode (Salvage), which the game's link
-- mode would then read as running.
local function DropStaleLinkMode(site)
  if site.interaction_mode and not GetUnitControlDlg(site) then
    site.interaction_mode = false
  end
end

-- As the extender's Link button (customDroneHubExtender): its click runs the game's link mode with
-- the site as its controlled unit, which answers it as a built extender does (the link methods,
-- Hooks.lua). It takes no Ctrl+click, as the game's does not.
local function LinkButton(strip, site, view, class, setting)
  local control = NewControl(site, setting, {
    hint = InfopanelButton.RolloverHint,
    hint_gamepad = InfopanelButton.RolloverHintGamepad,
    change = function()
      DropStaleLinkMode(site)
      View(site)[setting.toggle](site)
    end,
  })

  AddButton(strip, control, function(self, view)
    self:SetRolloverTitle(T(12868)) -- Link extender
    self:SetRolloverText(T(12867)) -- Link extender rollover

    DropStaleLinkMode(site)
    view[setting.toggle .. "_Update"](site, self)
  end)
end

local PRIORITY_ICONS = { "normal_priority.png", "high_priority.png" }

-- As the building's priority button (ipBuilding).
local function PriorityButton(strip, site, view, class, setting)
  local control = CycleControl(site, setting, {
    -- <left_click> Increase priority <right_click> Decrease priority<binding>, with no shortcut
    -- line: the priority shortcut, pressed on a site, sets the site's construction priority.
    hint = T { 567899375279, binding = "" },
    hint_gamepad = T(663927245094), -- <ButtonA> Change priority
  })

  AddButton(strip, control, function(self, view)
    self:SetIcon(IPBUTTONS .. (PRIORITY_ICONS[view.priority] or "urgent_priority.png"))
    self:SetRolloverTitle(T(594802000011, "Priority When Built"))
    self:SetRolloverText(WithTags(T(370449987367), view)) -- Priority rollover
  end)
end

-- A game button's hint without its second line, a Ctrl+click or a gamepad's Y reaching every
-- building, nor its shortcut (<binding>), which acts on the site's own construction.
local function OwnHint(text, view)
  if text == "" then
    return ""
  end

  local hint = TTranslate(WithTags(text, view, { binding = "" }), view)

  return Untranslated(hint:match("^(.-)%s*<newline>") or hint)
end

-- A building's toggle button. setting.game_button says what the game makes it of: its class, or the
-- title, text and hints ipBuilding or a custom section gives it inline. The class's OnContextUpdate
-- and the building's <toggle>_Update then draw its state, enabled or not included, their hints
-- replacing the first ones. The rollover is bound to the View (WithTags) last, as <toggle>_Update
-- may replace it.
local function ToggleButton(strip, site, view, class, setting)
  local look = setting.game_button
  local game = g_Classes[look.class or "InfopanelButton"]

  local def = {
    hint = function(view, button)
      return OwnHint(button.RolloverHint, view)
    end,
    hint_gamepad = function(view, button)
      return OwnHint(button.RolloverHintGamepad, view)
    end,
  }

  AddButton(strip, CycleControl(site, setting, def), function(self, view)
    self:SetIcon(game.Icon)
    self:SetRolloverTitle(Text(look.title, view, class) or game.RolloverTitle)
    self:SetRolloverText(look.text or game.RolloverText)
    self:SetRolloverHint(look.hint or game.RolloverHint)
    self:SetRolloverHintGamepad(look.hint_gamepad or game.RolloverHintGamepad)

    if game.OnContextUpdate ~= InfopanelButton.OnContextUpdate then
      game.OnContextUpdate(self, view)
    end

    local update = view[setting.toggle .. "_Update"]
    if update then
      update(view, self)
    end

    self:SetRolloverText(WithTags(self.RolloverText, view))
  end)
end

-- As the button of a built switch or valve, which its panel (ipSwitch) draws inline: it shows what
-- a click does, on a red halo while the grid is split and a green one while it is connected.
local function SwitchButton(strip, site, view, class, setting)
  local control = CycleControl(site, setting, {
    hint = function(view)
      return OwnHint(T(7650), view) -- <left_click> Activate/Deactivate, Ctrl+click for all
    end,
    hint_gamepad = InfopanelButton.RolloverHintGamepad,
  })

  AddButton(strip, control, function(self, view)
    local split = view.switched_state

    self:SetIcon(IPBUTTONS .. (split and "turn_on.png" or "turn_off.png"))
    self:Setbutton_color(split and "red" or "green") -- Kept past Open, as NotifyButton's.
    self:SetRolloverTitle(split and T(598) or T(599)) -- Connect, Split grid
    self:SetRolloverText(T(607170415280)) -- Switch or valve rollover
  end)
end

-- The look and texts of each order's button, by the order's id (M.ORDERS), as customDroneFactory
-- gives them inline.
local ORDER_BUTTONS = {
  Drone = {
    icon = "drone.png",
    title = T(8645), -- Construct Drone Prefab
    text = T(644918672836), -- Drone Prefab rollover, with its cost
    hint = T(735565998296), -- Construct, Cancel, Construct five, then one in each Vehicle Bay
    hint_gamepad = T(253061291513), -- The same for the gamepad
  },
  Android = {
    icon = "biorobot.png",
    title = T(6738), -- Construct Biorobot
    text = T(702517856120), -- Biorobot rollover, with its cost
    hint = T(253179162668), -- Construct, Cancel, Construct five, then one in each Vehicle Bay
    hint_gamepad = T(832755835305), -- The same for the gamepad
  },
}

-- An order button's hint without its last line, a Ctrl+click or a gamepad's Y ordering one in every
-- built bay.
local function OrderHint(text, view)
  local hint = TTranslate(WithTags(text, view), view)

  return Untranslated(hint:match("^(.*)<newline>") or hint)
end

-- As a Vehicle Bay's order buttons (customDroneFactory), one per order the colony can build: a
-- click orders one, a right click cancels one, five with Shift, and a Ctrl+click orders one on each
-- site.
local function OrderButtons(strip, site, view, class, setting)
  for _, order in ipairs(M.ResearchedOrders(view)) do
    local look = ORDER_BUTTONS[order.id]

    local control = NewControl(site, setting, {
      item = order.id,
      all = true,
      alt = true,
      alt_alone = true,
      alt_rb = true,
      each = true,
      hint = function(view)
        return OrderHint(look.hint, view)
      end,
      hint_gamepad = function(view)
        return OrderHint(look.hint_gamepad, view)
      end,
      change = function(step, broadcast, all)
        local count = all and not broadcast and 5 * step or step

        return function(target)
          M.ChangeOrders(target, order.id, count)
        end
      end,
    })

    AddButton(strip, control, function(self, view)
      self:SetIcon(IPBUTTONS .. look.icon)
      self:SetRolloverTitle(look.title)
      self:SetRolloverText(WithTags(look.text, view))
    end)
  end
end

-- A button ordering one of what its setting counts: a right click or the gamepad's Y cancels one,
-- and no other site is reached, as on the game's own. look: icon, title, hint, hint_gamepad,
-- update(self, view), which draws its text; five, as a control's all, for what orders five;
-- most(view), the most it can order.
local function CountButton(strip, site, setting, look)
  local control = NewControl(site, setting, {
    all = look.five,
    alt = true,
    alt_alone = true,
    alt_y = true,
    hint = look.hint,
    hint_gamepad = look.hint_gamepad,
    change = function(step, broadcast, all)
      return function(target)
        M.ChangeCount(target, setting.key, all and 5 * step or step, look.most)
      end
    end,
  })

  AddButton(strip, control, function(self, view)
    self:SetIcon(IPBUTTONS .. look.icon)
    self:SetRolloverTitle(look.title)
    look.update(self, view)
  end)
end

-- As a hub's Construct a Shuttle button (customShuttleHub, customJumperShuttleHub).
local function ShuttleButton(strip, site, view, class, setting)
  local jumper = IsKindOf(class, "JumperShuttleHubBase")

  CountButton(strip, site, setting, {
    icon = jumper and "jumper_shuttle.png" or "shuttle.png",
    title = T(821612835210), -- Construct a Shuttle
    hint = T(9803), -- Construct, Cancel, then Ctrl+click Construct five
    -- The same for the gamepad, five on X.
    hint_gamepad = jumper and T(655064239120) or T(638585106531),
    five = "ctrl",
    most = M.ShuttleRoom,
    update = function(self, view)
      local room = M.ShuttleRoom(view) - view[setting.key]

      -- The cost of a Shuttle, or No more shuttles can be constructed.
      self:SetRolloverText(WithTags(room > 0 and T(324514950847) or T(174054841334), view))
    end,
  })
end

-- As a Station's Construct Train button (customStation). Its right click only cancels, as a site
-- has no stock to take what decommissioning a Train gives back: in place of the game's hint, which
-- names both, the button's title and the game's Cancel construction.
local function TrainButton(strip, site, view, class, setting)
  local title = T(14474) -- Construct Train

  local function Hint(press, cancel, between)
    return table.concat({
      Untranslated(press .. " ") .. title,
      T { 671573618991, shortcut = Untranslated(cancel) }, -- <shortcut> Cancel construction
    }, between)
  end

  CountButton(strip, site, setting, {
    icon = "train_button.png",
    title = title,
    hint = Hint("<left_click>", "<right_click>", "<newline>"),
    hint_gamepad = Hint("<ButtonA>", "<ButtonY>", " "),
    update = function(self, view)
      self:SetRolloverText(WithTags(T(14473), view)) -- Construct Train rollover, with its cost
      view:ConstructTrain_Update(self) -- Off while a tutorial builds Trains elsewhere.
    end,
  })
end

M.AddHeader, M.AddStrip, M.DefaultPlace = AddHeader, AddStrip, DefaultPlace
M.NewButton, M.StatusLine = NewButton, StatusLine
M.NotifyButton, M.TraitsFilterButton, M.LinkButton = NotifyButton, TraitsFilterButton, LinkButton
M.PriorityButton, M.ToggleButton, M.SwitchButton = PriorityButton, ToggleButton, SwitchButton
M.OrderButtons, M.ShuttleButton, M.TrainButton = OrderButtons, ShuttleButton, TrainButton
