# Train Lights

Train Lights (id `TrainLights`): trains look lit when it is dark where they run: a roof headlamp and low lamps ahead of the leading locomotive, red tail lamps at the rear, lit windows on the passenger cars.
Bare paths in this file start from `mods/train-lights/`.

## Glossary

- **Dress**: what the mod puts on a train's units: a lit entity, palette, shadow flag, SI modulation, and attached lights and lens glows. **Undress** puts the game's own back.
- **Lit entity**: a copy of a stock train entity, its mesh and material, with lit base colour and SI textures: the locomotive in four variants (`Head`, `HeadLow`, `Tail`, `Day`), the passenger car in one (`Lit`).
- **Unknown**: a unit whose entity the mod has no lit copy of, read from the unit (`KNOWN`, `mod/Code/Dresser.lua`), likely another mod's model. An unknown locomotive makes its train **step aside**: nothing of the mod on it, tried again only when its targets change. An unknown car stays as drawn in a lit train. Each name is logged once a session.
- **Bracket**: the wrapper on the game's `PersistGame` that saves each dressed unit in its stock entity, under a lit copy.
- **Facts** and **targets**: what the driver knows of a train (the clock, its stagger offset, the storm and its type, the map kind, its motion, the stations around its lamps) and what the decision makes of them (each lamp's level, each unit's variant). A new rule extends both, and the dresser applies targets alone.
- **Inside** and **ahead**: a lamp's hex in a station or tunnel (`TrainNodeAt`, a junction left out), and the next one on the train's route. A tunnel always counts, a station only where the train **stops**: the platform it stands at or leaves, or its route's end; one mid-route is open track. What each kind does to the headlamp is data (`M.STATIONS`): the hexes before and after it where it is dark. A kind without them, the open-air stations, leaves a running train lit.
- **Storm**: a great storm lights a train as at night, any other type as at dusk (`M.STORMS`), the hours winning where they light more; the driver reads the type while the storm runs and keeps it for the end's stagger.
- **Map kind**: underground and eternal-night asteroids always lit, eternal-day asteroids never, the rest by the hours and storms (`M.MAPS`); an asteroid's kind comes from its normal lightmodel list. Only the map in view has its trains updated: a train crossing to another map is dressed for it by the tunnel hooks when that map is in view, else at the switch to it.
- **Settings**: the mod options as `M.Settings` reads them. **Brightness** scales a lit unit's lights' colour, its SI modulation and its glows, which grow once their opacity is full. The **switch** (`Enabled`) off undresses every train on every map, and the hooks, the clock and the fade loop then act on none.
- **Fade**: the headlamp's level eased in place over real time by one loop, running only while a fade is in progress on the current map. A reversal, a load and a map switch jump to the target.

## Structure

