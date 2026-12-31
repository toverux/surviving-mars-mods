-- When Built: the settings a colony's new sites start with, by building, and the button of a site's
-- When Built section that records them.
-- A default is what the section showed when it was recorded, the settings that point at one object
-- left out (setting.default). A site the player places from no copy starts from it, and holds it as
-- its own from then on: what of it the player could set on that site by hand, the rest waiting in
-- the default for the colony to unlock it.
-- It is kept in the save, on the colony, so every map of a game shares it. By the mod option Keep
-- Defaults for New Games, it is kept for the player's next games too, in the storage the game gives
-- each mod: a new colony starts with a copy of those, its own from then on.

local M = WhenBuilt
local Has, Matches, Valid, View, Stored = M.Has, M.Matches, M.Valid, M.View, M.Stored

-- The colony's field holding them, a save key: { [building's template id] = its settings }, by the
-- keys of copy_params. One recorded from an untouched site is an empty table.
local FIELD = "WhenBuiltDefaults"

---- The defaults ---------------------------------------------------------------

local function Recorded(id)
  local defaults = UIColony and rawget(UIColony, FIELD)
  local recorded = type(defaults) == "table" and defaults[id]

  return type(recorded) == "table" and recorded or nil
end

---- The next games ---------------------------------------------------------------

-- Whether this game shares its defaults with the next ones. A tutorial's colony is none of the
-- player's.
local function Keeps()
  return M.keeps_defaults
    and (CurrentModOptions or empty_table).KeepDefaults ~= false
    and not rawget(_G, "g_Tutorial")
end

