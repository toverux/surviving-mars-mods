-- The shared library: every mod of this repo ships its own copy, loaded first (mise fix writes it).
-- It defines one global, the mod's namespace, the table named after the mod's id; each of the mod's
-- files reads it back from there. Every key it writes on a game class is the mod's id plus a name,
-- and every log line starts with the mod's title, so two mods' copies never collide.

local M = rawget(_G, CurrentModId)

-- Creating a global asserts outside the startup load, and reading an undefined one asserts in a
-- mod's environment. A code reload empties the table, as a fresh load would.
if M then
  table.clear(M)
else
  M = {}
  _G[CurrentModId] = M
end

---- Log and health ---------------------------------------------------------------

function M.Log(fmt, ...)
  ModLog(CurrentModDef.title .. ": " .. fmt, ...)
end

M.disabled = {} -- { what, why } of each feature turned off, a hook problem included.
M.hook_problems = {} -- { what, why } of each hook left out.
M.failures = {} -- context -> count of the failures Guard caught.

-- Runs fn(...) and returns true and its results, or false and the error. The first failure in a
-- context goes through procall, which logs the error with its stack and lets the game flag the mod;
-- later ones are only counted. Every failure is one log line naming its context, which the stack
-- lacks.
function M.Guard(context, fn, ...)
  local seen = M.failures[context]
  local results = table.pack((seen and pcall or procall)(fn, ...))

  if not results[1] then
    M.failures[context] = (seen or 0) + 1

    if not seen then
      M.Log("%s failed: %s", context, tostring(results[2]))
    end
  end

  return table.unpack(results, 1, results.n)
end

-- fn wrapped in Guard, for UI callbacks.
-- On a failure it returns the error message, which the game's OnShortcut dispatch reads as no
-- answer: it tests a handler's result only for "break" (XDesktop.lua).
function M.Guarded(context, fn)
  return function(...)
    local results = table.pack(M.Guard(context, fn, ...))
    return table.unpack(results, 2, results.n)
  end
end

local function HookProblem(what, why)
  local problem = { what = what, why = why }
  M.hook_problems[#M.hook_problems + 1] = problem
  M.disabled[#M.disabled + 1] = problem
end

-- Logs the load banner, the mod's version and the game's revision then summary, each disabled
-- feature, and lines. ModsReloaded can come again with nothing changed: the same banner logs once.
function M.Banner(summary, lines)
  local banner = {
    string.format(
      "version %s on game revision %s: %s",
      tostring(CurrentModDef.version),
      tostring(LuaRevision),
      summary
    ),
  }
  for _, entry in ipairs(M.disabled) do
    banner[#banner + 1] = "disabled " .. entry.what .. ": " .. entry.why
  end
  table.iappend(banner, lines or empty_table)

  local text = table.concat(banner, "\n")
  if text == M.banner then
    return
  end

  M.banner = text
  for _, line in ipairs(banner) do
    M.Log("%s", line)
  end
end

---- Hooks ------------------------------------------------------------------------
-- A class method is wrapped once; a code reload only swaps the hook the wrapper reaches through the
-- class global at call time. At startup mods run before classes are built: the methods seen here
-- are the class's own (Init is a combined method once built), and the built class is a new table.
-- A wrapper a reload adds reaches subclasses only after a restart. A target missing from this game
-- leaves the hook out, as a hook problem.

-- Wraps class_name's method once, by wrap(original, hook), and sets the hook it calls to fn.
-- hook(...) calls the hook stored on the class at call time, if any: a save restores a thread
-- inside a wrapper even when loaded without the mod, its hooks then gone. Returns its key on the
-- class, or nil when the method is missing.
function M.Hook(class_name, method, name, fn, wrap)
  local class = rawget(_G, class_name)
  if type(class) ~= "table" or type(class[method]) ~= "function" then
    HookProblem("hook " .. class_name .. "." .. method, "not in this game")
    return
  end

  local key = CurrentModId .. name
  if not class[key] then
    class[method] = wrap(class[method], function(...)
      local hook = rawget(_G, class_name)[key]
      if hook then
        return hook(...)
      end
    end)
  end

  class[key] = fn

  return key
end

-- A wrap for M.Hook that calls the hook with the method's arguments once the original returns, and
-- returns the original's results. A save persists a game-time thread yielding inside the original
-- with this frame, where a C function such as table.pack cannot be saved: only Lua values wait
-- across the call.
function M.After(original, hook)
  local function Pass(args, ...)
    hook(table.unpack(args, 1, args.n))

    return ...
  end

  return function(...)
    return Pass(table.pack(...), original(...))
  end
end

-- Adds method name to class_name, running fn under Guard and returning fallback when it fails. A
-- method the game or another mod already defines is left alone, as a hook problem: mods avoid
-- adding methods of the same name. Returns its key on the class, or nil when left alone.
function M.AddMethod(class_name, name, fn, fallback)
  local class = rawget(_G, class_name)
  local key = CurrentModId .. name
  if type(class) ~= "table" then
    HookProblem("method " .. class_name .. "." .. name, "not in this game")
    return
  end

  if class[name] and not class[key] then
    HookProblem("method " .. class_name .. "." .. name, "already defined")
    return
  end

  if not class[key] then
    class[name] = function(...)
      return rawget(_G, class_name)[key](...)
    end
  end

  local context = class_name .. "." .. name
  class[key] = function(...)
    local results = table.pack(M.Guard(context, fn, ...))
    if not results[1] then
      return fallback
    end

    return table.unpack(results, 2, results.n)
  end

  return key
end
