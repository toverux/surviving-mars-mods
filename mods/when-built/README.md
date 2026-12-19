# When Built

A Surviving Mars: Relaunched mod. Select a construction site and set what the building will be like: priority, work shifts, ranges, crops, dome policies, and more. The building starts with those settings the moment it's built. You can also ask for a notification when it completes.

![When Built: set up a building while it is still a construction site](mod/Images/preview.jpg)

<table>
<tr>
  <td>
    <img src="mod/Images/screenshot-1.jpg" alt="A construction site's When Built section next to the finished building's panel">
  </td>
  <td>
    <img src="mod/Images/screenshot-2.jpg" alt="Dome policies set on a dome construction site">
  </td>
</tr>
<tr>
  <td>
    <img src="mod/Images/screenshot-3.jpg" alt="When Built sections on a university, a farm, an apartment building and a freight station">
  </td>
  <td>
    <img src="mod/Images/screenshot-4.jpg" alt="The settings When Built does not cover yet">
  </td>
</tr>
</table>

## How to use it

Select a construction site. Its panel gets a When Built section with the same rows the finished building's panel has. Change them like you would on the building. Rows you leave alone keep the game's defaults.

Ctrl+click works as it does on built buildings: on a row, or on a crop, recipe, trait or specialization in its list, it sets that value on every site of the same building, a dome's policies and traits filter on every dome site, and a station's resource storage mode on every train and freight station site.

Turn on Notify When Built to get a notification when the site completes. Click it to jump to the building.

A site placed with the game's Copy button starts with the copied building's settings, and its rows show them. A copy, or the rebuild of a destroyed building, also queues the upgrades the original has on or is constructing (a switched-off one isn't copied). Drones haul their resources once it's built, unless you unqueue them on the site.

## What you can set

- Every building: priority, on/off, notify when built.
- Workplaces: work shifts, worker slots, Heavy Workload, specialist-only workforce. With the DLC that adds Robots, shifts can also be set to Robots.
- Single-shift buildings (farms, ministries...): which shift they work.
- Schools, sanatoriums, universities: trained traits or specialization, training mode, trainee slots.
- Residences: closed slots.
- Domes: traits filter, birth policy, immigration, working and services in connected domes.
- Farms: crops. Food processing plants: recipes.
- Triboelectric scrubbers, subsurface heaters and other ranged buildings: range. Drone hubs: work radius.
- Storage and elevators: shuttle access. Mechanized depots: storage mode. Other depots with a construction site: each resource's storage mode. That covers universal depots from mods, such as Red Horizon's Large Universal Depot, and a dumping site or Delicacies Depot placed where drones must first clear the ground.
- Train and freight stations: each resource's storage mode.
- Hotels: tourists only. Shuttle hubs: transport mode. Stirling generators: open or closed.
- Buildings with upgrades: queued upgrades, whose construction starts when the building completes.
- Freight stations: lines built side by side share one set of settings, which goes to the station they become.

## Not covered yet

- Micro-G Habitats: immigration and traits filter.
- Pasture and vegetation harvest choices.
- Trade pad orders.
- Cable and pipe switch state.
- Mechanized depot shuttle access: the game stores it on an object the depot creates later.
- Robotics hub work radius.
- Orders such as drone or rover construction.

## Compatibility

A game update can rename something a setting relies on. When that happens, the mod turns that one setting off, says so in the When Built section, and keeps the rest working.

## Removing the mod

A save made with the mod loads without it, once you confirm the game's warning about the missing mod. Sites you configured still get the settings the game copies itself: priority, on/off, work shifts and slots, residence slots, specialist-only workforce, a storage depot's shuttle access, a depot's storage modes (except Remove on a dumping site) and a shuttle hub's transport mode. The others, such as ranges, crops, an elevator's shuttle access, queued upgrades, dome policies and traits filter, need the mod and are dropped.

## Reporting a problem

The mod writes lines starting with `When Built:` to the game log, including one per configured building listing what it applied. The logs are in `%AppData%\Surviving Mars Relaunched\logs\`. Attach the latest one to your report.
