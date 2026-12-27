-- When Built: the settings a colony's new sites start with, by building, and the button of a site's
-- When Built section that records them.
-- A default is what the section showed when it was recorded, the settings that point at one object
-- left out (setting.default). A site the player places from no copy starts from it, and holds it as
-- its own from then on. It is kept in the save, on the colony, so every map of a game shares it.

local M = WhenBuilt
local Matches, View, Stored = M.Matches, M.View, M.Stored

-- The colony's field holding them, a save key: { [building's template id] = its settings }, by the
-- keys of copy_params. One recorded from an untouched site is an empty table.
local FIELD = "WhenBuiltDefaults"

---- The defaults ---------------------------------------------------------------

local function Recorded(id)
  local defaults = UIColony and rawget(UIColony, FIELD)
  local recorded = type(defaults) == "table" and defaults[id]

  return type(recorded) == "table" and recorded or nil
end

local function Record(id, settings)
  local defaults = rawget(UIColony, FIELD)

  if type(defaults) ~= "table" then
    defaults = {}
    UIColony[FIELD] = defaults
  end

  defaults[id] = settings
end

-- A copy of what a default takes of settings, a site's or a recorded one: the settings the mod has
-- now, and the keys their rows write beside theirs, those left empty apart. A copy placed on the
-- site can have brought more, such as the name of a Dome.
local function Kept(settings)
  local kept = {}

  local function Keep(key)
    local value = settings[key]

    if value ~= nil and not (type(value) == "table" and next(value) == nil) then
      kept[key] = value
    end
  end

  for _, setting in ipairs(M.SETTINGS) do
    if setting.default ~= false then
      Keep(setting.key)

      for _, key in ipairs(setting.beside or empty_table) do
        Keep(key)
      end
    end
  end

  return table.copy(kept, true)
end

-- The settings a new site of a building starts with, a table of its own, or nil where it starts
-- with none: no default, or one that is the game's own settings.
function M.DefaultParams(id)
  local settings = Kept(Recorded(id) or empty_table)

  return next(settings) and table.overwrite(M.NewParams(), settings) or nil
end

-- Gives a site just placed its default, unless it stands for something that has its settings: a
-- ruin being rebuilt, a station it joins, or the first line of the station it is a line of.
function M.StartFromDefault(site)
  if site.rebuild or M.JoinsBuilt(site) or M.Holder(site) ~= site then
    return
  end

  site.copy_params = M.DefaultParams(site.building_class) or site.copy_params
end

---- The match ------------------------------------------------------------------

-- Whether two values read alike: an entry unset, off, or empty is the same as none.
local function Same(a, b)
  if type(a) ~= "table" and type(b) ~= "table" then
    return (a or false) == (b or false)
  end

  a, b = a or empty_table, b or empty_table
  if type(a) ~= "table" or type(b) ~= "table" then
    return false
  end

  for key, value in pairs(a) do
    if not Same(value, b[key]) then
      return false
    end
  end
  for key, value in pairs(b) do
    if a[key] == nil and not Same(nil, value) then
      return false
    end
  end

  return true
end

local function ShowAlike(setting, view, other, class)
  if not setting.mode then
    return Same(view[setting.key], other[setting.key])
  end

  for _, res in ipairs(setting.resources(view, class)) do
    if M.ResourceMode(setting, view, res) ~= M.ResourceMode(setting, other, res) then
      return false
    end
  end

  return true
end

-- Whether the site shows what it would if it had started from the default. Both are read as the
-- site stands, so a setting put back to what it was, or one the default names and this colony does
-- not have, makes no difference. A setting neither stores reads the same in both.
local function Shows(site, default)
  local view, class = View(site)
  local other = View(site, default)
  local stored = Stored(site) or empty_table

  for _, setting in ipairs(M.SETTINGS) do
    local key = setting.key
    local held = setting.mode or stored[key] ~= nil or default[key] ~= nil

    if
      held
      and setting.default ~= false
      and Matches(setting, view, class)
      and not ShowAlike(setting, view, other, class)
    then
      return false
    end
  end

  return true
end

-- "none": the building has no default. "same": the site shows it. "other": the site does not.
local function DefaultState(site)
  local recorded = Recorded(site.building_class)

  return not recorded and "none" or Shows(site, Kept(recorded)) and "same" or "other"
end

---- The button -----------------------------------------------------------------

local STATUS = {
  none = T(594802000072, "Current default: <em>the game's settings</em>"),
  same = T(594802000073, "Current default: <em>these settings</em>"),
  other = T(594802000074, "Current default: <em>other settings</em>"),
}

local CLEAR = T(594802000076, "Clear default")

local PRESS = {
  none = T(886675989885, "Set as default"),
  same = CLEAR,
  other = T(594802000075, "Replace default"),
}

-- A click records the site's settings, or clears the default they already are. A right click, or
-- the gamepad's Y, clears it whatever the site's settings.
local function Click(step)
  return function(site)
    local record = step > 0 and DefaultState(site) ~= "same"

    Record(site.building_class, record and Kept(Stored(site) or empty_table) or nil)
  end
end

-- Adds the button to parent, lit while the site shows its building's default. props are its
-- window's.
function M.DefaultButton(parent, site, setting, props)
  local state -- As of the last update, which runs before the hints.

  local function Hint(press, clear)
    return function()
      local hint = Untranslated(press .. " ") .. PRESS[state]

      return state == "other" and hint .. Untranslated("<newline>" .. clear .. " ") .. CLEAR or hint
    end
  end

  local control = M.NewControl(site, setting, {
    alt = true,
    alt_alone = true,
    alt_y = true,
    hint = Hint("<left_click>", "<right_click>"),
    hint_gamepad = Hint("<ButtonA>", "<ButtonY>"),
    change = Click,
  })

  M.NewButton(parent, control, {
    props = props,
    update = function(self)
      state = DefaultState(site)

      self:SetIcon(M.IMAGES .. (state == "same" and "default_on.png" or "default.png"))
      self:SetRolloverTitle(T(594802000070, "Set as Default"))
      self:SetRolloverText(table.concat({
        T {
          594802000071,
          "Start new <name> sites with this site's settings. Copies and rebuilt buildings keep their own.",
          name = BuildingTemplates[site.building_class].display_name,
        },
        STATUS[state],
      }, "<newline><newline>"))
    end,
  })
end
