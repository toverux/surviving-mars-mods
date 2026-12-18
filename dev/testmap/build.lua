-- Builds a mod's test map from a new game, sent by tools/game.sh testmap after lib.lua and the
-- mod's scene files (mods/<mod>/testmap/). Runs in a real-time thread; SmrMapBuild.step names the
-- step running, then "done" or "failed: <why>". The game ends paused. SmrMapBuild_Only, set before
-- it, runs only the steps it names, on the map as it stands.
SmrMapBuild = { step = "start", only = rawget(_G, "SmrMapBuild_Only") }
SmrMapBuild_Only = nil

-- The game rules of the new game: no needs, no wear, no disasters, fast everything.
local RULES = {
  EasyCompute = true,
  StoryBitsDisabled = true,
  NoDisasters = true,
  RichCoffers = true,
  EasyMaintenance = true,
  FastRockets = true,
  EasyResearch = true,
  MoreApplicants = true,
  EndlessSupply = true,
  IronColonists = true,
  FreeConstruction = true,
  FastScan = true,
}
local LATITUDE, LONGITUDE, SEED = 10, 20, 12345
local GROUND = 15800
-- The underground's cave floor; its rock mass stands well above it.
local UNDERGROUND = 10000

-- A new game on a fixed site and seed, as dev/fixture.lua starts one, with RULES.
local function NewMap()
  while IsChangingMap() or GeneratingMap do
    Sleep(100)
  end

  DoneGame()
  CloseAllDialogs()
  Sleep(1)
  WaitChangeMapDone()

  InitNewGameMissionParams()
  -- No mystery: a random one spawns its own objects (the Mirror Sphere) where scenes go.
  local settings = GetPGGameSettings()
  settings.idMystery = "none"
  NewGame(settings)
  PGGameSettingsDestroy()
  SetNewGameDefaultSettings("regular", RULES)
  Game.idMystery = "none"
  Game.idHintsMode = "off"
  HintsEnabled = "off"
  GenerateRocketCargo()
  GetOverlayValues(LATITUDE * 60, LONGITUDE * 60)
  g_CurrentMapParams.rocket_name, g_CurrentMapParams.rocket_name_base = GenerateRocketName(true)
  g_CurrentMapParams.Seed = SEED

  table.change(config, "SmrMapBuild", { StartGameOnPause = true })
  local ok, err = sprocall(GenerateCurrentRandomMap)
  table.restore(config, "SmrMapBuild")
  if not ok then
    return "map generation failed: " .. tostring(err)
  end

  ShowInGameInterface(true)
  local deadline = RealTime() + 30000
  while GetGameBlockingLoadingScreen() and RealTime() < deadline do
    Sleep(100)
  end
  if not (MainCity and GameState.gameplay) then
    return "not in game after generation"
  end

  -- A new game opens in the overview, which holds the camera: leave it as its own exit does.
  if GetInGameInterfaceMode() == "overview" then
    GetInGameInterface():SetMode("selection")
  end
  SetGameSpeed("pause")
end

local function TextureIndex(id)
  for i, tex in pairs(TerrainTextures) do
    if tex.id == id then
      return i
    end
  end
end

-- Every sector of a map deep-scanned.
local function Scan(map)
  map:SuspendPassEdits("SmrMapBuild")
  local sectors = map.City.MapSectors
  for x = 1, const.SectorCount do
    for y = 1, const.SectorCount do
      sectors[x][y]:Scan("deep scanned")
    end
  end
  map:ResumePassEdits("SmrMapBuild")
end

