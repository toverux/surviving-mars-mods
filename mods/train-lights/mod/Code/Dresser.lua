-- Train Lights: the dresser, which puts a train's lamp targets (Decision.lua) on its units: their
-- lit entities, palette and shadow flag, and the lights and lens glows attached.

local M = TrainLights

local TAG = CurrentModId

-- The lamps, in the prototype's terms, in cm on the locomotive with its nose at +x. A light sits
-- 30 cm before x, then back along the beam's axis, inside its housing, so a cone starts at the
-- lens; lift raises it. Pitch tilts a spotlight's beam down from the horizon and yaw swings it, in
-- degrees. Dim scales the colour in percent, since intensity is coarse and far from linear. Range
-- is in m, src in cm. A glow sits 3 cm proud of its lens, scale in percent of its preset.
local WHITE, RED = { 255, 242, 225 }, { 255, 6, 2 }
local LAMPS = {
  headlamp = {
    unit = "head",
    lights = {
      -- The roof beam lights the track and a pool ahead; its cutoff covers the pool.
      {
        x = 315,
        y = 0,
        z = 380,
        lift = 15,
        back = 130,
        pitch = 14,
        yaw = 0,
        color = WHITE,
        dim = 30,
        intensity = 245,
        range = 70,
        outer = 40,
        inner = 30,
        src = 0,
        cutoff = 20000,
      },
    },
    glows = { { preset = "White", x = 309, y = 2, z = 394, scale = 100 } },
  },
  low = {
    unit = "head",
    lights = {
      {
        x = 429,
        y = -120,
        z = 137,
        back = 130,
        pitch = 15,
        yaw = -10,
        color = WHITE,
        dim = 12,
        intensity = 245,
        range = 50,
        outer = 60,
        inner = 25,
        src = 100,
      },
      {
        x = 429,
        y = 120,
        z = 137,
        back = 130,
        pitch = 15,
        yaw = 10,
        color = WHITE,
        dim = 12,
        intensity = 245,
        range = 50,
        outer = 60,
        inner = 25,
        src = 100,
      },
    },
    glows = {
      { preset = "White", x = 429, y = -118, z = 137, scale = 100 },
      { preset = "White", x = 429, y = 121, z = 137, scale = 100 },
    },
  },
  tail = {
    unit = "tail",
    lights = {},
    glows = {
      { preset = "Red", x = 429, y = -118, z = 137, scale = 170 },
      { preset = "Red", x = 429, y = 121, z = 137, scale = 170 },
    },
  },
  spill = {
    unit = "tail",
    lights = {
      -- A faint red spill straight back. A shadowless light leaves a red trail on what it lit.
      {
        x = 429,
        y = 0,
        z = 137,
        pitch = 0,
        yaw = 0,
        color = RED,
        dim = 14,
        intensity = 240,
        range = 6,
        outer = 120,
        inner = 30,
        src = 200,
      },
    },
    glows = {},
  },
}

-- Each light's attach offset and orientation, with the prototype's integer arithmetic, and the lamp
-- each light and glow belongs to, which a fade reads.
for name, lamp in pairs(LAMPS) do
  for _, glow in ipairs(lamp.glows) do
    glow.lamp = name
  end

  for _, light in ipairs(lamp.lights) do
    light.lamp = name
    local pitch, yaw, back = light.pitch * 60, light.yaw * 60, light.back or 0

    light.offset = point(
      light.x + 30 - back * (cos(pitch) * cos(yaw) / 4096) / 4096,
      light.y - back * (cos(pitch) * sin(yaw) / 4096) / 4096,
      light.z + (light.lift or 0) + back * sin(pitch) / 4096
    )
    -- A spotlight shines down -z: tilted up to the horizon less its pitch, then swung by its yaw.
    light.axis, light.angle = ComposeRotation(axis_y, -(90 - light.pitch) * 60, axis_z, yaw)
  end
end

---- Lens glows ---------------------------------------------------------------------------

