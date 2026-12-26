---
date: 2026-12-15
area: dev
symptoms:
  - 'Outside Drone controller range'
  - 'freight lines never join'
  - 'game crashes natively while force-completing every template'
  - 'the bridge stops replying for good after a placement'
  - 'not enough memory'
  - 'HexGetCable or HexGetPipe finds nothing where a line was just placed'
  - 'Destroy() leaves no ruin and Rebuild() has nothing to act on'
tags: [smoke, bridge, placement, fixture, freight]
updated: 2026-12-26
---

# Buildings placed from the bridge fail, misbehave or crash

## Problem

`PlaceConstructionSite` and `site:Complete(true)` from the bridge produce sites that never build, lines that never merge, errors or a native crash, depending on where and what is placed.

## Root cause and fix

- Place inside the map (`GetMapSize()`): past its edge a building is off the object hex grid, and freight lines there never join. The fixture's is 614400 on a side, so the domes and hubs `gamepad.lua` and `filter.lua` place at y=760000 are outside it, which their panel checks do not mind.
- A hex is `const.GridSpacing` map units (1,000, 10 m): a building goes N hexes from another at `N * const.GridSpacing` along x, the same distance along y spanning more hexes.
- A site outside every drone controller's range shows "Outside Drone controller range": quick-build a `DroneHub` nearby.
- Dome sites (`labels.ConstructionSiteWithHeightSurfaces`) and freight lines (`labels.FreightStationConstructionSite`) are absent from `labels.ConstructionSite`: keep the handle `PlaceConstructionSite` returns.
- `instant_build` templates (depots, rockets, pods, dumps) complete on placement from the bridge, even paused; a player's placement keeps the site while rocks or stockpiles lie under its footprint (`ConstructionController:Place`). Passing `waste_rocks_underneath = {}` keeps the site until game time runs, when it completes by itself: read and complete it in the call that places it, with no yield between, as `mods/when-built/smoke/storage.lua` does. A site that must last longer takes a dev subclass with `instant_build = false` (`dev/DevBridge/Code/DevDepot.lua`), and build points where the template has none (a dump), whose site completes at once too. A dev subclass has no build menu preset, so `UIGetBuildingPrerequisites` and `CanCopy` fail on it: ask those of the game's own template's site, in the bridge call that places it, as `mods/when-built/smoke/panels.lua` does.
- Spires (`dome_spot == "Spire"`, such as WaterReclamationSystem) error in `GameInit` outside a dome; CrystalStatue and landscape sites raise errors of the game's own too.
- Force-completing every template crashes the game natively on the `LandscapeLake` prefab.
- A probe building freight lines can leave `FreightStationPart` objects with no parent, which break later placements (`FreightStation.lua:134`): delete them with `ResolveMap(UICity):MapGet("map", "FreightStationPart")`.
- `site:Complete(true)` updates labels on the next tick, and `site:SetUIWorking` updates `auto_connect` after the call returns: act in one bridge call, read the result in the next.
- A placed site joins `labels.ConstructionSite` by itself, at its GameInit, a tick after placement: a bridge call that places a site finds it in no label until the next call. One added by hand stays in the label once deleted, and the dead entry breaks later label loops (`HexAxialDistance` returns nil). A placed cable or pipe joins the hex grid (`HexGetCable`, `HexGetPipe`) the same way: place a switch or valve's site in the call after its line, as `mods/when-built/smoke/switch.lua` does.
- Buildings on the same hexes, a dome inside another, or one end of a track tunnel alone near other tracks can send the game's own code round for good, even paused, until its memory is full: the bridge never answers again and only a restart helps. The log says `not enough memory`, or nothing (a `StationSmall` completed where another stands, this repo's mods unloaded too). Give each building a place of its own, as `Groups` does in `mods/when-built/smoke/sweep.lua`, and run `smoke/check.lua` twice before `smoke/place.lua` again: the second run deletes the copies the next round's would land on.
- `Destroy()` on a building that leaves no ruin (`use_demolished_state = false`, every mechanized depot) returns at once with no error (`Building:Destroy`): check the building's `destroyed` before testing a ruin or its `Rebuild()`.

## Prevention

`mods/when-built/smoke/defaults.lua` holds the working pattern: it skips `instant_build` and places what needs a dome (`dome_required`) in the fixture's, the rest on a grid inside the map.
