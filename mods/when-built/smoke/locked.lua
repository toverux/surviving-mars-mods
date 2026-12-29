-- The rows of the upgrades the colony has not unlocked (Locked.lua), run three times
-- (tools/game.sh smoke).
--   1  places two sites and three buildings with the same upgrades, and puts the colony's upgrades
--      and techs where the cases want them, as step 3 does again once done.
--   2  on a site and on a finished building alike: the rows each level of the option shows, in the
--      building's order, one queued showing at every level, an unreadable level read as the
--      default. What the rows and their tooltips say, locked and waiting. An upgrade no tech of
--      this game can unlock has no row, by every reason there is, and keeps one once it waits, to
--      cancel it. A tech drawn as an unknown one is secret. An upgrade two techs unlock is secret,
--      and names a tech, by those this game can offer. The upgrades unlocked by code. A click, a
--      Ctrl+click and the gamepad's buttons queue and cancel on the objects they should reach, a
--      bell asks, and goes with its upgrade.
--   3  with a building's own panel open: it follows the option, a breakthrough revealed, and that
--      one researched, whose upgrades start, two of one name making one entry. The panel takes some
--      of the free space for its locked rows, and no more than their height, not under a gamepad.

local M = WhenBuilt
local Panel = WhenBuiltPanel

local AI, AUTOMATION, AMPLIFY, MAINTENANCE, FLOW =
  "PolymerPlant_FactoryAI",
  "PolymerPlant_Automation",
  "PolymerPlant_Amplify",
  "PolymerPlant_PredictiveMaintenance",
  "PolymerPlant_MaterialFlowOptimization"
local BREAKTHROUGH = "FactoryAutomation"

