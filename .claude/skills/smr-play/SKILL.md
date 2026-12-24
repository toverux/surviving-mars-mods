---
name: smr-play
description: Run game time in the running game from the bridge and see what it did. Use before a check that needs drones, colonists or buildings to act (deliveries, construction, production, upgrades), to watch the game, or when a game-time result never changes.
---

# Playing the game from the bridge

A check that runs game time is a **scene**: built and watched through the harness in [`dev/play.lua`](../../../dev/play.lua) (the global `SmrPlay`, its functions described in its comments), streamed to a Monitor by `tools/game.sh watch`.
Each trap below has a way through. Hit a new trap, or find a line here or a helper wrong? Fix this file or the harness in the same change, as a rule or a recipe, never as an account of the session.
Placement traps (map spots off the grid, templates that cannot be force-completed) live in [`docs/solutions/test-placements-from-the-bridge.md`](../../../docs/solutions/test-placements-from-the-bridge.md).

## 1. Quiet

`bun tools/sm.ts -f dev/play.lua` once per game session, then `SmrPlay.Begin()` before anything that runs game time.
Popups and story events then take their first choice instead of pausing the game, no disaster starts, Ctrl, Shift, and Alt read as up whatever the keyboard says, and time runs fast.
`game.sh smoke` runs under the same harness, paused.

## 2. Scene

One Lua file in a scratch folder, run with `bun tools/sm.ts -f`, that calls `Begin`, builds through the helpers (they track what they place for `Clear`), selects the subject, and keeps every handle on `SmrPlay`.

- **Where:** around (300000, 440000) on the fixture, between its dome and the row the smoke tests place on.
- **Drones:** `Hub(pos)`: a hub working unpowered, its drones never short of battery. A subject is served once `#bld.command_centers > 0`, within the hub's `work_radius`.
- **Resources:** `Depot(pos)`: a depot full of every resource.
- **Control:** a `Site` beside the subject, of a template drones build (`Site` refuses an `instant_build` one). It completing proves drones reach the spot, which `terrain.IsPassable` cannot tell: it answers false on open ground.

## 3. Watch

A second Lua file calls `SmrPlay.Watch(probe, timeout_ms)`: `probe` returns a one-line state and, as its second result, whether the scene is done.
Start it under the Monitor tool with `tools/game.sh watch <file>`: each change of state, pause and resume arrives as an event, and the stream ends on `end done`, `end failed`, `end timeout`, or `end gone` where the game no longer answers.
Every change of the line is an event: keep it to milestones, the subject's state and the control's.
On a stall, watch again with the drones' `command`s in the line: all `GoHome`, no task reaches them; `EmergencyPower` or `NoBattery`, batteries; `PickUp` then `CreateDumpingStockpile`, they could not deliver.

## 4. Look

`tools/game.sh shot` once the watch starts, and again on its end: the selected subject's infopanel shows its state in the game's own words, whatever the camera frames, and the notification list (top left) names what the colony lacks.

## 5. Clear

`SmrPlay.Clear()` deletes what the helpers placed, then `SmrPlay.End()` closes every scene, and comes before any save: it restores the popups, the disasters, and the three keys, which stay dead for the player without it, and pauses the game.
