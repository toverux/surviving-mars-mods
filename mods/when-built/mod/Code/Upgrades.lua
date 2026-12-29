-- When Built: the bell on an upgrade's row, Notify When Upgraded, on a site as on the finished
-- building (sectionUpgrades), and the notification it asks for. The row is then a group of two
-- buttons, the bell the second one. An upgrade not turned on has it dimmed; one built has none.
-- What is asked is { [upgrade id] = true } under notify_upgrades: a setting of the site's
-- (Settings.lua), then the finished building's own field, each id leaving it as its upgrade
-- completes. A save keeps both. The upgrades queued are held the same way, under queued_upgrades:
-- on a finished building, those waiting for their research (Waiting.lua).

local M = WhenBuilt
local View, Set = M.View, M.Set
local NewControl, NewButton, StatusLine = M.NewControl, M.NewButton, M.StatusLine

M.UPGRADE_NOTIFICATION = "WhenBuiltUpgradeComplete"

---- What is queued and asked --------------------------------------------------

local function IsBuilt(obj)
  return not IsKindOf(obj, "ConstructionSite")
end

-- What the upgrades queued and asked for are read from: the finished building, or the site's View.
local function Source(obj)
  return IsBuilt(obj) and obj or View(obj)
end

-- Whether the upgrade is queued: on a site, or on a finished building waiting for its research.
-- view is the obj's Source, here and below.
local function Queued(view, id)
  local queued = view.queued_upgrades

  return type(queued) == "table" and queued[id] or false
end

-- Whether the upgrade is to come: queued, or under construction on a building.
local function IsComing(obj, view, id)
  return Queued(view, id) or IsBuilt(obj) and obj:IsUpgradeBeingConstructed(id)
end

-- Whether the building has the upgrade, or is constructing it.
local function IsStarted(bld, id)
  return bld:HasUpgrade(id) or bld:IsUpgradeBeingConstructed(id)
end

local function IsAsked(view, id)
  local asked = view.notify_upgrades

  return asked and asked[id] or false
end

-- A copy of a set of upgrades, { [id] = true } or nil, with the id in it or out: nil once empty.
-- A save can hold anything under the set's name: what is no table counts as none.
local function WithUpgrade(set, id, on)
  local ids = table.copy(type(set) == "table" and set or empty_table)
  ids[id] = on or nil

  return next(ids) and ids or nil
end

-- Puts the upgrade in obj's set under key, or takes it out.
local function Keep(obj, key, id, on)
  local value = WithUpgrade(Source(obj)[key], id, on)

  if IsBuilt(obj) then
    obj[key] = value
  else
    Set(obj, key, value)
  end
end

local function Ask(obj, id, on)
  if IsAsked(Source(obj), id) ~= on then
    Keep(obj, "notify_upgrades", id, on)
  end
end

-- Queues the upgrade, or takes it off with its bell.
local function Queue(obj, id, on)
  Keep(obj, "queued_upgrades", id, on)

  if not on and M.SETTINGS_BY_KEY.notify_upgrades then
    Ask(obj, id, false)
  end
end

-- Hands a building just completed what its site asked for, but for an upgrade it does not have, or
-- has already.
local function CarryAsked(bld, value)
  for id in pairs(value) do
    if bld:GetUpgradeTier(id) and not bld:HasUpgrade(id) then
      Ask(bld, id, true)
    end
  end
end

---- The bell -------------------------------------------------------------------

local BELL_WIDTH, DIVIDER = 54, 2
local ROW_OVERHANG = 8 -- How far a row runs past the screen's edge.

-- What a row's bell moves, by the margin right of each while it is there.
local BESIDE = { idContent = 12, idRolloverBack = BELL_WIDTH, idSelectionShine = BELL_WIDTH }

local function RowMargins(row)
  local margins = {}

  for id in pairs(BESIDE) do
    margins[id] = row[id].Margins
  end

  return margins
end

-- Sets the row's content and lights for the bell beside them, or back to margins, the game's.
local function FitRow(row, margins, bell)
  for id, right in pairs(BESIDE) do
    local game = margins[id]

    row[id]:SetMargins(bell and box(game:minx(), game:miny(), right, game:maxy()) or game)
  end
end

