-- Train Lights: the save bracket. A lit entity in a save loads without the mod as a grey cube, so
-- each dressed unit is saved as stock, under a lit copy the game deletes on load. Its lights stay
-- attached: they are DeleteOnLoadGame. Its glows, saved as part of the object they attach to,
-- move to the copy.

local M = TrainLights

-- Each dressed unit, to true.
M.dressed = setmetatable({}, weak_keys_meta)

-- The lit look over the unit while it is stock, so a save shows no change; 101% hides the unit
-- under it.
local function Cover(unit, saved)
  local cover = PlaceObjectIn("Shapeshifter", unit:GetMap())
  saved.cover = cover
  DeleteOnLoadGame(cover)
  cover:ChangeEntity(saved.lit)
  for i = 1, const.MaxColorizationMaterials do
    cover:SetColorizationMaterial(i, unit:GetColorizationMaterial(i))
  end
  cover:SetCastLightShadow(saved.shadow)
  cover:SetSIModulation(saved.si)
  cover:SetScale(101)
  unit:Attach(cover)

  for _, glow in ipairs(saved.glows) do
    cover:Attach(glow.obj)
    glow.obj:SetAttachOffset(glow.offset)
  end
end

-- A stock unit blocks its lights, which sit inside their housings: they cast no shadow meanwhile.
-- An entity change puts the stock shadow flag back, and the unit takes the stock SI modulation.
-- A glow left on the unit is saved with it: one the copy failed to take goes, and the train is
-- dressed again at the next update. A unit another mod gave its own entity since it was dressed is
-- saved in that one.
local function Undress(unit, undressed)
  local saved = {
    lit = unit:GetEntity(),
    shadow = unit:GetCastLightShadow(),
    si = unit:GetSIModulation(),
    lights = {},
    glows = {},
  }
  undressed[unit] = saved

  unit:ForEachAttach(function(obj)
    if not M.Ours(obj) then
      return
    elseif IsKindOf(obj, "ParSystemBase") then
      saved.glows[#saved.glows + 1] = { obj = obj, offset = obj:GetAttachOffset() }
    elseif obj:GetCastShadows() then
      saved.lights[#saved.lights + 1] = obj
    end
  end)

  if not M.Guard("save cover", Cover, unit, saved) then
    for _, glow in ipairs(saved.glows) do
      if IsValid(glow.obj) and glow.obj:GetParent() == unit then
        DoneObject(glow.obj)
      end
    end

    if IsValid(saved.cover) then
      DoneObject(saved.cover)
    end

    saved.glows = {}
    M.Redo(unit)
  end

  for _, light in ipairs(saved.lights) do
    light:SetCastShadows(false)
  end

  unit:ChangeEntity(M.Stock(saved.lit))
  unit:SetSIModulation(M.STOCK_SI)
end

-- The lit entity goes back before the cover goes, so no frame shows neither.
local function Redress(unit, saved)
  unit:ChangeEntity(saved.lit)
  unit:SetCastLightShadow(saved.shadow)
  unit:SetSIModulation(saved.si)

  for _, light in ipairs(saved.lights) do
    if IsValid(light) then
      light:SetCastShadows(true)
    end
  end

  for _, glow in ipairs(saved.glows) do
    unit:Attach(glow.obj)
    glow.obj:SetAttachOffset(glow.offset)
  end
end

-- Losing the save is worse than saving a lit unit: a failed swap never stops it, and no cover
-- outlives the call.
function M.Persist(persist, ...)
  local undressed = {}

  for unit in pairs(M.dressed) do
    if IsValid(unit) then
      M.Guard("save undress", Undress, unit, undressed)
    end
  end

  local results = table.pack(pcall(persist, ...))

  for unit, saved in pairs(undressed) do
    if not M.Guard("save redress", Redress, unit, saved) then
      M.Redo(unit)
    end

    if IsValid(saved.cover) then
      M.Guard("save uncover", DoneObject, saved.cover)
    end
  end

  if not results[1] then
    error(results[2], 0)
  end

  return table.unpack(results, 2, results.n)
end

-- The wrapper is kept on the mod's definition, which survives every reload: a reload of the mod's
-- code finds it in place and keeps it, a reload of the game's Lua puts the game's own back and
-- gets wrapped again. The wrapper finds M.Persist through the namespace, which a reload refills.
function M.BracketSaves()
  local def = CurrentModDef
  local persist = rawget(_G, "PersistGame")
  M.bracketed = false

  if type(persist) ~= "function" then
    M.disabled[#M.disabled + 1] = { what = "save bracket", why = "PersistGame not in this game" }
    return
  end

  if persist ~= def.persist_wrapper then
    def.persist_wrapper = function(...)
      local namespace = rawget(_G, CurrentModId)
      if not namespace or not namespace.Persist then
        return persist(...)
      end

      return namespace.Persist(persist, ...)
    end

    PersistGame = def.persist_wrapper
  end

  M.bracketed = true
end
