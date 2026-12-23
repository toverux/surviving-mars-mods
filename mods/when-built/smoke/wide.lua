-- The wide run's first step (smoke/wide.sh): generates an asteroid, and gives the other steps what
-- they call. WhenBuiltWide holds the city of each map, which a replayed mismatch names.

local Panel = WhenBuiltPanel

local wide = { surface = MainMap.City, underground = UndergroundMap.City }

rawset(_G, "WhenBuiltWide", wide)

-- Shows the map called name over its middle, where the first sites stand, then sweeps every
-- template on it.
function Panel.SweepMap(name, options)
  local city = wide[name]
  local width, height = city:GetMap():GetMapSize()

  SmrPlay.View(city, point(width / 2, height / 2))

  options.city, options.plain = city, true
  options.context = options.context == "EVERY" and Panel.EVERY or options.context

  return name .. ": " .. Panel.Sweep(options)
end

-- Whether wide.sh planned a sweep for each of smoke/sweep.lua's contexts, planned being its list.
function Panel.CheckPlanned(planned)
  local contexts = table.concat(Panel.CONTEXTS, " ")

  return contexts == planned and "PASS wide: every context planned"
    or "FAIL wide: planned under " .. planned .. ", where smoke/sweep.lua has " .. contexts
end

function Panel.ResearchAll()
  for id in sorted_pairs(Techs) do
    UIColony:SetTechResearched(id)
  end

  return "every tech researched"
end

local asteroid = UIColony:SpawnAsteroid(Presets.DiscoveryAsteroidPreset.Default.Asteroid_C, true)

Asteroids:GenerateMap(asteroid)
wide.asteroid = asteroid.map.City

return "an asteroid generated"