local function BellControl(obj, id)
  return NewControl(obj, M.SETTINGS_BY_KEY.notify_upgrades, {
    item = id,
    built = IsBuilt(obj),
    hint = function(view)
      return IsComing(obj, view, id) and T(981073571813) or "" -- <left_click> Toggle
    end,
    hint_gamepad = T(557369093639), -- <ButtonA> Toggle
    change = function()
      local on = not IsAsked(Source(obj), id)

      return function(target)
        if IsComing(target, Source(target), id) then
          Ask(target, id, on)
        end
      end
    end,
  })
end

local function DrawBell(bell, view, margins, obj, id)
  local shown = not (IsBuilt(obj) and obj:HasUpgrade(id))
  local coming = IsComing(obj, view, id)
  local on = coming and IsAsked(view, id)

  bell:SetVisible(shown)
  bell:SetEnabled(coming)
  FitRow(bell.parent, margins, shown)

  bell.idTint:SetBackground(on and RGB(34, 140, 84) or RGB(120, 160, 200))
  bell.idTint:SetTransparency(on and 110 or coming and 225 or 255)
  bell.idBell:SetImage(M.IMAGES .. (on and "upgrade_bell_on.png" or "upgrade_bell.png"))
  bell.idBell:SetTransparency(coming and 0 or 165)
  bell.idBell:SetDesaturation(coming and 0 or 255)

  local status
  if coming then
    status = StatusLine(on)
  elseif IsBuilt(obj) and UIColony:IsUpgradeUnlocked(id) then
    status = T(594802000065, "Start the upgrade first.")
  else
    status = T(594802000064, "Turn on the upgrade first.")
  end

  bell:SetRolloverTitle(T(594802000062, "Notify When Upgraded"))
  bell:SetRolloverText(table.concat({
    T(
      594802000063,
      "Show a notification when this upgrade completes. Click it to view the building."
    ),
    status,
  }, "<newline><newline>"))
end

-- The bell's windows, under the row's own shapes: a line between the two buttons, the tint of its
-- state, and the light of a row under the pointer.
local function BuildBell(bell)
  local inner = box(DIVIDER, 1, 0, 1)
  local light = bell.parent.idRolloverBack

  XWindow:new({ Id = "idTint", Dock = "box", Margins = inner }, bell)
  XWindow:new({
    Dock = "left",
    MinWidth = DIVIDER,
    MaxWidth = DIVIDER,
    Margins = box(0, 1, 0, 1),
    Background = RGBA(10, 16, 28, 230),
  }, bell)
  XFrame:new({
    Id = "idShine",
    Dock = "box",
    Margins = box(DIVIDER, 4, 0, 4),
    Visible = false,
    Image = light.Image,
    FrameBox = light.FrameBox,
  }, bell)
  XImage:new({
    Id = "idBell",
    HAlign = "center",
    VAlign = "center",
    Margins = box(DIVIDER, 0, ROW_OVERHANG, 0),
    MaxHeight = 40,
    ImageFit = "smallest",
  }, bell)
end

local function OnBellRollover(bell, rollover)
  XTextButton.OnSetRollover(bell, rollover)

  local row = bell.parent
  if bell.window_state ~= "destroying" and row and row.window_state ~= "destroying" then
    M.Guard("upgrade bell rollover", function()
      bell.idShine:SetVisible(rollover and bell.enabled)
      row:OnSetRollover(row.rollover)
    end)
  end
end

-- The row stays hovered under its bell, and the pointer can enter the bell first: its lights are
-- out while the bell has the pointer or the focus, whichever of the two changes last.
local function DimUnderBell(row, bell)
  function row.OnSetRollover(self, rollover)
    InfopanelActiveSection.OnSetRollover(self, rollover and not bell.rollover)
  end
end

local function NewBell(row, margins, obj, id)
  return NewButton(row, BellControl(obj, id), {
    class = "XTextButton",
    props = {
      WhenBuiltBell = id,
      Dock = "right",
      ZOrder = 4,
      MinWidth = BELL_WIDTH,
      MaxWidth = BELL_WIDTH,
      Margins = box(0, 0, -ROW_OVERHANG, -1),
      LayoutMethod = "Box",
      Background = 0,
      RolloverBackground = 0,
      PressedBackground = 0,
      FocusedBackground = 0,
      DisabledBackground = 0,
      RolloverTemplate = row.RolloverTemplate,
      RolloverAnchor = row.RolloverAnchor,
      RolloverOffset = row.RolloverOffset,
      RolloverOnFocus = true,
      -- The row's left and right move the focus between the two.
      RelativeFocusOrder = "next-in-line",
      MouseCursor = row.MouseCursor,
      FXMouseIn = "ActionButtonHover",
      OnSetRollover = OnBellRollover,
      ResolveRolloverAnchor = function(_, ...)
        return row:ResolveRolloverAnchor(...) -- Beside the panel, as the row's.
      end,
    },
    build = BuildBell,
    update = function(bell, view)
      DrawBell(bell, view, margins, obj, id)
    end,
  })
