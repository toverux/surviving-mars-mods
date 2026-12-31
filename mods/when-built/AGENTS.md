# When Built

When Built (id `WhenBuilt`): set a building's settings (priority, shifts, crops, ...) on its construction site; optionally notify when it completes.
Its section in the site's infopanel edits `site.copy_params`, which the game applies on completion (ADR 0003).
On a finished building's panel it adds the upgrades' bells and the locked upgrades' rows alone.
Bare paths in this file start from `mods/when-built/`.

## Glossary

- **Site**: a construction site.
- **Project**: the site of a landscaping tool or of Blast Mining, which leaves no building. Notify is its one setting, its notification apart from the buildings' (`Projects.lua`).
- **Placer**: a building that only places what the player builds, a rocket or a rover, and deletes itself. A rocket's site is read as the rocket, and completion applies the settings to what was placed (`Places`, `Core.lua`).
- **Setting**: a `SETTINGS` entry (`mod/Code/Settings.lua`, whose header documents the fields).
- **Control**: what a setting's clicks, Set for all and hints do on a site, whatever window shows it.
- **Strip**: the hex buttons at the top of a building's panel; its **sections** are listed under it. The mod's **header** has a strip of its own.
- **Bell**: the second button of an upgrade's row, Notify When Upgraded, on a site and on the finished building alike (`Upgrades.lua`).
- **Locked** upgrade: one the colony has not unlocked. Its row (`Locked.lua`) shows by the mod option Locked Upgrades, and by whether its tech is **secret**: hidden from the tech tree, or drawn there as unknown.
- **Waiting** upgrade: a locked one queued on a finished building, by a click or by its site. It starts by itself once unlocked (`Waiting.lua`), and always keeps its row, to cancel it.
- **Stuck** site: one short of a resource drones could bring, that got no delivery for the mod option's number of Sols. Its **wait** counts from its last delivery, or from when it could first receive one (`Stuck.lua`). A line's or passage's is its group leader's.
- **Deferred** site: one waiting, by the row Build After, for another site to complete: turned off as the game's On/Off button does, then turned on. Turned on by any other hand, it is deferred no more. A group is deferred, and waited for, as one (`BuildAfter.lua`).
- **Default**: the settings a colony's new sites of one building start with, recorded from a site by Set as Default (`Defaults.lua`), the header's last button. A new site gets what of it the player could set there by hand (`offered`, `Settings.lua`): what the colony has locked waits in the default, until a default recorded from that site replaces it whole. A site placed from a copy, a rebuild's, a line joining a built station, and what the game's scripts place ignore it.
- **Kept** default: one kept for the player's next games too, by the mod option Keep Defaults for New Games. A new colony starts with a copy of them, and a game already started never reads them.
- **View**: the read-only stand-in for the future building every panel value is read through: site settings, then template, then class, with modifiers.
- **Settle**: turn what the player stored into what the building will have, once laws, bonuses and the place had their say (ADR 0006). The View answers settled, `Stored` as stored.
- **Pose**: how a model stands to show a setting (an open Stirling Generator, a scrubber's ball at its range's height). A site's follows its settings at once; the finished building starts from the game's pose and plays the game's own animation.
- **Broadcast**: Ctrl+click, making the click's change on every site of the same building, or on every site the setting's `broadcast` names; an order is added to each site's own queue.

## Structure

Every file of `mod/Code/`, `smoke/` and `checks/` opens with a header saying what it holds.

- `mod/Code/`: `Core.lua` (View, `Validate`, apply), `Settings.lua`, `Shifts.lua` (work shifts: settling, clicks, what the built building gets back), `Orders.lua` (what a Vehicle Bay, a Shuttle Hub and a Station are to construct: clicks, placing a bay's orders once built), `Projects.lua` (what a project is, its notification), `Controls.lua`, `Pose.lua` (the model of a site and of the construction cursor), `Header.lua` (strip buttons), `Upgrades.lua` (what is queued and asked for, the bell, its notification), `Waiting.lua` (what waits on finished buildings, the notification of those started), `Stuck.lua` (each site's wait for a delivery, the notification of the stuck ones, its options), `Defaults.lua` (recording a default, those kept for the next games, the sites that start from one, its button), `Rows.lua` (sections), `Locked.lua` (which locked upgrades show, their rows, the panel's height), `BuildAfter.lua` (the deferred sites: what ends their wait, the row, the pick of the other site), `TraitsFilter.lua`, `Compat.lua` (what one other mod needs, an entry each), `Hooks.lua` (the section, the site's stand-in methods, the game hooks), all sharing the `WhenBuilt` table.
- `smoke/`: every step finds controls through `WhenBuiltPanel` (`controls.lua`). A setting's case goes in `place.lua`, its place on the panel in `ORDERS` (`panels.lua`), an error path in `faults.lua`, a project's in `projects.lua`; `storage.lua` compares the resource lines and capacity of every depot, dump and station; `defaults.lua` covers every untouched site by itself but a placer's, which is `rocket.lua`'s; `recorded.lua` covers Set as Default, `locked.lua` the rows of locked upgrades, `waiting.lua` what waits and starts, `stuck.lua` the stuck sites, `after.lua` the deferred ones. `contexts.lua`, `laws.lua`, `sweep.lua` and `wide.sh` (with `wide.lua`) compare sites with their buildings under laws, bonuses and the like (`docs/contexts.md`). `compat.lua` holds a case per entry of `Compat.lua`, skipped while its mod is off; `mods.txt` lists the mods `tools/game.sh mods on when-built` turns on for it.
- `checks/`: `buttons.txt` lists the game button actions left out, with the reason, and `laws.txt` what each law, game rule, sponsor and commander does to a setting. To see `laws.ts`, `order.ts` or `pins.ts` fail, edit the rule in a copy of `ModTools/Src` under a fake `HOME`; for `strip.ts`, a pack of edited sprites in its `Packs/`.

