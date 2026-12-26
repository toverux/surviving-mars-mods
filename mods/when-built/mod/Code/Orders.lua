-- When Built: a Vehicle Bay's orders on its site: the Drones and Biorobots its queue holds, what a
-- click changes of it, the bay as its panel's texts read it, and placing the orders once it is
-- built. Header.lua draws the order buttons, Rows.lua the Rover row and the Construction section.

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

M.IsResearched, M.ResearchedOrders, M.CanQueue = IsResearched, ResearchedOrders, CanQueue
M.ChangeOrders, M.QueueBay, M.RoverBay = ChangeOrders, QueueBay, RoverBay
M.IsQueue, M.PlaceOrders, M.IsRoverOffered = IsQueue, PlaceOrders, IsRoverOffered
