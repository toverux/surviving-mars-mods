# shellcheck shell=bash
# When Built's smoke sequence, sourced by tools/game.sh smoke: each step is smoke/<step>.lua, and a
# sleep lets game time run what a step started (a site completing, a copy placed) before the next
# reads it. SM_TIMEOUT_MS raises the bridge's reply timeout for a step that takes long.
step controls
step place
sleep 2
step check
sleep 2
step check
step freight
sleep 2
step freight
sleep 2
step freight
step uplink
sleep 2
step uplink
sleep 2
step uplink
sleep 2
step uplink
SM_TIMEOUT_MS=30000 step panels
SM_TIMEOUT_MS=30000 step gamepad
step broadcast
sleep 2
step broadcast
SM_TIMEOUT_MS=30000 step filter
step defaults
sleep 3
SM_TIMEOUT_MS=30000 step defaults
step faults
