-- When Built: the upgrades the colony has not unlocked, on a site's panel and on the finished
-- building's: which of them show, by the mod option and by what the player knows of their techs,
-- their rows, and the room the panel takes for them. One queued on a site waits for the building
-- too, one on a finished building for its research alone (Waiting.lua).

local M = WhenBuilt
local Queued = M.Queued

---- What unlocks an upgrade ----------------------------------------------------

-- The upgrades unlocked by code inside a tech, which no effect of it names, and only in a game
-- where asteroids never leave. checks/pins.ts holds them, and that condition, to the game's.
local UNLOCKED_BY_CODE = {
  ReconCenter_Slot2 = "ReconCenter",
  ReconCenter_Slot3 = "DeepSpaceScanning",
}

-- The techs unlocking each upgrade, by its id, in the game's order: read once the mods are loaded
-- (ValidateLocked), as they can add some.
local techs_of = {}

local function ReadTechs()
  techs_of = {}

  local function Add(id, tech)
    techs_of[id] = techs_of[id] or {}
    table.insert_unique(techs_of[id], tech)
  end

  ForEachPreset("Tech", function(tech)
    for _, effect in ipairs(tech) do
      if IsKindOf(effect, "Effect_UnlockUpgrade") then
        Add(effect.Upgrade, tech)
      end
    end
  end)

  for id, tech in pairs(UNLOCKED_BY_CODE) do
    if Techs[tech] then
      Add(id, Techs[tech])
    end
  end
end

-- Whether the tech is out of the player's sight: left out of the tech tree, or drawn there as an
-- unknown one (XTechNode).
local function IsSecret(tech)
  local state = GetTechState(tech.id)

  return state == "hidden" or state == "locked" and tech.Unknown
end

-- The tech that can still unlock a locked upgrade in this game, one in the player's sight first,
-- then whether it is secret. Nil where none can.
local function UnlockingTech(id)
  local forced = UIColony.force_locked_upgrades
  local left_out = UNLOCKED_BY_CODE[id] and not rawget(_G, "AsteroidsNeverLeave107")
  if left_out or forced and forced[id] then
    return
  end

  local secret

  for _, tech in ipairs(techs_of[id] or empty_table) do
    local offered = not tech.Obsolete
      and not IsTechResearched(tech.id)
      and UIColony:TechAvailableCondition(tech)

    if offered then
      if not IsSecret(tech) then
        return tech, false
      end

      secret = secret or tech
    end
  end

  return secret, secret ~= nil
end

---- Which show -----------------------------------------------------------------

-- The mod option's levels, by the labels the game stores (items.lua, and metadata.lua's
-- default_options): whether locked upgrades show, and whether those of secret techs do.
local LEVELS = {
  ["Hidden"] = { shows = false },
  ["Known Techs"] = { shows = true },
  ["All"] = { shows = true, secret = true },
}

local function Level()
  return LEVELS[(CurrentModOptions or empty_table).LockedUpgrades] or LEVELS["Known Techs"]
end

-- Whether a locked upgrade shows by the option, given what UnlockingTech says of it.
local function Shows(tech, secret)
  local level = Level()

  return tech and level.shows and (level.secret or not secret)
end

-- Whether a new site's panel lets the player queue the upgrade.
local function IsUpgradeOffered(id)
  return UIColony:IsUpgradeUnlocked(id) or M.locked_rows and Shows(UnlockingTech(id)) or false
end

-- What the row of an upgrade says of it, or nil where obj's panel has none:
--   tier, id
--   tech     the tech it waits for, nil where none can unlock it.
--   secret   the player does not know of that tech yet.
local function ReadLocked(obj, view, tier, upgrade)
  local id = upgrade.id

  if
    UIColony:IsUpgradeUnlocked(id)
    or M.ComesInstalled(upgrade)
    or view:HasUpgrade(id)
    or M.IsBuilt(obj) and obj:IsUpgradeBeingConstructed(id)
  then
    return
  end

  local tech, secret = UnlockingTech(id)

  -- One already queued always shows, so that it can be canceled.
  if Queued(view, id) or Shows(tech, secret) then
    return { tier = tier, id = id, tech = tech, secret = secret }
  end
end