-- PlaceObj reads a class's properties as a flat list of names and values.
local function Props(props)
  local list = {}

  for name, value in pairs(props) do
    list[#list + 1] = name
    list[#list + 1] = value
  end

  return list
end

-- A small hot core and a faint halo facing the camera, as the game's WindTurbine_RedLight does.
local function Emitter(bin, size, alpha)
  return PlaceObj(
    "ParticleEmitter",
    Props {
      label = "Lens " .. bin,
      bins = set(bin),
      world_space = false,
      emit_detail_level = 100,
      max_live_count = 1,
      parts_per_sec = 100000,
      lifetime_min = 100000000,
      lifetime_max = 100000000,
      size_min = size,
      size_max = size,
      shader = "Additive",
      texture = "Textures/Particles/GlowSoft.tga",
      far_softness = 0,
      near_softness = 30,
      alpha = range(alpha, alpha),
      outlines = { { point(96, 3904), point(3904, 3904), point(3904, 128), point(224, 128) } },
    }
  )
end

local GLOWS = {
  White = {
    color = RGBA(255, 240, 215, 255),
    halo = 900,
    halo_alpha = 60,
    core = 350,
    core_alpha = 220,
  },
  Red = { color = RGBA(255, 0, 0, 255), halo = 700, halo_alpha = 120, core = 280, core_alpha = 255 },
}

-- The particle presets, defined again on every load of the code: the game keeps one per id.
function M.DefineGlows()
  for name, glow in pairs(GLOWS) do
    local id = TAG .. "_Lens" .. name
    local old = ParticleSystemPresets[id]

    if old then
      old:delete()
    end

    PlaceObj("ParticleSystemPreset", {
      id = id,
      group = "Default",
      particles_scale_with_object = true,
      PlaceObj(
        "ParticleBehaviorColorize",
        Props {
          bins = set("B", "C"),
          start_color_min = glow.color,
          start_color_max = glow.color,
          type = "Start color only",
        }
      ),
      Emitter("B", glow.halo, glow.halo_alpha),
      Emitter("C", glow.core, glow.core_alpha),
    })
    ParticlesReload(id)
  end

  M.glows = true
end

---- Dress ----------------------------------------------------------------------------------

-- Whether an attach is the mod's. A glow is part of its unit, which the game saves and gives a new
-- Lua table on a load: its preset name tells.
function M.Ours(obj)
  if IsKindOf(obj, "ParSystemBase") then
    return obj:GetParticlesName():sub(1, #TAG + 1) == TAG .. "_"
  end

  return rawget(obj, TAG)
end

-- A unit's SI modulation as the game draws it, which a lit unit's brightness scales.
M.STOCK_SI = 100

-- A light's colour at level, in percent of its lamp's at full brightness: intensity is coarse and
-- far from linear.
local function Shade(obj, light, level)
  local k = light.dim * level / 100
  local color = light.color

  obj:SetColor(RGB(color[1] * k / 100, color[2] * k / 100, color[3] * k / 100))
end

-- The mod's objects keep the light or glow they were placed for under TAG, its lamp's level setting
-- their colour or opacity.
local function PlaceLight(unit, light, level, placed)
  local obj = PlaceObjectIn("SpotLight", unit:GetMap())
  placed[#placed + 1] = obj
  obj[TAG] = light
  DeleteOnLoadGame(obj)

  Shade(obj, light, level)
  obj:SetIntensity(light.intensity)
  obj:SetAttenuationRadius(light.range * guim)
  obj:SetSourceRadius(light.src)
  obj:SetAttenuationShape(0)
  obj:SetConeOuterAngle(light.outer)
  obj:SetConeInnerAngle(Min(light.inner, light.outer - 1))
  obj:SetCastShadows(true)
  -- A light is eye candy by default, which a lower Object Detail may hide.
  obj:SetDetailClass("Essential")
  if light.cutoff then
    obj:SetProperty("CutOff", light.cutoff)
  end

  unit:Attach(obj)
  obj:SetAttachOffset(light.offset)
  obj:SetAttachAxis(light.axis)
  obj:SetAttachAngle(light.angle)
end

-- A glow at level: its opacity, which stops at 100, then its size past it.
local function Glow(obj, glow, level)
  obj:SetScale(glow.scale * Max(100, level) / 100)
  obj:SetOpacity(level)
end

local function PlaceGlow(unit, glow, level, placed)
  local obj = PlaceParticles(unit:GetMap(), TAG .. "_Lens" .. glow.preset)
  placed[#placed + 1] = obj
  obj[TAG] = glow

  unit:Attach(obj)
  obj:SetAttachOffset(point(glow.x + 3, glow.y, glow.z))
  Glow(obj, glow, level)
end

-- The mod's attaches on a unit.
local function Strip(unit)
  local doomed = {}

  unit:ForEachAttach(function(obj)
    if M.Ours(obj) then
      doomed[#doomed + 1] = obj
    end
  end)

  DoneObjects(doomed)
end

-- Each train unit class, to the stock entities the mod knows on it, true where it has a lit copy.
local KNOWN = {
  TrainLocomotive = { TrainEngine = true },
  TrainCarPassenger = { TrainCarPassenger = true },
  TrainCar = { TrainCar = false },
}

-- The unknown entity names already logged, once each a session.
M.unknown = {}

-- Whether the unit has a lit copy: true, false for a known unit the mod never dresses, nil for an
-- unknown one, likely another mod's model, logged once per entity name.
local function Known(unit)
  local stock = M.Stock(unit:GetEntity())
  local known = KNOWN[unit.class] and KNOWN[unit.class][stock]

  if known == nil and not M.unknown[stock] then
    M.unknown[stock] = true

    local locomotive = IsKindOf(unit, "TrainLocomotive")

    M.Log(
      "unknown train %s %s, likely another mod's: %s",
      locomotive and "model" or "car model",
      stock,
      locomotive and "trains with it stay unlit"
        or "these cars stay unlit, their train keeps its lamps"
    )
  end

  return known
end

-- Puts variant on the unit at brightness, in percent, or its stock entity back with no variant;
-- returns whether its entity changed. A dressed locomotive casts no shadow from lights, since its
-- lamps sit inside their housings; an entity change puts the flag back on.
local function Wear(unit, variant, brightness)
  local stock = M.Stock(unit:GetEntity())
  local entity = variant and TAG .. "_" .. stock .. "_" .. variant
  local was = M.dressed[unit]

  if not entity or not IsValidEntity(entity) then
    entity = stock
  end

  M.dressed[unit] = entity ~= stock or nil

  if M.dressed[unit] or was then
    unit:SetSIModulation(M.dressed[unit] and M.STOCK_SI * brightness / 100 or M.STOCK_SI)
  end

  local changed = unit:GetEntity() ~= entity
  if changed then
    unit:ChangeEntity(entity)
  end

  if M.dressed[unit] and IsKindOf(unit, "TrainLocomotive") then
    unit:SetCastLightShadow(false)
  end

  return changed
end

-- placed collects every object placed, which a failure deletes. Returns true when the train
-- steps aside: a locomotive is unknown, and nothing is placed.
local function Dress(train, targets, placed)
  local units = train.train_units
  local head, tail = units[1].obj, units[#units].obj
  local repaint = false
  local known = {}

  for i, entry in ipairs(units) do
    known[i] = Known(entry.obj)

    if known[i] == nil and IsKindOf(entry.obj, "TrainLocomotive") then
      return true
    end
  end

  -- An entity in a save without the mod loads as a grey cube: without the bracket, lights only.
  -- A unit with no lit copy is left as drawn.
  if M.bracketed then
    for i, entry in ipairs(units) do
      local unit = entry.obj
      local place = unit == head and "head" or unit == tail and "tail" or "car"

      if known[i] then
        repaint = Wear(unit, targets.variants[place], targets.brightness) or repaint
      else
        -- A unit another mod re-skinned since it was dressed is no longer the mod's: it takes the
        -- stock SI modulation back, which an entity change keeps.
        Wear(unit)
      end
    end
  end

  -- Skins are recolours of one entity, set on the entity in place.
  if repaint then
    train:UpdatePalette()
  end

  for _, entry in ipairs(units) do
    Strip(entry.obj)
  end

  for name, lamp in pairs(LAMPS) do
    local level = targets.levels[name] * targets.brightness / 100
    local unit = lamp.unit == "head" and head or tail

    if level > 0 then
      for _, light in ipairs(lamp.lights) do
        PlaceLight(unit, light, level, placed)
      end

      -- A glow is saved with its unit: only a unit the bracket covers wears one.
      for _, glow in ipairs(M.glows and M.dressed[unit] and lamp.glows or empty_table) do
        PlaceGlow(unit, glow, level, placed)
      end
    end
  end
end

-- Puts the game's own look back on every unit of the train.
local function Undress(train)
  local repaint = false

  for _, entry in ipairs(train.train_units or empty_table) do
    local unit = entry.obj

    if IsValid(unit) then
      Strip(unit)
      repaint = Wear(unit) or repaint
    end
  end

  if repaint then
    train:UpdatePalette()
  end
end

-- Sets the targets' levels on the lights and glows in place, which a fade changes every frame.
local function Fade(train, targets)
  local units = train.train_units

  for _, unit in ipairs { units[1].obj, units[#units].obj } do
    unit:ForEachAttach(function(obj)
      local spec = rawget(obj, TAG)
      local level = spec and targets.levels[spec.lamp]

      if not level then
        return
      end

      level = level * targets.brightness / 100

      if IsKindOf(obj, "ParSystemBase") then
        Glow(obj, spec, level)
      else
        Shade(obj, spec, level)
      end
    end)
  end
end

-- Whether a train dressed for worn takes targets in place: the same variants and brightness, and
-- the same lamps lit, which are placed only while lit.
local function InPlace(targets, worn)
  if
    not (worn and targets and targets.brightness == worn.brightness)
    or not table.equal_values(targets.variants, worn.variants)
  then
    return false
  end

  for name, level in pairs(targets.levels) do
    if (level > 0) ~= (worn.levels[name] > 0) then
      return false
    end
  end

  return true
end

-- Dresses the train for targets, or with no targets puts it back as the game draws it; worn, the
-- targets it wears, has a fade set its levels in place. A train stepping aside, and a failure, put
-- the whole train back: it is all lit or all stock, never half. Returns whether the train wears
-- targets, stepping aside included: only a failure is tried again.
function M.Dress(train, targets, worn)
  if InPlace(targets, worn) then
    return M.Guard("fade", Fade, train, targets)
  end

  local placed = {}
  local ok, aside = false, false

  if targets then
    ok, aside = M.Guard("dress", Dress, train, targets, placed)
  end

  if not ok or aside then
    for _, obj in ipairs(placed) do
      if IsValid(obj) then
        DoneObject(obj)
      end
    end

    M.Guard("undress", Undress, train)
  end

  return ok
end

M.Guard("glows", M.DefineGlows)
