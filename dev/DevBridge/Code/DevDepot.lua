-- Dev-only building templates for smoke: depots the game builds instantly, so that a site of one
-- completes as soon as it is placed, built from a site here as other mods' depots are (Red
-- Horizon's Large Universal Depot). Each is its game template with instant_build off; one whose DLC
-- is missing is skipped. Never publish.
local DEPOTS = {
  SmrDevDepot = { parent = "UniversalStorageDepot" },
  -- The dump has no build points, which complete its site at once.
  SmrDevDump = { parent = "WasteRockDumpBig", build_points = 10000 },
  SmrDevFoodDepot = { parent = "UniversalIngredientsDepot", dlc = "norman" },
}

for id, depot in pairs(DEPOTS) do
  if not depot.dlc or IsDlcAvailable(depot.dlc) then
    DefineClass[id] = {
      __parents = { depot.parent },
      instant_build = false,
      build_points = depot.build_points,
    }
  end
end

-- As SetupBuildingTemplateTables registers a template, without a build menu entry.
function OnMsg.BuildingTemplatesCreated()
  for id in pairs(DEPOTS) do
    if g_Classes[id] then
      BuildingTemplates[id] = setmetatable({ template_name = id }, g_Classes[id])
    end
  end
end
