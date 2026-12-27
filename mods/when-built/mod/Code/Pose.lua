-- When Built: the pose of a site's model, which shows the settings that change the finished
-- building's: an open Stirling Generator, the height of a scrubber's ball, a split switch.
-- A setting's pose (Settings.lua) moves one body, an object drawing the building: a site has two,
-- itself for the part built and the game's ghost for the rest, the construction cursor one.
-- It moves at once, on real time: the game's animations stand still under pause, when players set
-- sites up. The finished building starts from the game's own pose and plays its own animation.

local M = WhenBuilt
local Matches, View = M.Matches, M.View

-- Puts body in an animation state, playing or still as it was. A body whose model lacks the state,
-- such as another mod's, is left as it is.
function M.PoseState(body, state)
  if not body:HasState(state) or body:GetStateText() == state then
    return
  end

  local speed = body:GetAnimSpeed(1)

  body:SetState(state, 0, 0) -- No cross-fade: under pause it would hold the previous state.
  body:SetAnimSpeed(1, speed)
end

-- Raises a scrubber's ball to its range's height, as TriboelectricScrubberBase:MoveSphere does. A
-- body without the ball, or its spots, is left as it is.
function M.PoseBall(body, range, class)
  local low, high = body:GetSpotBeginIndex("Min"), body:GetSpotBeginIndex("Max")
  if low < 0 or high < 0 then
    return
  end

  local meta = class:GetPropertyMetadata("UIRange")
  local bottom, top = body:GetSpotPos(low):z(), body:GetSpotPos(high):z()
  local height = bottom + MulDivTrunc(top - bottom, range - meta.min, meta.max - meta.min)

  body:ForEachAttach(function(attach)
    -- By its entity: the ghost's is a copy of another class.
    if attach:GetEntity() == "TriboelectricScrubberSphere" then
      local rest = body:GetSpotPos(attach:GetAttachSpot()):z()

      -- With no duration: given one, 0 included, it stands still under pause.
      attach:SetAttachOffset(point(0, 0, height - rest))
    end
  end)
end

local function PoseBodies(site, bodies)
  local view, class = View(site)
  if not view then
    return
  end

  for _, setting in ipairs(M.SETTINGS) do
    if setting.pose and Matches(setting, view, class) then
      M.Guard("pose " .. setting.key .. " (" .. class.class .. ")", function()
        for _, body in ipairs(bodies) do
          setting.pose(body, view, class)
        end
      end)
    end
  end
end

-- Poses a site's model as its settings are now. A site just placed has no ghost yet: the game
-- copies it from the site, pose included. A site the game completes a second time is gone by
-- then, though its settings are written once more.
M.PoseSite = M.Guarded("pose site", function(site)
  if not IsValid(site) then
    return
  end

  PoseBodies(site, { site, (GetConstructionProxy(site, "don't add")) })
end)

-- Poses a construction controller's cursor as the site it would place, which starts from settings,
-- or from none.
function M.PoseCursor(controller, settings)
  local site = setmetatable({
    building_class = controller.template,
    copy_params = settings,
    city = controller.city,
  }, { __index = ConstructionSite })

  PoseBodies(site, { controller.cursor_obj })
end
