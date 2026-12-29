---
date: 2026-12-29
status: accepted
area: mods/when-built
---

# A locked upgrade waits on the finished building until it is unlocked

## Context

ADR 0003 replays a site's intents as the building completes, and the game refuses a `ConstructUpgrade` on an upgrade not yet unlocked. A player also wants to queue one on a building already standing.

## Decision

A queued upgrade still locked at completion moves to the finished building's own `queued_upgrades`, under the site's key and shape, and starts through `ConstructUpgrade` once unlocked. This extends ADR 0003, which stands.

## Consequences

- The mod now acts after completion: on `UpgradeUnlocked`, and once per load for what was unlocked while it was off.
- A copy and a rebuild gather waiting upgrades from the building too.
- If anything else defines `Building.queued_upgrades`, upgrade queueing turns off whole, unlocked upgrades included: the site and the building share the name.
