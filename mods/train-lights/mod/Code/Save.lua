-- Train Lights: the save bracket. A lit entity in a save loads without the mod as a grey cube, so
-- each dressed unit is saved in its stock entity, under a lit copy the game deletes on load.
-- Its lights stay attached: they are DeleteOnLoadGame.

local M = TrainLights

-- Each dressed unit, to its stock entity.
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
  cover:SetSIModulation(unit:GetSIModulation())
  cover:SetCastLightShadow(saved.shadow)
  cover:SetScale(101)
  unit:Attach(cover)
end

-- An entity change resets the shadow flag: the unit keeps its own.
local function Undress(unit, stock, undressed)
  local saved = { lit = unit:GetEntity(), shadow = unit:GetCastLightShadow() }
  undressed[unit] = saved

  if not M.Guard("save cover", Cover, unit, saved) and IsValid(saved.cover) then
    DoneObject(saved.cover)
  end

  unit:ChangeEntity(stock)
  unit:SetCastLightShadow(saved.shadow)
end

-- The lit entity goes back before the cover goes, so no frame shows neither.
local function Redress(unit, saved)
  unit:ChangeEntity(saved.lit)
  unit:SetCastLightShadow(saved.shadow)
end

-- Losing the save is worse than saving a lit unit: a failed swap never stops it, and no cover
-- outlives the call.
function M.Persist(persist, ...)
  local undressed = {}

  for unit, stock in pairs(M.dressed) do
    if IsValid(unit) then
      M.Guard("save undress", Undress, unit, stock, undressed)
    end
  end

  local results = table.pack(pcall(persist, ...))

  for unit, saved in pairs(undressed) do
    M.Guard("save redress", Redress, unit, saved)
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

M.BracketSaves()