local failures = {}
local function Expect(ok, text)
  if not ok then
    failures[#failures + 1] = text
  end
end

local function Is(value, want, text)
  Expect(value == want, text .. ": " .. tostring(value) .. ", want " .. tostring(want))
end

local function Result(text)
  return (#failures == 0 and "PASS " or "FAIL ")
    .. text
    .. (#failures > 0 and "\n" .. table.concat(failures, "\n") or "")
end

-- Puts back what the cases change: the upgrades locked but two, the breakthrough unknown.
local function Reset()
  UIColony:LockUpgrade(MAINTENANCE)
  UIColony:LockUpgrade(FLOW)
  for _, effect in ipairs(Techs[BREAKTHROUGH]) do
    if IsKindOf(effect, "Effect_UnlockUpgrade") then
      UIColony:LockUpgrade(effect.Upgrade)
    end
  end
  UIColony:UnlockUpgrade(AI)
  UIColony:UnlockUpgrade(AMPLIFY)

  for _, id in ipairs { BREAKTHROUGH, "PredictiveMaintenance", "MaterialFlowOptimization" } do
    UIPlayer.tech_researched[id] = nil
  end
  AddPresetLockStateReason(Techs[BREAKTHROUGH], "hidden", false, false, UIPlayer)
  Panel.SetLevel("Known Techs")
end

-- The upgrade rows on obj's panel, window, top to bottom: the end of each one's id, * after a
-- locked one and ! after one waiting.
local function Rows(window, obj)
  local rows = {}

  for i, row in ipairs(Panel.UpgradeRows(window, obj)) do
    local mark = not row.locked and "" or M.Queued(M.Source(obj), row.id) and "!" or "*"
    rows[i] = row.id:match("_(.+)$") .. mark
  end

  return table.concat(rows, " ")
end

-- The rows on obj's panel, built off screen.
local function Shown(obj)
  local window = Panel.OpenUpgradeRows(obj)
  local rows = Rows(window, obj)
  window:delete()

  return rows
end

local function OnRow(obj, id, fn)
  local window = Panel.OpenUpgradeRows(obj)
  local row = Panel.UpgradeRow(window, obj, id)

  Expect(row, id .. ": no row on the " .. obj.class)
  if row then
    fn(row, window)
  end
  window:delete()
end

local function Click(obj, id, how)
  OnRow(obj, id, function(row)
    Panel.Click(row, how)
  end)
end

local function ClickBell(obj, id, how)
  OnRow(obj, id, function(row)
    Panel.Click(Panel.Bell(row, id), how)
  end)
end

local function Tip(obj, id)
  local text

  OnRow(obj, id, function(row)
    text = Panel.Plain(row:GetRolloverText(), obj)
  end)

  return text or ""
end

local function Has(text, part, case)
  Expect(text:find(part, 1, true), case .. ": it says " .. text)
end

local function Lacks(text, part, case)
  Expect(not text:find(part, 1, true), case .. ": it says " .. text)
end

local function Waits(obj, id)
  return M.Queued(M.Source(obj), id)
end

local state = rawget(_G, "WhenBuiltLockedState")

if not state then
  local function Place(id, x)
    return PlaceConstructionSite(UICity, id, point(x, 470000), 0)
  end

  Reset()
  rawset(_G, "WhenBuiltLockedState", {
    run = 2,
    site = Place("PolymerPlant", 100000),
    other_site = Place("PolymerPlant", 145000),
    built = Place("PolymerPlant", 190000):Complete(true),
    other_built = Place("PolymerPlant", 235000):Complete(true),
    factory = Place("MachinePartsFactory", 280000):Complete(true),
  })

  return Result("locked: placed")
end

local site, other_site, built, other_built =
  state.site, state.other_site, state.built, state.other_built

if state.run == 2 then
  state.run = 3
  Panel.WaitBuilt { built, other_built, state.factory }

  local LEVELS = {
    { "Hidden", "FactoryAI Amplify", "FactoryAI Amplify MaterialFlowOptimization!" },
    {
      "Known Techs",
      "FactoryAI Amplify PredictiveMaintenance* MaterialFlowOptimization*",
      "FactoryAI Amplify PredictiveMaintenance* MaterialFlowOptimization!",
    },
    {
      "All",
      "FactoryAI Automation* Amplify PredictiveMaintenance* MaterialFlowOptimization*",
      "FactoryAI Automation* Amplify PredictiveMaintenance* MaterialFlowOptimization!",
    },
  }

  -- The dialog offers those labels and no other, the default the same wherever it is read.
  local def = table.find_value(ModsLoaded, "id", "WhenBuilt")
  local option = table.find_value(def:GetOptionItems(), "name", "LockedUpgrades")

  Is(table.concat(option.ChoiceList, ", "), "Hidden, Known Techs, All", "the option's labels")
  Is(option.DefaultValue, "Known Techs", "the option's default")
  Is(def.default_options.LockedUpgrades, "Known Techs", "the option's default in the metadata")

  LEVELS[4] = { "no such level", LEVELS[2][2], LEVELS[2][3] }

  for _, obj in ipairs { site, built } do
    for _, level in ipairs(LEVELS) do
      Panel.SetLevel(level[1])
      Is(Shown(obj), level[2], obj.class .. ", " .. level[1])
      M.Queue(obj, FLOW, true)
      Is(Shown(obj), level[3], obj.class .. ", " .. level[1] .. ", one waiting")
      M.Queue(obj, FLOW, false)
    end

    -- A secret one queued shows at the default level.
    Panel.SetLevel("Known Techs")
    M.Queue(obj, AUTOMATION, true)
    Has(Shown(obj), "FactoryAI Automation! Amplify", obj.class .. ", a secret one waiting")
    M.Queue(obj, AUTOMATION, false)
  end

  -- What the rows say.
  Panel.SetLevel("All")
  for _, obj in ipairs { site, built } do
    local on_site = obj == site
    local name = obj.class .. "'s row"

    OnRow(obj, MAINTENANCE, function(row)
      Is(Panel.Plain(row:GetTitle(), obj), "Upgrade: Predictive Maintenance", name)
      Is(Panel.Plain(row:GetTitleRight(), obj), on_site and "No" or "", name .. ", locked")
      Expect(row.idPadlock:GetVisible(), name .. " has no padlock")
      Expect(row.idIcon:GetTransparency() > 0, name .. " is not dimmed")
      Expect(row.idIconBack:GetImage():find("ip_sections_base", 1, true), name .. " is lit")

      Panel.Click(row)
      Is(Panel.Plain(row:GetTitleRight(), obj), on_site and "Yes" or "Waiting", name .. ", queued")
      Expect(row.idPadlock:GetVisible(), name .. ", queued, has no padlock")
      Is(row.idIcon:GetTransparency(), 0, name .. ", queued, dimmed by")
      Has(
        row.idIconBack:GetImage(),
        on_site and "ip_sections_on" or "ip_sections_limit",
        name .. ", queued, its background"
      )

      local hint = Panel.Plain(row:GetRolloverHint(), obj)
      local all = "Set for all Polymer Factor" .. (on_site and "y sites" or "ies")
      Has(hint, "Toggle", name .. "'s hint")
      Has(hint, all, name .. "'s hint")
      Has(Panel.Plain(row:GetRolloverHintGamepad(), obj), all, name .. "'s gamepad hint")
    end)

    local tip = Tip(obj, MAINTENANCE)
    Has(tip, "Construction starts once Predictive Maintenance is researched", name .. ", waiting")
    if on_site then
      Has(tip, "researched and the building is complete.", name .. ", waiting")
    else
      Lacks(tip, "the building is complete", name .. ", waiting")
    end

    Click(obj, MAINTENANCE)
    tip = Tip(obj, MAINTENANCE)
    local description = Panel.Plain(M.Source(obj):GetUpgradeDescription(4), obj)
    Has(tip, description, name .. ", locked")
    Has(tip, "Requires Predictive Maintenance.", name .. ", locked")
    Lacks(tip, "revealed", name .. ", locked")

    tip = Tip(obj, AUTOMATION)
    Has(tip, "Requires Factory Automation (Breakthrough).", name .. ", secret")
    Has(tip, "This tech isn't revealed yet, and may never be.", name .. ", secret")
  end

  -- An upgrade this game cannot unlock, each time on both.
  local tech = Techs.PredictiveMaintenance
  local function Without(case, change, undo)
    change()
    for _, obj in ipairs { site, built } do
      local ok, err = pcall(function()
        Lacks(Shown(obj), "PredictiveMaintenance", obj.class .. ", " .. case)

        M.Queue(obj, MAINTENANCE, true)
        Has(Shown(obj), "PredictiveMaintenance!", obj.class .. ", " .. case .. ", waiting")
        Has(Tip(obj, MAINTENANCE), "Locked by research.", obj.class .. ", " .. case)
        Lacks(Tip(obj, MAINTENANCE), "Construction starts", obj.class .. ", " .. case)
        Click(obj, MAINTENANCE)
        Expect(not Waits(obj, MAINTENANCE), obj.class .. ", " .. case .. ": a click keeps it")
      end)
      Expect(ok, case .. ": " .. tostring(err))
    end
    undo()
  end

  Without("force-locked", function()
    UIColony:ForceLockUpgrade(MAINTENANCE)
  end, function()
    UIColony.force_locked_upgrades[MAINTENANCE] = nil
  end)
  Without("its tech obsolete", function()
    rawset(tech, "Obsolete", true)
  end, function()
    rawset(tech, "Obsolete", nil)
  end)
  Without("its tech left out of this game", function()
    rawset(tech, "Condition", function()
      return false
    end)
  end, function()
    rawset(tech, "Condition", nil)
  end)
  Without("its tech researched without unlocking it", function()
    UIPlayer.tech_researched[tech.id] = true
  end, function()
    UIPlayer.tech_researched[tech.id] = nil
  end)
  Has(Shown(site), "PredictiveMaintenance*", "the tech back, on a site")

  -- A breakthrough in the tech tree, drawn there as an unknown one, is as secret as one left out.
  RemovePresetLockStateReason(Techs[BREAKTHROUGH], "hidden", false, UIPlayer)
  AddPresetLockStateReason(Techs[BREAKTHROUGH], "locked", false, false, UIPlayer)
  Is(GetTechState(BREAKTHROUGH), "locked", "an unknown tech's state")
  Has(Tip(site, AUTOMATION), "isn't revealed yet", "an unknown tech")
  Panel.SetLevel("Known Techs")
  Lacks(Shown(site), "Automation", "an unknown tech")
  Panel.SetLevel("All")
  RemovePresetLockStateReason(Techs[BREAKTHROUGH], "locked", false, UIPlayer)
  AddPresetLockStateReason(Techs[BREAKTHROUGH], "hidden", false, false, UIPlayer)

  -- One no tech unlocks.
  local mohole = PlaceConstructionSite(UICity, "TheExcavator", point(400000, 470000), 0)
  local unlocked = UIColony.unlocked_upgrades.Excavator_ImprovedRefining_1
  UIColony.unlocked_upgrades.Excavator_ImprovedRefining_1 = false
  Lacks(Shown(mohole), "ImprovedRefining_1", "no known tech")
  UIColony.unlocked_upgrades.Excavator_ImprovedRefining_1 = unlocked
  DoneObject(mohole)

  -- Two techs unlock the Medical Center's: MineralApplications_MineralTreatments, in sight, and
  -- the secret one of a mystery.
  local SHARED, MYSTERY = "MedicalCenter_JumboCave", "JumboCaveUpgrades"
  local center = PlaceConstructionSite(UICity, "MedicalCenter", point(400000, 470000), 0)
  local seen = Techs.MineralApplications_MineralTreatments
  local was_unlocked = UIColony.unlocked_upgrades[SHARED]
  local rework = UndergroundRework106

  UIColony.unlocked_upgrades[SHARED] = false
  AddPresetLockStateReason(Techs[MYSTERY], "hidden", false, false, UIPlayer)
  UndergroundRework106 = true
  Panel.SetLevel("Known Techs")
  Has(Shown(center), "JumboCave*", "two techs, one in sight")
  Has(Tip(center, SHARED), Panel.Plain(seen.DisplayName, seen), "two techs, one in sight")
  Lacks(Tip(center, SHARED), "revealed", "two techs, one in sight")

  UndergroundRework106 = false
  Lacks(Shown(center), "JumboCave", "two techs, only the secret one offered")
  Panel.SetLevel("All")
  local jumbo = Techs[MYSTERY]
  Has(Tip(center, SHARED), Panel.Plain(jumbo.DisplayName, jumbo), "only the secret one offered")
  Has(Tip(center, SHARED), "isn't revealed yet", "only the secret one offered")
  UndergroundRework106 = rework
  UIColony.unlocked_upgrades[SHARED] = was_unlocked
  DoneObject(center)

  -- Those unlocked by code inside their techs.
  local recon = PlaceConstructionSite(UICity, "ReconCenter", point(400000, 470000), 0)
  local never_leave = AsteroidsNeverLeave107

  AsteroidsNeverLeave107 = true
  Has(Shown(recon), "Slot2*", "unlocked by code")
  Has(Shown(recon), "Slot3*", "unlocked by code")
  Has(Tip(recon, "ReconCenter_Slot2"), "Requires Recon Center.", "unlocked by code")
  Has(Tip(recon, "ReconCenter_Slot3"), "Requires Deep Space Scanning.", "unlocked by code")
  AsteroidsNeverLeave107 = false
  Lacks(Shown(recon), "Slot", "unlocked by code, asteroids leaving")
  AsteroidsNeverLeave107 = never_leave
  DoneObject(recon)

  -- The clicks.
  for _, pair in ipairs { { site, other_site, built }, { built, other_built, site } } do
    local obj, same, apart = pair[1], pair[2], pair[3]
    local name = obj.class

    Click(obj, FLOW)
    Expect(Waits(obj, FLOW) and not Waits(same, FLOW), name .. ": a click does not queue it alone")
    Expect(
      IsKindOf(obj, "ConstructionSite") or not obj:IsUpgradeBeingConstructed(FLOW),
      name .. ": a click starts a locked upgrade"
    )
    ClickBell(obj, FLOW)
    Expect((M.Source(obj).notify_upgrades or {})[FLOW], name .. ": the bell does not ask")
    Click(obj, FLOW)
    Expect(not Waits(obj, FLOW), name .. ": a second click keeps it")
    Is(M.Source(obj).notify_upgrades, nil, name .. ": canceled, its bell")
    Is(rawget(obj, "queued_upgrades"), nil, name .. ": the empty field")
    ClickBell(obj, FLOW)
    Is(M.Source(obj).notify_upgrades, nil, name .. ": a bell with its upgrade off")

    for case, how in sorted_pairs { ctrl = { ctrl = true }, Y = { button = "Y" } } do
      Click(obj, FLOW, how)
      Expect(Waits(obj, FLOW) and Waits(same, FLOW), name .. ", " .. case .. ": missed one")
      Expect(not Waits(apart, FLOW), name .. ", " .. case .. ": reached the " .. apart.class)
      ClickBell(obj, FLOW, how)
      Expect((M.Source(same).notify_upgrades or {})[FLOW], name .. ", " .. case .. ": no bell")
      Click(obj, FLOW, how)
      Expect(not Waits(obj, FLOW) and not Waits(same, FLOW), name .. ", " .. case .. ": kept one")
      Is(M.Source(same).notify_upgrades, nil, name .. ", " .. case .. ": the other's bell")
    end

    Click(obj, FLOW, { button = "A" })
    Expect(Waits(obj, FLOW) and not Waits(same, FLOW), name .. ": A does not queue it alone")
    Click(obj, FLOW)
  end

  Expect(not next(M.failures), "recorded " .. table.concat(table.keys(M.failures, true), ", "))
  return Result("locked: rows")
end

rawset(_G, "WhenBuiltLockedState", nil)
Reset()

local factory = state.factory
local FACTORY_AUTOMATION = "MachinePartsFactory_Automation"

-- Waits until the building's own panel shows these rows, as Rows writes them.
local function PanelShows(want, case)
  local shown

  Panel.WaitFor(function()
    local panel = GetDialog("Infopanel")
    shown = panel and Rows(panel, built)

    return shown == want
  end)
  Is(shown, want, case)
end

local known = "FactoryAI Amplify PredictiveMaintenance* MaterialFlowOptimization*"
local every = "FactoryAI Automation* Amplify PredictiveMaintenance* MaterialFlowOptimization*"

GetInGameInterface():SetMode("selection")
SelectObj(built)
PanelShows(known, "its own panel")

-- The panel's height, one row past the game's margin, then no further than its least.
local function Bottom()
  return GetDialog("Infopanel").Margins:maxy()
end
local height = GetDialog("Infopanel").WhenBuiltLockedHeight

Is(Bottom(), Max(80, 130 - height), "two locked rows, the free space")
Panel.SetLevel("Hidden")
Msg("ApplyModOptions", "WhenBuilt")
PanelShows("FactoryAI Amplify", "the option hidden, its panel open")
Is(Bottom(), 130, "no locked row, the free space")
UIColony:LockUpgrade(FLOW)
M.Queue(built, FLOW, true)
SelectObj(false)
SelectObj(built)
PanelShows("FactoryAI Amplify MaterialFlowOptimization!", "hidden, one waiting")
Is(Bottom(), 130 - height / 2, "one locked row, the free space")

GamepadUIStyle[1] = "gamepad"
Msg("GamepadUIStyleChanged")
Is(Bottom(), 130, "one locked row under a gamepad, the free space")
GamepadUIStyle[1] = "keyboard"
Msg("GamepadUIStyleChanged")
Is(Bottom(), 130 - height / 2, "back to the keyboard, the free space")

M.Queue(built, FLOW, false)
Panel.SetLevel("Known Techs")
Msg("ApplyModOptions", "WhenBuilt")
PanelShows(known, "the option back to known techs")

-- The breakthrough revealed, then researched.
UIColony:SetTechDiscovered(BREAKTHROUGH)
PanelShows(every, "its breakthrough revealed")
Has(Tip(built, AUTOMATION), "Requires Factory Automation (Breakthrough).", "revealed")
Lacks(Tip(built, AUTOMATION), "revealed", "revealed")

for _, obj in ipairs { built, other_built } do
  Click(obj, AUTOMATION)
end
Click(factory, FACTORY_AUTOMATION)
RemoveNotification(M.STARTED_NOTIFICATION)
UIColony:SetTechResearched(BREAKTHROUGH)
PanelShows(
  "FactoryAI Automation Amplify PredictiveMaintenance* MaterialFlowOptimization*",
  "its breakthrough researched"
)
for _, obj in ipairs { built, other_built } do
  Expect(obj:IsUpgradeBeingConstructed(AUTOMATION), "researched, a waiting upgrade did not start")
  Is(rawget(obj, "queued_upgrades"), nil, "started, what waits")
end
Expect(factory:IsUpgradeBeingConstructed(FACTORY_AUTOMATION), "the factory's did not start")
Is(Panel.Listed(M.STARTED_NOTIFICATION), "Automation (3)", "one tech, one name on two buildings")

SelectObj(false)
Reset()
RemoveNotification(M.STARTED_NOTIFICATION)
for _, obj in ipairs { site, other_site, built, other_built, factory } do
  DoneObject(obj)
end
Expect(not next(M.failures), "recorded " .. table.concat(table.keys(M.failures, true), ", "))

return Result("locked: followed")
