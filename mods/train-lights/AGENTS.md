# Train Lights

Train Lights (id `TrainLights`): trains look lit when it is dark where they run: a roof headlamp and low lamps ahead of the leading locomotive, red tail lamps at the rear, lit windows on the passenger cars.
Bare paths in this file start from `mods/train-lights/`.

## Glossary

- **Dress**: what the mod puts on a train's units: a lit entity, palette, SI modulation, shadow flag, and attached lights and lens glows. **Undress** puts the game's own back.
- **Bracket**: the wrapper on the game's `PersistGame` that saves each dressed unit in its stock entity, under a lit copy.

## Structure

- `mod/Code/Save.lua`: the bracket, and `M.dressed`, the dressed units it brackets.
- `mod/Code/Core.lua`: the load banner.
- `smoke/load.lua`: the namespace and its banner, beside When Built's. `smoke/save.lua`: the bracket inside a real in-memory save, on stand-in units, with a failure injected at each step.
- `checks/save.ts`: the game's save code the bracket rests on; each pin's message says what to change.

## Commits

Areas, scoped `train-lights/<area>`: `core`, `save`, `store`, `smoke`, `checks`, `agents` (this file).

## Save safety

A save holds no unit in a lit entity, only lit copies the game deletes on load, so it loads without the mod as stock, and the lit entity names are no save contract.

- **Bracket**: every save reaches `PersistGame`, so every save is bracketed.
- **Lights and glows** are `DeleteOnLoadGame`: the game deletes them on load, with or without the mod.
- **Copy**: while a save runs, a lit copy at 101% covers each stock unit, so the train shows no change but that size; it is `DeleteOnLoadGame`.
- **No wrapper** (`M.bracketed` false): the dresser changes no entity, and trains get lights alone.
- **Failures**: a unit failing to undress is saved lit, and loads without the mod as grey cubes; a copy failing leaves its unit stock on screen for the save; a unit failing to dress again shows stock until its next dress.

`/smr-save-safety train-lights` runs the loads with:

- **Stage**: trains the mod dressed at night, then an autosave.
- **Check**: after the load the trains are dressed again, with one set of lights each.
- **Without the mod**: every unit in its stock entity with no light attached, and no cube on screen; the log names each lit entity the copies wear in one `[Entity Error]` line.

## After a game update

`/smr-game-update` runs this step after its generic ones, against the update's diff in `~/Documents/Dev/smr-source`.
Report it as unchanged, updated, or broken with what broke.

1. **The bracket** (Save safety): `checks/save.ts` and smoke's `save` step passing keep it; on a failure, do what the failing pin or case says.
