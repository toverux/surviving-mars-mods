-- When Built: Build After, by which a site waits for another one to complete: a deferred site.
-- It is turned off as the game's own button does, so nothing serves it, and turned on once the
-- other completes. Turned on by any other hand, it waits no more.
-- A site canceled hands what it waited for itself to the sites waiting on it, or lets them build.
-- The row picks the other site through the game's link mode, the site its controlled unit
-- (SITE_METHODS, Hooks.lua). What turns the sites on works without the row, so a break in the
-- game's interface leaves no site off.
--
-- A site, or its group's leader, holds in WhenBuiltAfter the handle of the site it waits for, or
-- of that one's leader: a save holds it, and every later release reads it.

local M = WhenBuilt

local FIELD = "WhenBuiltAfter"

-- The link modes that pick the other site: for the site alone, and for every site of its building.
local PICK, PICK_ALL = "WhenBuiltAfter", "WhenBuiltAfterAll"

local SECTIONS = "UI/IconsRemaster/Sections/"

---- The wait -------------------------------------------------------------------

-- The leaders of the deferred sites, for a site gone to find those waiting on it: read anew from
-- the sites of a save as it loads.
local deferred = setmetatable({}, { __mode = "k" })

-- A group's sites are built as one, and wait as one.
local function Leader(site)
  return site:GetConstructionGroupLeader()
end

local function IsDeferred(site)
  if not M.defers then
    return false
  end

  local leader = Leader(site)

  return leader[FIELD] ~= nil and not leader.ui_working
end

-- The site of a handle, or nil where it is one no more.
local function SiteAt(handle)
  local site = type(handle) == "number" and HandleToObject[handle]

  return IsValid(site) and IsKindOf(site, "ConstructionSite") and site or nil
end

-- The leader of what the site waits for, or nil.
local function Target(site)
  return IsDeferred(site) and SiteAt(Leader(site)[FIELD]) or nil
end

