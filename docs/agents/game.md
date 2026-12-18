# Driving the game

How every mod's work runs in the game: the bridge, `game.sh`, and the rules of the dev loop.

## The bridge

The bridge is `dev/DevBridge/` (mod `SmrDevBridge`) with `tools/sm.ts`: the dev-only mod runs the Lua `sm.ts` sends, with developer mode on (`Platform.cheats`: dev menu, console), and holds the dev-only building templates smoke places (`DevDepot.lua`). Never publish it.
Beside it, `dev/fixture.lua` is the new game `game.sh fixture` starts, `dev/play.lua` the play harness (`SmrPlay`: game time with no popup pause or disaster, scene helpers, `SmrPlay.Logged` counting mod-log lines, a watch streaming state changes to the log) that `game.sh smoke` runs under and `/smr-play` drives, and `dev/release.lua` the bridge side of `/smr-release <mod>`, uploading through the game's Mod Editor.

## Commands

A `[mod]` argument names one mod's folder; with none, the command acts on every mod. A command needing one mod, given none, exits listing them.

- `bun tools/sm.ts '<lua>'` (or `-f file.lua`, `-` for stdin): evaluates Lua in the running game; statements need `return`. Exit 1 on a Lua error or no reply.
- `tools/game.sh`:
  - `start`, `stop` (kills it), `restart`, `wait` (for the bridge).
  - `load [save]`, `save [name]` (overwrites; both default to `SmrTest`).
  - `reload <mod>`: re-runs its `mod/` in place, reopens the infopanel.
  - `fixture`: new game, fixed seed, a dome: what smoke needs.
  - `smoke [mod]`: each mod's `smoke/sequence.sh` under one play harness, after its generated payload's check (`mise check:payload`), which skips its steps with one FAIL line, then the health step (`dev/health.lua`) on that mod's namespace, failing on a disabled feature or a recorded failure; its lines under its name. A step injecting a failure clears it, and its error text holds the word `injected`, which the log step of `verify` lets through. Smoke runs on the running game, so a step that removes a game global puts it back even when it throws.
  - `verify [mod]`: `mise build`, `mise check`, cold restart, the links and no store copy of a repo mod enabled in the game, fixture, smoke, a log free of every mod's errors. A store copy loads beside the link, and smoke alone misses it: disable it from the bridge with `SetModEnabled(d, false)`, never unsubscribe.
  - `link [mod [payload]]`: links `Mods/<ModId>` to each mod's payload, or to a worktree's `payload`, and `Mods/DevBridge` to the bridge; leaves anything not a link alone.
  - `errors`, `dismiss` (closes popups that pause the game), `log [regex]`.
  - `watch file.lua`: runs a file starting `SmrPlay.Watch`, prints its lines until it ends: run it under Monitor.
  - `shot [name] [panel]`: prints a JPEG's path; `panel` crops the infopanel.
- `bun tools/bench.ts <mod>`: what the mod costs a frame, on against off in its `bench/` scene. On mains only; it pins the CPU and lifts the frame cap, and puts both back on any exit, a killed run's on the next start. Its options are in its header.

## The dev loop

- Drive the game through `game.sh` and `sm.ts`. Computer use is for input the bridge cannot produce (UI clicks, keys): stop and ask for it.
- `XCreateRolloverWindow(control, gamepad, true)` then `game.sh shot` shows a control's hint for mouse or gamepad, with no real input; a gamepad one keeps the UI in gamepad style until a restart, so take it last.
- `stop` loses unsaved state: use it at the main menu or on a throwaway save. It, `restart` and `verify` kill the game every session on this repo shares: with another session at work, ask the user first.
- Close the game with `game.sh stop` once your work no longer needs it, under the rule above.
- A new local mod is discovered only at startup. From the bridge, with `d = g_ModManager:GetAllModData(id)[1]`: `g_ModManager:SubscribeMod(d)`, `g_ModManager.active_playset:SetModEnabled(d, true)`, then `g_ModManager:AsyncApplyPlayset()` in a real-time thread, which loads it live.
- Test saves are throwaway; use cheats (`PlaceConstructionSite`, `site:Complete(true)`, unlocks). Delete what a test builds before `game.sh save`, a deleted hub's drones too (`OrphanDrone` label): hundreds of them stall the game for minutes whenever buildings complete.
- A save keeps every mod it was ever saved with (`SavegameMeta.active_mods` only grows): to drop one, remove its entry in game, then save.
- A bridge call running a UI action (an item dialog's `action`) can hang the reply: run it in `CreateRealTimeThread`, read the result in a second call.
- A Lua error in a mod raises a popup that pauses the game: `game.sh dismiss`. Reloading DevBridge kills it: restart instead. The bridge has no `MapForEach`: iterate `UICity.labels`, or query through `CurrentMap:` (`CurrentMap:MapCount(...)`), which counts attached SpotLights too.
- The game log is buffered: a `print` lands after `FlushLogFile()`.
- Jump the clock with `Colony.hour` and `RestartGlobalGameTimeThread("DateTimeThread")`: `SetTimeOfDay(hour, 0)` crashes the game, its second argument being the hour's length. After a jump the lightmodel can keep its previous phase: jump to before the phase change and run game time through it.
- A mod's generated payload (`mise build`) loads at the game's start: restart after a rebuild.
- `dxvk.conf` beside `Mars.exe` caps the game at 15 fps to keep the laptop cool; write it again after a Steam validate.
