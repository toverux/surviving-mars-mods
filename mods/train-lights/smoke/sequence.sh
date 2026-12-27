# shellcheck shell=bash
# Train Lights' smoke sequence, sourced by tools/game.sh smoke: each step is smoke/<step>.lua, and a
# sleep lets game time run what a step started (smoke/models.lua's build, smoke/motion.lua's runs);
# smoke/line.lua's build and the storm, night, clock, drive and options steps' runs are waited on.
# The saves and loads, between clock and loaded and inside options, leave the play harness, which a
# save must not hold; each load must log no mod error.

# Waits up to 30 s for the Lua condition to hold, a FAIL line naming it if it never does.
await() {
  local held

  for _ in $(seq 1 30); do
    held="$(bun "$HERE/sm.ts" "return $1 == true")" || still_there "await $1"
    [ "$held" = true ] && return
    sleep 1
  done
  echo "FAIL await: $1 not true after 30 s"
}

step load
step entities
step decision
step line
await TrainLightsLine.ready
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
step storm
await TrainLightsStorm.ready
step storm
step maps
step night
await TrainLightsNight.ready
step night
await TrainLightsNight.ready
step night
step clock
await TrainLightsLine.ran
step clock
await TrainLightsLine.ran
step clock
await TrainLightsLine.ran
step clock
await TrainLightsLine.ran
step drive
await TrainLightsMotion.pass.ready
errors="$(mod_errors)"
bun "$HERE/sm.ts" 'SmrPlay.End() return true' >/dev/null
save_game TrainLightsSmoke >/dev/null && load_save TrainLightsSmoke >/dev/null \
  || echo "FAIL loaded: the save or the load failed"
bun "$HERE/sm.ts" 'SmrPlay.Begin("pause") return true' >/dev/null
step loaded
step drive
await TrainLightsMotion.pass.ready
step drive
await TrainLightsMotion.pass.ready
step drive
after="$(mod_errors)"
[ "$after" = "$errors" ] || printf 'FAIL drive: the load logged\n%s\n' "${after#"$errors"}"
step options
await TrainLightsOptions.ready
step options
await TrainLightsOptions.ready
step options
bun "$HERE/sm.ts" 'SmrPlay.End() return true' >/dev/null
save_game TrainLightsSmokeOff >/dev/null && load_save TrainLightsSmokeOff >/dev/null \
  || echo "FAIL options: the save or the load failed"
bun "$HERE/sm.ts" 'SmrPlay.Begin("pause") return true' >/dev/null
step options
errors="$(mod_errors)"
[ "$errors" = "$after" ] || printf 'FAIL options: the load logged\n%s\n' "${errors#"$after"}"
step clear
