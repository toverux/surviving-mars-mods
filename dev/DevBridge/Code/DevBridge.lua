-- Dev-only Lua eval bridge for tools/sm.ts. Never publish.
-- The release build has no debug server and no usable sockets, and the mod sandbox hides
-- load/dofile/io. So: tools/sm.ts writes Inbox/request.lua into this mod's folder (mounted live
-- from disk); a thread runs it every POLL_MS through ModDef.LoadCode (outside the sandbox), and the
-- reply goes to the game log between "[DevBridge#<id>]" markers, flushed at once.
local INBOX = "Inbox/request.lua"
local POLL_MS = 250
local MAX_RESULT = 200000

local function Format(value)
  local kind = type(value)
  if kind == "string" then
    return string.format("%q", value)
  end
  if kind ~= "table" then
    return tostring(value)
  end

  -- Objects (their class is their metatable) and class tables; a plain table holding a class key (a
  -- mod's setting) is dumped like any other.
  if value.class and (getmetatable(value) or g_Classes[value.class] == value) then
    return string.format("<%s %s>", value.class, tostring(rawget(value, "handle") or ""))
  end

  local ok, code = pcall(ValueToLuaCode, value)
  return ok and code or tostring(value)
end

local function Run(code)
  return table.pack(LuaCodeToTuple(code))
end

-- Called first by the expression form: a syntax error is raised before anything runs, so a failure
-- before this call means the code is not an expression.
local started = false
rawset(_G, "DevBridgeStarted", function()
  started = true
end)

-- Runs code as an expression, else as statements; returns ok, text.
local function Eval(code)
  started = false
  local out = Run("(function() DevBridgeStarted() return " .. code .. "\nend)()")
  if out[1] and not started then
    out = Run("(function() " .. code .. "\nend)()")
  end

  if out[1] then
    return false, tostring(out[1])
  end

  local parts = {}
  for i = 2, out.n do
    parts[#parts + 1] = Format(out[i])
  end

  local text = table.concat(parts, ", ")
  if #text > MAX_RESULT then
    text = text:sub(1, MAX_RESULT) .. "\n...truncated"
  end

  return true, text
end

local last_id = false

-- Called by Inbox/request.lua, which runs again on every poll until the client deletes it.
local function Handle(id, code)
  if id == last_id then
    return
  end
  last_id = id

  local ok, text = Eval(code)
  print(
    string.format("\n[DevBridge#%s] %s\n%s\n[/DevBridge#%s]", id, ok and "ok" or "error", text, id)
  )
  FlushLogFile()
end

rawset(_G, "DevBridgeHandle", Handle) -- _G is this mod's env, where the inbox file runs.

-- Makes a test game's map (dev/fixture.lua, dev/testmap/build.lua), every mod's
-- ReadModPersistentData answering nothing meanwhile. Returns what sprocall does.
rawset(_G, "DevBridgeNewMap", function()
  local reads = {}
  for _, mod in ipairs(ModsLoaded) do
    if mod.env then
      reads[mod.env] = rawget(mod.env, "ReadModPersistentData")
      rawset(mod.env, "ReadModPersistentData", empty_func)
    end
  end

  local ok, err = sprocall(GenerateCurrentRandomMap)

  for env, read in pairs(reads) do
    rawset(env, "ReadModPersistentData", read)
  end

  return ok, err
end)

local def = table.find_value(ModsLoaded, "id", CurrentModId)
local inbox_def = setmetatable({ code = { INBOX } }, { __index = def })

if def.devbridge_thread then
  DeleteThread(def.devbridge_thread)
end
def.devbridge_thread = CreateRealTimeThread(function()
  while true do
    Sleep(POLL_MS)
    def.LoadCode(inbox_def) -- A missing inbox only returns an error.
  end
end)

-- Developer mode: the release build leaves Platform.cheats unset, and mods see Platform read-only.
-- GedRpcBindToGlobal rawsets any global, so Platform becomes a copy with cheats on. The dev menu
-- (Cheats, Editors, Map) is built once by the hidden shortcuts host, so it is built here.
local function SetGlobal(name, value)
  GedRpcBindToGlobal({
    ResolveObj = function()
      return value
    end,
  }, nil, name)
end

local function EnableDeveloperMode()
  if not Platform.cheats then
    local platform = {}
    for key, value in pairs(Platform) do
      platform[key] = value
    end
    platform.cheats = true
    SetGlobal("Platform", platform)
  end

  SetGlobal("ConsoleEnabled", true)

  CreateRealTimeThread(function()
    while not XShortcutsTarget do
      Sleep(100)
    end

    local dev = XShortcutsTarget
    if not dev.idMenubar then
      dev:CreateDevMenu()
    end

    -- A window left new takes none of its host's action updates (XActionsView:OnUpdateActions), so
    -- the bar would keep the entries of the mode it was built in, without Cheats, a Game mode entry.
    for _, win in ipairs(dev) do
      if win.window_state == "new" then
        win:Open()
      end
    end

    ReloadShortcuts()
    while IsValidThread(XShortcutsThread) do
      Sleep(100)
    end

    dev.idMenubar:RebuildActions(dev)
    dev:SetUIVisible(true)
  end)
end

EnableDeveloperMode()

-- The game hides the dev menu whenever the shortcuts take a mode other than Editor, the Game mode
-- its startup ends on included: show it again after each.
local GameXShortcutsSetMode = XShortcutsSetMode

SetGlobal("XShortcutsSetMode", function(mode, exit_func)
  GameXShortcutsSetMode(mode, exit_func)
  if XShortcutsTarget then
    XShortcutsTarget:SetUIVisible(true)
  end
end)

-- Every map change outside the mod editor also turns the console off and hides the dev menu
-- (Mod.lua, CurrentMapChangeDone): turn them back on once the game's handler has run.
function OnMsg.CurrentMapChangeDone()
  CreateRealTimeThread(function()
    SetGlobal("ConsoleEnabled", true)
    if XShortcutsTarget and XShortcutsTarget.idMenubar then
      XShortcutsTarget:SetUIVisible(true)
    end
  end)
end

-- The game's window comes up over what the user is doing, and their cursor crossing its edge would
-- scroll the camera off the view an agent set: edge scrolling stays off, whatever the Mouse Edge
-- Scrolling option says. The game applies that option on this message (ProjectOptions.lua), before
-- this handler runs.
function OnMsg.ApplyAccountOptions()
  hr.CameraRTSDisableMouseScroll = 1
end

-- An agent drives the game unattended: a popup never waits for an answer. Each takes its last
-- choice the moment it would show, the one Escape picks in the game's own popup (Close, OK), and
-- its title and text go to the log for the agent to read. The game's own unattended mode
-- (config.NoUserInteraction) takes the first choice instead, which can act (open the Planetary
-- View), so this follows its path with the last. Under that mode, which the play harness sets,
-- WaitPopupNotification returns the first choice itself, so the game's own path answers.
local function PopupText(text, context)
  local ok, english = pcall(_InternalTranslate, text, context)
  return ok and english or tostring(text)
end

local GameShowPopupNotification = ShowPopupNotification

SetGlobal("ShowPopupNotification", function(preset, params, persistable, parent, callback)
  if config.NoUserInteraction then
    return GameShowPopupNotification(preset, params, persistable, parent, callback)
  end

  local suppressed = g_Tutorial and g_Tutorial.SuppressedPopups
  if preset and suppressed and suppressed[preset] then
    return
  end

  local context = _GetPopupNotificationContext(preset, params or {}, persistable)
  if preset and context.show_once then
    if g_ShownPopupNotifications[preset] then
      return
    end

    g_ShownPopupNotifications[preset] = true
  end

  context.callback = context.callback or callback
  context.async_signal = context.async_signal or {}
  local last = 1
  while (context["choice" .. (last + 1)] or "") ~= "" do
    last = last + 1
  end

  local title, text = PopupText(context.title, context), PopupText(context.text, context)
  print("[DevBridge] popup", preset, title, text)
  local func = context["choice" .. last .. "_func"]
  if func and func ~= empty_func then
    procall(func, context, nil)
  end

  -- As the popup's choice and close do: the callback, then the signal WaitPopupNotification waits
  -- on, from a thread, so the caller is waiting by then.
  CreateRealTimeThread(function()
    if context.callback then
      procall(context.callback, last, context)
    end

    Msg(context.async_signal, last)
  end)

  return nil, context.async_signal, nil
end)

-- The question a save's missing or disabled mods raise on load is a popup whose last choice is not
-- "Load anyway": the game's own switch loads anyway, its warning logged after "Load anyway".
config.SkipPromptLoadAnyway = true

-- A Lua error whose stack runs through a mod flags it: one "Mod Flagged" box per mod and session.
-- Two kinds never flag one, so that a box always means a real error: every error in Lua the bridge
-- runs has the bridge on its stack, and the message of smoke's own opens with the word "injected",
-- after the position of the chunk the bridge runs, [string "..."]:<line>, where Lua puts one.
-- mod_errors (tools/game.sh) holds the same rule.
local GameReportModLuaError = ReportModLuaError

SetGlobal("ReportModLuaError", function(mod, err, stack)
  local message = err:gsub('^%[string "[^%]]*"%]:%d+: ', "")

  if mod.id ~= CurrentModId and not message:find("^injected%f[^%w_]") then
    GameReportModLuaError(mod, err, stack)
  end
end)

print("[DevBridge] polling", INBOX)
FlushLogFile()
