-- Smoke test: a train saved mid-run drives on after the load, with the mod and as if without it.
-- One phase per run, the save and load between the first two (smoke/sequence.sh):
--   1  smoke/motion.lua's passing train is sent to its line's other end and paused three hexes past
--      its platform, inside the hooked motion methods.
--   2  after the load, game time runs for a second.
--   3  the train has moved on, still in its drive; then every hook the mod set on the train
--      classes is removed, as a load without the mod leaves the wrappers the save restored, and
--      game time runs for another second.
--   4  the train has moved on again; the hooks are put back.
-- Each phase but the last leaves TrainLightsMotion.pass.ready true once its game time has run.

local pass = TrainLightsMotion and TrainLightsMotion.pass
local train = pass and HandleToObject[pass.trains[1]]

if not train then
  return "FAIL drive: no train"
end

local function Lead()
  return train.train_units[1].obj:GetPos()
end

local phase = (pass.phase or 0) + 1

pass.phase, pass.ready = phase, false

if phase == 1 then
  local first, far = HandleToObject[pass.objects[1]], HandleToObject[pass.objects[3]]

  CreateRealTimeThread(function()
    local deadline = RealTime() + 15000

    train:SetCommand("GotoStation", train.station == far and first or far)
    SetGameSpeed(1)

    -- The departure can reverse the train, its lead then the other end.
    while train.station and RealTime() < deadline do
      Sleep(10)
    end

    local q = WorldToHex(Lead())

    while abs(WorldToHex(Lead()) - q) < 3 and RealTime() < deadline do
      Sleep(10)
    end

    SetGameSpeed("pause")
    pass.saved = RealTime() < deadline and Lead()
    pass.ready = true
  end)

  return "drive: started"
end

-- Runs a second of game time.
local function Run()
  CreateRealTimeThread(function()
    SetGameSpeed(1)
    Sleep(1000)
    SetGameSpeed("pause")
    pass.ready = true
  end)
end

-- Whether the train drove on since the last phase, else its failure.
local function Drove(how)
  local stopped = Lead() == pass.saved or train.command ~= "GotoStation"
  local failure = stopped
    and string.format(
      "FAIL drive: the train stopped %s, in %s at %s",
      how,
      tostring(train.command),
      tostring(Lead())
    )

  pass.saved = Lead()

  return failure
end

if phase == 2 then
  if not pass.saved then
    return "FAIL drive: the train never got three hexes into its run"
  end

  Run()

  return "drive: running"
elseif phase == 3 then
  local failure = Drove("after the load")

  if failure then
    return failure
  end

  pass.hooks = {}

  for _, class in ipairs { Train, TrainEngine } do
    for key, value in pairs(class) do
      -- TrainLightsHold is smoke's own command (smoke/line.lua).
      if type(key) == "string" and key:starts_with("TrainLights") and key ~= "TrainLightsHold" then
        pass.hooks[#pass.hooks + 1] = { class, key, value }
      end
    end
  end

  for _, hook in ipairs(pass.hooks) do
    rawset(hook[1], hook[2], nil)
  end

  Run()

  return "drive: running without the hooks"
end

for _, hook in ipairs(pass.hooks) do
  rawset(hook[1], hook[2], hook[3])
end

return Drove("without the hooks") or "PASS drive"