-- What the site waits for, then what that one waits for, and so on.
local function Chain(site)
  local chain = {}
  local target = Target(site)

  while target and not table.find(chain, target) do
    chain[#chain + 1] = target
    target = Target(target)
  end

  return chain
end

-- Why the site cannot wait for target, or nil.
local function Refusal(site, target)
  if Leader(target) == Leader(site) then
    return T(594802000095, "<red>A site cannot wait for itself</red>")
  end

  if table.find(Chain(target), Leader(site)) then
    return T(594802000094, "<red>These sites would wait for each other</red>")
  end
end

-- Has the panel of the site, whichever of its group shows it, drawn anew.
local function Redraw(leader)
  for _, site in ipairs(leader.construction_group or { leader }) do
    ObjModified(site)
  end
end

local function Defer(site, target)
  local leader = Leader(site)

  leader[FIELD] = Leader(target).handle
  deferred[leader] = true
  leader:SetUIWorking(false)
  Redraw(leader)
end

-- Ends the wait of a site turned on.
local function Forget(leader)
  leader[FIELD] = nil
  deferred[leader] = nil
end

local function Start(leader)
  Forget(leader)
  leader:SetUIWorking(true)
  Redraw(leader)
end

-- Runs fn(leader, ...) on each site waiting for the one of the handle.
local function EachWaiting(handle, fn, ...)
  for _, leader in ipairs(table.keys(deferred)) do
    if IsValid(leader) and leader[FIELD] == handle then
      M.Guard("build after", fn, leader, ...)
    end
  end
end

-- A site canceled leaves those waiting for it what it waits for itself.
function M.SiteCanceled(site)
  local target = Target(site)

  if target then
    EachWaiting(Leader(site).handle, Defer, target)
  end
end

-- Once a site is gone, those still waiting for it are turned on.
function M.SiteGone(site)
  if M.defers then
    EachWaiting(site.handle, Start)
  end
end

-- A save may have run without the mod, its sites turned on by hand and those they waited for gone.
-- A code reload in a running game starts with none.
function M.ReadDeferred()
  if not M.defers then
    return
  end

  AllMapsForEach(true, "ConstructionSite", function(site)
    if site[FIELD] == nil then
      return
    end

    if site.ui_working then
      Forget(site)
    elseif Target(site) then
      deferred[site] = true
    else
      M.Guard("build after", Start, site)
    end
  end)
end

-- Has a site placed from the copy of a deferred one wait as it did, for what is still a site.
function M.DeferCopy(site, handle)
  local target = M.defers and SiteAt(handle)

  -- A freight line can join the group of the site it would wait for.
  if target and not Refusal(site, target) then
    Defer(site, target)
  end
end

-- The handle a copy of the site takes (DeferCopy), or nil.
function M.DeferredHandle(site)
  local target = Target(site)

  return target and target.handle
end

---- The arrows -----------------------------------------------------------------

-- A group's leader can be an object of its own, with no model and no place to view: the first of
-- its sites on the map of site, which waits for it, stands for it.
local function Shown(leader, site)
  local group = leader.construction_group or empty_table

  for i = 2, #group do
    if IsValid(group[i]) and group[i].city == site.city then
      return group[i]
    end
  end

  return leader
end

function M.DrawDeferredArrows(obj)
  if not M.picks_after or not IsKindOf(obj, "ConstructionSite") then
    return
  end

  for _, target in ipairs(Chain(obj)) do
    M.ArrowOver(Shown(target, obj))
  end
end

---- The pick -------------------------------------------------------------------

local function IsPick(mode)
  return mode == PICK or mode == PICK_ALL
end

-- The mode picking the other site for this one, or nil.
local function Picking(site)
  local dlg = GetUnitControlDlg(site)

  return dlg and IsPick(dlg.interaction_mode) and dlg.interaction_mode or nil
end

-- What the link mode asks of the site while it picks, or nil: whether obj is one to wait for, and
-- the cursor's text.
local function CanPick(site, obj, mode)
  if not IsValid(obj) or not IsKindOf(obj, "Building") or obj.city ~= site.city then
    return false
  end

  -- A passage's sites are hovered as the passage they make, which names their leader until built.
  if not obj:HasMember("GetConstructionGroupLeader") or not Leader(obj) then
    return false, T(594802000096, "<red>Already built</red>")
  end

  local refusal = Refusal(site, obj)
  if refusal then
    return false, refusal
  end

  if mode == PICK_ALL then
    return true,
      T {
        594802000093,
        "Build all <name> sites after <target>",
        name = BuildingTemplates[site.building_class].display_name,
        target = obj:GetDisplayName(),
      }
  end

  return true, T { 594802000092, "Build after <name>", name = obj:GetDisplayName() }
end

local function EndPick(site)
  SetUnitControlInteractionMode(site, false)
end

local function PickSite(site, target, mode)
  SelectionArrowClearAll()
  EndPick(site)

  M.Broadcast(site, mode == PICK_ALL, function(each)
    if not Refusal(each, target) then
      Defer(each, target)
    end
  end)

  M.DrawDeferredArrows(site)
  return true
end

-- Starts the pick, or ends it where it runs. A pick for the site alone turns into one for all.
local function TogglePick(site, all)
  local mode = Picking(site)

  if mode and not (all and mode == PICK) then
    EndPick(site)
    return
  end

  GetInGameInterfaceModeDlg():ActivateUnitControl(site)
  SetUnitControlInteractionMode(site, all and PICK_ALL or PICK)
  SetUnitControlFocus(true, site)
end

---- The row --------------------------------------------------------------------

local TITLE = T(594802000086, "Build After")

local function RolloverText(site)
  local lines = {
    T(
      594802000090,
      "Turns this site off until another construction site completes, then turns it on. Turn the site on to build it now."
    ),
  }

  local chain = Chain(site)
  if #chain > 0 then
    local names = {}
    for i = #chain, 1, -1 do
      names[#names + 1] = Shown(chain[i], site):GetDisplayName()
    end

    lines[2] = T {
      594802000091,
      "Waiting for:<right><em><names></em><left>",
      names = table.concat(names, "<newline>"),
    }
  end

  return table.concat(lines, "<newline><newline>")
end

-- What each device's hint line shows: its keys, and the game's own text for ending a pick.
local MOUSE = {
  press = Untranslated("<left_click>"),
  clear = Untranslated("<right_click>"),
  cancel = T(573980873474), -- <...> Cancel
}
local GAMEPAD = {
  press = Untranslated("<ButtonA>"),
  clear = Untranslated("<ButtonX>"),
  cancel = T(604953715889), -- <...> Cancel
}

local function Hint(site, keys)
  if Picking(site) then
    return keys.cancel
  end

  if not IsDeferred(site) then
    return T { 594802000097, "<press> Select a site", press = keys.press }
  end

  return T {
    594802000098,
    "<press> Select another site <clear> Clear and turn on",
    press = keys.press,
    clear = keys.clear,
  }
end

-- Puts at the row's right the button of the game's Uplink section, naming the other site and
-- selecting it. That section builds it inline: it is made in a window apart, gone with the row if
-- it breaks, and its button moved.
local function AddPill(row)
  local stage = XWindow:new({}, row)
  local section = sectionUplink:new(nil, stage, { uplink = false })
  local pill = GetFirstChildOfKind(section, "XTextButton", true)

  if not pill then
    error("no target button in sectionUplink")
  end

  local holder = pill.parent
  holder:SetFoldWhenHidden(true)
  holder:SetDock("right")
  -- It adds nothing to the title's height, which keeps the row as high as any other.
  holder:SetMargins(box(0, -8, 0, -8))
  holder:SetParent(row.idSectionTitles)
  stage:delete()

  pill:SetRolloverText(T(594802000099, "Construction site this one waits for."))
  -- The rollover opens beside the panel, not over it.
  pill:SetRolloverOffset(row.RolloverOffset)
  pill.ResolveRolloverAnchor = function(_, ...)
    return row:ResolveRolloverAnchor(...)
  end

  -- A long name ends in an ellipsis, the rollover's title giving it whole. It leaves the row's
  -- title room for its longest translation.
  pill:SetUseXTextControl(true)
  pill.idLabel:SetWordWrap(false)
  pill.idLabel:SetShorten(true)
  pill:SetMaxWidth(240)

  return pill
end

-- One row: a click picks the other site, a right click clears it. Ctrl held, both act on every site
-- of the building.
function M.BuildAfterRow(window, site, setting)
  local pill

  local control = M.NewControl(site, setting, {
    alt = true,
    alt_x = true,
    hint = function()
      return Hint(site, MOUSE)
    end,
    hint_gamepad = function()
      return Hint(site, GAMEPAD)
    end,
    change = function(step, broadcast)
      if step == 1 then
        TogglePick(site, broadcast)
        return
      end

      -- As a right click on the map does.
      if Picking(site) then
        EndPick(site)
        return
      end

      SelectionArrowClearAll()

      return function(each)
        if IsDeferred(each) then
          Start(Leader(each))
        end
      end
    end,
  })

  local sets_for_all = control.sets_for_all

  M.AddRow(window, control, {
    build = function(row)
      row.idSectionTitle:SetWordWrap(false)
      row.idSectionTitle:SetShorten(true)
      pill = AddPill(row)
    end,
    update = function(self)
      local target, mode = Target(site), Picking(site)
      local named = target and not mode

      -- A pick for all has nothing left for a Ctrl+click to widen.
      control.sets_for_all = sets_for_all and mode ~= PICK_ALL

      self:SetIcon(SECTIONS .. "destination_selector.png")
      self:SetIconBack(
        SECTIONS
          .. (
            mode and "ip_sections_on.png"
            or target and "ip_sections_limit.png"
            or "ip_sections_base.png"
          )
      )

      if mode == PICK_ALL then
        self:SetTitle(T {
          594802000089,
          "Select a Site for All <name>",
          name = BuildingTemplates[site.building_class].display_name_pl,
        })
      elseif mode then
        self:SetTitle(T(594802000088, "Select a Construction Site"))
      else
        self:SetTitle(named and TITLE or T(594802000087, "Build After Another Site"))
      end

      self:SetTitleHAlign(named and "left" or "center")
      self.idSectionTitle:SetTextHAlign(named and "left" or "center")
      self:SetRolloverTitle(TITLE)
      self:SetRolloverText(RolloverText(site))

      pill.parent:SetVisible(named)
      if named then
        local shown = Shown(target, site)

        pill:SetContext(shown)
        pill:SetRolloverTitle(shown:GetDisplayName())
      end
    end,
  })
end

---- Validation -----------------------------------------------------------------

local function WaitBroken()
  if g_Classes.ConstructionSite[FIELD] ~= nil then
    return "ConstructionSite:" .. FIELD .. " is taken"
  end

  return M.MissingGlobal { "AllMapsForEach", "HandleToObject" }
    or M.MissingMethod("ConstructionSite", "GetConstructionGroupLeader", "SetUIWorking")
end

local function RowBroken()
  if not g_Classes.sectionUplink then
    return "no class sectionUplink"
  end

  for _, method in ipairs {
    "CanBeControlled",
    "CanInteractWithObject",
    "GetCursor",
    "InteractWithObject",
    "OnInteractionModeChanged",
    "ResolveObjAt",
  } do
    if M.site_refused[method] then
      return "no site method " .. method
    end
  end

  return M.MissingGlobal {
    "GetInGameInterfaceModeDlg",
    "GetUnitControlDlg",
    "SelectionArrowAdd",
    "SelectionArrowClearAll",
    "SetUnitControlFocus",
    "SetUnitControlInteractionMode",
  } or M.MissingMethod("UnitDirectionModeDialog", "ActivateUnitControl")
end

-- Sets whether deferred sites are turned on (M.defers), and whether a site can be deferred
-- (M.picks_after). What breaks one goes in M.disabled, once.
function M.ValidateBuildAfter()
  M.defers = M.Works("turning on the sites of Build After", WaitBroken)
  M.picks_after = M.defers and M.Works("row of Build After", RowBroken)
end

M.IsPick, M.PickingSite, M.CanPick, M.PickSite = IsPick, Picking, CanPick, PickSite
M.IsDeferred, M.Forget = IsDeferred, Forget
