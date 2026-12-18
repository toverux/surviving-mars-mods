-- Smoke test, the stub's one step: its copy of the shared library and its string work, and its
-- library copy and When Built's stay apart.
--   namespace  SmrStub is the stub's own table, with its own copy of each library function, none
--              of them also a global.
--   log        its lines start with its title.
--   guard      Guard returns a call's results, records a failure once with one log line.
--   string     its T string carries its id from its block.
--   complete   on one completion, ConstructionSite.Complete runs its hook and When Built's, each
--              reached by its own key on the class.
--   fallbacks  Hook on a missing class or method records a hook problem and returns nil; AddMethod
--              on a method already defined leaves it alone and records one; an added method that
--              throws returns its fallback, with one failure and one log line. The records are
--              restored after, for the health step.
-- The game's "mod-related problem" popup is off during the injected failures.

local M = rawget(_G, "SmrStub")
local WB = rawget(_G, "WhenBuilt")
if type(M) ~= "table" or type(WB) ~= "table" then
  return "FAIL stub: SmrStub or WhenBuilt is not loaded"
end

local lines = {}
local function Expect(ok, what)
  if not ok then
    lines[#lines + 1] = what
  end
end

-- namespace
Expect(M ~= WB, "namespace: SmrStub is WhenBuilt's table")
for name, value in pairs(M) do
  if type(value) == "function" then
    Expect(rawget(_G, name) ~= value, "namespace: " .. name .. " is also a global")
    Expect(WB[name] ~= value, "namespace: " .. name .. " is When Built's function")
  end
end

-- log
local token = tostring(RealTime())
M.Log("smoke %s", token)
Expect(ModMessageLog[#ModMessageLog]:ends_with("Stub: smoke " .. token), "log: no title prefix")

-- guard
local ok, value = M.Guard("smoke ok", function(x)
  return x + 1
end, 1)
Expect(ok == true and value == 2, "guard: did not return the call's results")

local reporting = config.DisableErrorReporting
config.DisableErrorReporting = true
ok = M.Guard("smoke injected", error, "injected")
config.DisableErrorReporting = reporting

Expect(ok == false and M.failures["smoke injected"] == 1, "guard: failure not recorded once")
Expect(
  ModMessageLog[#ModMessageLog]:find("Stub: smoke injected failed", 1, true),
  "guard: no log line"
)
M.failures["smoke injected"] = nil

-- string
Expect(TGetID(M.SUMMARY) == 594802001001, "string: id is not 594802001001")
Expect(_InternalTranslate(M.SUMMARY) ~= "", "string: translates empty")

-- complete
local WB_KEY = "WhenBuiltApplyExtras"
Expect(
  M.complete_key == "SmrStubCompleted",
  "complete: the stub's key is " .. tostring(M.complete_key)
)
Expect(type(ConstructionSite[M.complete_key]) == "function", "complete: no stub hook on the class")
Expect(type(ConstructionSite[WB_KEY]) == "function", "complete: no When Built hook on the class")
Expect(ConstructionSite[M.complete_key] ~= ConstructionSite[WB_KEY], "complete: one hook for both")

local site = PlaceConstructionSite(UICity, "SolarPanel", point(100000, 470000), 0)
site.copy_params = {}
M.completed = nil

-- When Built's hook runs only for a site with copy_params; its recorder calls it through.
local wb_hook, wb_ran = ConstructionSite[WB_KEY], nil
ConstructionSite[WB_KEY] = function(bld, ...)
  wb_ran = bld
  return wb_hook(bld, ...)
end
local ran, bld = pcall(site.Complete, site, true)
ConstructionSite[WB_KEY] = wb_hook

Expect(ran, "complete: Complete failed: " .. tostring(bld))
Expect(M.completed == site, "complete: the stub's hook did not run")
Expect(wb_ran ~= nil and wb_ran == bld, "complete: When Built's hook did not run")
if ran and IsValid(bld) then
  DoneObject(bld)
end

-- fallbacks
-- Problem is true when the last call recorded exactly one hook problem, what and why.
local problems, disabled = #M.hook_problems, #M.disabled
local seen = problems
local function Problem(what, why)
  local problem = M.hook_problems[#M.hook_problems]
  local one = #M.hook_problems == seen + 1

  seen = #M.hook_problems

  return one and problem.what == what and problem.why == why and M.disabled[#M.disabled] == problem
end
local function Wrap(original)
  return original
end

Expect(
  M.Hook("SmrStubNoClass", "Complete", "NoClass", empty_func, Wrap) == nil,
  "fallbacks: Hook on a missing class returned a key"
)
Expect(
  Problem("hook SmrStubNoClass.Complete", "not in this game"),
  "fallbacks: no hook problem for a missing class"
)

Expect(
  M.Hook("ConstructionSite", "SmrStubNoMethod", "NoMethod", empty_func, Wrap) == nil,
  "fallbacks: Hook on a missing method returned a key"
)
Expect(
  Problem("hook ConstructionSite.SmrStubNoMethod", "not in this game"),
  "fallbacks: no hook problem for a missing method"
)
Expect(
  rawget(ConstructionSite, "SmrStubNoMethod") == nil,
  "fallbacks: Hook on a missing method wrote its key"
)

local complete = ConstructionSite.Complete
Expect(
  M.AddMethod("ConstructionSite", "Complete", empty_func) == nil,
  "fallbacks: AddMethod on a defined method returned a key"
)
Expect(ConstructionSite.Complete == complete, "fallbacks: AddMethod replaced a defined method")
Expect(
  rawget(ConstructionSite, "SmrStubComplete") == nil,
  "fallbacks: AddMethod on a defined method wrote its key"
)
Expect(
  Problem("method ConstructionSite.Complete", "already defined"),
  "fallbacks: no hook problem for a defined method"
)

-- The added method goes on a game class: a global the bridge sets stays in its own env, out of the
-- library's reach.
local logged = #ModMessageLog
reporting = config.DisableErrorReporting
config.DisableErrorReporting = true
local key = M.AddMethod("ConstructionSite", "StubSmokeThrow", function()
  error("injected")
end, "fallback")
local result = key and ConstructionSite:StubSmokeThrow()
config.DisableErrorReporting = reporting
rawset(ConstructionSite, "StubSmokeThrow", nil)
if key then
  rawset(ConstructionSite, key, nil)
end

Expect(key == "SmrStubStubSmokeThrow", "fallbacks: AddMethod's key is " .. tostring(key))
Expect(result == "fallback", "fallbacks: a throwing method returned " .. tostring(result))
Expect(
  M.failures["ConstructionSite.StubSmokeThrow"] == 1,
  "fallbacks: a throwing method's failure not recorded once"
)
local lines_logged = SmrPlay.Logged("Stub: ConstructionSite.StubSmokeThrow failed", logged)
Expect(lines_logged == 1, "fallbacks: a throwing method logged " .. lines_logged .. " lines")

M.failures["ConstructionSite.StubSmokeThrow"] = nil
for i = #M.hook_problems, problems + 1, -1 do
  M.hook_problems[i] = nil
end
for i = #M.disabled, disabled + 1, -1 do
  M.disabled[i] = nil
end

return #lines == 0 and "PASS stub" or "FAIL stub\n" .. table.concat(lines, "\n")
