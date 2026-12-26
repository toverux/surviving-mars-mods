# Checking a setting in every context

A building must end as its site showed, whatever holds in the game as it completes.
Bare paths start from `mods/when-built/`.

1. **Find the contexts** that can touch the setting: read what the game's code for it reads, and what changes it in or after `GameInit`. Look for laws, game rules, techs, the sponsor, Robots-only workplaces (a Machine Dome, a sponsor without colonists), bonuses to capacity, workers or visitors, spires, and the map. `checks/laws.txt` says what each law, rule, sponsor and commander does.
2. **Add what is missing.** A context `smoke/contexts.lua` lacks becomes a condition there and a letter in the contexts of `smoke/sweep.lua`, whose coverage check says which pairs are left. The sweep clicks on no setting of its `DIALOGS`: a context moving one of those gets its case in `smoke/laws.lua` at once. A condition held while a case yields also reaches every other building whose `GameInit` runs meanwhile: wait for those first (`Panel.WaitBuilt`).
3. **Sweep the buildings your change touches** in each context found, alone and combined, and on each map found, `only` naming them (the header of `smoke/sweep.lua` gives the call), then run `tools/game.sh smoke when-built`: no `FAIL` in either.
4. **Fix each mismatch**, then give it its case in `smoke/laws.lua`.

Done when both pass; name to the user any context left unchecked, a rocket's or a switch's included.

## The full sweep

`tools/game.sh smoke when-built --wide` is for a release and a game update, whose skills run it: a change goes without it. A mismatch it finds goes through step 4. The header of `smoke/wide.sh` says what it compares. It leaves out rockets, switches and valves, which `smoke/rocket.lua` and `smoke/switch.lua` compare under no condition, the depots and dumps that stand as soon as they are placed, whose site exists only over rocks and which `smoke/place.lua` compares under none (`smoke/storage.lua` their resource lines, with a bonus to capacity and without), and tunnels, whose site only offers the notification.
