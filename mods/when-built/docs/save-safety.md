# When Built's save-safety loads

What `/smr-save-safety when-built` stages, checks, and expects without the mod.
Bare paths start from `mods/when-built/`.

## Stage

Sites placed unbuilt, at positions the check finds them by, each with what the staged release's code writes: the `copy_params` of its `smoke/place.lua` case.

- Two scratch scripts share that file's case table: one places the sites, running each case's `before`; the other, after the load, completes them and puts them in the global `WhenBuiltSmoke` as `place.lua` does. Read the buildings in a later bridge call, once `GameInit` has run.
- The script completing an older release's sites takes each case's `site` function from the current `place.lua`: the older one looks for the panel as its release drew it.
- The bonus of the case `Apartments under a capacity bonus` is saved with the game and reaches every Apartments: in the script completing the sites, add it to the `closed` that `Apartments with fewer slots than counted` expects.
- Send `smoke/controls.lua`, then `smoke/contexts.lua`, before anything else after every game start.
- The release that last saved a game is in the save's own metadata: `SavegameMeta.active_mods`, each mod's `id` and `version`. A site's settings can be older than it.
- Leave out the cases with an `after`, which acts on a built building.
- The extender case's `before` builds its hub: at completion, set its `LINKED["uplink.handle"]` from the site's `copy_params.uplink_handle`.
- A release with the switch setting (`switched_state`): `place.lua` has no case for it, a switch's site standing on a cable or pipe. Place the lines and sites of `smoke/switch.lua`'s first two runs, and set one site of each kind to split.
- A release with the Refuel setting (`refuel_disabled`): `place.lua` has no case for the rockets, whose site completes into a placer. Place the lander and rover sites of `smoke/rocket.lua`'s first run, with its settings.
- A release before the `Smr` rename names the dev depot `WhenBuiltDevDepot`: place `SmrDevDepot`.

From a release with `Compat.lua`, also this, with the Fix Pack of `smoke/mods.txt` loaded in both games:

- **Depot**: a surface Elevator Depot site (`SMROptInElevatorDepotDev`) with `WhenBuiltElevatorDepotRows` set to `{ Metals = "disabled", Concrete = "to_surface" }`. It completes with both (`SMRElevatorDepot.State`).

From a release with projects, also these, marked by `WhenBuiltPanel.MarkProject` (`smoke/controls.lua`):

- **Pending**: a Flatten project on the surface and a Clear one underground, Notify on, completed right before the save: Project Complete, which lasts a minute of real time, counts two.
- **Marked**: a Flatten project with Notify on, left unbuilt.

From a release with the upgrades' bell (`notify_upgrades`), also these, the upgrades `MachinePartsFactory_FactoryAI`, `MachinePartsFactory_Automation` and `MachinePartsFactory_Amplify` unlocked:

- **Belled**: a `MachinePartsFactory` site with the first two in `queued_upgrades` and `notify_upgrades`, left unbuilt.
- **Upgrading**: another completed from such a site, game time run until both upgrades are under construction, then the first one completed (`ApplyUpgrade`) right before the save: Upgrade Complete, which lasts a minute of real time, lists it, and the building's `notify_upgrades` holds the second alone.

From a release with waiting upgrades (`Waiting.lua`), also these, `PolymerPlant_MaterialFlowOptimization` and `PolymerPlant_PredictiveMaintenance` locked, `PolymerPlant_Amplify` unlocked:

- **Queued**: a `PolymerPlant` site with the three in `queued_upgrades`, left unbuilt.
- **Waiting**: another completed from such a site, with the first of them in `notify_upgrades` too.
- **Started**: two more completed with `PolymerPlant_PredictiveMaintenance` waiting, then that upgrade unlocked right before the save, the Waiting one's leaving with theirs: Waiting Upgrades Started, which lasts a minute of real time, has one entry counting three.

From a release without them, the belled site above stands for the queued one: lock `MachinePartsFactory_Automation` once loaded, before completing it.

From a release with a Vehicle Bay's orders, also these, the techs `DronePrinting`, `ThePositronicBrain` and `RoverPrinting` researched:

- **Ordered**: a `DroneFactory` site with `construction_queue` set to `{ "Drone", "Android", "Drone" }` and `rover_construction_class` to `"RCTransportBuilding"`.

From a release with a Shuttle Hub's and a Station's orders, also these:

- **Counted**: a `ShuttleHub` site with `queued_shuttles_for_construction` set to 2, and a `StationSmall` site with `trains_in_construction` set to 3.

From a release with the uplink setting, also these, under the play harness, around one Drone Hub site as their target, with `SmrPlay.End()` before the save:

- **Linked**: an extender site linked to the target.
- **Waiting**: two extenders completed from sites linked to the target, game time run until each `uplink_handle` holds the target's handle.
- **Ruin**: one of those two then destroyed (`Destroy`), its rebuild params (`orig_state[3]`) holding the handle.
- **Link mode**: an extender site whose `interaction_mode` reads `set_uplink`: selection mode and `SelectObj` in one bridge call, its Link button clicked in the next (`LinkMode`, `smoke/uplink.lua`).

From a release with Set as Default (`Defaults.lua`), also these:

