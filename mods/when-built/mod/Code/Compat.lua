-- When Built: what one other mod needs, an entry each and nowhere else. The other files hold only
-- general means that name no mod: a setting's fields (Settings.lua), M.JOINED_DOMES (Core.lua).
-- Each entry says what its mod does that the general code cannot follow, and what to look at once
-- that mod changes. docs/compatibility.md lists the mods checked and how to check one.
--   mod     the mod's id, and title, its name for the log.
--   class   the building class the entry is about, or
--   found   found(): whether what it is about is in the game, where that is no class.
--   check   check(): why it cannot work with this version of the mod, or nil.
--   apply   apply(): gives the settings table or M.JOINED_DOMES what the mod needs. ModsReloaded
--           can run it again on the same table, where it must end the same: JOINED_DOMES is emptied
--           first and a setting marked compat taken out, and what it changes in a setting of the
--           game's is set again, never added twice.
-- An entry whose mod is not loaded does nothing. One whose mod is there without what it needs is
-- disabled like a setting, with one log line, and the settings then do what they do for any mod.

local M = WhenBuilt

-- The entry of M.ALL for key, and its place.
local function Setting(key)
  local i = table.find(M.ALL, "key", key)

  return M.ALL[i], i
end

---- Nurseries Limit Births ------------------------------------------------------
-- It adds a fourth birth policy, BirthPolicy.NurseryLimited, once the game's classes are built, and
-- extends BirthPolicy.MAX, to which CycleBirthPolicy counts. Without this, a Dome's site could not
-- choose the policy, and the copy of a Dome set to it would be built with births allowed.
-- Its texts and look are its own, but out of other mods' reach: copied here, the texts under its
-- string ids. The counts are those of a Dome just built, as the row of the game's own policy
-- limiting births says. Its icon's background is read by the mod's id: its own code reads it by a
-- path that fails on Steam, so a built Dome shows none.

local function NurseryPolicy()
  local policies = Setting("birth_policy")
  local limited, nurseries = policies.looks[BirthPolicy.Limited], BirthPolicy.NurseryLimited

  policies.looks[nurseries] = {
    limited[1],
    "Mod/mSTRrs/Images/birth_nursery_limit_back.png",
    T(973451820001, "Births limited to Nurseries"),
    limited[4],
    T {
      973451820005,
      "Set the birth policy for this Dome. Colonists at high Comfort will have children only while the number of children in the Dome is lower than the total enabled capacity of operational Nurseries.<newline><newline>Current status: <em><status></em><newline>Children: <children> / Nursery capacity: <capacity>",
      status = T(973451820003, "Births are forbidden (No operational Nursery capacity)"),
      children = 0,
      capacity = 0,
    },
  }
  table.insert_unique(policies.values, nurseries)
end

---- Relaunched Fix Pack: Opt-In Modules, its Elevator Depot ---------------------
-- A station in two halves, one a map, whose cabin carries cargo between them. A resource is
-- imported (it goes down), exported (it comes up), or not accepted: its SetAcceptResourceState
-- ignores a station's own three states, whose rows it therefore never gets (transport_states).
-- The surface half alone is set; the other shows what that one holds, so its site has no rows.
-- One pair a colony: Ctrl+click reaches nothing else, as on the built half.
-- The pack's option for it only hides it from the build menu: its class is always there.
-- The slider of each row and the depot's Drone Access stay on the built half.
-- SMRElevatorDepot is the pack's own table for its files and the console, no interface promised to
-- other mods: a name gone from it disables this.

local ELEVATOR_DEPOT = "SMROptInElevatorDepotDevBase"

local function IsUnderground(map)
  return GetEnvironment(map) == "Underground"
end

-- The built half on the other map waiting for a surface one, whose rows a new surface half with
-- none of its own takes. A ruin pairs with nothing, though it stays in the label.
local function LoneUndergroundHalf()
  for _, half in ipairs(UIColony.labels.SMROptInElevatorDepotDev or empty_table) do
    local waits = not half.destroyed and IsUnderground(half:GetMap())

    if waits and not SMRElevatorDepot.TwinOf(half) then
      return half
    end
  end
end

local function DepotRows(half)
  return half and rawget(half, SMRElevatorDepot.ROWS) or empty_table
end

-- The site's surface half, storing resources, as SMRElevatorDepot's functions and the depot's own
-- methods read one.
local function SurfaceHalf(view, resources)
  return setmetatable({
    [SMRElevatorDepot.ROWS] = view.WhenBuiltElevatorDepotRows or empty_table,
    storable_resources = resources,
    GetMap = function()
      return view.city:GetMap()
    end,
    GetDepotState = function(self, res)
      return SMRElevatorDepot.State(self, res)
    end,
  }, { __index = view })
end

-- As the built half's rows name the states.
local WORDS = {
  to_surface = Untranslated("Export"),
  to_underground = Untranslated("Import"),
  disabled = Untranslated("Not accepted"),
}

