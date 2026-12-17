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
    glows = {
      { preset = "Red", x = 429, y = -118, z = 137, scale = 170 },
      { preset = "Red", x = 429, y = 121, z = 137, scale = 170 },
    },
  },
}

-- Each light's attach offset and orientation, with the prototype's integer arithmetic.
for _, lamp in pairs(LAMPS) do
  for _, light in ipairs(lamp.lights) do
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

local function PlaceLight(unit, light, level, placed)
  local obj = PlaceObjectIn("SpotLight", unit:GetMap())
  placed[#placed + 1] = obj
  obj[TAG] = true
  DeleteOnLoadGame(obj)
  local k = light.dim * level / 100
  local color = light.color

  obj:SetColor(RGB(color[1] * k / 100, color[2] * k / 100, color[3] * k / 100))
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

local function PlaceGlow(unit, glow, placed)
  local obj = PlaceParticles(unit:GetMap(), TAG .. "_Lens" .. glow.preset)
  placed[#placed + 1] = obj

  unit:Attach(obj)
  obj:SetAttachOffset(point(glow.x + 3, glow.y, glow.z))
  obj:SetScale(glow.scale)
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

-- The game's own entity of a unit, which a code reload may find wearing a lit one.
local function Stock(unit)
  return M.dressed[unit] or unit:GetEntity():match("^" .. TAG .. "_(%a+)_%a+$") or unit:GetEntity()
end

-- Puts variant on the unit, or its stock entity back with no variant; returns whether its entity
-- changed. A dressed locomotive casts no shadow from lights, since its lamps sit inside their
-- housings; an entity change puts the flag back on.
local function Wear(unit, stock, variant, locomotive)
  local entity = variant and TAG .. "_" .. stock .. "_" .. variant

  if not entity or not IsValidEntity(entity) then
    entity = stock
    M.dressed[unit] = nil
  else
    M.dressed[unit] = stock
  end

  local changed = unit:GetEntity() ~= entity
  if changed then
    unit:ChangeEntity(entity)
  end

  unit:SetCastLightShadow(not (locomotive and M.dressed[unit]))

  return changed
end

-- placed collects every object placed, which a failure deletes.
local function Dress(train, targets, placed)
  local units = train.train_units
  local head, tail = units[1].obj, units[#units].obj
  local repaint = false

  -- An entity in a save without the mod loads as a grey cube: without the bracket, lights only.
  if M.bracketed then
    for _, entry in ipairs(units) do
      local unit = entry.obj
      local locomotive = IsKindOf(unit, "TrainLocomotive")
      local place = unit == head and "head" or unit == tail and "tail" or "car"

      repaint = Wear(unit, Stock(unit), targets.variants[place], locomotive) or repaint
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
    local level = targets.levels[name]
    local unit = lamp.unit == "head" and head or tail

    if level > 0 then
      for _, light in ipairs(lamp.lights) do
        PlaceLight(unit, light, level, placed)
      end

      -- A glow is saved with its unit: only a unit the bracket covers wears one.
      for _, glow in ipairs(M.glows and M.dressed[unit] and lamp.glows or empty_table) do
        PlaceGlow(unit, glow, placed)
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
      repaint = Wear(unit, Stock(unit)) or repaint
    end
  end

  if repaint then
    train:UpdatePalette()
  end
end

-- Dresses the train for targets, or with no targets puts it back as the game draws it. A failure
-- puts the whole train back: it is all lit or all stock, never half. Returns whether it is dressed.
function M.Dress(train, targets)
  local placed = {}
  local dressed = targets and M.Guard("dress", Dress, train, targets, placed)

  if not dressed then
    for _, obj in ipairs(placed) do
      if IsValid(obj) then
        DoneObject(obj)
      end
    end

    M.Guard("undress", Undress, train)
  end

  return dressed
end

if not M.Guard("glows", M.DefineGlows) then
  M.disabled[#M.disabled + 1] = { what = "lens glows", why = "their particle preset failed" }
end
