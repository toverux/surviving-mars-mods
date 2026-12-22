-- When Built: the traits filter of a Dome or a Habitat on its site: the game's own dialog
-- (DomeTraits), opened with the site as its dome, and the control that opens it.

local M = WhenBuilt
local Matches, View, Params = M.Matches, M.View, M.Params

-- On a site's dialog, a trait's rollover leaves out the double-click and the gamepad's X, which the
-- guard blocks there (Hooks.lua).
local function DropSelectHint(list)
  for _, item in ipairs(list) do
    if item.rollover then
      item.rollover.hint = nil
      item.rollover.gamepad_hint = T(7580) -- <DPadLeft> Change value <DPadRight>
    end
  end
end

-- The dialog's object lists its categories from copies of its properties, whose items drop the
-- select colonists line. Its lists fill on their first layout (XContentList:Measure), after this.
local function DropSelectHints(dlg)
  local context, props = dlg.context, {}

  for i, prop in ipairs(context:GetProperties()) do
    local items = prop.items

    props[i] = table.copy(prop)
    props[i].items = items
      and function(obj)
        local list = items(obj)

        -- The game lists a category page through this, unguarded (FilterTable).
        M.Guard("traits rollover", DropSelectHint, list)
        return list
      end
  end

  context.GetProperties = function()
    return props
  end
end

-- Set for all: the dialog's object names its reach in the header, and its APPLY, which the site's
-- ApplyTraitsFilter makes on every Dome and Habitat site (Hooks.lua), is enabled while it would
-- change any of their filters, the clicked site's included, a trait's state included (the game's
-- rule compares the traits alone). CLOSE asks under the game's rule, an edit not applied.
local function SetForAll(dlg, site)
  local context, setting = dlg.context, M.SETTINGS_BY_KEY.traits_filter

  -- Whether any site's filter differs from the one APPLY writes: on a category page, the clicked
  -- site's with that category's traits replaced (TraitsObject:ApplyDomeFilter).
  local function Differs(self, category_id)
    local result = self.filter
    if category_id then
      result = table.copy(site.traits_filter)
      for id, trait in pairs(TraitPresets) do
        if trait.group == category_id then
          result[id] = self.filter[id]
        end
      end
    end

    for _, target in ipairs(M.LabelSites(site, setting.broadcast)) do
      local view, class = View(target)
      if
        view
        and Matches(setting, view, class)
        and not table.equal_values(view.traits_filter, result)
      then
        return true
      end
    end

    return false
  end

  local function CanApplyToAll(self, category_id)
    local ok, differs = M.Guard("set for all", Differs, self, category_id)
    if ok then
      return differs
    end
    return TraitsObject.CanApplyFilter(self, category_id)
  end

  dlg:ActionById("apply").ActionName = T(594802000054, "APPLY TO ALL SITES")
  dlg:ActionsUpdated()

  context.WhenBuiltSetForAll = true
  context.GetDomeName = function() -- As TraitsObject:GetDomeName, on the name of what it reaches.
    return GetCargoSumTitle(T {
      594802000053,
      "Set for all <name> sites",
      name = setting.broadcast_name,
    })
  end
  context.CanApplyFilter = CanApplyToAll
  context.WaitAskToApplyTraitsFilter = function(self)
    self.CanApplyFilter = nil
    TraitsObject.WaitAskToApplyTraitsFilter(self)
    self.CanApplyFilter = CanApplyToAll
  end
  ObjModified(context) -- Redraws the header, which the dialog drew on open.
end

-- Community:OpenFilterTraits's steps, run here: called on the site, it would lift the quarantine on
-- the site object, not in its settings. The site is the dialog's dome (DomeTraits:Open selects and
-- frames it), holding for the dialog's life the dome fields the dialog reads: a copy of its filter
-- and no colonists. The dialog's APPLY calls site:ApplyTraitsFilter (Hooks.lua); under broadcast,
-- it sets the filter on every Dome and Habitat site (SetForAll).
local function OpenTraitsFilter(site, broadcast)
  -- The camera the dialog's Close returns to: the one before any filter dialog opened.
  local camera = DomeTraitsCameraParams or { GetCamera() }
  DomeTraitsCameraParams = false
  CloseDialog("DomeTraits")

  site.traits_filter = table.copy(View(site).traits_filter)
  site.labels = { Colonist = {} }

  local dlg = OpenDialog("DomeTraits", nil, {
    dome = site,
    filter = site.traits_filter,
    colonists = site.labels.Colonist,
  })

  -- Opening the filter lifts the quarantine.
  Params(site).accept_colonists = true
  DomeTraitsCameraParams = camera

  if HintsEnabled ~= "off" then
    HintTrigger("HintFilters")
  end

  -- PREVIOUS/NEXT DOME cycle the built domes (CycleFilterTraits).
  for _, id in ipairs { "prev", "next" } do
    local action = dlg:ActionById(id)

    if action then
      dlg:RemoveAction(action)
    end
  end
  DropSelectHints(dlg)

  if broadcast then
    SetForAll(dlg, site)
  end
end

-- Every way the dialog closes ends in XDialog:Done, which sends DialogClose: the site drops the
-- dome fields, and its panel redraws with the quarantine lifted.
local function DropDomeFields(dlg)
  local site = dlg.context.dome

  if IsKindOf(site, "ConstructionSite") then
    site.traits_filter, site.labels = nil, nil
    ObjModified(site)
  end
end

function OnMsg.DialogClose(dlg)
  if IsKindOf(dlg, "DomeTraits") then
    M.Guard("traits filter close", DropDomeFields, dlg)
  end
end

-- As the game's Filter by Traits button: a click opens the game's dialog on the site, a Ctrl+click
-- opens it to set the filter on every Dome and Habitat site. A right click, Ctrl held or not, and
-- the gamepad's X clear the clicked site's filter.
local function TraitsFilterControl(site, setting)
  return M.NewControl(site, setting, {
    alt = true,
    alt_alone = true,
    alt_x = true,
    hint = function(view)
      local activate = T { 10947, hint = "" } -- <left_click><hint> Activate
      return next(view.traits_filter)
          and T { 594802000051, "<hint><newline><right_click> Clear filter", hint = activate }
        or activate
    end,
    hint_gamepad = function(view)
      local activate = InfopanelButton.RolloverHintGamepad
      return next(view.traits_filter)
          and T { 594802000052, "<hint><newline><ButtonX> Clear filter", hint = activate }
        or activate
    end,
    change = function(step, broadcast)
      if step > 0 then
        OpenTraitsFilter(site, broadcast)
      elseif next(View(site).traits_filter) then
        return function(target)
          Params(target).traits_filter = nil
        end
      end
    end,
  })
end

M.TraitsFilterControl = TraitsFilterControl
