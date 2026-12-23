-- When Built: projects, the sites of the game's landscaping tools and of Blast Mining. They leave
-- no building, so Notify is all they have, and their notification is raised as they complete (the
-- hook on their Complete, Hooks.lua), apart from the buildings' one.

local M = WhenBuilt

M.PROJECT_NOTIFICATION = "WhenBuiltProjectComplete"

local function IsProject(site)
  return IsKindOf(site, "LandscapeConstructionSiteBase")
end

-- The notification's entry for a project about to complete with Notify on, else nil. A save keeps
-- it: plain data, whose names and shape every later release reads.
--   name, icon   its tool's.
--   pos          where its site stands.
--   city         the handle of its map's city, which no map taking that one's place has.
local function ReadProject(site)
  if not M.projects_notify or not IsValid(site) or not M.Get(site, "notify") then
    return
  end

  local template = BuildingTemplates[site.building_class]

  return {
    name = template.display_name,
    icon = template.display_icon,
    pos = site:GetVisualPos(),
    city = site.city.handle,
  }
end

-- The city of the map a project was on, or nil once that map is gone.
local function ProjectCity(project)
  local city = HandleToObject[project.city]

  return IsValid(city) and city or nil
end

-- The game changes map by itself for an object only, not for a place, for which its own click
-- (NotificationViewObj, Lua/MarsNotifications.lua) comes down to ViewObjectMars.
local function ViewProject(project)
  local city = ProjectCity(project)
  if not city then
    return
  end

  local slot = city:GetMapSlot()

  CreateRealTimeThread(function()
    -- This returns at once on the map in view, and sleeps otherwise, which Guard's procall
    -- forbids: only the view is guarded.
    ChangeCurrentMapSlot(slot, true)
    M.Guard("view project", ViewObjectMars, project.pos)
  end)
end

if not NotificationPresets[M.PROJECT_NOTIFICATION] then
  M.Guard("project notification preset", PlaceObj, "NotificationPreset", {
    id = M.PROJECT_NOTIFICATION,
    group = "Default",
    Title = T(594802000059, "Project Complete"),
    -- The game counts only entries that are objects.
    RightTitle = Untranslated("<GetCountWhenMany>"),
    ItemText = T(100525517456, "<DisplayName>"),
    Image = M.IMAGES .. "notification_project.png",
    FxAction = "UINotification",
    Expiration = 60000,
    GameTime = false,
    -- The entry goes in as obj, by which a click tells one from the next.
    GetObjectItem = function(self, project)
      return SubContext(self, {
        obj = project,
        DisplayName = project.name,
        display_icon = project.icon,
        obj_icon_big = true, -- Highlighted as a building's row, whose icon has the same size.
      })
    end,
    ViewFunc = function(_, project)
      M.Guard("view project", ViewProject, project)
    end,
    -- The game's own validation passes any entry that is no object of a map.
    UpdatePeriod = 1000,
    UpdateFunc = function(self)
      M.Guard("validate projects", ValidateNotificationObjects, self, ProjectCity)
    end,
  })
end

-- Why no project can notify in this game, or nil.
local function ProjectsBroken()
  if not NotificationPresets[M.PROJECT_NOTIFICATION] then
    return "no notification preset"
  end

  return M.MissingGlobal {
    "AddObjectToNotification",
    "ChangeCurrentMapSlot",
    "HandleToObject",
    "SubContext",
    "ValidateNotificationObjects",
    "ViewObjectMars",
  } or M.MissingMethod("NotificationPreset", "GetCountWhenMany")
end

-- Sets whether projects can notify (M.projects_notify), without which they have no button. What
-- breaks it goes in M.disabled, once: a hook left out (M.PROJECT_HOOK, Hooks.lua) is there already.
function M.ValidateProjects()
  M.projects_notify = M.PROJECT_HOOK ~= nil
  if not M.projects_notify then
    return
  end

  local ok, why = M.Guard("validate project notification", ProjectsBroken)

  why = ok and why or not ok and "validation failed"
  if why then
    M.projects_notify = false
    M.disabled[#M.disabled + 1] = { what = "notification of projects", why = why }
  end
end

M.IsProject, M.ReadProject = IsProject, ReadProject
