# Driving the game

How every mod's work runs in the game: the bridge, `game.sh`, and the rules of the dev loop.

## The bridge

The bridge is `dev/DevBridge/` (mod `SmrDevBridge`) with `tools/sm.ts`: the dev-only mod runs the Lua `sm.ts` sends, with developer mode on (`Platform.cheats`: dev menu, console). A send's globals outlive it until the game quits, so a script sent again starts its tables fresh (`X = {}`, not `X = X or {}`). It answers every popup with its last choice (Close, OK) as it would show, logged as `[DevBridge] popup`, and skips a save's missing-mod question, its warning logged after `Load anyway`. Under the play harness the game answers popups itself, with its first choice and no log line. The bridge holds the dev-only building templates smoke places (`DevDepot.lua`). Never publish it.
Beside it, `dev/fixture.lua` is the new game `game.sh fixture` starts, `dev/testmap/` the test map builder (Test maps), `dev/play.lua` the play harness (`SmrPlay`: game time with no popup pause or disaster, scene helpers, `SmrPlay.Logged` counting mod-log lines, a watch streaming state changes to the log, `SmrPlay.Progress` and `SmrPlay.View` to show a long run on screen) that `game.sh smoke` runs under and `/smr-play` drives, and `dev/release.lua` the bridge side of `/smr-release <mod>`, uploading through the game's Mod Editor.

## Commands

A `[mod]` argument names one mod's folder; with none, the command acts on every mod. A command needing one mod, given none, exits listing them.

- `bun tools/sm.ts '<lua>'` (or `-f file.lua`, `-` for stdin): evaluates Lua in the running game; statements need `return`. Exit 1 on a Lua error or no reply.
- `tools/game.sh`:
  - `start`, `stop` (kills it), `restart`, `wait` (for the bridge). `start` returns before the mods load: follow it with `wait`, which fails when a store copy of a repo mod is loaded or enabled beside the link.
    To turn that copy off, never unsubscribe: `g_ModManager.active_playset:SetModEnabled(d, false)` on its `d` (`d.source` is `steam` or `paradox`), then `g_ModManager:SetActivePlayset(g_ModManager.active_playset:Clone())`. `restart` once `IsValidThread(SaveAccountStorageThread)` is false: until then, the local copy's files are `File Not Found`.
  - `load [save]`, `save [name]` (overwrites; both default to `SmrTest`).
  - `reload <mod>`: re-runs its `mod/` in place, reopens the infopanel. It fails when a code file does not load or a store copy of the mod is loaded. It runs the code files `metadata.lua` listed when the game started: restart after adding one. It keeps the hook wrappers of the earlier load, which still use that load's local tables: test a change to a wrap, or to a local it shares with other code, after a restart. The earlier load's `OnMsg` handlers stay too, running beside the new ones: the same goes for a change to one. A preset the mod places only where it is absent stays as the earlier load placed it, functions included: restart for it too.
  - `fixture`: new game, fixed seed, a dome: what smoke needs.
  - `testmap <mod> [step...]`: builds the mod's test map from a new game (Test maps), printing each step, then `done` with each step's time; step names run only those steps, on the map as it stands.
  - `smoke [mod] [--wide[=seed]]`: each mod's `smoke/sequence.sh` under one play harness, after its generated payload's check (`mise check:payload`), which skips its steps with one FAIL line, then the health step (`dev/health.lua`) on that mod's namespace, failing on a disabled feature or a recorded failure; its lines under its name. `--wide`, for a release and a game update only, adds each mod's `smoke/wide.sh`: tens of minutes, on a fixture to take anew after it. Run it in the background under a Monitor on its output. A `FAIL` line saying the game stopped answering names the step it did on: read `game.sh log`, then `restart`. A step injecting a failure clears it, and its error message opens with the word `injected`, which the log step of `verify` lets through. Smoke runs on the running game, so a step that removes a game global puts it back even when it throws.
  - `verify [mod] [--wide[=seed]]`: `mise build`, `mise check`, cold restart, the links, no store copy, fixture, smoke, a log free of every mod's errors.
  - `link [mod [payload]]`: links `Mods/<ModId>` to each mod's payload, or to a worktree's `payload`, and `Mods/DevBridge` to the bridge; leaves anything not a link alone.
  - `mods on <mod>`, `mods off`: restarts the game with the other mods `<mod>`'s tests run beside (`mods/<mod>/smoke/mods.txt`) on top of the player's own, store copies of the repo's mods off, then puts the player's set back. The set waits in `SmrPlayset.txt` of `%AppData%` meanwhile, where a second `on` never overwrites it: finish every session that turned them on with `mods off`. `off` keeps it as `SmrPlayset.txt.last`: should the player's set change afterwards, rename that back to `SmrPlayset.txt` and run `mods off` again.
  - `errors`, `dismiss` (closes message boxes: Mod Flagged), `log [regex]`.
  - `watch file.lua`: runs a file starting `SmrPlay.Watch`, prints its lines until it ends, `end gone` where the game no longer answers: run it under Monitor.
  - `shot [name] [crop] [pad]`: prints the path of a 1280x720 JPEG of the screen, or with a crop, of a PNG at the game's own size cut to it and grown by `pad` pixels: `panel` (the infopanel, its icons' overhang included), `x1,y1,x2,y2` in the game's screen pixels, the pixels a window's `box` is in, or a Lua expression giving a window or a box (`'GetDialog("Infopanel").idContent'`).
