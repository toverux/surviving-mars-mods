-- Smoke test, step 2 (run twice by tools/game.sh smoke): compares the buildings with their
-- expectations, then quick-builds a copy of each as the Copy button does, from its GetCopyParams
-- marked is_copy and handed to the site at placement; the second run compares the copies, then
-- deletes what a case's before() built for both. One line per building, "ok" or the mismatches.

local pending = rawget(_G, "WhenBuiltSmoke")
if not pending then
  return "FAIL: run place.lua first"
end

local notification = FindNotification("WhenBuiltComplete")
local lines, failed, copies = {}, false, { copies = true }
for i, case in ipairs(pending) do
  local bld = HandleToObject[case.handle]
  local params = not pending.copies and bld:GetCopyParams()
  local bad = {}

  if case.unlock then
    bad[#bad + 1] = case.unlock(bld)
  end
  bad[#bad + 1] = case.problem
  bad[#bad + 1] = case.check and case.check(bld)

  -- A path walks the building's fields (closed_shifts.2,
  -- upgrades_under_construction.<id>.canceled) or calls its methods (GetResStorageMode(Metals));
  -- "nil" wants the field absent.
  for path, want in sorted_pairs(case.expect) do
    local got = bld
    for part in path:gmatch("[^.]+") do
      if type(got) ~= "table" then
        got = nil
        break
      end

      local method, arg = part:match("^(%w+)%((%w*)%)$")
      if method then
        got = got[method](got, tonumber(arg) or arg)
      else
        got = got[tonumber(part) or part]
      end
    end

    if want == "nil" and got == nil then
      got = want
    end
    if got ~= want then
      bad[#bad + 1] = string.format("%s=%s (want %s)", path, tostring(got), tostring(want))
    end
  end

  if
    case.notify
    and not (notification and notification.objects and table.find(notification.objects, bld))
  then
    bad[#bad + 1] = "not in notification"
  end

  failed = failed or #bad > 0
  lines[#lines + 1] = (pending.copies and "copy of " or "")
    .. (case.label or case.class)
    .. ": "
    .. (#bad == 0 and "ok" or table.concat(bad, ", "))

  if not pending.copies then
    local pos, copy, problem = point(100000 + i * 45000, 470000), nil, nil
    params.is_copy = true -- As the Copy button marks it (Infopanel.lua).

    -- ConstructionController:Place applies the params before the building's GameInit.
    if case.instant then
      copy = PlaceBuildingIn(case.instant, MainMap, { city = UICity })
      copy:SetPos(pos)
      copy:ApplyCopyParams(params)
    else
      local site = PlaceConstructionSite(UICity, case.class, pos, 0, { copy_params = params })
      problem = case.site and case.site(site)
      copy = site:Complete(true)
    end

    copies[#copies + 1] = {
      class = case.class,
      label = case.label,
      handle = copy.handle,
      expect = case.copy or case.expect,
      check = case.check,
      problem = problem,
      made = case.made,
    }
  end

  DoneObject(bld)

  -- A hub's drones too, which would otherwise wander off as orphans.
  for _, obj in ipairs(pending.copies and case.made or empty_table) do
    for _, drone in ipairs(table.copy(obj.drones or empty_table)) do
      DoneObject(drone)
    end
    DoneObject(obj)
  end
end

-- The first run deleted the notified buildings: the notification must have dropped them.
if pending.copies and notification and not notification.removed then
  for _, obj in ipairs(notification.objects or empty_table) do
    if not IsValid(obj) then
      failed = true
      lines[#lines + 1] = "notification keeps a deleted building"
      break
    end
  end
end

rawset(_G, "WhenBuiltSmoke", not pending.copies and copies or nil)
return (failed and "FAIL\n" or "PASS\n") .. table.concat(lines, "\n")
