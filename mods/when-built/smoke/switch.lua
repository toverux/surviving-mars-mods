-- A power switch's and a pipe valve's sites, run four times (tools/game.sh smoke). Each stands on
-- the middle of a line of three cables or pipes, whose ends are on one grid while it is connected.
--   1  places the lines, which join the hex grid in their GameInit.
--   2  places the sites, which join their building's label in theirs.
--   3  a switch and a valve completed from untouched sites are connected. A site's section shows
--      Notify and the switch's button, and no control of a building's; the button is the built
--      one's own in both states, its hint the game's first line over the mod's Set for all. A
--      Ctrl+click reaches every site of the same building and none of the other one, a plain click
--      the clicked site alone. Completes the sites: one split and notifying, one set back to
--      connected, one split by the Ctrl+click. Each site's model, and the game's ghost over it,
--      stands as a built one in its state (Pose.lua).
--   4  each switch holds what its site did, its line's ends on two grids where it is split, and the
--      notification names the one that asked for it.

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

-- What each kind of line is made of, by the template its site builds.
local KINDS = {
  ElectricitySwitch = {
    place = PlaceCableLine,
    find = HexGetCable,
    element = "electricity",
  },
  LifesupportSwitch = { place = PlacePipeLine, find = HexGetPipe, element = "water" },
}
local CASES = { "built", "split", "connected", "reached" }

local state = rawget(_G, "WhenBuiltSwitch")

-- Places a line of the kind on the next stretch of flat, clear ground of a scan of the map, spot
-- holding where the scan is. Returns the line's first hex, or nothing with no ground left.
local function PlaceLine(kind, spot)
  while spot.y <= 340000 do
    local q, r = WorldToHex(point(spot.x, spot.y))

    spot.x = spot.x + 20000
    if spot.x > 460000 then
      spot.x, spot.y = 120000, spot.y + 10000
    end

    local _, tried = kind.place(UICity, q, r, 0, 2, true, false)
    local clear = true

    for step = 0, 2 do
      local cell = tried.data[step]
      clear = clear
        and cell.status == SupplyGridElementHexStatus.clear
        and not cell.bld
        and not cell.cable
        and not cell.pipe
        and #cell.rocks + #cell.stockpiles == 0
    end

    if clear then
      kind.place(UICity, q, r, 0, 2, false, false)
      return q, r
    end
  end
end

if not state then
  state = { run = 2 }

  local spot = { x = 120000, y = 290000 }

  for id, kind in sorted_pairs(KINDS) do
    state[id] = {}

    for _, name in ipairs(CASES) do
      local q, r = PlaceLine(kind, spot)
      if not q then
        return "FAIL switch: no clear ground for the line of " .. id .. " " .. name
      end

      state[id][name] = { q = q, r = r, line = {} }
    end
  end

  rawset(_G, "WhenBuiltSwitch", state)
  return Result("switch: lines placed")
end

if state.run == 2 then
  state.run = 3

  for id, kind in sorted_pairs(KINDS) do
    for _, name in ipairs(CASES) do
      local case = state[id][name]

      for step = 0, 2 do
        case.line[step + 1] = kind.find(GetObjectHexGrid(UICity), case.q + step, case.r)
      end
      if #case.line < 3 then
        rawset(_G, "WhenBuiltSwitch", nil)
        return "FAIL switch: a piece of the line of " .. id .. " " .. name .. " is missing"
      end

      case.site = PlaceConstructionSite(
        UICity,
        id,
        point(HexToWorld(case.q + 1, case.r)),
        0,
        { obj_to_turn_into_switch = case.line[2], place_stockpile = false },
        false,
        true
      )
    end
  end

  return Result("switch: sites placed")
end

-- Whether the case's element is a switch that splits its grid, or not, and its line with it.
local function ExpectSplit(id, name, split)
  local line = state[id][name].line
  local switch, element = line[2], KINDS[id].element
  local what = id .. " " .. name

  Expect(switch.is_switch, what .. ": no switch")
  Expect(switch.switched_state == split, what .. ": splits is " .. tostring(switch.switched_state))
  Expect(
    (line[1][element].grid ~= line[3][element].grid) == split,
    what .. ": its line's ends are " .. (split and "on one grid" or "on two grids")
  )
end

-- What a strip button shows of the switch, its hint's first line alone.
local function Look(button)
  local halo = button.idRollover

  return table.concat({
    button:GetIcon(),
    TTranslate(button:GetRolloverTitle(), button.context),
    TTranslate(button:GetRolloverText(), button.context),
    (TTranslate(button:GetRolloverHint(), button.context):gsub("%s*<newline>.*", "")),
    (TTranslate(button:GetRolloverHintGamepad(), button.context):gsub("%s*<newline>.*", "")),
    tostring(halo:GetImageColor()),
    tostring(halo:GetDesaturation()),
  }, " | ")
