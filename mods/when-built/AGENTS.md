# When Built

When Built (id `WhenBuilt`): set a construction site's building settings (priority, shifts, ranges, ...) before it is built; optionally notify when it completes.
Its "When Built" section in the site's infopanel edits `site.copy_params`, which the game applies on completion (`ConstructionSite:Complete`); ADR 0003 says why.
Bare paths in this file start from `mods/when-built/`.

## Glossary

- **Site**: a construction site; its settings live in `site.copy_params`.
- **Setting**: a `SETTINGS` entry (`mod/Code/Settings.lua`): a building field, the buildings that have it, where the game shows it, its strip button or row, how it reaches the building.
- **Control**: what a setting's clicks, Set for all and hints do on a site, whatever window shows it (`mod/Code/Controls.lua`).
- **Strip**: the hex buttons at the top of the game's building panel; its **sections** are listed under it. The When Built **header** has a strip of its own: the title on a lookalike of the game's title bar, then Notify and the settings the game shows as strip buttons.
- **View**: the read-only stand-in for the future building every panel value is read through: site settings, then template, then class, with modifiers.
- **Broadcast**: Ctrl+click, setting a value on every site of the same building.

## Structure

- `mod/Code/`: its code files, sharing the `WhenBuilt` table. `Core.lua`: the View, `Validate` and the settings' plumbing. `Controls.lua`: the settings' controls. `TraitsFilter.lua`: the dome's traits filter dialog on a site, and its button's control. `Header.lua`: the header, its strip and the button builders. `Rows.lua`: the row builders, the Work Shifts title over the shift rows, and the extender's Uplink section, the game's own. Each button or row draws a control. `Settings.lua`: `SETTINGS`. `Hooks.lua`: the "When Built" section and the hooks into the game.
- `smoke/`: `controls.lua`, run first: `WhenBuiltPanel`, which opens a site's When Built section and finds a setting's control on a panel by its key and clicks it; every other step finds controls through it. `place.lua`: per setting family, the `copy_params` the panel writes and the fields expected on the building and on a copy. `defaults.lua`: an untouched site's View matches the building it becomes, per template, and so do its Work Shifts title and shift rollovers. `panels.lua`: every template's section, its controls, their order, their texts and its Work Shifts title. `gamepad.lua`: the header and its strip under a gamepad, on a dome site's and an extender site's own infopanels, and the Work Shifts title beside a built factory's. `broadcast.lua`: every strip button's clicks and hints, and Ctrl+click. `freight.lua`: freight lines, whose settings live on the line that becomes the station. `uplink.lua`: an extender's uplink, the game's link mode run with the site as its controlled unit, and the Uplink section that shows it. `faults.lua`: the error paths, each clearing the failure it injects.
- `checks/`: `lib/settings.ts` reads `SETTINGS` for the checks. `buttons.ts` fails on a game button action neither a `SETTINGS` toggle nor in `buttons.txt`. `order.ts` fails when `SETTINGS` is not in the order the game's building panel creates its strip buttons and its sections (`ipBuilding:Init`), or a setting's `strip` or `section` names a class that no longer creates its control. `strip.ts` runs `art/strip.py --check`, which fails when the game's packs no longer hold the hexes and the hovered-button look the Notify images copy, or the header images the bar borrows. `pins.ts` fails on a game rule the header, the rows or Ctrl+click mirror that the game's source (`tools/game-source.ts`) no longer holds. To see `order.ts` or `pins.ts` fail, edit the rule in a copy of `ModTools/Src` under a fake `HOME`; for `strip.ts`, a pack of edited sprites in its `Packs/`.

## Commits

Areas, scoped `when-built/<area>`: `core` (View, hooks, `Validate`), `header` (the bar and its strip), `rows`, `settings`, `broadcast`, `notify`, `i18n`, `art`, `store`, `smoke`, `agents` (this file).

## Code

