-- The scene helpers art/capture.sh needs in the game, sent through the bridge before the mod's own
-- art/capture.lua, which adds its scene to the same global Art.

local A = rawget(_G, "Art") or { hidden = {} }
rawset(_G, "Art", A)

local HOUR = 10 -- Every scene's time of day.

-- The capture windows. The interface stays in selection mode: a new game can open in overview mode,
-- which hides the notifications' text.
function A.Begin()
  local igi = GetInGameInterface()

  igi:SetMode("selection")

  for _, w in ipairs(igi) do
    if w.class == "XVignetteOverlay" then
      A.vignette = w
    end
  end

  -- Above the scene and the pause vignette, below the HUD, the infopanel and the notifications.
  A.backdrop = XWindow:new({
    Id = "idArtBackdrop",
    ZOrder = 0,
    Dock = "box",
    Background = RGB(0, 0, 0),
    HandleMouse = false,
  }, igi)
  A.backdrop:SetVisible(false)

  -- Takes the mouse during a capture: no hovered row, no tooltip.
  A.shield = XWindow:new(
    { Id = "idArtShield", ZOrder = 10000000, Dock = "box", HandleMouse = true },
    terminal.desktop
  )
  A.shield:SetVisible(false)
end

-- The same light for every scene, and no status sign floating over a building.
function A.Light()
  SetTimeOfDay(HOUR * 60 * 1000, const.HourDuration)

  local list = GetCurrentLightmodelList(CurrentMap)
  SetLightmodel(
    CurrentMap,
    1,
    (FindNextLightmodel(list, HOUR * 60) or GetStaticLightmodel(list)).id,
    0
  )

  for _, label in ipairs { "Building", "Dome" } do
    for _, o in ipairs(UICity.labels[label] or empty_table) do
      o:ForEachAttach(function(attach)
        if attach.class:starts_with("Sign") then
          attach:ClearEnumFlags(const.efVisible)
        end
      end)
    end
  end
end

-- Hides or brings back every interface window.
function A.UI(show)
  if show then
    for _, w in ipairs(A.hidden) do
      if w.window_state ~= "destroying" then
        w:SetVisible(true)
      end
    end
    A.hidden = {}
  else
    for _, w in ipairs(GetInGameInterface()) do
      if w:GetVisible() and w ~= A.backdrop then
        w:SetVisible(false)
        A.hidden[#A.hidden + 1] = w
      end
    end
  end
end

-- "black" or "white": the interface alone over that colour. nil: back to the scene.
function A.Matte(colour)
  if colour then
    A.backdrop:SetBackground(colour == "black" and RGB(0, 0, 0) or RGB(255, 255, 255))
  end

  A.backdrop:SetVisible(not not colour)
  A.vignette:SetVisible(not colour)
end

-- Also hides the developer menu bar, which the bridge's developer mode shows over the scene.
function A.Shield(on)
  A.shield:SetVisible(on)
  for _, w in ipairs(terminal.desktop) do
    if w.class == "DeveloperInterface" then
      w:SetVisible(not on)
    end
  end
  terminal.desktop:UpdateMouseTarget()
  XDestroyRolloverWindow(true)
end

-- The interface scales with the window: a larger one gives sharper cuts.
function A.Mode(width, height)
  CreateRealTimeThread(function()
    ChangeVideoMode(width, height, 0, false, true)
    WaitChangeVideoMode()
    SetupViews()
  end)
end

-- A window hidden on another workspace shrinks without the interface following: a shot would hold
-- only the interface's top left corner, with no error.
function A.WindowFits()
  local window, interface = UIL.GetScreenSize(), terminal.desktop.box:size()

  if window ~= interface then
    error(
      string.format(
        "window %s smaller than its interface %s: is it on a hidden workspace?",
        window,
        interface
      )
    )
  end
end

-- After the mod's own teardown: the interface and camera as they were, the capture windows gone.
function A.End()
  SelectObj(false)
  A.UI(true)
  A.Matte()

  for _, w in ipairs { A.backdrop, A.shield } do
    if w and w.window_state ~= "destroying" then
      w:delete()
    end
  end

  cameraRTS.Activate(1)

  SetGameSpeed("pause")
  rawset(_G, "Art", nil)
end

return true