- `mod/Code/Save.lua`: the bracket, and `M.dressed`, the dressed units it brackets.
- `mod/Code/Decision.lua`: facts to targets, pure: the options read, the lamps' hours, storms and map kinds, each train's stagger, its motion and stations, the headlamp's fade.
- `mod/Code/Driver.lua`: the game's events and motion hooks to facts; it dresses a train when its targets change, runs the fade loop, and checks at load the game names the lamps read.
- `mod/items.lua`: the options, their defaults also in `mod/metadata.lua`'s `default_options`; names and descriptions are English, as the game shows them untranslated.
- `mod/Code/Dresser.lua`: targets onto a train's units, all or nothing: the lamps' values, the lens glows' particle presets, the models it knows.
- `mod/Code/Entities.lua`: each lit entity takes its stock entity's `EntityData`, without which it fades with distance.
- `mod/Code/Core.lua`: `Validate`, which hooks and checks each feature's game names, then the load banner.
- `art/payload.py`: builds the lit entities into the payload (`art/AGENTS.md`); `mod/metadata.lua`'s `entities` lists them, and the game loads them itself.
- `smoke/load.lua`: the namespace and its banner, beside When Built's. `smoke/entities.lua`: the lit entities as the game loaded them. `smoke/decision.lua`: the decision as a table. `smoke/line.lua` builds three stations, two runs of track and a train at each end, held halfway along its run (`TrainLightsHold`): a held train reads as moving on open track, lit in full. `smoke/dress.lua`, `models.lua` (a freight line of its own, then unknown models), `faults.lua` (each hook target removed), `save.lua` (the bracket inside a real in-memory save, a failure injected at each step), `motion.lua` (an unheld line's train through a stop and a reversal, another line's train through a station it does not stop at, then the fade loop and a map switch), `storm.lua` (real storms by day, normal, great and one started over another, each train switching on its minute), `maps.lua` (the map kinds, the reads stubbed), `night.lua` (the game's night pass over units dressed inside it), `clock.lua` (game speeds across dusk and dawn), `drive.lua` (a train saved mid-run drives on after the load, with and without the hooks), `loaded.lua` (after a real save and load), `options.lua` (the options as the dialog sets them, the switch off through a real save and load) and `clear.lua` (a train removed at night, then the lines) use the line in turn.
- `bench/scene.lua`: the benchmark's scene, smoke's line and four more, its cases and the mod's states; `bench/bench.ts`: the cases' bars.
- `checks/save.ts`: the game's save code the bracket rests on; `checks/lamps.ts`: the game rules the lamps rest on; `checks/stations.ts`: the motion hooks and the station and tunnel kinds; `checks/options.ts`: the game's mod options code. Each pin's message says what to change.

## Commits

Areas, scoped `train-lights/<area>`: `core`, `lamps` (`Code/Decision.lua`, `Driver.lua`, `Dresser.lua`), `entities` (`art/`, `Code/Entities.lua`), `save`, `store`, `smoke`, `bench`, `testmap`, `checks`, `agents` (this file).

## Save safety

A save holds no unit in a lit entity, only lit copies the game deletes on load, so it loads without the mod as stock, and the lit entity names are no save contract.

- **Bracket**: every save reaches `PersistGame`, so every save is bracketed.
- **Lights** are `DeleteOnLoadGame`: the game deletes them on load, with or without the mod.
- **Copy**: while a save runs, a lit copy at 101%, at the unit's SI modulation, covers each stock unit, so the train shows no change but that size; it is `DeleteOnLoadGame`, and the unit's lens glows ride on it, since a particle system is saved with its parent and ignores `DeleteOnLoadGame`. The unit is saved with its stock shadow flag, the lights casting no shadow until the save ends.
- **No wrapper** (`M.bracketed` false): the dresser changes no entity, and trains get lights alone.
- **Re-skinned**: a dressed unit another mod gives its own entity keeps it, with the mod's lamps, until its train's next targets, when the train steps aside or the car is left, at the stock SI modulation; a save meanwhile holds that entity.
- **Threads**: a train saved mid-run keeps the library's wrappers in its thread; loaded without the mod they call no hook, and the train drives on (`smoke/drive.lua`). The log then holds `Unpersist missing permanent: Mod/TrainLights`, harmless.
- **Failures**: a unit failing to undress is saved lit, and loads without the mod as grey cubes; a copy failing leaves its unit stock on screen for the save; a unit failing to dress again shows stock until its next dress.

`/smr-save-safety train-lights` runs the loads with:

- **Stage**: trains the mod dressed at night, or by day in a storm, one of them mid-run, then a save.
- **Check**: after the load the trains are dressed again, with one set of lights each.
- **Without the mod**: every unit in its stock entity with no light attached, and no cube on screen, the train saved mid-run driving on; the log names each lit entity the copies wear in one `[Entity Error]` line.

## Benchmark

`bun tools/bench.ts train-lights` (about 35 minutes); `--states on,entities,lights,shadowless,glowless --runs 6` measures each part apart (`bench/scene.lua`). Ten passenger trains held on open track, lit in full, without a moving train's own updates. 2026-12-27: RTX 4070 Laptop (driver 580.196.07), 1920×1080 windowed, Ultra with DLSS, on mains, CPU pinned at 2.0 GHz, frame rate uncapped during samples; GPU-bound (99%) in every case.