-- The locked upgrades obj's panel shows, by tier: what their rows say (ReadLocked). view is the
-- obj's Source.
local function LockedUpgrades(obj, view)
  if not M.locked_rows then
    return empty_table
  end

  local ok, locked = M.Guard("read locked upgrades", function()
    local locked = {}

    for tier, upgrade in ipairs(view.upgrades or empty_table) do
      locked[tier] = ReadLocked(obj, view, tier, upgrade)
    end

    return locked
  end)

  return ok and locked or empty_table
end

-- Whether a click on a row can queue the upgrade on the finished building bld, or take it off.
local function CanQueueLocked(bld, id)
  return not bld.destroyed
    and bld:GetUpgradeTier(id)
    and not UIColony:IsUpgradeUnlocked(id)
    and not M.IsStarted(bld, id)
end

---- The rows -------------------------------------------------------------------

local PADLOCK = "UI/CommonRemaster/padlock.png"

local function TechName(tech)
  if tech.group ~= "Breakthroughs" then
    return tech.DisplayName
  end

  local mark = T(470486781236) -- Breakthrough
  return Untranslated { "<tech> (<mark>)", tech = tech.DisplayName, mark = mark }
end

local function LockedStatus(obj, locked, queued)
  if not locked.tech then
    return T(7513) -- Locked by research.
  end

  local name, status = TechName(locked.tech), nil

  if not queued then
    status = T { 594802000078, "Requires <em><tech></em>.", tech = name }
  elseif M.IsBuilt(obj) then
    status = T {
      594802000079,
      "Construction starts once <em><tech></em> is researched.",
      tech = name,
    }
  else
    status = T {
      594802000080,
      "Construction starts once <em><tech></em> is researched and the building is complete.",
      tech = name,
    }
  end

  if locked.secret then
    status = status
      .. "<newline>"
      .. T(594802000081, "This tech isn't revealed yet, and may never be.")
  end

  return status
end

-- As any upgrade's row, stepping back until it is queued. Queued, it is green on a site as the
-- others are, and yellow on a finished building, where green is an upgrade that works.
local function DrawLocked(row, obj, view, locked)
  local built, queued = M.IsBuilt(obj), Queued(view, locked.id)
  local back = not queued and "ip_sections_base.png"
    or built and "ip_sections_limit.png"
    or "ip_sections_on.png"

  M.DrawUpgrade(row, view, locked.tier, queued, back)
  if built then
    row:SetTitleRight(queued and T(594802000077, "Waiting") or "")
  else
    row:SetTitleRight(M.YesNo(queued))
  end

  row.idIcon:SetTransparency(queued and 0 or 130)
  row.idIcon:SetDesaturation(queued and 0 or 255)
  row.idSectionTitle:SetTransparency(queued and 0 or 110)
  row.idSectionTitleRight:SetTransparency(queued and 0 or 110)
  row.idPadlock:SetTransparency(queued and 0 or 90)

  row:SetRolloverTitle(view:GetUpgradeDisplayName(locked.tier))
  row:SetRolloverText(Untranslated {
    "<description><newline><newline><status>",
    description = view:GetUpgradeDescription(locked.tier),
    status = LockedStatus(obj, locked, queued),
  })
end

local function BuildLocked(window, obj, locked)
  local row, drew = M.AddRow(window, M.UpgradeControl(obj, locked.id), {
    title_align = "left",
    build = function(row)
      row.WhenBuiltLocked = locked.id
      XImage:new({
        Id = "idPadlock",
        Dock = "right",
        VAlign = "center",
        Margins = box(8, 0, 4, 0),
        Image = PADLOCK,
      }, row.idSectionTitles)
      M.ShortenTitle(row)
    end,
    update = function(row, view)
      DrawLocked(row, obj, view, locked)
    end,
  })

  if drew then
    M.AddBell(row, obj, locked.id)
  end

  return drew
end

-- Adds the row of a locked upgrade (LockedUpgrades) at the end of window. A failure adds none.
-- Every one runs under one name, so that what breaks them all is one log line.
local function LockedRow(window, obj, locked)
  local first, context = #window + 1, M.control_context

  M.control_context = "locked upgrades"
  local ok, drew = M.Guard("build locked upgrades", BuildLocked, window, obj, locked)
  M.control_context = context

  if not (ok and drew) then
    M.DeleteFrom(window, first)
  end
end

