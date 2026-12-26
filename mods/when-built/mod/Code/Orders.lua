-- When Built: what a site orders for its building to construct. A Vehicle Bay's: the Drones and
-- Biorobots its queue holds, what a click changes of it, the bay as its panel's texts read it, and
-- placing the orders once it is built. A Shuttle Hub's Shuttles and a Station's Trains: a count
-- each, which the building's own method orders. Header.lua draws the order buttons, Rows.lua the
-- Rover row and the sections.

local M = WhenBuilt
local View, Set = M.View, M.Set

-- What a bay queues, as its buttons order it (customDroneFactory):
--   id       its name in the building's construction_queue.
--   tech     the tech that lets the bay build it.
--   method   the building's method ordering it, which takes how many.
M.ORDERS = {
  { id = "Drone", tech = "DronePrinting", method = "ConstructDrone" },
  { id = "Android", tech = "ThePositronicBrain", method = "ConstructAndroid" },
}

local function IsResearched(view, tech)
  return view.city.colony:IsTechResearched(tech)
end

-- The orders, of M.ORDERS, the colony can build.
local function ResearchedOrders(view)
  return table.ifilter(M.ORDERS, function(order)
    return IsResearched(view, order.tech)
  end)
end

-- Whether the colony can order anything a bay queues.
local function CanQueue(view)
  return #ResearchedOrders(view) > 0
end

-- Adds count of an order at the end of the site's queue, or takes away the last ones where count is
-- negative, as the building's ConstructDrone and ConstructAndroid do.
local function ChangeOrders(site, id, count)
  local queue = table.icopy(View(site).construction_queue)

  for _ = 1, count do
    queue[#queue + 1] = id
  end

  local i = #queue
  while count < 0 and i > 0 do
    if queue[i] == id then
      table.remove(queue, i)
      count = count + 1
    end

    i = i - 1
  end

  Set(site, "construction_queue", #queue > 0 and queue or nil)
end

-- The bay its Construction section's texts are read on: view, with what the building counts as
-- orders are placed.
local function QueueBay(view)
  local counts = { Drone = 0, Android = 0 }
  for _, id in ipairs(view.construction_queue) do
    counts[id] = counts[id] + 1
  end

  return setmetatable({
    drones_in_construction = counts.Drone,
    androids_in_construction = counts.Android,
  }, { __index = view })
end

-- The bay its Rover row's texts are read on: view, with the requests the building creates in its
-- GameInit, nothing delivered yet.
local function RoverBay(view)
  local requests = {}
  for _, res in ipairs(GetRoverConstructionResourceIds()) do
    requests[res] = true
  end

  return setmetatable({
    rover_construction_requests = requests,
    rover_construction_stockpiled = empty_table,
  }, { __index = view })
end

-- Whether value is a queue a bay can hold.
local function IsQueue(value)
  if type(value) ~= "table" then
    return false
  end

  for _, id in ipairs(value) do
    if not table.find(M.ORDERS, "id", id) then
      return false
    end
  end

  return true
end

-- Places the queue's orders on the built bay, one by one to keep their order. The building refuses
-- one its colony cannot build, without a word. Returns a note counting those, if any.
local function PlaceOrders(bld, queue)
  local before = #bld.construction_queue

  for _, id in ipairs(queue) do
    local order = table.find_value(M.ORDERS, "id", id)

    bld[order.method](bld, 1)
  end

  local refused = #queue - (#bld.construction_queue - before)
  if refused > 0 then
    return "refused " .. refused
  end
end

-- Whether the game offers the Rover, by its building's name, in a bay's picker.
local function IsRoverOffered(id)
  return table.find(GetRoverConstructionOptions(), "template_name", id) ~= nil
end

---- A count of Shuttles or Trains ----------------------------------------------

-- Whether value is a count of orders a building can take.
local function IsCount(value)
  return type(value) == "number" and value >= 0 and value == math.floor(value)
end

-- Adds count to the orders the site holds under key, or takes some away where count is negative,
-- keeping them between none and most(view), or with no limit where most is nil.
local function ChangeCount(site, key, count, most)
  local view = View(site)
  local orders = Clamp(view[key] + count, 0, most and most(view) or max_int)

  Set(site, key, orders > 0 and orders or nil)
end

-- How many Shuttles a hub can order as it starts: its maximum, less those it comes with.
local function ShuttleRoom(view)
  return Max(view.max_shuttles - view.starting_shuttles, 0)
end

-- The hub its Shuttle construction section's texts are read on: view, with the empty stock the
-- building's CreateResourceRequests gives it, which alone names the resources a Shuttle costs.
local function StockedHub(view)
  local hub = setmetatable({ AddRequest = empty_func }, { __index = view })

  hub:CreateResourceRequests()
  return hub
end

-- Whether the building's panel has a section of its own kind (sectionCustom), where a hub's and a
-- station's orders are: a mod's building can inherit the class without its panel.
local function HasOwnPanel(view)
  for _, name in ipairs { view.class, view.object_class or nil } do
    if XTemplates["custom" .. name] or XDefs["custom" .. name] then
      return true
    end
  end

  return false
end

M.IsCount, M.ChangeCount, M.ShuttleRoom = IsCount, ChangeCount, ShuttleRoom
M.StockedHub, M.HasOwnPanel = StockedHub, HasOwnPanel
M.IsResearched, M.ResearchedOrders, M.CanQueue = IsResearched, ResearchedOrders, CanQueue
M.ChangeOrders, M.QueueBay, M.RoverBay = ChangeOrders, QueueBay, RoverBay
M.IsQueue, M.PlaceOrders, M.IsRoverOffered = IsQueue, PlaceOrders, IsRoverOffered
