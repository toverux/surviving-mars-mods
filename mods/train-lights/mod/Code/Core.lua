-- Train Lights: what the features need, checked, then the load banner.

local M = TrainLights

-- Hooks the game and checks the names each feature reads: a missing one disables its feature
-- alone, one banner line each. Smoke runs it again with a target removed.
function M.Validate()
  M.disabled, M.hook_problems = {}, {}
  M.BracketSaves()

  if not M.glows then
    M.disabled[#M.disabled + 1] = { what = "lens glows", why = "their particle preset failed" }
  end

  M.HookTrains()
  M.HookOptions()
  M.Banner(string.format("%d disabled", #M.disabled))
end

M.Validate()

-- A code reload finds the trains dressed by the code it replaces.
if UIColony then
  M.Restart()
end
