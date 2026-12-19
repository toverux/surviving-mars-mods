---
date: 2026-12-15
area: dev
symptoms:
  - 'Outside Drone controller range'
  - 'freight lines never join'
  - 'game crashes natively while force-completing every template'
tags: [smoke, bridge, placement, fixture, freight]
---

# Buildings placed from the bridge fail, misbehave or crash

## Problem

`PlaceConstructionSite` and `site:Complete(true)` from the bridge produce sites that never build, lines that never merge, errors or a native crash, depending on where and what is placed.

## Root cause and fix

- Buildings placed at y=760000 on the fixture map land off the object hex grid: freight lines there never join. `freight.lua` places its lines at y=300000.
- A site outside every drone controller's range shows "Outside Drone controller range": quick-build a `DroneHub` nearby.
- Dome sites (`labels.ConstructionSiteWithHeightSurfaces`) and freight lines (`labels.FreightStationConstructionSite`) are absent from `labels.ConstructionSite`: keep the handle `PlaceConstructionSite` returns.
- `instant_build` templates (depots, rockets, pods, dumps) complete on placement, even paused: they never have a site panel. Test one's site on a dev subclass with `instant_build = false` (`dev/DevBridge/Code/DevDepot.lua`), and build points where the template has none (a dump), whose site completes at once too.
- Spires (`dome_spot == "Spire"`, such as WaterReclamationSystem) error in `GameInit` outside a dome; CrystalStatue and landscape sites raise errors of the game's own too.
- Force-completing every template crashes the game natively on the `LandscapeLake` prefab.
- A probe building freight lines can leave `FreightStationPart` objects with no parent, which break later placements (`FreightStation.lua:134`): delete them with `ResolveMap(UICity):MapGet("map", "FreightStationPart")`.
- `site:Complete(true)` updates labels on the next tick, and `site:SetUIWorking` updates `auto_connect` after the call returns: act in one bridge call, read the result in the next.
- A placed site joins `labels.ConstructionSite` by itself, shortly after placement. One added by hand stays in the label once deleted, and the dead entry breaks later label loops (`HexAxialDistance` returns nil).

## Prevention

`mods/when-built/smoke/defaults.lua` holds the working pattern: it skips `instant_build` and places spires in the fixture dome.
