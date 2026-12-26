---
date: 2026-12-15
status: accepted
area: mods/when-built
---

# Settings ride in the site's copy_params, intents replay after GameInit

## Context

Replaces ADR 0001, which kept settings with no state before the building exists (upgrades, build orders, occupants) out of scope. A construction site has no building yet, so its settings need a home until completion. The game already has one: `ConstructionSite.copy_params`, which the Copy button and destroyed-building rebuilds fill and `ConstructionSite:Complete` applies through the building's `ApplyCopyParams`. The alternative was a table the mod owns, applied by its own hook.

A player who knows a building will need its upgrades has to come back once it completes and click each. An upgrade exists only as construction on the built building, so it has no field to preset. The live alternative was folding the upgrade cost into the site's construction cost, which rewrites a cost the game reads in many places and bypasses its cancel and refund.

## Decision

The mod writes every setting into `site.copy_params` and applies only the keys the game does not apply itself, after the building's `GameInit` (ADR 0006 adds those the game then changes). A setting with no pre-build state rides as an intent under a key of the mod's own and is replayed through the game's own action after `GameInit`, as the player would click it: `queued_upgrades` through `ConstructUpgrade`, so the game's rules, other mods' rules, and its cancel and refund all apply. Occupants stay out of scope.

## Consequences

- A save made with the mod still gets the settings the game copies once the mod is removed; `ApplyCopyParams` defines them, and the rest drop.
- Copy and rebuild carry the mod's keys too, through a `GetCopyParams` wrapper; an intent is gathered from the built building's state (an upgrade built and on, or under construction and not canceled).
- The game's `ApplyCopyParams` shapes what the mod writes: tables it iterates must exist, and keys it knows are applied by the game. The mod applies some of them again, as the game then changes them (ADR 0006) or does not apply them on every building the setting covers; `specialist_enforce_mode` is applied twice to no effect. An intent's key never takes a name the View reads from the template (`upgrades`).
- A placer (a rocket's or a rover's building) deletes itself, and what the game copied onto it goes with it: the mod applies the priority to the rocket placed, and without the mod that rocket has the game's defaults.
- A replay checks state first where the game's action toggles: `ConstructUpgrade` cancels an upgrade already under construction.
- A copy placed with no site (an instant template on clear ground, `ConstructionController:Place`) gets its params before `GameInit` and never reaches the mod's apply: a key the mod applies is inert there unless a hook of its own applies it, as `storage_modes`' `PendingRemoval` hook does for a dump.
- A Vehicle Bay's build orders are intents too, `construction_queue` and `rover_construction_class`, replayed through `ConstructDrone`, `ConstructAndroid` and `SetRoverConstruction`. They are not gathered from a built bay: what is left in its queue depends on the moment, so its copy and its rebuild start with none, as in the game, while a copy of a site carries the site's. Their keys are the building's own field names, which its panel's texts read; a pin fails if the game starts copying them itself.
- A Shuttle Hub's orders and a Station's follow the same rules, each a count, `queued_shuttles_for_construction` and `trains_in_construction`, replayed through `QueueConstructShuttle` and `ConstructTrain`. A Station's queue is not stored as the list it keeps, since every entry is the same.
