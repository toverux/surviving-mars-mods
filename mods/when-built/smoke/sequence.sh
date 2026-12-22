# shellcheck shell=bash
# When Built's smoke sequence, sourced by tools/game.sh smoke: each step is smoke/<step>.lua, and a
# sleep lets game time run what a step started (a site completing, a copy placed) before the next
# reads it.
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
step harvest
sleep 2
step harvest
step trade
sleep 2
step trade
sleep 2
step trade
sleep 2
step trade
step panels
step gamepad
step broadcast
sleep 2
step broadcast
step filter
step defaults
sleep 3
step defaults
step faults