| Case | Frame, off → on | On vs off (noise) | p99, off → on | Mod Lua a frame (longest call) | CPU a frame, off → on |
|---|---|---|---|---|---|
| day | 8.52 → 8.54 ms | +0.1% (±0.3%) | 9.83 → 9.90 ms | 0 | 15.0 → 15.1 ms |
| night | 8.76 → 8.82 ms | +0.6% (±0.1%) | 10.16 → 10.26 ms | 0 | 18.3 → 19.7 ms |
| dusk | 8.41 → 8.44 ms | +0.4% (±0.4%) | 11.48 → 12.03 ms | 87.1 µs (2.1 ms) | 17.3 → 18.0 ms |

## Test map

`game.sh testmap train-lights` builds it, `TrainLightsTestMap` its save (`docs/agents/game.md`, Test maps). Each scene is one lighting case, `testmap/sceneNN.lua`, its stations named `S<n> <what>`:

| # | Scene | Proves |
|---|---|---|
| 1 | Train Station to Train Station, 30 hexes straight | Beam, low lamps, stop and reversal at an open-air station |
| 2 | Three Train Stations, the train serving the two ends | Pass-through keeps the lights on |
| 3 | As 2, the middle station switched off | The known limit: dims on approach, then relights |
| 4 | Large Train Station | Its platform and glow |
| 5 | Freight Station to Freight Station | Freight locomotives, cargo cars |
| 6 | Dome Terminal, straight approach | The 3-hex rule, tail glow dropped in the tube |
| 7 | Dome Terminal behind two hairpins | Distance measured along the track |
| 8 | Single track, two trains, a passing loop | A train standing on open track, two trains meeting |
| 9 | Tunnel pair on the surface | Headlamp at the portal, whether the tail glow leaks |
| 10 | Surface station to underground station, cross-map tunnel | The crossing, both directions: one train at a time, as the line is single track |
| 11 | A line entirely underground | Lamps always on underground |
| 12 | Ten trains on parallel tracks | Each train switching on its own minute |
| 13 | A line past a lit dome and buildings, then at a factory wall | Lamps against other light, a beam on a wall |

`verify` runs on the fixture, which has no underground: the crossing (scene 10) and the underground line (11) are checked by `testmap/checks/maps.lua` instead, run after a change to the map kinds, the tunnel hooks or the update path: `game.sh load TrainLightsTestMap`, `bun tools/sm.ts -f mods/train-lights/testmap/checks/maps.lua`, then the same command until it prints PASS or FAIL (about a minute). It deletes its trains; never save the map after it.

## Decisions

- The rear locomotive has a full-size base colour of its own, red-lensed with a dark cab, since a shared one lit by the scene shows the front cab's console at the rear; the head states share another, and the payload stays under 26 MB.
- A tail lamp inside a Dome Terminal drops its red spill and keeps its lenses, as the prototype did in its tube: a shell lets the mod's lights through. By the user's ruling, open-air stations and tunnels keep it (`shell` in `M.STATIONS`).
- By the user's ruling, the low lamps and lenses stay at full wherever they are on, though the prototype dimmed them to 30% in a station, and a train running through a station without stopping stays lit.

## After a game update

`/smr-game-update` runs this step after its generic ones, against the update's diff in `~/Documents/Dev/smr-source`.
Report it as unchanged, updated, or broken with what broke.

1. **The lit entities**: `mise build train-lights`, which rebuilds them when the game's train files changed; a build failing on a file the packs no longer hold means the train's mesh, material or textures moved: update `UNITS` in `art/payload.py`. A rebuild goes through an art checkpoint with the user.
2. **The bracket** (Save safety): `checks/save.ts` and smoke's `save` step passing keep it; on a failure, do what the failing pin or case says.
3. **The lamps** and **the options**: `checks/lamps.ts`, `checks/stations.ts`, `checks/options.ts` and the smoke passing keep them; on a failure, do what the failing pin or case says. When the update touches tunnels, map transfers or the underground, also run `testmap/checks/maps.lua` (Test map). A changed train mesh or night, or a new station or tunnel kind, means new values, through an art checkpoint with the user.