## Commits

Areas, scoped `when-built/<area>`: `core` (View, hooks, `Validate`), `header`, `rows`, `settings`, `broadcast`, `notify`, `i18n`, `art`, `store`, `smoke`, `agents` (this file and `docs/`).

## Code

A setting shows as the finished building's panel shows it: the game's place, form, text and title over it.
The order buttons (`orders`, `Settings.lua`) alone leave the game's place: they come last of the settings in the strip, after what the building is set to.
Before adding or moving one, shoot the built panel beside the site's and compare the whole block.

- **New setting**: a `SETTINGS` entry with its `strip` and `button` (`Header.lua`), its `section` and `row` (`Rows.lua`), or both where the game shows both, and its smoke case. A default records it by itself, unless `default = false` leaves it out. One whose value names what a tech, a DLC or a rule can lock, or is a number that can be more than the colony allows, has an `offered`. A strip button `ToggleButton` cannot draw gets its own builder, on `AddButton`.
- **Model**: a setting that changes the finished building's model has a `pose`, compared with the building's in `smoke/pose.lua`. Under pause only a state set with no cross-fade and an offset set with no duration show.
- **Behaviour** lives in the control, which acts with no window: a button or row draws it and hands it its gestures. A strip button's hint is the game's own first line over the mod's Set for all, and a Vehicle Bay order button's the game's lines but its last, over the mod's Queue one on each site.
- **Contexts**: a setting is done once its building ends as its site showed under every law, game rule, tech, sponsor, bonus and map that can touch it, alone and combined: follow `docs/contexts.md`.
- **Drawing**: run the game's own functions, getters and class methods on the View (ADR 0005); an `Init` or `GameInit` value out of reach is a `SETTINGS` `initial`. `WithTags(text, view)` fills a game text's tags from the View; its params are only for a tag the mod computes.
- **Validation**: a game update renaming what a setting uses is expected, and `Validate` then disables that setting alone with one log line. So an entry names every method it calls on the building in `get`, `set`, `toggle`, `shows` or `needs`, and in `check` the game globals its builder reads for that class alone. An `offered` runs under a Guard of its own, and what it alone calls goes in none of them: a break there costs one key of a default, not the setting.
- **Shared fields**: check a rule against the settings sharing its fields, and against a disabled setting's key a copied site still carries (the View returns it). Call a method only under the setting naming it.
- **Other mods**: a building of another mod gets its settings from the general rules, by the game classes it inherits. A fix naming a mod, its ids or its classes is an entry of `Compat.lua`, with its case in `smoke/compat.lua`; the other files gain at most a general means the entry fills, naming no mod. To check a mod, or before adding or changing an entry: `docs/compatibility.md`.
- **Section titles** belong to no one setting: the first row builder that shows adds it (`AddShiftsTitle`), under Guards of its own, and what it alone calls goes in no `needs` or `check`.
- **The mod's own strings** are for its own concepts: When Built, Notify, Priority When Built, Set as Default, Build After, Ctrl+click on sites, an upgrade waiting, its failures.

## Save safety

The mod writes `site.copy_params` keys, and on a built extender `uplink_handle`, the handle of the target site it waits on (`LinkUplink`, `Core.lua`), cleared once the wait ends.
A finished building holds `notify_upgrades`, the upgrades it is still to notify of, each leaving it as it completes, and `queued_upgrades`, those waiting, each leaving it as it starts.
A pending Upgrade Complete notification holds the entries of `OnUpgraded` (`Upgrades.lua`), and a pending Waiting Upgrades Started one those of `NotifyStarted` (`Waiting.lua`).
All their names and shapes are save keys too.
A site, or its group's leader, holds `WhenBuiltWait`, its wait for a delivery (`Stuck.lua`): its fields and their shapes are save keys too. A pending Construction Site Stuck holds the sites themselves.
A deferred site, or its group's leader, holds `WhenBuiltAfter`, the handle of the site it waits for, or of that one's leader (`BuildAfter.lua`): a save key too, cleared as the site is turned on.
A pending Project Complete notification holds the plain entries of `ReadProject` (`Projects.lua`): their names and shapes are save keys too.
The colony (`UIColony`) holds `WhenBuiltDefaults`, the defaults by building template id, each a table of `site.copy_params` keys: that field and those ids are save keys too.
The kept defaults are in no save but in the storage the game gives the mod (`WriteModPersistentData`), `{ defaults = the same table }` as Lua code: every later release reads that shape too.
A Robots shift is stored with all its colonist slots closed: without the mod, the game copies `closed_workplaces` as stored (`Workplace:ApplyCopyParams`, which runs after `RobotWorkplace`'s), and open ones would let colonists into it.
The link mode also leaves the game's `interaction_mode` field on an extender's site.
A site's model keeps its pose in a save; without the mod it stays so until the site completes, into a building with the game's own.
`/smr-save-safety when-built` runs the stage, the check and the without-the-mod condition of `docs/save-safety.md`.

## After a game update

`/smr-game-update` runs the steps of `docs/game-update.md`.
