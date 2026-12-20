---
date: 2026-12-20
status: accepted
area: mods/when-built
---

# A Copy drops a Drone Hub Extender's uplink, a rebuild keeps it

## Context

ADR 0003 has a copy carry the mod's keys, and the game gathers a building's copy for its Copy button and for a destroyed building's rebuild alike. A Drone Hub Extender's uplink names one hub or extender. Two alternatives were live: carry the link in a copy as every other key rides, or remove it from a Copy's sites when they complete.

## Decision

A site placed from the Copy button starts unlinked, and a rebuild's site keeps the link, the one exception to ADR 0003's rule. Carrying the link would make a copy something the game's Copy never makes, every copy linked to the source's target. Removing it at completion would also remove a link the player picks on a copied site, so the link leaves at placement, before any pick.

## Consequences

- A rebuilt extender links to its target again, as it was before its destruction.
- The mod tells a Copy from a rebuild by the game's `is_copy` mark, pinned in `checks/pins.ts`.
