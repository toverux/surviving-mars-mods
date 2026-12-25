# When Built after a game update

The steps `/smr-game-update` runs after its generic ones, against the update's diff in `~/Documents/Dev/smr-source`.
Report each item as unchanged, updated, or broken with what broke.
Bare paths start from `mods/when-built/`, code files from its `mod/Code/`.

1. **What the mod relies on.** Check each changed file defining a class, method, field, preset or text id the mod names against the code it reaches, and fix a break in this run; a copied rule the fix touches gets its pin in `checks/pins.ts`.
   - **Hooks** (`Hooks.lua`): each wrapped method keeps its signature and return, and the game code each hook's comment cites still does what it says; `ConstructionSite:Complete` still applies `copy_params`, `GridSwitchConstructionSite:Complete` still turns the element under the site into the switch, `LandscapeConstructionSiteBase:Complete` still removes the site, `BaseBuilding:GetCopyParams` still gathers them.
   - **Settings** (`Settings.lua`): `Validate` catches a renamed name, never a changed meaning: values, effects, an `initial` whose `Init` or `GameInit` changed, a law or DLC that now moves the value.
   - **Shifts** (`Shifts.lua`): for each hash of `checks/pins.ts` that fails, read the function's diff and carry the change to the copy.
   - **Contexts**: give each law, game rule, sponsor, commander or effect `checks/laws.ts` reports as new its line in `checks/laws.txt`, and look through the diff for what the check cannot read: a new way the code names one, a loop over every law, an id held in a variable. Then follow `docs/contexts.md` for each new one.
   - **Projects** (`Projects.lua`): a new landscaping tool's site is a `LandscapeConstructionSiteBase` completing through its `Complete`, and the notification library (`CommonLua/Libs/Notifications/`) still takes entries that are no object.
   - **Header** (`Header.lua`): `Infopanel:Init`, `InfopanelButton`, and the inline buttons of `ipBuilding:Init`, `ipSwitch:Init`, `sectionDome`, `sectionMicroGHabitat` and `customDroneHubExtender`.
   - **Rows** (`Rows.lua`, `Controls.lua`, `TraitsFilter.lua`): each section of `Lua/XDef/` a row mirrors keeps its title, rollover, conditions and looks.
   - **Poses** (`Pose.lua`): where the pin of `checks/pins.ts` on a building's model fails, compare a site with its finished building in the game, half-built and under pause.
   - **New in the game**: a building class, infopanel section or setting worth a control, or a setting that now moves a model, goes to the roadmap (`/ca-roadmap`); a new DLC is checked like a law, against every setting whose value it moves.
2. **Looks.** The repo's `tools/game.sh shot update panel` with a site selected, beside the panel of `mod/Images/screenshot-1.jpg`: if the interface restyled, rebuild the images (`art/AGENTS.md`).
3. **Copies now within reach.** A copy stays only while the game's own is out of reach (the repo's `docs/agents/code.md`, "Reuse before copying"). Go over every one: the pins of `checks/pins.ts`, each `initial`, each `apply`, `gather` or `check` repeating game code, each value, look, condition or text a builder makes itself, each `T(id)` of inline text. Where the game now offers it as a getter, class member, template property, section `Title` or `RolloverText`, or function split out where the mod can call it, read that and drop the pin. Report each copy as reused or still out of reach.
4. **Beside other mods.** Update the Workshop mods of `smoke/mods.txt`, then the run of `docs/compatibility.md`, "The run beside them": an entry a mod's own update broke is fixed, or dropped where the mod no longer needs it.