- The UI/UX goal, here: the When Built section's strip buttons and rows look, hint and broadcast as the building's own do.
- A setting shows as the finished building's panel shows it: at the game's place, in the game's form, and under the title the game puts over it, or bare where the game leaves it bare. Before adding or moving one, shoot the built panel beside the site's and compare the whole block, not the control alone. A title is added by the builders of the rows under it, each calling it before its own rows: the first one that shows adds it (`AddShiftsTitle`, `Rows.lua`). A title belongs to no one setting, so it builds and draws under Guards of its own, and what it alone calls goes in no `needs` or `check`.
- A new setting is a `SETTINGS` entry with its `strip` or `section`, its builder and a `smoke/place.lua` case. The builder is `button` (`Header.lua`) for a strip setting, `row` (`Rows.lua`) for a section one; a strip button `ToggleButton` cannot draw gets a builder of its own, on `AddButton`. A setting the game shows in both places (the extender's uplink) has both.
- What a click or Set for all does, and the hints, belong to the setting's control, which acts with no window; the control of a setting only one builder shows is defined in that builder. A button or row draws its control and hands it its gestures; the control writes the hints. A strip button's hint is the game's own first line, its "all <buildings>" lines and its shortcut left out, over the mod's Set for all.
- Reuse before copying (`docs/agents/code.md`) runs the building's getters and class methods on the View; an `Init`/`GameInit` value out of reach is a `SETTINGS` `initial`.
- Check a rule also against settings sharing its fields, and a disabled setting's key a copied site still carries (the View returns it). Call a method only under the setting naming it.
- A game update renaming what a setting uses is expected: `Validate` disables that setting with one log line. Name every method an entry calls on the building in its `get`, `set`, `toggle`, `shows` or `needs`, and a game global it reads in its `check`, so validation sees it: only the globals its builder reaches for the class it matches, none the whole mod reads (`Resources`).
- A button or row shows the game's own text wherever the building's control has some: its title, rollover, status line, empty-slot text, tags filled from the View. `WithTags(text, view)` (`Core.lua`) fills a game text's tags from the View, as the building's getters and fields would; its params are only for a tag the mod computes.
- The mod's own concepts, its `T(id, "English")` strings, ids `594802000xxx`: When Built, Notify, Priority When Built, Ctrl+click on sites, its failures.

## Save safety

It writes `site.copy_params` keys, and one field on a built building: `uplink_handle`, a number, the target site a built extender waits on (`LinkUplink`, `Core.lua`), cleared once the wait ends. The link mode also leaves the game's `interaction_mode` field on an extender's site, which a save keeps. `/smr-save-safety when-built` runs the two loads, with:

- **Stage**: at positions a later script finds them by, what the staged release's code writes:
  - Sites placed unbuilt, each with the `copy_params` its `smoke/place.lua` case writes. `smoke/controls.lua` is sent first, after every game start: a case's `site` finds its control through it. Two scratch scripts from a `place.lua` case table: one places the sites, running each case's `before`; the other completes them and puts them in the global `WhenBuiltSmoke` as `place.lua` does; a later bridge call reports each building's fields, since one read in the call completing it has not run `GameInit`. Skip cases with an `after`: it acts on a built building. The extender case's `before` builds its hub: at completion, read its `LINKED["uplink.handle"]` from the site's `copy_params.uplink_handle`. A release before the `Smr` rename names the dev depot `WhenBuiltDevDepot`: place `SmrDevDepot` instead.
  - From a release with the uplink setting, the uplink cases, under the play harness, around one Drone Hub site as their target, and `SmrPlay.End()` before the save:
    - An extender site linked to the target.
    - Two extenders completed from sites linked to the target, game time then run until each one's `uplink_handle` field holds the target's handle.
    - One of those two then destroyed into a ruin (`Destroy`), its rebuild params (`orig_state[3]`) holding the handle.
    - An extender site in link mode: the UI set to selection mode (`GetInGameInterface():SetMode("selection")`) and the site selected (`SelectObj`) in one bridge call, its Link button clicked (`WhenBuiltPanel.Click`, as `smoke/uplink.lua`'s `LinkMode` does) in the next, until its `interaction_mode` reads `set_uplink`.
- **Check**: complete the sites, the uplink ones in this order: the linked and link-mode sites, the target, then the ruin's `Rebuild()` site. Send `smoke/controls.lua`, then run `smoke/check.lua` twice: it checks the buildings, then their copies; both PASS. Once `SmrPlay.Begin()` has run game time, the extenders of the linked site, the waiting extender and the rebuild link to the target's building, each `uplink_handle` field cleared, and the link-mode site's extender stays unlinked. Selecting the site saved in link mode starts no link mode, and its `interaction_mode` reads false.
- **Without the mod**: every site completes, the ruin's `Rebuild()` site too, and each building holds only what the game copies itself (`ApplyCopyParams`), none of the mod's own keys taking effect. Every extender completes unlinked, with the game's "not connected to an Uplink" warning; the waiting one keeps its `uplink_handle`, which the game never reads, and linked by hand (`SetUplink`), it takes the same uplink and warnings as a fresh extender linked the same way. Selecting the site saved in link mode starts no link mode, and it completes.

## Decisions

`docs/adr/` at the repo's root: 0003, settings ride in the site's `copy_params`, intents replay after `GameInit` (superseding 0001); 0005, the mod draws its own controls, reads the game's texts through the View, and spawns a game's section class only where it fits a site unchanged (superseding 0002).

## After a game update

`/smr-game-update` runs these steps after its generic ones, against the update's diff in `~/Documents/Dev/smr-source`.
Report each item as unchanged, updated, or broken with what broke.

1. **The diff, against what the mod relies on.** Each changed file that `mods/when-built/` names a class, method, field, preset or text id of is checked against the mod code it reaches:
   - **Hooks** (`mod/Code/Hooks.lua`): each wrapped method keeps its signature and its return, and the game code each hook's comment cites still behaves as the comment says: `ConstructionSite:Complete` still applies `copy_params` (ADR 0003), `BaseBuilding:GetCopyParams` still gathers them.
   - **Settings** (`mod/Code/Settings.lua`): `Validate` catches a renamed name, never a changed meaning. A field, getter or setter a setting names that changed its values or its effects, an `initial` whose `Init` or `GameInit` changed, a law or DLC that now moves its value.
   - **Header** (`mod/Code/Header.lua`): the bar mirrors `Infopanel:Init`, the buttons `InfopanelButton` and the inline ones of `ipBuilding:Init`, `sectionDome` (Filter by Traits) and `customDroneHubExtender` (Link).
   - **Rows** (`mod/Code/Rows.lua`) and **controls** (`mod/Code/Controls.lua`, `TraitsFilter.lua`): each section of `Lua/XDef/` a row mirrors keeps the title, rollover, conditions and looks the row reads or copies.
   - **New in the game**: a building class, an infopanel section or a setting worth a control of its own goes to the roadmap through `/ca-roadmap`; a new DLC is checked like a law, against every setting whose value it moves.

   A change that breaks the mod is fixed in this run; a copied rule the fix touches gets its pin in `checks/pins.ts`.
2. **Looks.** With a site selected, the repo's `tools/game.sh shot update panel` beside the panel of `mod/Images/screenshot-1.jpg`: when the interface restyled, rebuild the images as `art/AGENTS.md` says.
3. **What the update puts within reach.** The mod copies a game rule only while it is out of reach (`docs/agents/code.md`, "Reuse before copying"); an update can bring one within reach. Go over every copy against the diff:
   - each pin of `checks/pins.ts`, which names its copy in the mod;
   - each `SETTINGS` `initial`, and each `apply`, `gather` or `check` that repeats game code;
   - each value, look, condition or text a button, row or control builds itself where the building's control has its own, and each `T(id)` of text the game built inline.

   A copy is within reach when the game now holds it as a getter, a class method or field, a template property, a section's `Title` or `RolloverText`, or a method split out where the mod can call it. Rewrite each such copy to read the game's own and remove its pin.
   Report each copy as reused, or still out of reach.
