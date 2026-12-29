-- When Built's scene for the repo's art/capture.sh, sent through the bridge after its helpers
-- (art/capture.lua), into the same global Art. Positions are for the map of `tools/game.sh fixture`.

local A = rawget(_G, "Art")
A.made = A.made or {}

local DOME = point(255000, 440000) -- Flat ground, a rock ridge to the north-west.
local DOME_SITE = point(15500, 4500) -- The unbuilt dome, from DOME.
-- In range of every site, out of every frame.
local HUBS = { point(26000, -6000), point(-30000, 7000) }
-- The factory's place in the dome, from its centre.
local FACTORY = point(-3300, 0)
-- Where the sites captured for their panel alone go.
local PANEL = point(3300, 600)
-- The freight station's site, from the dome, behind the dome shot's camera.
local FREIGHT = point(-16000, -12000)
local FACTORY_VIEW = point(4800, -6900, 10000) -- Three-quarter view, free camera.
-- Morgan's framing, RTS camera.
local DOME_VIEW = { point(256324, 441321, 26871), point(269465, 448054, 20244) }

local function obj(handle)
  return handle and HandleToObject[handle]
end

local function keep(o)
  A.made[#A.made + 1] = o.handle
  return o
end

local function build(class, pos, angle)
  return keep(PlaceConstructionSite(UICity, class, pos, angle or 0):Complete(true))
end

local function dome_site(pos)
  -- Without its skin a dome completes as its construction entity: no grass, lamps or floor.
  local skin = GetBuildingSkins("DomeBasic")[1]
  return PlaceConstructionSite(
    UICity,
    "DomeBasic",
    pos,
    0,
    { dome_skin = skin, alternative_entity_t = { entity = skin[1] } }
  )
end

-- A position and angle where the building's whole shape lies on the dome's free buildable hexes,
-- the nearest to `near`.
function A.Spot(class, near)
  local dome = obj(A.dome)
  local dq, dr = WorldToHex(dome:GetPos())
  local ddir = HexAngleToDirection(dome:GetAngle())

  local free = {}
  for _, p in ipairs(dome:GetBuildableAreaShape()) do
    local q, r = HexRotate(p:x(), p:y(), ddir)
    free[(dq + q) .. "," .. (dr + r)] = { dq + q, dr + r }
  end
  for key in pairs(A.taken) do
    free[key] = nil
  end

  local shape = GetEntityOutlineShape(BuildingTemplates[class].entity)
  local best, best_dist, cells
  for _, cell in pairs(free) do
    for dir = 0, 5 do
      local fits, used = true, {}
      for _, sp in ipairs(shape) do
        local q, r = HexRotate(sp:x(), sp:y(), dir)
        local key = (cell[1] + q) .. "," .. (cell[2] + r)
        if not free[key] then
          fits = false
          break
        end
        used[#used + 1] = key
      end

      local pos = fits and point(HexToWorld(cell[1], cell[2]))
      if pos and (not best_dist or pos:Dist2D(near) < best_dist) then
        best, best_dist, cells = { pos, dir * 60 * 60 }, pos:Dist2D(near), used
      end
    end
  end

  return best[1], best[2], cells
end

-- Sets the mod option Locked Upgrades, and returns the level it had.
local function set_level(level)
  local options = table.find_value(ModsLoaded, "id", "WhenBuilt").options
  local before = options:GetProperty("LockedUpgrades")

  options:SetProperty("LockedUpgrades", level)
  return before
end

-- Step 1 of the scene: the drone hubs and the dome's site, the rows of locked upgrades hidden.
-- The site needs a few seconds of game time before Setup2 completes it.
function A.Setup()
  A.level = A.level or set_level("Hidden")

  for _, offset in ipairs(HUBS) do
    build("DroneHub", DOME + offset)
  end
  A.dome_site = dome_site(DOME).handle
  SetGameSpeed("normal")
end

-- Step 2: the dome, buildings in it, a small base in front and the unbuilt dome.
function A.Setup2()
  A.dome = keep(obj(A.dome_site):Complete(true)).handle
  A.taken = {}

  local pos, angle, cells = A.Spot("MachinePartsFactory", DOME + FACTORY)
  A.factory_spot = { pos, angle } -- Kept free for the factory.
  for _, key in ipairs(cells) do
    A.taken[key] = true
  end

  for _, class in ipairs { "Apartments", "Diner", "LivingQuarters", "Infirmary", "LivingQuarters" } do
    local pos, angle, used = A.Spot(class, DOME + point(2500, -1500))
    build(class, pos, angle)
    for _, key in ipairs(used) do
      A.taken[key] = true
    end
  end

  local site = HexGetNearestCenter(DOME + DOME_SITE)
  for i = 0, 3 do
    build("SolarPanel", HexGetNearestCenter(site + point(2500 - i * 2400, -11500)))
  end
  for i = 0, 2 do
    build("SolarPanel", HexGetNearestCenter(site + point(1300 - i * 2400, -13600)))
  end

  build("WaterTank", HexGetNearestCenter(DOME + point(6500, -9000)))
  build("OxygenTank", HexGetNearestCenter(DOME + point(4200, -10200)))
  build("MoistureVaporator", HexGetNearestCenter(DOME + point(9000, -9500)))

  local unbuilt = dome_site(site)
  WhenBuilt.Edit(unbuilt, function(params)
    params.notify, params.priority = true, 3
  end)
  A.unbuilt = unbuilt.handle
  SetGameSpeed("pause")
end

-- The factory's site with settings changed, so the finished building's panel has something to show.
function A.Factory()
  SelectObj(false)
  if IsValid(obj(A.factory)) then
    DoneObject(obj(A.factory))
  end
  local site =
    PlaceConstructionSite(UICity, "MachinePartsFactory", A.factory_spot[1], A.factory_spot[2])

  -- Its first three upgrades unlocked (more rows would overflow the panel), two of them queued, one
  -- of these with its bell on, so the rows show every state.
  local upgrades = {}

  for i = 1, 3 do
    upgrades[i] = BuildingTemplates.MachinePartsFactory.upgrades[i].id
    UIColony:UnlockUpgrade(upgrades[i])
  end

  WhenBuilt.Edit(site, function(params)
    params.notify, params.priority = true, 3
    params.closed_shifts, params.closed_workplaces = { false, false, true }, { 0, 4 }
    params.queued_upgrades = { [upgrades[1]] = true, [upgrades[2]] = true }
    params.notify_upgrades = { [upgrades[1]] = true }
  end)
  ObjModified(site)
  A.factory = site.handle

  for i = #Notifications, 1, -1 do
    RemoveNotification(Notifications[i])
  end
end

-- Completes the factory; its notification comes after a few seconds of game time.
function A.Complete()
  A.factory = obj(A.factory):Complete(true).handle
  SetGameSpeed("normal")
end

-- Leaves the mod's notification alone on screen.
function A.OnlyOurNotification()
  for i = #Notifications, 1, -1 do
    if Notifications[i].id ~= "WhenBuiltComplete" then
      RemoveNotification(Notifications[i])
    end
  end
end

local PANEL_CLASS = { UpgradedFarm = "HydroponicFarm" }

-- The settings each panel site shows changed from the defaults.
local PANEL_PARAMS = {
  MartianUniversity = function(params)
    params.notify, params.closed_shifts = true, { false, false, false }
  end,
  HydroponicFarm = function(params, site)
    local crops = {}
    for _, crop in ipairs(g_Classes[site.building_class]:GetCropsAvailable()) do
      if IsCropAvailable(crop) and #crops < 3 then
        crops[#crops + 1] = crop
      end
    end
    params.notify, params.selected_crop = true, crops
    -- No upgrade row, whether or not UpgradedFarm came first.
    UIColony:LockUpgrade("HydroponicFarm_Automation")
  end,
  UpgradedFarm = function(params)
    params.notify, params.priority = true, 3
    UIColony:UnlockUpgrade("HydroponicFarm_Automation")
    params.queued_upgrades = { HydroponicFarm_Automation = true }
    params.notify_upgrades = { HydroponicFarm_Automation = true }
  end,
  SmartApartmentsCCP1 = function(params)
    UIColony:UnlockUpgrade("SmartApartmentsCCP1_HomeCollective")
    params.queued_upgrades = { SmartApartmentsCCP1_HomeCollective = true }
    params.notify_upgrades = { SmartApartmentsCCP1_HomeCollective = true }
    params.closed_residence_slots = 5
  end,
  FreightStation = function(params)
    params.transport_states = { Food = "stockpile", PreciousMinerals = "disabled" }
  end,
}

-- A site captured for its panel alone; it needs a moment of game time to find its dome. A freight
-- station goes outside the dome, which forbids it.
function A.Panel(name)
  A.PanelDone()

  local class = PANEL_CLASS[name] or name
  local site
  if class == "FreightStation" then
    site = FreightStation:PlaceConstructionSite(
      UICity,
      class,
      HexGetNearestCenter(DOME + FREIGHT),
      0,
      {}
    )
  else
    local pos, angle = A.Spot(class, DOME + PANEL)
    site = PlaceConstructionSite(UICity, class, pos, angle)
  end

  if PANEL_PARAMS[name] then
    WhenBuilt.Edit(site, function(params)
      PANEL_PARAMS[name](params, site)
    end)
    ObjModified(site)
  end

  A.panel = site.handle
  SetGameSpeed("normal")
end

function A.PanelDone()
  SelectObj(false)
  if IsValid(obj(A.panel)) then
    DoneObject(obj(A.panel))
  end
  A.panel = nil
end

-- What: "factory", "panel" or "unbuilt" (the dome's site).
function A.Select(what)
  SelectObj(obj(A[what]))
end

function A.View(what)
  if what == "unbuilt" then
    cameraRTS.Activate(1)
    cameraRTS.SetCamera(DOME_VIEW[1], DOME_VIEW[2], 0)
  else
    -- The RTS camera ties its pitch to its zoom; the free camera takes any view.
    local at = obj(A[what]):GetPos():SetTerrainZ(CurrentMap) + point(0, 0, 300)

    cameraMax.Activate(1)
    cameraMax.SetCamera(at + FACTORY_VIEW, at, 0)
  end
end

-- Removes the scene, before art/capture.lua's End.
function A.Teardown()
  SelectObj(false)
  if A.level then
    set_level(A.level)
    A.level = nil
  end

  local hubs = {}
  for _, key in ipairs { "factory", "panel", "unbuilt", "dome_site" } do
    if IsValid(obj(A[key])) then
      DoneObject(obj(A[key]))
    end
  end

  for _, handle in ipairs(A.made) do
    local o = obj(handle)
    if IsValid(o) then
      -- A save carrying a deleted hub's drones stalls the game.
      for _, drone in ipairs(o.drones or empty_table) do
        hubs[#hubs + 1] = drone
      end
      DoneObject(o)
    end
  end

  for _, drone in ipairs(hubs) do
    if IsValid(drone) then
      DoneObject(drone)
    end
  end
  for _, drone in ipairs(table.copy(UICity.labels.OrphanDrone or empty_table)) do
    if IsValid(drone) then
      DoneObject(drone)
    end
  end
end

return true