- **Defaults**: `UIColony.WhenBuiltDefaults` holding a default for `Farm` (`priority` 3, `notify` true), recorded from a Farm site by `WhenBuiltPanel.SetAsDefault(site)` (`smoke/controls.lua`), which leaves the account's kept defaults alone, and an empty one for `School`, recorded the same way from an untouched site. Leave the Farm site unbuilt.

From a release with stuck sites (`Stuck.lua`), also these, by a Drone Hub with no drones, `WhenBuiltWait.since` set 3 Sols back and `WhenBuilt.CheckSites()` run right before the save:

- **Stuck**: two `MachinePartsFactory` sites, the first dismissed with its notification before the second is set back: Construction Site Stuck lists the second alone.
- **Counting**: a `PolymerPlant` site whose wait game time started, not set back.

From a release with Build After (`BuildAfter.lua`), also these `PolymerPlant` sites and an `Elevator`, each made to wait by `WhenBuilt.PickSite(site, target, "WhenBuiltAfter")`:

- **Deferred**: a site and the elevator waiting for one `MachinePartsFactory` site, and another site waiting for the first.
- **Orphan**: a site waiting for a second `MachinePartsFactory` site.

From a release without poses (`Pose.lua`), a Triboelectric Scrubber site left untouched beside those of the settings with a `pose`: loaded in the new code, every one stands as its settings say, the untouched one's ball at its default range's height.

## Check

1. Complete the sites, the uplink ones in this order: linked and link mode, the target, then the ruin's `Rebuild()` site.
2. Run `smoke/check.lua` twice, the buildings then their copies: both PASS.
3. Each switch site set to split completes into a switch with `switched_state` true, the others connected.
4. The lander's site completes into a rocket with its priority, service area, Refuel off and its upgrade under construction, and the notification names it and the rover.
5. Once `SmrPlay.Begin()` has run game time, the linked, waiting and rebuilt extenders are linked to the target's building, every `uplink_handle` cleared, and the link-mode site's extender is unlinked.
6. Selecting the site saved in link mode starts no link mode, and its `interaction_mode` reads false.
7. The ordered bay's site completes into a bay with the same `construction_queue`, in order, and `rover_construction_class`.
8. The counted sites complete into a hub and a station with the same counts, the station's `construction_queue` holding three `"Train"`.
9. Project Complete still counts the pending projects, each named with its icon, and clicks view each on its map; the marked project, completed, joins it.
10. Upgrade Complete still lists the upgrading factory's first upgrade, by both names, and a click selects it. Its second one's bell reads ON on its panel; completed, it joins the list, and `notify_upgrades` is gone from the building. The belled site completes into a factory holding both.
11. A new Farm site starts with priority 3 and Notify on, its button and the saved site's blue, and an untouched School site's button is blue.

12. Waiting Upgrades Started still has its one entry, `Predictive Maintenance (3)`, and clicks go through the three buildings. The waiting building's rows show Material Flow Optimization as Waiting, its bell on. The queued site completes into a factory building Amplify and Predictive Maintenance, Material Flow Optimization waiting. Unlocking that one then starts it on both, and `queued_upgrades` is gone from them.
13. From a release without waiting upgrades, the belled site completes into a factory with the locked upgrade waiting, its bell on, and unlocking it starts it.
14. Construction Site Stuck still lists the second stuck site alone, and `WhenBuilt.CheckSites()` keeps it so. The counting site's `since` is the one it was saved with. A delivery to the dismissed one (`AddResource`) starts its wait again, its `dismissed` gone.
15. The deferred sites are off, their rows naming what they wait for. The target completed, the first site and the elevator are on with no `WhenBuiltAfter`, the second site still off; the first completed, the second is on.
16. From the save written again without the mod, below: every site is on as it loads, with no `WhenBuiltAfter`.

## Without the mod

- Every site completes, the ruin's `Rebuild()` site too, each building holding only what the game copies itself (`ApplyCopyParams`).
- The Elevator Depot completes with every resource on Import, the pack's default.
- The building of a case with `counted_slots` closes the slots as stored.
- Every switch completes connected.
- The lander's site completes into a rocket with the game's defaults: the game copies onto the placer alone.
- The ordered bay completes with no order, and so do the counted hub and station.
- Every extender completes unlinked, with the game's "not connected to an Uplink" warning. The waiting one keeps its `uplink_handle`, which the game never reads, and links by hand (`SetUplink`) as a fresh one does.
- Selecting the site saved in link mode starts no link mode.
- `UIColony` keeps its `WhenBuiltDefaults`, which the game never reads: a new Farm site starts with the game's settings, and the saved one completes with priority 3.
- The pending Upgrade Complete is gone. The upgrading factory keeps its `notify_upgrades`, which the game never reads, and its second upgrade completes with no notification. The belled site's building starts neither upgrade.
- The pending Waiting Upgrades Started is gone, and the upgrades it lists go on. The waiting building keeps its `queued_upgrades`, which the game never reads: once unlocked, the upgrade starts by a click on the game's own row alone. The queued site's building starts none.
- The pending Construction Site Stuck is gone. The sites keep their `WhenBuiltWait`, which the game never reads, and complete.
- The deferred sites are off, and stay so once the target completes. They keep their `WhenBuiltAfter`, which the game never reads; one click on the On/Off button starts each, and it completes. Turn the elevator on by hand, complete the first site, remove the orphan's target, then save again for check 16.
- The pending Project Complete is gone, and the marked project completes, with no notification.
