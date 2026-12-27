---
date: 2026-12-20
area: mods/when-built
symptoms:
  - "a copied elevator site's ends get the default priority"
  - 'a freight line placed from a copy reads the first line''s settings'
tags: [copy, copy-params, construction-group, elevator, freight, tunnel]
updated: 2026-12-27
---

# Reading the copy a site was placed from

## Problem

A `ConstructionSitePlaced` handler needs the copy a site was placed from (`copy_params`), and the usual lookups miss it or return another site's.

## Root cause

- `ElevatorBase:PlaceConstructionSite` (`Elevator.lua`) places both ends from fresh params: the copy reaches only the group's leader, through `CreateConstructionGroup`.
- `M.Stored(site)` (`Core.lua`) answers a freight line in an unbuilt station's group with line 1's table, where the group's settings live, and any other site with its own alone.
- The leader completes into nothing (`ConstructionGroupLeader:Complete`), so a copy left on it reaches no building.
- It sets its members' `construction_group` to false before completing them: the lookup below works as a site is placed, and finds nothing as it completes.
- `TunnelConstructionController:Activate` (`TunnelConstruction.lua`) places both ends from fresh params and never reads `copy_params`: a copied tunnel's site is placed with no copy, so it takes the tunnel's default (`Defaults.lua`), where any other copy ignores one.

## Fix

`site.copy_params or group and group[1].copy_params`, `group` being `site.construction_group`: the `OnMsg.ConstructionSitePlaced` handler in `mods/when-built/mod/Code/Hooks.lua`, which then gives each site, so each of the two ends, a deep copy of its own: a building keeps the inner tables it is handed as its live state (an elevator's `resource_storage_states`), and two built from one table would share it.