-- Flat bare ground on a map: the decorations gone, one height and one texture.
local function Level(map, height, texture)
  local w = terrain.GetMapSize(map)

  -- The decoration classes by name, looked up once: a query by class list runs in the engine.
  local decorations = {}
  for name, class in pairs(g_Classes) do
    local decoration = name:starts_with("Stones")
      or name:starts_with("Rocks")
      or name:starts_with("RemovableRocks")
      or name:starts_with("Cliff")
      or name:starts_with("DecCrater")
      or name:starts_with("Underground_Arch")
      or name:starts_with("DecDustDevils")
      or name:starts_with("DecLavaCoils")
    if decoration and not IsKindOf(class, "Object") then
      decorations[#decorations + 1] = name
    end
  end

  -- Each deletion rebuilds the passability under the object unless pass edits wait: the ground step
  -- rebuilds it whole at its end anyway.
  map:SuspendPassEdits("SmrMapBuild")
  map:MapDelete("map", decorations)
  map:ResumePassEdits("SmrMapBuild")

  -- Only game objects hold a height of their own to keep; the rest follow the ground.
  local keep = {}
  map:MapForEach("map", "Object", function(o)
    local p = o:GetPos()
    if p:IsValidZ() then
      keep[#keep + 1] = { o, p:z() - terrain.GetHeight(map, p) }
    end
  end)

  terrain.SetHeight(map, { height = height })
  terrain.InvalidateHeight(map)
  for _, e in ipairs(keep) do
    if IsValid(e[1]) then
      e[1]:SetPos(e[1]:GetPos():SetZ(height + e[2]))
    end
  end

  terrain.SetTerrainType(map, { type = TextureIndex(texture) })
  terrain.InvalidateType(map, box(0, 0, w, w))
  terrain.RebuildPassability(map)
  RebuildBuildableGrid(map)
end

-- The surface: scanned and levelled.
local function Ground()
  Scan(MainMap)
  Level(MainMap, GROUND, "SandRed_1")
end

-- A strip of dark rock just outside the playable border.
local function Border()
  local map = MainMap
  local w = terrain.GetMapSize(map)
  local B = map.mapdata.PassBorder
  local rock = TextureIndex("RockDark")
  local lo, hi = B - 800, w - B + 800
  for v = lo, hi, 500 do
    for _, p in ipairs { point(v, lo), point(v, hi), point(lo, v), point(hi, v) } do
      terrain.SetTypeCircle(map, p, 800, rock)
    end
  end
  terrain.InvalidateType(map, box(0, 0, w, w))
end

-- No cold areas. The game never takes a cold area's cold back off the heat grid, deleted or not
-- (static heaters), so both grids go back to full heat and the other heaters apply again.
local function Warm()
  local map = MainMap
  local heat_grid = map.heat_grid
  map:MapForEach("map", "ColdArea", function(area)
    heat_grid.heaters[area] = nil
    DoneObject(area)
  end)

  heat_grid.grid_target:clear(const.MaxHeat)
  heat_grid.grid:clear(const.MaxHeat)
  heat_grid:ApplyHeaters(true)
  heat_grid:ApplyHeaters(false)
  heat_grid:OnHeatGridChanged()
end

-- Every tech, breakthroughs included, every building and the underground; no building wear.
local function Unlocks()
  UIColony:SetLabelModifier(
    "Consts",
    "SmrTestMapNoWear",
    Modifier:new {
      prop = "BuildingMaintenancePointsModifier",
      amount = 0,
      percent = -100,
      id = "SmrTestMapNoWear",
    }
  )

  PauseInfiniteLoopDetection("SmrMapBuild")
  ForEachPreset("Tech", function(tech)
    local main = not tech.Unknown
      and tech.LockState ~= "hidden"
      and TechGroupToSection(tech.group) == "Main"
    local breakthrough = tech.group == "Breakthroughs" and tech.CanBeResearched
    if (main or breakthrough) and not UIColony:IsTechResearched(tech.id) then
      if breakthrough then
        UIColony:SetTechDiscovered(tech.id)
      end
      UIPlayer:UIResearch(tech.id, "force")
    end
  end)
  ResumeInfiniteLoopDetection("SmrMapBuild")

  CheatUnlockAllBuildings()
  CheatUnlockUnderground()
  local deadline = RealTime() + 60000
  while not UIColony.underground_map_unlocked and RealTime() < deadline do
    Sleep(200)
  end
  if not UIColony.underground_map_unlocked then
    return "underground still locked"
  end
end

-- Every deposit, anomaly and their markers on a map, the research's included, and the underground's
-- rubble and caves, but the passages an Elevator snaps to; then the sectors' lists of them and the
-- stray particle systems.
local function ClearDeposits(map)
  local doomed = {}
  map:MapForEach("map", "Object", function(o)
    -- The underground's rubble and caves are buildings: they go before the buildings are kept.
    if IsKindOfClasses(o, "CaveInRubble", "TunnelBlockerRubble", "JumboCave", "CaveOfWonders") then
      doomed[#doomed + 1] = o
      return
    end

    if
      IsKindOfClasses(
        o,
        "Building",
        "ElevatorPassage",
        "SurfaceUndergroundTunnelMarker",
        "SurfaceUndergroundTunnelSign"
      )
    then
      return
    end

    if
      IsKindOfClasses(
        o,
        "Deposit",
        "DepositMarker",
        "SubsurfaceAnomaly",
        "SafariSight",
        "EffectDeposit"
      )
    then
      doomed[#doomed + 1] = o
    end
  end)
  map:MapForEach("map", "ParSystem", function(o)
    doomed[#doomed + 1] = o
  end)
  DoneObjects(doomed)

  for x = 1, const.SectorCount do
    for y = 1, const.SectorCount do
      local s = map.City.MapSectors[x][y]
      for _, list in pairs(s.markers or empty_table) do
        for i = #list, 1, -1 do
          local m = list[i]
          if not IsValid(m) then
            table.remove(list, i)
            list[m] = nil
          end
        end
      end
      for _, cat in pairs(s.deposits or empty_table) do
        for _, d in pairs(cat) do
          if type(d) == "table" then
            d.amount, d.count = 0, 0
          end
        end
      end
    end
  end
end

-- The underground: scanned, cleared and levelled to its cave floor, one open cave.
local function Underground()
  local map = UndergroundMap
  Scan(map)
  ClearDeposits(map)
  Level(map, UNDERGROUND, "Underground_Gravel_01")
end

-- Drone Hubs of radius R on a hex lattice covering the playable area, without drones: the hubs
-- spawn theirs on the first game tick, which is run here.
local function Hubs()
  local map = MainMap
  local w = terrain.GetMapSize(map)
  local B = map.mapdata.PassBorder
  local R = 50
  local lo, hi = B + 3000, w - B - 3000
  local passages = {}
  map:MapForEach("map", "UndergroundPassage", function(p)
    passages[#passages + 1] = { WorldToHex(p:GetPos():xy()) }
  end)

  local function near(q, r, list, d)
    for _, c in ipairs(list) do
      if HexAxialDistance(q, r, c[1], c[2]) < d then
        return true
      end
    end
  end

  local function plan(oq, orr)
    local centers = {}
    local function add(q, r)
      local x, y = HexToWorld(q, r)
      q, r = WorldToHex(Clamp(x, lo, hi), Clamp(y, lo, hi))
      while near(q, r, passages, 8) do
        q = q + 1
      end
      if not near(q, r, centers, 20) then
        centers[#centers + 1] = { q, r }
      end
    end

    local cq, cr = WorldToHex(w / 2, w / 2)
    cq, cr = cq + oq, cr + orr
    for i = -8, 8 do
      for j = -8, 8 do
        add(cq + i * (R + 1) - j * R, cr + i * R + j * (2 * R + 1))
      end
    end

    -- A hub on each point the lattice left uncovered; a covered point stays covered.
    for x = B, w - B, 2000 do
      for y = B, w - B, 2000 do
        local q, r = WorldToHex(x, y)
        if not near(q, r, centers, R + 1) then
          add(q, r)
        end
      end
    end
    return centers
  end

  local best
  for oq = 0, 50, 10 do
    for orr = 0, 100, 20 do
      local centers = plan(oq, orr)
      if not best or #centers < #best then
        best = centers
      end
    end
    Sleep(1)
  end

  for _, c in ipairs(best) do
    SmrMap.Build("DroneHub", c[1], c[2], 0):SetWorkRadius(R)
  end

  SetGameSpeed(1)
  Sleep(3000)
  SetGameSpeed("pause")
  for _, drone in ipairs(table.copy(UIColony.labels.Drone or empty_table)) do
    drone:DespawnNow()
  end
end

-- The scenes, in order, in this real-time thread: they run game time and switch the view. Their
-- tracks complete once a game tick has run.
local function Scenes()
  local numbers = table.keys(SmrMap.Scenes, true)
  for _, i in ipairs(numbers) do
    local ok, err = pcall(SmrMap.Scenes[i])
    if not ok then
      return "scene " .. i .. ": " .. tostring(err)
    end
  end

  SmrMap.Settle()
end

-- One passage pair where the test map wants its Elevator, at the west end of the spare band r = 551
-- on the surface and on the same hex underground, made as the map generator makes one, and the
-- Elevator on it; the generated pairs and the tunnel signs go. The underground scenes go around the
-- Elevator's underground end, which reveals the ground about it.
local function Elevator()
  local doomed = {}
  local generated = {
    "ElevatorPassage",
    "SurfaceUndergroundTunnelMarker",
    "SurfaceUndergroundTunnelSign",
  }
  for _, map in ipairs { MainMap, UndergroundMap } do
    map:MapForEach("map", generated, function(o)
      doomed[#doomed + 1] = o
    end)
  end
  DoneObjects(doomed)

  local r = 551
  local q = SmrMap.RowEnds(r) + 15
  local up = PlaceBuildingIn("UndergroundPassage", MainMap)
  up:SetPos(MainMap:SnapToTerrain(SmrMap.Hex(q, r)))
  up:SetGameFlags(const.gofPermanent)
  local down = PlaceBuildingIn("SurfacePassage", UndergroundMap)
  down:SetPos(UndergroundMap:SnapToTerrain(SmrMap.Hex(q, r)))
  down:SetGameFlags(const.gofPermanent)
  down:Link(up)

  -- A new building registers in the hex grid the Elevator snaps through a moment after it's placed.
  Sleep(1000)
  SmrMap.Build("Elevator", q, r, 0)
end

local STEPS = {
  { "new game", NewMap },
  { "ground", Ground },
  { "border", Border },
  { "warm", Warm },
  { "unlocks", Unlocks },
  {
    "clear",
    function()
      ClearDeposits(MainMap)
    end,
  },
  { "underground", Underground },
  { "hubs", Hubs },
  { "elevator", Elevator },
  { "scenes", Scenes },
}

-- SmrMapBuild.step names the step running, then "done" or "failed: ...", each step's time after.
CreateRealTimeThread(function()
  local names = table.map(STEPS, 1)
  for _, name in ipairs(SmrMapBuild.only or empty_table) do
    if not table.find(names, name) then
      SmrMapBuild.step = string.format("failed: no step %q (%s)", name, table.concat(names, ", "))
      return
    end
  end

  local times = {}
  for _, step in ipairs(STEPS) do
    if SmrMapBuild.only and not table.find(SmrMapBuild.only, step[1]) then
      goto continue
    end

    SmrMapBuild.step = step[1]
    local start = GetPreciseTicks()
    local ok, err = sprocall(step[2])
    times[#times + 1] = string.format("%s %.1fs", step[1], (GetPreciseTicks() - start) / 1000.0)
    if not ok or err then
      local failure = step[1] .. ": " .. tostring(err)
      SmrMapBuild.step = "failed: " .. failure .. " (" .. table.concat(times, ", ") .. ")"
      return
    end

    Sleep(500)
    ::continue::
  end

  SmrMapBuild.step = "done (" .. table.concat(times, ", ") .. ")"
end)

return "started"
