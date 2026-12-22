---
date: 2026-12-22
status: accepted
area: mods/when-built
---

# The mod draws its own controls, and spawns a game's section class only where it fits a site unchanged

## Context

Replaces ADR 0002, which had the mod draw every setting as a row of its own and never spawn a building's section class (`section*`): those classes show a live building's state, their hints are written for a built building, and some reset their click handlers on every update. Two things changed. The settings the finished building shows in its panel's top strip are now strip buttons, under a header of the mod's own. An extender's target, which the game shows as a clickable pill in its Uplink section (`sectionUplink`), fits badly in a row, and that section has none of the faults above: its `Init` reads only the target from its context. The alternative was to rebuild the section from the generic controls, which copies a look the game already draws.

## Decision

The mod draws its controls from the infopanel's generic classes: a strip button from `InfopanelButton`, a row from `InfopanelActiveSection`, `InfopanelSection` or `InfopanelSlider`. On them it uses the game's data and runs the game's functions: a section class's `Title` and `RolloverText`, a button class's `OnContextUpdate`, and the class's getters run on the View, whose tag lookup (`ResolveValue`) fills a game text's tags as the building's would (`WithTags`).

It spawns a building's section class only when all three hold: the class reads no live building state, its title and hints fit a site unchanged, and the mod takes over none of its handlers. The Uplink section is the one case.

## Consequences

- A control shows the game's wording and values without copying the logic behind them, and follows the game when an update changes them.
- Each drawn control's look and click handling stay the mod's code, so a game control's new behaviour reaches it only when the mod adds it; a spawned section brings its own.
- `checks/pins.ts` holds what the Uplink section must keep to fit a site. When a pin fails and the section no longer fits, it is rebuilt from the generic controls.
- A getter that only a text's tag calls is still named in its setting's `needs`, so a rename disables that setting.
