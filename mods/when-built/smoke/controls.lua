-- The lookup every other step finds a setting's control by, whatever its form on the panel, run
-- first by sequence.sh: the global WhenBuiltPanel. The mod marks each window it adds for a setting
-- with the setting's key (WhenBuiltSetting), and with which of the setting's controls it is where
-- it has several (WhenBuiltItem: a resource or its group, an upgrade, a shift, a slot).

local Panel = {}

-- The site's When Built section, built off screen: the caller deletes it.
function Panel.Open(site)
  local window = XWindow:new({}, terminal.desktop)

  sectionConstructionSite.WhenBuiltAddSections(window, site)
  return window
end

-- The settings' controls in window (an Open one, or a site's infopanel), in the panel's order.
function Panel.Controls(window)
  local controls = {}

  local function walk(win)
    if rawget(win, "WhenBuiltSetting") then
      controls[#controls + 1] = win
    end
    for _, child in ipairs(win) do
      walk(child)
    end
  end
  walk(window)

  return controls
end

-- The setting's control in window, or nil: the one for item, or its first.
function Panel.Control(window, key, item)
  for _, win in ipairs(Panel.Controls(window)) do
    local of_item = item == nil or rawget(win, "WhenBuiltItem") == item

    if win.WhenBuiltSetting == key and of_item then
      return win
    end
  end
end

rawset(_G, "WhenBuiltPanel", Panel)

return "controls: ready"
