-- Stub: records each construction site that completes, through the shared library (Lib.lua).

local M = SmrStub

M.SUMMARY = T(594802001001, "Records each construction site that completes")

M.complete_key = M.Hook(
  "ConstructionSite",
  "Complete",
  "Completed",
  M.Guarded("complete", function(site)
    M.completed = site
  end),
  M.After
)

M.Banner(string.format("%d disabled", #M.disabled))
