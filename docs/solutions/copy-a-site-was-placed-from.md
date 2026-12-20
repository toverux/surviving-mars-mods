---
date: 2026-12-20
area: mods/when-built
symptoms:
  - "a copied elevator site's ends get the default priority"
  - 'a freight line placed from a copy reads the first line''s settings'
tags: [copy, copy-params, construction-group, elevator, freight]
---

# Reading the copy a site was placed from

## Problem

A `ConstructionSitePlaced` handler needs the copy a site was placed from (`copy_params`), and the usual lookups miss it or return another site's.

## Root cause

- `ElevatorBase:PlaceConstructionSite` (`Elevator.lua`) places both ends from fresh params: the copy reaches only the group's leader, through `CreateConstructionGroup`.
- `M.Shared(site)` (`Core.lua`) answers a freight line in an unbuilt station's group with line 1's table, where the group's settings live.

## Fix

`site.copy_params or group and group[1].copy_params`, `group` being `site.construction_group`: the `OnMsg.ConstructionSitePlaced` handler in `mods/when-built/mod/Code/Hooks.lua`.
