---
date: 2026-12-22
status: accepted
area: mods/when-built
---

# A site shows its settings as the game will settle them, by the mod's own copy of the rules

## Context

As a building completes, laws, bonuses, the sponsor and the dome change its shifts and slots, so it ended up otherwise than its site showed. The game also applies a copy's shifts after its laws: a stored night shift came back open under the law banning it.

The game has no function that computes the result: its rules sit in setters that also change a live building. Ruled out: running those setters on a stand-in, with side effects on workers, labels and power, and settling the building only once complete, which leaves the site wrong.

## Decision

One pure function per group of settings (a setting's `settle`; `SettleShifts` in `Shifts.lua`) turns the stored choices into what the building will have. The View answers with its result, so every row, click and hint shows it, and completion hands the same result to the game in place of the stored choices. Four of them the mod also puts back after the building's `GameInit`, as the game's law handlers and the colonists moving in change what was handed over: the open shifts (`OpenShifts`), the closed slots of the shifts (`CloseShiftSlots`) and of a home (`closed_residence_slots`' `apply`), each sending away who moved in over them, and the shift of a single-shift building (`active_shift`'s `apply`), then `ui_working`, which opening a shift switches on, and which `GameInit` switches off with every shift closed, though a School can be on so. This amends ADR 0003, by which the mod applies only the keys the game does not.

The choices stay stored as the player made them: a law repealed while the site waits brings them back, and a click stores what the site shows then. A count of closed slots is stored with how many slots there were (`counted_slots`), since the slots a law takes later come off the closed ones first.

## Consequences

- The rules are copies of the game's, each held by a hash in `checks/pins.ts`: an update changing one fails `mise check`, and the site shows the old rule until the copy follows.
- A site left untouched stores nothing, and the game settles its building itself, but where the building would lose its shifts by itself (a setting's `loses`).
- A new rule moving these settings, from the game or another mod, is unknown to the site until it is added.