- `bun tools/bench.ts <mod>`: what the mod costs a frame, on against off in its `bench/` scene. On mains only, the frame rate uncapped during samples only. Leave the game on the workspace in view. Its header gives its options and what it sets, all put back on any exit, a killed run's on the next start. After an outright kill, stop the `game.sh fixture` it leaves: it polls the bridge for up to 4 minutes and can fail the next run.

## The dev loop

- Drive the game through `game.sh` and `sm.ts`. Computer use is for input the bridge cannot produce (UI clicks, keys): stop and ask for it. With computer use, click with `relative=true`, the capture being offset from the game's pixels by the window's frame, and send a second pointer move nearby after a jump, the game not taking the first as a move.
- `XCreateRolloverWindow(control, gamepad, true)` then `game.sh shot` shows a control's hint for mouse or gamepad, with no real input; a gamepad one keeps the UI in gamepad style until a restart, so take it last.
- Keep the game window shown: hidden, the game slows to a crawl, so when a step hits its time limit with no error, check for that first and ask the user to show it. A panel shot needs it too, with the UI in selection mode (`GetInGameInterface():SetMode("selection")`; overview shows no panel), and game time run since placement, so a built building has had its `GameInit`.
- Timing the game: with another window focused, the engine sleeps about 10 ms a frame, even with the game on top. Set `hr.BackgroundSleepTime = 0` first.
- With its window covered, the game draws about one frame a second while game time runs on at full speed: a smoke step's label, two frames, then lets up to 2 s pass before the step's code. Have game time stop itself on the minute a check reads (`TrainLightsRun`, `mods/train-lights/smoke/line.lua`), never a `sleep`.
- `cameraMax.SetCamera` takes integer points: a float point gives a black frame (`math.floor`; `//` keeps a float). `cameraRTS.SetCamera` needs a point with z (`SetTerrainZ`), a point without one skewing the view until a restart.
- `stop` loses unsaved state: use it at the main menu or on a throwaway save. It, `restart`, `verify`, `mods on` and `mods off` kill the game every session on this repo shares: with another session at work, ask the user first.
- Close the game with `game.sh stop` once your work no longer needs it, under the rule above.
- Prove a new smoke check red on a broken copy of the mod's `mod/`, never the working tree: `game.sh link <mod> /tmp/<copy>` and a restart, then `game.sh link <mod>` and a restart to put the shared payload back; or, with no restart, a wrap from the bridge of a function the mod calls through its namespace (`WhenBuilt.Broadcast`), put back after.
- A new local mod is discovered only at startup. From the bridge, with `d = g_ModManager:GetAllModData(id)[1]`: `g_ModManager:SubscribeMod(d)`, `g_ModManager.active_playset:SetModEnabled(d, true)`, then `g_ModManager:AsyncApplyPlayset()` in a real-time thread, which loads it live. Starting the game with a mod's `Mods/` link removed disables it in the playset, and `game.sh link` does not enable it again. Once relinked and restarted, run the same `SetModEnabled(d, true)` and `AsyncApplyPlayset()` on the `d` of `GetAllModData(id)` whose `d.source == "appdata"` (a store copy's reads `steam` or `paradox`), then check that `ModsLoaded` lists it: without it, smoke fails with `no result` on nearly every step.
- Enable or disable any installed mod as a test needs, without asking, by the calls above, or a mod's whole test set by `game.sh mods on <mod>`. Subscribed Workshop mods sit disabled until then. The Paradox account's sync ends well after the bridge first answers, and can undo a toggle made by hand before then (`wait`, `verify`, `mods on` and `mods off` wait for it): check `ModsLoaded` again before relying on one.
- Test saves are throwaway; use cheats (`PlaceConstructionSite`, `site:Complete(true)`, unlocks). Delete what a test builds before `game.sh save`, a deleted hub's drones too (`OrphanDrone` label): hundreds of them stall the game for minutes whenever buildings complete.
- A save keeps every mod it was ever saved with (`SavegameMeta.active_mods` only grows): to drop one, remove its entry in game, then save.
- The bridge holds one request: leave it alone, `sm.ts` and every `game.sh` command that asks the game included, while a `smoke`, `verify`, `testmap` or `bench.ts` runs in the background. A second send can replace the run's, which then waits for its reply until its time limit. Meanwhile, change a `.sh` file it uses by a new file `mv`ed over it, never in place: bash reads a script as it runs.
- A bridge call running a UI action (an item dialog's `action`) can hang the reply: run it in `CreateRealTimeThread`, read the result in a second call.
- A Lua error in a mod raises a Mod Flagged message box, once per mod until a restart: `game.sh dismiss`. An error whose message opens with `injected` raises none and leaves the mod to be flagged later, so a box always means a real error: never turn boxes off in a step (`config.DisableErrorReporting`). Reloading DevBridge kills the bridge: restart instead. The box takes the focus, and another mod's building can raise it: a smoke step placing other mods' buildings goes after the gamepad and panel steps. The bridge has no `MapForEach`: iterate `UICity.labels`, or query through `CurrentMap:` (`CurrentMap:MapCount(...)`), which counts attached SpotLights too.
- The game log is buffered: a `print` lands after `FlushLogFile()`.
- An open infopanel redraws itself every second: a case proving that a change announces itself (`ObjModified`) first stops that with `panel:DeleteThread("update")`, or it passes on broken code.
- Give every loop waiting on the game a time limit, and have it say what it waited for: a game out of memory keeps running and never answers.
- A step that views a place or an object, above all on another map, waits, with a time limit, until the camera rests there on that map, no loading screen is up and the object is selected, as `LookOn` does in `mods/when-built/smoke/controls.lua`: a fixed time fails on a slow change of map, and the camera alone on a map that already showed the place, the game selecting a moment later.
- `SelectObj` sends `SelectionChange` through `DelayedCall`, so what a selection triggers (the uplink arrows, a link mode ending) is read in the next bridge call.
- Jump the clock with `Colony.hour` and `RestartGlobalGameTimeThread("DateTimeThread")`: `SetTimeOfDay(hour, 0)` crashes the game, its second argument being the hour's length. After a jump the lightmodel can keep its previous phase: jump to before the phase change and run game time through it.
- A mod's generated payload (`mise build`) loads at the game's start: restart after a rebuild.
- `dxvk.conf` beside `Mars.exe` caps the game at 15 fps to keep the laptop cool; write it again after a Steam validate.

## Test maps

A mod's test map is a new game on flat bare ground with no wear, no needs, every tech and building unlocked, an underground, then the mod's scenes: `dev/testmap/` holds the steps (`build.lua`) and the helpers (`lib.lua`, `SmrMap`), `mods/<mod>/testmap/*.lua` the scenes, each setting `SmrMap.Scenes[n]`; the mod's `AGENTS.md` says what each scene proves.

- The recipe is the map's source and the save `<ModId>TestMap` its cache: whenever you need a clean map, run `game.sh testmap <mod>` (2 to 4 minutes) and `game.sh save <ModId>TestMap` over the old one, no backup. No map or save file is committed.
- The map holds no units. A test places the trains it needs from a station's reserve of 5 (`station:PlaceTrain`), and deletes them before a save. Every building is off the grids and its inputs (`SmrMap.Supplied`); the hubs have no drones.
- A dust storm under the No Disasters rule: `CheatDustStorm("normal", "DustStorm_VeryLow")` starts one once game time runs, `StopDustStorm()` ends it on the next tick. A storm started over a running one leaves both storm loops running, their looks stacked: to change type, `StopDustStorm()` and run game time until `HasDustStorm(MainMap)` is false first.

Game facts a scene runs into:

- The playable border comes from the map preset on every load: it cannot be removed.
- Researching the breakthroughs spawns deposits, anomalies and their markers: clear after the research.
- A Drone Hub spawns its starting drones on the first game tick, whatever `starting_drones` says. The UI caps a hub's radius at 50, and drones keep within 1 km of their hub (`const.DroneRestrictRadius`) whatever its radius.
- Underground, `CaveInRubble`, `TunnelBlockerRubble`, `JumboCave` and `CaveOfWonders` are buildings: a clear that keeps buildings deletes them by name.
- An Elevator snaps to a new passage only a moment after the passage is placed, and places a linked site on the other map (`linked_obj`): complete both.
- `CheatCompleteAllConstructions` covers only the map in view: complete each loaded map's sites with `CompleteBuildConstructionSite`.
- Building underground needs the view there (`ChangeCurrentMapSlot`); the tunnel tool switches it itself between its two clicks. Underground, only the ground within 27 hexes of the Elevator and of each Light Tripod is revealed.
- A cross-map tunnel's underground end needs its model's "Underground" spots, 4.5 hexes behind it and up to 19 m high, buried in rock (`SmrMap.Wall`).
- A producer's `consumption_amount` divides its production: never set it to 0; `consumption_resource_type = "no_consumption"` stops its consumption.
