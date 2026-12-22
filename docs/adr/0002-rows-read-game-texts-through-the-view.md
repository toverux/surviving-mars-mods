---
date: 2026-12-15
status: superseded by 0005
area: mods/when-built
---

# The mod draws its own rows and reads the game's texts through the View

## Context

A site's When Built rows stand in for controls the building does not have yet, and drawing them by hand repeats what the game's infopanel already draws. Two ways to have the game draw them were considered. A real building kept off the map would run `Building:Init`, which starts its update thread and opens its maintenance and consumption requests, and its setters act on the colony (`Workplace:ToggleOvertime` broadcasts). The game's section classes, such as `sectionWorkshifts`, accept the View as their context, but they show a live building's state (No Workers, 0% performance), add their own header and hints written for a built building, and `UIWorkshiftUpdate` resets `ProcessToggle`, `OnActivate` and the worker icons' `OnPress` on every update, so taking their clicks over means patching them after each one. The saving was small on the largest section and smaller elsewhere.

## Decision

The mod builds its rows from the infopanel's generic controls (`InfopanelActiveSection`, `InfopanelSection`, `InfopanelSlider`) and never spawns a building's own section class (`section*`). On those rows it uses the game's data and runs the game's functions: a section class's `Title` and `RolloverText`, a button class's `OnContextUpdate`, and the class's getters run on the View. The View answers the game's tag lookup (`ResolveValue`), so a game text bound to it with `WithTags` fills its tags as the building's would.

## Consequences

- A row shows the game's wording and values without copying the logic behind them, and follows the game when an update changes them.
- Each row's drawing and click handling stay the mod's code, so a game control's new behaviour reaches a row only when the mod adds it.
- A getter that only a text's tag calls is still named in its setting's `needs`, so a rename disables that setting.