end

-- The switch's button on a built one's own panel, drawn as the panel's updates leave it.
local function BuiltLook(switch)
  local panel = WhenBuiltPanel.OpenInfopanel(switch)
  local button = panel:ResolveId("idMainButtons")[1]
  button:OnContextUpdate(switch)

  local look = Look(button)
  panel:delete()

  return look
end

-- Runs fn on the site's switch button, its section open.
local function OnButton(site, fn)
  local window = WhenBuiltPanel.Open(site)
  local button = WhenBuiltPanel.Control(window, "switched_state")
  local result = button and fn(button, window)

  window:delete()
  return result
end

local function Click(site, how)
  OnButton(site, function(button)
    WhenBuiltPanel.Click(button, how)
  end)
end

local function Splits(id, name)
  return M.View(state[id][name].site).switched_state
end

if state.run == 3 then
  state.run = 4

  for id in sorted_pairs(KINDS) do
    -- No control was clicked on it: copy_params is still false.
    Expect(not state[id].built.site.copy_params, id .. ": an untouched site has settings")
    state[id].built.site:Complete(true)
  end

  for id in sorted_pairs(KINDS) do
    local sites = state[id]
    local site, switch = sites.split.site, sites.built.line[2]
    local other = id == "ElectricitySwitch" and "LifesupportSwitch" or "ElectricitySwitch"

    ExpectSplit(id, "built", false)

    local keys = OnButton(site, function(_, window)
      local keys = {}
      for _, control in ipairs(WhenBuiltPanel.Controls(window)) do
        keys[#keys + 1] = control.WhenBuiltSetting
      end
      return table.concat(keys, " ")
    end)
    Expect(keys == "notify switched_state", id .. ": a site shows " .. tostring(keys))

    for _, split in ipairs { false, true } do
      if split then
        Click(site)
        switch:Switch()
      end

      local got, want = OnButton(site, Look), BuiltLook(switch)
      Expect(got == want, id .. ": the button is " .. tostring(got) .. "\n  want " .. want)
      Expect(Splits(id, "split") == split, id .. ": a click did not step the setting")
    end
    switch:Switch()

    local hint = OnButton(site, function(button)
      return TTranslate(button:GetRolloverHint(), site)
    end)
    local name = TTranslate(BuildingTemplates[id].display_name)
    Expect(
      hint and hint:find("Set for all " .. name .. " sites", 1, true),
      id .. ": the hint is " .. tostring(hint)
    )

    -- From connected, so the Ctrl+click splits.
    Click(site)
    local before = Splits(other, "reached")
    Click(site, { ctrl = true })
    for _, reached in ipairs { "split", "connected", "reached" } do
      Expect(Splits(id, reached), id .. ": a Ctrl+click left out the " .. reached .. " site")
    end
    Expect(Splits(other, "reached") == before, id .. ": a Ctrl+click reached " .. other)

    Click(sites.connected.site)
    Expect(not Splits(id, "connected"), id .. ": a click did not set a site back")
    Expect(Splits(id, "split") and Splits(id, "reached"), id .. ": a click reached other sites")

    for name, split in pairs { split = true, connected = false } do
      local posed, want = sites[name].site, split and switch.off_state or switch.on_state
      for _, body in ipairs { posed, (GetConstructionProxy(posed)) } do
        local pose = body:GetStateText()
        Expect(pose == want, id .. ": the " .. name .. " site's model is " .. pose)
      end
    end

    WhenBuiltPanel.Params(site).notify = true
  end

  for id in sorted_pairs(KINDS) do
    for _, name in ipairs { "split", "connected", "reached" } do
      state[id][name].site:Complete(true)
    end
  end

  return Result("switch: set and completed")
end

rawset(_G, "WhenBuiltSwitch", nil)

local notification = FindNotification(M.NOTIFICATION)
local objects = notification and notification.objects or empty_table

for id in sorted_pairs(KINDS) do
  ExpectSplit(id, "split", true)
  ExpectSplit(id, "connected", false)
  ExpectSplit(id, "reached", true)

  Expect(table.find(objects, state[id].split.line[2]), id .. ": not in the notification")
  Expect(not table.find(objects, state[id].reached.line[2]), id .. ": one not asked for notifies")

  for _, name in ipairs(CASES) do
    for _, element in ipairs(state[id][name].line) do
      if IsValid(element) then
        DoneObject(element)
      end
    end
  end
end

return Result("switch: switches and valves as their sites were set")
