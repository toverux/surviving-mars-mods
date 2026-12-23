# shellcheck shell=bash
# When Built's wide run, sourced by tools/game.sh smoke --wide once the smoke's sequence ran:
# smoke/sweep.lua over every template in every context, its clicks from the run's seed, on the
# surface, underground, and on an asteroid smoke/wide.lua generates, then on the surface with every
# tech researched, under no condition and under EVERY: every one at once but the automation bonus,
# the sponsor, and the Machine Dome, which hide what the others do.
# The game looks frozen for most of each sweep. It keeps the asteroid and the techs: take a new
# fixture after the run.

# The contexts of smoke/sweep.lua, one per line there: CheckPlanned fails where any was missed.
mapfile -t contexts < <(sed -nE 's/^  "([A-Z]+)",$/\1/p' "$MODS/$SMOKE_MOD/smoke/sweep.lua")

# $1 a map, $2 a context, $3 the clicks.
sweep() {
  plan "$1 under ${2:-no condition}, $3" \
    "return WhenBuiltPanel.SweepMap('$1', { context = '$2', $3 })"
}

# $1 a map: its sites untouched with nothing on, then under EVERY.
untouched() {
  sweep "$1" "" "untouched = true"
  sweep "$1" EVERY "untouched = true"
}

plan "generating an asteroid" "$(cat "$MODS/$SMOKE_MOD/smoke/wide.lua")"
plan "checking the plan" "return WhenBuiltPanel.CheckPlanned('${contexts[*]}')"

for map in surface underground asteroid; do
  untouched "$map"
  for context in "${contexts[@]}"; do sweep "$map" "$context" "seed = $WIDE_SEED"; done
done

plan "researching every tech" 'return WhenBuiltPanel.ResearchAll()'
untouched surface
sweep surface "" "seed = $WIDE_SEED"
sweep surface EVERY "seed = $WIDE_SEED"