end

-- Adds its bell to an upgrade's row, obj being the site or the finished building. A failure leaves
-- the row as it was. Returns the bell.
local function AddBell(row, obj, id)
  if not M.SETTINGS_BY_KEY.notify_upgrades then
    return
  end

  local context = "upgrade bell (" .. id .. ")"
  local read, margins = M.Guard(context, RowMargins, row)
  if not read then
    return
  end

  local first = #row + 1
  local ok, bell = M.Guard(context, NewBell, row, margins, obj, id)
  if ok and bell then
    DimUnderBell(row, bell)
    return bell
  end

  M.DeleteFrom(row, first)
  M.Guard(context, FitRow, row, margins, false)
end

-- Adds the bells of a finished building's upgrade section, whose rows hold their upgrade's tier.
local function AddBells(section, bld)
  if not M.SETTINGS_BY_KEY.notify_upgrades then
    return
  end

  for _, row in ipairs(section) do
    if IsKindOf(row, "InfopanelActiveSection") then
      AddBell(row, bld, bld:GetUpgradeID(row.context.i))
    end
  end
end

---- The notification -----------------------------------------------------------

-- An upgrade completed: lists it where it was asked for. A save keeps the entry: its fields and
-- their shape are read by every later release.
--   building   the building.
--   name       the upgrade's name.
local function OnUpgraded(id, bld)
  if not IsValid(bld) or not IsAsked(bld, id) then
    return
  end

  Ask(bld, id, false)

  if M.SETTINGS_BY_KEY.notify_upgrades then
    local name = bld:GetUpgradeDisplayName(bld:GetUpgradeTier(id))

    AddObjectToNotification({ building = bld, name = name }, nil, M.UPGRADE_NOTIFICATION)
  end
end

local function IsListed(entry)
  return IsValid(entry.building)
end

if not NotificationPresets[M.UPGRADE_NOTIFICATION] then
  M.Guard("upgrade notification preset", PlaceObj, "NotificationPreset", {
    id = M.UPGRADE_NOTIFICATION,
    group = "Default",
    Title = T(594802000066, "Upgrade Complete"),
    -- The game counts only entries that are objects.
    RightTitle = Untranslated("<GetCountWhenMany>"),
    ItemText = T(594802000067, "<DisplayName>: <upgrade>"),
    Image = M.IMAGES .. "notification_upgrade.png",
    FxAction = "UINotification",
    Expiration = 60000,
    GameTime = false,
    -- An entry of its own for each upgrade of a building, drawn and viewed as the building's.
    GetObjectItem = function(self, entry)
      return SubContext(entry.building, { obj = entry.building, upgrade = entry.name }, self)
    end,
    -- Drops demolished buildings, the game's own validation passing any entry that is no object.
    UpdatePeriod = 1000,
    UpdateFunc = function(self)
      M.Guard("validate upgrades", ValidateNotificationObjects, self, IsListed)
    end,
  })
end

-- Why no upgrade can notify in this game, or nil.
local function UpgradesBroken()
  if not NotificationPresets[M.UPGRADE_NOTIFICATION] then
    return "no notification preset"
  end

  if g_Classes.Building.notify_upgrades ~= nil then
    return "Building:notify_upgrades is taken"
  end

  return M.MissingGlobal {
    "AddObjectToNotification",
    "SubContext",
    "ValidateNotificationObjects",
  } or M.MissingMethod("NotificationPreset", "GetCountWhenMany")
end

M.IsBuilt, M.IsStarted, M.Source = IsBuilt, IsStarted, Source
M.Queued, M.Queue, M.WithUpgrade = Queued, Queue, WithUpgrade
M.CarryAsked, M.UpgradesBroken = CarryAsked, UpgradesBroken
M.AddBell, M.AddBells, M.OnUpgraded = AddBell, AddBells, OnUpgraded