local function ElevatorDepotRows()
  local station, at = Setting("transport_states")
  local STATES = { "to_surface", "to_underground", "disabled" }

  local setting = {
    key = "WhenBuiltElevatorDepotRows",
    compat = true,
    class = ELEVATOR_DEPOT,
    section = station.section,
    row = station.row,
    broadcast = false,
    when = function(view)
      return view.show_depot_details and not IsUnderground(view.city:GetMap())
    end,
    needs = { "GetResAcceptIcon", "ResourceRolloverText", "ExpandStorableResources" },
    check = station.check,
    valid = M.ResourceStates(STATES),
    initial = function()
      return table.copy(DepotRows(LoneUndergroundHalf()))
    end,
    depot = function(view)
      return SurfaceHalf(view, station.resources(view, g_Classes[view.class]))
    end,
    resources = station.resources,
    modes = STATES,
    default_state = "to_underground",
    mode = "GetDepotState",
    row_title = function(name, state)
      return name .. Untranslated(" · ") .. WORDS[state]
    end,
    row_hints = function(state)
      return Untranslated("<left_click> ") .. WORDS[state],
        Untranslated("<ButtonA> ") .. WORDS[state]
    end,
    -- Every state is stored, Import too: it is the default, but one the other half can hold rows
    -- against.
    write = function(params, view, resources, mode)
      local rows = table.copy(view.WhenBuiltElevatorDepotRows or empty_table)

      for _, res in ipairs(resources) do
        rows[res] = mode
      end
      params.WhenBuiltElevatorDepotRows = rows
    end,
    apply = function(bld, value)
      local refused = {}

      for res, state in sorted_pairs(value) do
        if not SMRElevatorDepot.SetRow(bld, res, state) then
          refused[#refused + 1] = res
        end
      end

      return #refused > 0 and "refused " .. table.concat(refused, " ") or nil
    end,
    -- The underground half's are the surface one's, which its SetRow refuses.
    gather = function(bld)
      local rows = IsUnderground(bld:GetMap()) and empty_table or DepotRows(bld)

      return next(rows) and table.copy(rows) or nil
    end,
  }

  table.insert(M.ALL, at + 1, setting)
end

---- WW Outpost Barrack ----------------------------------------------------------
-- A home outside every Dome which joins the nearest one as it is built (its BuildingInit handler,
-- repeated here), so that Dome's bonuses reach its slots. It joins two of the Dome's labels: the
-- mod's code adds it to Residence, and the game's power grid to SupplyGridBuildings.

local function NearestDome(site)
  local nearest, best

  for _, dome in ipairs(site.city.labels.Dome or empty_table) do
    local dist = site:GetDist2D(dome)

    if not best or dist < best then
      nearest, best = dome, dist
    end
  end

  return nearest, { "Residence", "SupplyGridBuildings" }
end

---- Applying them ---------------------------------------------------------------

local ENTRIES = {
  {
    mod = "mSTRrs",
    title = "Nurseries Limit Births",
    found = function()
      return BirthPolicy.NurseryLimited
    end,
    apply = NurseryPolicy,
  },
  {
    mod = "SMR_CommunityOptInPack",
    title = "Relaunched Fix Pack: Opt-In Modules (Elevator Depot)",
    class = ELEVATOR_DEPOT,
    check = function()
      local depot = rawget(_G, "SMRElevatorDepot") or empty_table

      if type(depot.ROWS) ~= "string" then
        return "no SMRElevatorDepot.ROWS"
      end

      for _, name in ipairs { "SetRow", "State", "TwinOf" } do
        if type(depot[name]) ~= "function" then
          return "no SMRElevatorDepot." .. name
        end
      end
    end,
    apply = ElevatorDepotRows,
  },
  {
    mod = "SXvJxif",
    title = "WW Outpost Barrack",
    class = "DomeLessResidence",
    apply = function()
      M.JOINED_DOMES.DomeLessResidence = NearestDome
    end,
  },
}

-- What each entry did, { [title] = "applied", "absent", or why it is disabled }, for smoke/.
M.compat = {}

-- Runs at the head of Validate (Core.lua), which checks a setting an entry adds as any other.
function M.ApplyCompat()
  M.JOINED_DOMES = {}
  for i = #M.ALL, 1, -1 do
    if M.ALL[i].compat then
      table.remove(M.ALL, i)
    end
  end

  for _, entry in ipairs(ENTRIES) do
    local loaded = table.find(ModsLoaded, "id", entry.mod)
    local found = entry.class and g_Classes[entry.class] or entry.found and entry.found()
    local why

    if not found then
      why = loaded and "what it adds is gone from it"
    else
      local ok, reason = M.Guard("compatibility check, " .. entry.title, entry.check or empty_func)
      why = ok and reason or not ok and "check failed"

      if not why and not M.Guard("compatibility, " .. entry.title, entry.apply) then
        why = "failed"
      end
    end

    if why then
      M.disabled[#M.disabled + 1] = { what = "support for " .. entry.title, why = why }
    end
    M.compat[entry.title] = why or found and "applied" or "absent"
  end
end
