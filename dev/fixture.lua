-- Starts the smoke fixture: a new game on a fixed landing site and seed, the way the release
-- build's missing AgentNewGame (Lua/AgentPlayTest.lua, developer builds only) does, plus a dome,
-- where When Built's smoke stands every building that needs one. Runs in a real-time thread; the
-- result (true or an error string) lands in the global SmrFixture, which tools/game.sh fixture
-- polls.

rawset(_G, "SmrFixture", nil)
local LATITUDE, LONGITUDE, SEED = 10, 20, 12345

local function Start()
  while IsChangingMap() or GeneratingMap do
    Sleep(100)
  end

  DoneGame()
  CloseAllDialogs()
  Sleep(1)
  WaitChangeMapDone()

  InitNewGameMissionParams()
  NewGame(GetPGGameSettings())
  PGGameSettingsDestroy()
  SetNewGameDefaultSettings("regular", GetDefaultGameRules())
  Game.idHintsMode = "off"
  HintsEnabled = "off"
  GenerateRocketCargo()
  GetOverlayValues(LATITUDE * 60, LONGITUDE * 60)
  g_CurrentMapParams.rocket_name, g_CurrentMapParams.rocket_name_base = GenerateRocketName(true)
  g_CurrentMapParams.Seed = SEED

  table.change(config, "SmrFixture", { StartGameOnPause = true })
  local ok, err = sprocall(GenerateCurrentRandomMap)
  table.restore(config, "SmrFixture")
  if not ok then
    return "map generation failed: " .. tostring(err)
  end

  ShowInGameInterface(true)

  local deadline = RealTime() + 30000
  while GetGameBlockingLoadingScreen() and RealTime() < deadline do
    Sleep(100)
  end
  if not (MainCity and GameState.gameplay) then
    return "not in game after generation"
  end

  local dome = PlaceConstructionSite(UICity, "DomeBasic", point(300000, 520000), 0)
  dome:Complete(true)
  SetGameSpeed("pause")

  return true
end

CreateRealTimeThread(function()
  local ok, result = sprocall(Start)
  rawset(_G, "SmrFixture", ok and result or tostring(result))
end)

return "starting"
