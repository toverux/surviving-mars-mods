# shellcheck shell=bash
# Train Lights' smoke sequence, sourced by tools/game.sh smoke: each step is smoke/<step>.lua, and a
# sleep lets game time run what a step started (smoke/line.lua's build, smoke/motion.lua's and
# smoke/clock.lua's runs). The save and load between clock and loaded leave the play harness, which
# a save must not hold.
step load
step entities
step decision
step line
sleep 10
step dress
step models
sleep 10
step models
step faults
step save
step motion
sleep 8
step motion
sleep 30
step motion
sleep 10
step motion
step clock
sleep 5
step clock
sleep 6
step clock
sleep 18
step clock
sleep 1
bun "$HERE/sm.ts" 'SmrPlay.End() return true' >/dev/null
save_game TrainLightsSmoke >/dev/null && load_save TrainLightsSmoke >/dev/null \
  || echo "FAIL loaded: the save or the load failed"
bun "$HERE/sm.ts" 'SmrPlay.Begin("pause") return true' >/dev/null
step loaded
step clear