-- The storage holds { defaults = the same table as the colony's field }, as Lua code. What cannot
-- be read counts as none.
local function ReadKept()
  local err, code = ReadModPersistentData()
  if not err and not code then
    return {}
  end

  local stored
  if not err then
    err, stored = LuaCodeToTuple(code)
  end

  local defaults = not err and type(stored) == "table" and stored.defaults
  if type(defaults) == "table" then
    return defaults
  end

  M.Log("defaults kept for new games not read: %s", tostring(err or "not a table of defaults"))
  return {}
end

-- Records the settings, or none, for the next games too. The other buildings' stay, those this game
-- does not have included.
local function Keep(id, settings)
  local defaults = ReadKept()
  defaults[id] = settings

  local err = WriteModPersistentData(TupleToLuaCode { defaults = defaults })
  if err then
    M.Log("default of %s not kept for new games: %s", id, tostring(err))
  end
end

local function StartColony()
  if Keeps() and rawget(UIColony, FIELD) == nil then
    local defaults = ReadKept()

    UIColony[FIELD] = next(defaults) and defaults or nil
  end
end

-- Sent once per new game, as its first map is made, and by no load of a save.
OnMsg.CityStart = M.Guarded("defaults of a new colony", StartColony)

local function KeepBroken()
  return M.MissingGlobal {
    "LuaCodeToTuple",
    "ReadModPersistentData",
    "TupleToLuaCode",
    "WriteModPersistentData",
  }
end

-- Sets whether defaults can be kept for new games (M.keeps_defaults). What breaks it goes in
-- M.disabled, once.
function M.ValidateDefaults()
  M.keeps_defaults = M.Works("defaults for new games", KeepBroken)
end

---- What a site starts with ------------------------------------------------------

-- Records the settings as the building's default, or none.
local function Record(id, settings)
  local defaults = rawget(UIColony, FIELD)

  if type(defaults) ~= "table" then
    defaults = {}
    UIColony[FIELD] = defaults
  end

  defaults[id] = settings

  if Keeps() then
    M.Guard("default for new games", Keep, id, settings)
  end
end

-- A copy of what a default takes of settings, a site's or a recorded one: the settings the mod has
-- now, and the keys their rows write beside theirs, those left empty apart. A copy placed on the
-- site can have brought more, such as the name of a Dome.
local function DefaultOf(settings)
  local default = {}

  local function Take(key)
    local value = settings[key]

    if value ~= nil and not (type(value) == "table" and next(value) == nil) then
      default[key] = value
    end
  end

  for _, setting in ipairs(M.SETTINGS) do
    if setting.default ~= false then
      Take(setting.key)

      for _, key in ipairs(setting.beside or empty_table) do
        Take(key)
      end
    end
  end

  return table.copy(default, true)
end

-- What of a recorded default the player could set on the site by hand, as the colony stands: a crop
-- still locked, or a Rover before its tech, is left out. A value under a setting of other buildings
-- stays: a station copied keeps a locked resource's removal in the depots' storage_modes.
local function Offered(site, recorded)
  local settings = DefaultOf(recorded)
  local view, class = View(site, settings)
  if not view then
    return settings
  end

  local offered = table.copy(settings)

  for _, setting in ipairs(M.SETTINGS) do
    local key = setting.key
    local value = settings[key]

    if value ~= nil and Has(class, setting) then
      if not Matches(setting, view, class) or not Valid(key, value, view, class) then
        offered[key] = nil
      elseif setting.offered then
        local ok, rest = M.Guard("offered " .. key, setting.offered, value, view, class)

        offered[key] = ok and rest or nil
      end
    end
  end

  -- A Robots shift left out goes to colonists: it had closed all their slots.
  local slots, robots = offered.closed_workplaces, recorded.robot_shifts
  if not offered.robot_shifts and type(slots) == "table" and type(robots) == "table" then
    for shift, was in pairs(robots) do
      if was then
        slots[shift] = 0
      end
    end
  end

  return offered
end

-- The settings a new site starts with, a table of its own, or nil where it starts with none: its
-- building has no default, or one that is the game's own settings.
function M.DefaultParams(site)
  local recorded = Recorded(site.building_class)
  if not recorded then
    return
  end

  local settings = Offered(site, recorded)

  return next(settings) and table.overwrite(M.NewParams(), settings) or nil
end

-- Gives a site just placed its default, unless it stands for something that has its settings: a
-- ruin being rebuilt, a station it joins, or the first line of the station it is a line of.
function M.StartFromDefault(site)
  if site.rebuild or M.JoinsBuilt(site) or M.Holder(site) ~= site then
    return
  end

  site.copy_params = M.DefaultParams(site) or site.copy_params
end

-- A stand-in for the site a construction controller would place, which starts from the copy the
-- controller holds, or from the building's default.
function M.CursorSite(controller)
  local site = setmetatable({
    building_class = controller.template,
    city = controller.city,
  }, { __index = ConstructionSite })

  site.copy_params = controller.copy_params or M.DefaultParams(site)
  return site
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

-- "none": the building has no default. "same": the site shows it, whole as it was just recorded or
-- as a new site starts with it. "other": the site does neither.
local function DefaultState(site)
  local recorded = Recorded(site.building_class)
  if not recorded then
    return "none"
  end

  local same = Shows(site, DefaultOf(recorded)) or Shows(site, Offered(site, recorded))

  return same and "same" or "other"
end

---- The button -----------------------------------------------------------------

-- What the button does: in this game, and in the next ones where they get the default too.
local function Purpose(site)
  local name = BuildingTemplates[site.building_class].display_name

  if Keeps() then
    return T {
      594802000100,
      "Start new <name> sites with this site's settings, in this game and those you start later. Copies and rebuilt buildings keep their settings.",
      name = name,
    }
  end

  return T {
    594802000071,
    "Start new <name> sites with this site's settings. Copies and rebuilt buildings keep their settings.",
    name = name,
  }
end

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
-- the gamepad's Y, clears it whatever the site's settings, and does nothing where the colony has
-- none: one kept for new games stays.
local function Click(step)
  return function(site)
    local state = DefaultState(site)
    if step < 0 and state == "none" then
      return
    end

    local record = step > 0 and state ~= "same"

    Record(site.building_class, record and DefaultOf(Stored(site) or empty_table) or nil)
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
        Purpose(site),
        STATUS[state],
      }, "<newline><newline>"))
    end,
  })
end

-- For smoke/.
M.StartColony = StartColony
