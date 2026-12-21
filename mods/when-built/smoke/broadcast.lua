-- Ctrl+click (run twice by tools/game.sh smoke: sites join their building's label in GameInit)
-- works as the game's own broadcast does: it edits each site of the building, without copying.
-- Two Farm sites, a SecurityStation and a SecurityPostCCP1 site, two MachinePartsFactory sites, an
-- ElectronicsFactory site, two School sites:
--   a row      a Ctrl+click on a Farm's priority sets it on the other Farm, whose own settings
--              stay; a plain click on the clicked Farm only; the gamepad's Y as Ctrl+click, one
--              step up; a Ctrl+click on the station's priority skips the post, another building in
--              the same label.
--   a picker   a crop picked with broadcast lands in that slot on both Farms, the others' slots
--              staying, even when the clicked Farm held it already; a trait picked with broadcast
--              lands on the clicked School and not on the one holding it in another slot.
--   a shift    a Ctrl+click on a factory's shift 1 closes it on the other factory too, whose other
--              shifts and closed slots stay.
--   an upgrade a Ctrl+click on a factory's Factory AI row queues it on both factories and not on an
--              ElectronicsFactory site, with a hint that toggles and never starts construction; a
--              second one unqueues it on both.
--   a resource on two dev universal depot sites (dev/DevBridge), a Ctrl+click on Metals cycles it
--              on both, the other's other resources staying; a Shift+click on Fuel, then the
--              gamepad's X on Metals, set every resource of the clicked site alone; on a small
--              train station site, a Ctrl+click on Metals sets it on a big train station site and
--              on a 3-line freight station group, the others' other resources staying, and not on a
--              passenger station site; a plain click on the clicked site only; a copied removal
--              (storage_modes) reads as Remove, and a Ctrl+click drops it on both train station
--              sites.

local state = rawget(_G, "WhenBuiltBroadcast")
if not state then
  local function Place(id, x, y)
    return PlaceConstructionSite(UICity, id, point(x, y or 470000), 0)
  end

  -- Returns the group's last line, whose panel a player clicks.
  local function FreightLines(x, y)
    local q, r = WorldToHex(point(x, y))
    local site

    for line = 1, 3 do
      site = FreightStation:PlaceConstructionSite(
        UICity,
        "FreightStation",
        point(HexToWorld(q, r + 2 * (line - 1))),
        0,
        {}
      )
    end

    return site
  end
  rawset(_G, "WhenBuiltBroadcast", {
    a = Place("Farm", 150000),
    b = Place("Farm", 190000),
    station = Place("SecurityStation", 240000),
    post = Place("SecurityPostCCP1", 290000),
    f1 = Place("MachinePartsFactory", 150000, 520000),
    f2 = Place("MachinePartsFactory", 200000, 520000),
    s1 = Place("School", 150000, 570000),
    s2 = Place("School", 200000, 570000),
    e = Place("ElectronicsFactory", 250000, 520000),
    d1 = Place("SmrDevDepot", 250000, 570000),
    d2 = Place("SmrDevDepot", 300000, 570000),
    t1 = Place("StationSmall", 150000, 620000),
    t2 = Place("StationBig", 250000, 620000),
    p = Place("PassengerStation", 350000, 620000),
    freight = FreightLines(450000, 570000),
  })
  return "broadcast: placed"
end

rawset(_G, "WhenBuiltBroadcast", nil)
local a, b, station, post, f1, f2 = state.a, state.b, state.station, state.post, state.f1, state.f2
local s1, s2, e, d1, d2 = state.s1, state.s2, state.e, state.d1, state.d2
local t1, t2, p, freight = state.t1, state.t2, state.p, state.freight

local failures = {}
local function Expect(ok, text)
  if not ok then
    failures[#failures + 1] = text
  end
end

local Get, Params = WhenBuilt.Get, WhenBuilt.Params

-- Runs a click on the site's control for the setting key, and its item where it has several, how
-- saying what is held or pressed: ctrl, shift, or the gamepad's button ("Y" or "X").
local function Click(site, key, item, how)
  how = how or empty_table

  local window = WhenBuiltPanel.Open(site)
  local row = WhenBuiltPanel.Control(window, key, item)
  local hint = row and TTranslate(row:GetRolloverHint(), site)

  if row then
    -- IsMassUIModifierPressed reads Ctrl through terminal.IsKeyPressed.
    local pressed = terminal.IsKeyPressed
    terminal.IsKeyPressed = function(vk)
      -- Not the real keys, which a keystroke elsewhere on the machine can hold.
      if vk == const.vkControl then
        return how.ctrl
      end
      if vk == const.vkShift then
        return how.shift
      end

      return pressed(vk)
    end
    if how.button == "Y" then
      row:OnAltActivate(site, true)
    elseif how.button == "X" then
      row:OnShortcut("ButtonX", "gamepad")
    else
      row:OnActivate(site)
    end
    terminal.IsKeyPressed = pressed
  end

  window:delete()
  return row, hint
end

Params(b).forbidden_resources = { "Metals" }

local row, hint = Click(a, "priority", nil, { ctrl = true })
Expect(row, "no priority row on a Farm site")
Expect(hint and hint:find("Ctrl", 1, true), "the priority row's hint does not say Ctrl")

local want = Get(a, "priority")
Expect(
  want and Get(b, "priority") == want,
  "Ctrl+click: the other Farm site has priority "
    .. tostring(Get(b, "priority"))
    .. ", want "
    .. tostring(want)
)
Expect(
  table.find(Get(b, "forbidden_resources", empty_table), "Metals"),
  "Ctrl+click wiped the other Farm site's own settings"
)

Click(a, "priority")
Expect(
  Get(b, "priority") == want and Get(a, "priority") ~= want,
  "a plain click reached the other Farm site"
)

want = WhenBuilt.NextValue(WhenBuilt.SETTINGS_BY_KEY.priority, Get(a, "priority"), 1)
Click(a, "priority", nil, { button = "Y" })
Expect(
  Get(a, "priority") == want and Get(b, "priority") == want,
  "the gamepad's Y did not step the priority up on both Farm sites"
)

Expect(station and post, "a SecurityStation or SecurityPostCCP1 site did not place")
Click(station, "priority", nil, { ctrl = true })
Expect(
  Get(station, "priority") and Get(post, "priority") == nil,
  "Ctrl+click on a SecurityStation site reached a SecurityPostCCP1 site"
)

local function Crop(site, slot)
  return Get(site, "selected_crop", empty_table)[slot]
end

b:SetCrop(1, "Corn")
a:SetCrop(2, "Wheat", true)
Expect(
  Crop(a, 2) == "Wheat" and Crop(b, 2) == "Wheat",
  "a crop picked with broadcast is not in slot 2 on both Farm sites"
)
Expect(Crop(b, 1) == "Corn", "a crop picked with broadcast changed the other Farm site's slot 1")
b:SetCrop(2, "Corn")
a:SetCrop(2, "Wheat", true)
Expect(
  Crop(b, 2) == "Wheat",
  "a crop the clicked Farm site holds, picked with broadcast, did not reach the other"
)
a:SetCrop(2, "Potato")
Expect(Crop(b, 2) == "Wheat", "a crop picked without broadcast reached the other Farm site")

Params(f2).closed_shifts = { false, false, true }
Params(f2).closed_workplaces = { 0, 2, 0 }
Click(f1, "closed_shifts", 1, { ctrl = true })

local shifts, slots =
  Get(f2, "closed_shifts", empty_table), Get(f2, "closed_workplaces", empty_table)

Expect(
  Get(f1, "closed_shifts", empty_table)[1] and shifts[1],
  "Ctrl+click on shift 1 did not close it on both factory sites"
)
Expect(
  not shifts[2] and shifts[3] and slots[2] == 2,
  "Ctrl+click on shift 1 changed the other factory site's other shifts or slots"
)

Expect(s1 and s2, "a School site did not place")
Params(s2).trait2 = "Enthusiast"
s1:SetTrait(1, "Enthusiast", true)
Expect(
  Get(s1, "trait1") == "Enthusiast",
  "a trait picked with broadcast did not land on the clicked School"
)
Expect(
  Get(s2, "trait1") == nil,
  "a trait picked with broadcast landed on a School holding it in another slot"
)

local AI = "MachinePartsFactory_FactoryAI"
UIColony:UnlockUpgrade(AI)

local function Queued(site)
  return Get(site, "queued_upgrades", empty_table)[AI]
end

row, hint = Click(f1, "queued_upgrades", AI, { ctrl = true })
Expect(row, "no Factory AI row on a MachinePartsFactory site")
Expect(
  hint and hint:find("Toggle", 1, true) and hint:find("Ctrl", 1, true),
  "the upgrade row's hint does not say Toggle and Ctrl: " .. tostring(hint)
)
Expect(
  hint and not hint:find("construction", 1, true),
  "the upgrade row's hint offers the game's construction hint: " .. tostring(hint)
)
Expect(Queued(f1) and Queued(f2), "Ctrl+click did not queue Factory AI on both factory sites")
Expect(Get(e, "queued_upgrades") == nil, "Ctrl+click on an upgrade reached an ElectronicsFactory")

Click(f1, "queued_upgrades", AI, { ctrl = true })
Expect(
  Get(f1, "queued_upgrades") == nil and Get(f2, "queued_upgrades") == nil,
  "a second Ctrl+click did not unqueue Factory AI on both factory sites"
)

local function Mode(site, res)
  local view = WhenBuilt.View(site)
  return view:GetResStorageMode(res)
end

Params(d2).storage_modes = { Concrete = "stockpile" }
row, hint = Click(d1, "storage_modes", "Metals", { ctrl = true })
Expect(row, "no Metals row on a dev universal depot site")
Expect(
  hint and hint:find("Ctrl", 1, true) and hint:find("Shift", 1, true),
  "the Metals row's hint does not say Ctrl and Shift: " .. tostring(hint)
)
Expect(
  Mode(d1, "Metals") == "stockpile" and Mode(d2, "Metals") == "stockpile",
  "Ctrl+click on Metals did not move it from Auto to Stockpile on both depot sites"
)
Expect(Mode(d2, "Concrete") == "stockpile", "Ctrl+click on Metals changed the other's Concrete")

Click(d1, "storage_modes", "Fuel", { shift = true })
local all = true
for _, res in ipairs(SmrDevDepot.storable_resources) do
  all = all and Mode(d1, res) == "stockpile"
end
Expect(all, "Shift+click on Fuel did not set every resource of the depot site to Stockpile")
Expect(Mode(d2, "Fuel") == "auto", "Shift+click reached the other depot site")

Click(d1, "storage_modes", "Metals", { button = "X" })
all = true
for _, res in ipairs(SmrDevDepot.storable_resources) do
  all = all and Mode(d1, res) == "remove"
end
Expect(all, "the gamepad's X did not set every resource of the depot site to Remove")
Expect(
  #Get(d1, "forbidden_resources") == #SmrDevDepot.storable_resources
    and Get(d1, "storage_modes") == nil,
  "Remove on every resource did not list them all in forbidden_resources alone"
)

local function State(site, res)
  local view = WhenBuilt.View(site)

  return view:GetTransportState(res)
end

Expect(
  #freight.merge_leader.construction_group == 4,
  "the 3 freight station lines did not merge into one group"
)

Params(t2).transport_states = { Concrete = "disabled" }
Params(freight).transport_states = { Polymers = "stockpile" }
row, hint = Click(t1, "transport_states", "Metals", { ctrl = true })
Expect(row, "no Metals row on a small train station site")
Expect(
  hint and hint:find("Ctrl", 1, true) and not hint:find("Shift", 1, true),
  "the station Metals row's hint does not say Ctrl, or says Shift: " .. tostring(hint)
)
Expect(
  State(t1, "Metals") == "stockpile"
    and State(t2, "Metals") == "stockpile"
    and State(freight, "Metals") == "stockpile",
  "Ctrl+click on a station site's Metals did not set Stockpile on every train and freight "
    .. "station site"
)
Expect(
  State(t2, "Concrete") == "disabled" and State(freight, "Polymers") == "stockpile",
  "Ctrl+click on a station site's Metals changed another station site's other resources"
)
Expect(
  Get(p, "transport_states") == nil,
  "Ctrl+click on a station site's Metals reached a passenger station site"
)

Click(t1, "transport_states", "Metals")
Expect(
  State(t1, "Metals") == "disabled" and State(t2, "Metals") == "stockpile",
  "a plain click on a station site's Metals reached another station site"
)

Params(t1).storage_modes = { Fuel = "remove" }
Params(t2).storage_modes = { Fuel = "remove", Concrete = "remove" }
Expect(State(t1, "Fuel") == "disabled", "a station site does not read a copied removal as Remove")
Click(t1, "transport_states", "Fuel", { ctrl = true })

local modes = Get(t2, "storage_modes") or empty_table

Expect(
  State(t1, "Fuel") == "balance" and State(t2, "Fuel") == "balance",
  "Ctrl+click on a station site's Fuel, Remove by a copied removal, did not set Balance on both"
)
Expect(
  Get(t1, "storage_modes") == nil and modes.Fuel == nil and modes.Concrete == "remove",
  "Ctrl+click on a station site's Fuel did not drop the copied removal of Fuel alone"
)

local leader = freight.merge_leader

leader:ReturnResources()
for _, line in ipairs(table.icopy(leader.construction_group)) do
  DoneObject(line)
end
DoneObject(t1)
DoneObject(t2)
DoneObject(p)
DoneObject(a)
DoneObject(b)
DoneObject(station)
DoneObject(post)
DoneObject(f1)
DoneObject(f2)
DoneObject(s1)
DoneObject(s2)
DoneObject(e)
DoneObject(d1)
DoneObject(d2)
return (#failures == 0 and "PASS broadcast" or "FAIL broadcast\n" .. table.concat(failures, "\n"))
