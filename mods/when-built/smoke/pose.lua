-- The model of a site against its finished building's (Pose.lua), run three times (tools/game.sh
-- smoke). A switch's and a valve's are in switch.lua, a failing pose in faults.lua.
--   1  places the sites, which join their building's label in their GameInit.
--   2  a site shows its settings, on itself and on the game's ghost over it: untouched, placed from
--      a copy, set by a click, and by another site's Ctrl+click, all under pause; an open Stirling
--      Generator's turned off, closed. The construction cursor shows the same, plain or for a copy,
--      and once made anew. Completes the sites and lets game time run.
--   3  each building, its own animation played, stands as its site did.

local M = WhenBuilt

local failures = {}
local function Expect(ok, text)
  if not ok then
    failures[#failures + 1] = text
  end
end

local function Result(text)
  return (#failures == 0 and "PASS " or "FAIL ")
    .. text
    .. (#failures > 0 and "\n" .. table.concat(failures, "\n") or "")
end

-- Each building's setting, a value other than its default, and a third one where it has more.
local KINDS = {
  TriboelectricScrubber = { key = "UIRange", value = 8, other = 3 },
  StirlingGenerator = { key = "opened", value = true },
  AdvancedStirlingGenerator = { key = "opened", value = true },
}

-- What obj's model shows: its animation state and the height of a scrubber's ball, which a built
-- one no longer holds attached.
local function Shown(obj)
  local ball = rawget(obj, "sphere")

  obj:ForEachAttach(function(attach)
    if attach:GetEntity() == "TriboelectricScrubberSphere" then
      ball = attach
    end
  end)

  return obj:GetStateText()
    .. (ball and " ball " .. ball:GetVisualPos():z() - obj:GetVisualPos():z() or "")
end

local state = rawget(_G, "WhenBuiltPose")

if state and state.built then
  rawset(_G, "WhenBuiltPose", nil)
  SetGameSpeed("pause")

  for _, case in ipairs(state.built) do
    local shown = Shown(case.bld)

    Expect(shown == case.shown, case.name .. ": built " .. shown .. ", its site " .. case.shown)
    DoneObject(case.bld)
  end

  return Result("pose: " .. #state.built .. " buildings stand as their sites did")
end

local function Params(key, value)
  return { [key] = value, closed_workplaces = {}, forbidden_resources = {} }
end

if not state then
  local x = 100000

  state = {}
  for id, kind in sorted_pairs(KINDS) do
    local placed = {
      plain = false,
      copied = Params(kind.key, kind.value),
      other = kind.other and Params(kind.key, kind.other),
      off = not kind.other and Params(kind.key, kind.value) or nil,
      set = false,
      reached = false,
    }

    state[id] = {}
    for name, params in sorted_pairs(placed) do
      x = x + 15000
      state[id][name] =
        PlaceConstructionSite(UICity, id, point(x, 440000), 0, { copy_params = params })
    end
  end

  rawset(_G, "WhenBuiltPose", state)
  return Result("pose: sites placed")
end

-- What a site and its ghost show, which must agree.
local function SiteShown(name, site)
  local ghost = GetConstructionProxy(site)
  local shown = Shown(site)

  Expect(Shown(ghost) == shown, name .. ": the ghost shows " .. Shown(ghost) .. ", not " .. shown)

  return shown
end

local controller = GetConstructionController("construction")
local built = {}

for id, kind in sorted_pairs(KINDS) do
  local key, value = kind.key, kind.value

  local function CursorShows(params, shown)
    controller:Activate(id, { copy_params = params })
    local first = Shown(controller.cursor_obj)

    controller:RecreateCursorObj(controller.cursor_obj:GetEntity())
    local again = Shown(controller.cursor_obj)
    controller:Deactivate()

    Expect(
      first == shown and again == shown,
      id .. ": the cursor shows " .. first .. " then " .. again .. ", not " .. shown
    )
  end

  local sites = state[id]
  local set, reached = sites.set, sites.reached

  local default = SiteShown(id .. " plain", sites.plain)
  local shown = SiteShown(id .. " copied", sites.copied)
  Expect(default ~= shown, id .. ": a copied site shows the default, " .. default)

  -- Its ghost made before the setting, unlike the copied one's.
  SiteShown(id .. " set", set)
  SiteShown(id .. " reached", reached)
  if kind.other then -- Its control is a slider, which reaches its own site alone.
    M.Set(set, key, value)
    M.Set(reached, key, kind.other)
    Expect(
      SiteShown(id .. " reached", reached) == SiteShown(id .. " other", sites.other),
      id .. ": a set site shows otherwise than a copied one"
    )
  else
    local window = WhenBuiltPanel.Open(set)
    WhenBuiltPanel.Click(WhenBuiltPanel.Control(window, key), { ctrl = true })
    window:delete()

    Expect(
      SiteShown(id .. " reached", reached) == shown,
      id .. ": a Ctrl+click leaves the other site's model"
    )
    M.Set(reached, key, false)
    Expect(SiteShown(id .. " reached", reached) == default, id .. ": a site set back stays posed")

    M.Set(sites.off, "ui_working", false)
    Expect(SiteShown(id .. " off", sites.off) == default, id .. ": a site turned off stays open")
  end
  Expect(SiteShown(id .. " set", set) == shown, id .. ": a set site shows " .. Shown(set))

  CursorShows(false, default)
  CursorShows(Params(key, value), shown)

  for name, site in sorted_pairs(sites) do
    built[#built + 1] = { name = id .. " " .. name, shown = Shown(site), bld = site:Complete(true) }
  end
end

state.built = built
SetGameSpeed(5)

return Result("pose: sites and cursors show their settings")