-- Adds the locked upgrades to a finished building's upgrade section (sectionUpgrades), each before
-- the game's row of the next one in the building's list, as the game shows it once unlocked.
local function AddLocked(section, bld)
  local locked = LockedUpgrades(bld, bld)

  for tier = 1, #(bld.upgrades or empty_table) do
    if locked[tier] then
      local last = #section
      LockedRow(section, bld, locked[tier])

      -- Only the game's rows hold their tier.
      local after = table.findfirst(section, function(_, row)
        local shown = row.context and row.context.i

        return shown and shown > tier
      end)
      if #section > last and after then
        table.insert(section, after, table.remove(section))
        section:InvalidateLayout()
      end
    end
  end

  M.GrowPanel(section)
end

---- The panel's height ---------------------------------------------------------

-- The least the panel leaves free under itself with locked upgrades on it, less than the game's own
-- margin: the game draws a whole panel smaller once it reaches that.
local LEAST_BOTTOM = 80

-- The panel's margin at the bottom, the game's less the height of its locked rows. Not under a
-- gamepad, whose list of hints stands in that corner.
local function FitPanel(panel)
  local game = panel.WhenBuiltMargins
  local bottom = game:maxy()

  if IsUIStyleUsingKeyboard() then
    bottom = Max(bottom - panel.WhenBuiltLockedHeight, Min(bottom, LEAST_BOTTOM))
  end

  panel:SetMargins(box(game:minx(), game:miny(), game:maxx(), bottom))
end

-- Lets the panel holding window, where its upgrades are, take some of the free space for its locked
-- rows.
local function GrowPanel(window)
  M.Guard("panel height", function()
    local panel, height = GetParentOfKind(window, "InfopanelDlg"), 0

    for _, row in ipairs(window) do
      if rawget(row, "WhenBuiltLocked") then
        height = height + row.idIconBack.parent.MaxHeight -- A row is as high as its icon.
      end
    end

    if panel and height > 0 then
      panel.WhenBuiltMargins, panel.WhenBuiltLockedHeight = panel.Margins, height
      FitPanel(panel)
    end
  end)
end

OnMsg.GamepadUIStyleChanged = M.Guarded("panel height", function()
  local panel = GetDialog("Infopanel")

  if panel and rawget(panel, "WhenBuiltLockedHeight") then
    FitPanel(panel)
  end
end)

---- What changes them ----------------------------------------------------------

-- Opens the selection's panel again, as the game does when an upgrade unlocks
-- (RefreshUpgradeInfopanel).
local Refresh = M.Guarded("refresh locked upgrades", function()
  if GetDialog("Infopanel") and IsKindOf(SelectedObj, "UpgradableBuilding") then
    ReopenSelectionXInfopanel(SelectedObj, false)
  end
end)

local function UnlocksOne(tech, obj)
  local view = M.Source(obj)

  for _, upgrade in ipairs(view and view.upgrades or empty_table) do
    if table.find(techs_of[upgrade.id] or empty_table, tech) then
      return true
    end
  end
end

-- A tech was revealed, hidden, or came within reach.
OnMsg.PresetLockStateChanged = M.Guarded("tech revealed", function(preset)
  if
    M.locked_rows
    and Techs[preset.id] == preset
    and IsKindOf(SelectedObj, "UpgradableBuilding")
    and UnlocksOne(preset, SelectedObj)
  then
    DelayedCall(20, Refresh)
  end
end)

function OnMsg.ApplyModOptions(id)
  if id == CurrentModId then
    DelayedCall(20, Refresh)
  end
end

---- Validation -----------------------------------------------------------------

local function LockedBroken()
  local effect = g_Classes.Effect_UnlockUpgrade
  if not effect or type(effect.Upgrade) ~= "string" then
    return "no Effect_UnlockUpgrade.Upgrade"
  end

  return M.MissingGlobal { "ForEachPreset", "GetTechState", "IsTechResearched", "Techs" }
    or M.MissingMethod("Colony", "TechAvailableCondition")
    or not M.Guard("read techs", ReadTechs) and "techs not read"
end

-- Sets whether locked upgrades show (M.locked_rows), and reads what unlocks them. What breaks it
-- goes in M.disabled, once.
function M.ValidateLocked()
  M.locked_rows = M.SETTINGS_BY_KEY.queued_upgrades ~= nil
    and M.Works("rows of locked upgrades", LockedBroken)
end

M.LockedUpgrades, M.CanQueueLocked = LockedUpgrades, CanQueueLocked
M.IsUpgradeOffered = IsUpgradeOffered
M.LockedRow, M.AddLocked, M.GrowPanel = LockedRow, AddLocked, GrowPanel
