# When Built beside other mods

Most mods need nothing: what the general rules cannot follow is an entry of `mod/Code/Compat.lua`, whose header documents its fields and where each entry says why it exists.
Bare paths start from `mods/when-built/`.

## Checking a mod

1. **Read its code** (`~/.local/share/Steam/steamapps/workshop/content/3215050/<id>/`, some packed as `.fpk`: `art/fpk.py` of the repo). Look for what the rules rely on: a class replacing a setter or a getter a setting names, a value added to a list the game had closed, a building joining a Dome or a label by the mod's own code, a rule put in or after `GameInit`, an upgrade every building of a kind shares.
2. **Turn it on**, with the options its buildings need: a line in `smoke/mods.txt`, then `tools/game.sh mods on when-built`. List its templates from the bridge; one placing them by code lists none, so read their ids in it:
   `local d, ids = table.find_value(ModsLoaded, "id", "<ModId>"), {} d:ForEachModItem("ModItemBuildingTemplate", function(item) ids[#ids + 1] = item.id end) return table.concat(ids, " ")`
3. **Compare its sites with its buildings** on the smoke fixture: `smoke/defaults.lua` takes in every loaded template with a setting of its own, then sweep the mod's (`WhenBuiltPanel.Sweep`, header of `smoke/sweep.lua`) with `only` and `plain = true`, with no context, then each of `docs/contexts.md` that can touch them. A depot or dump that stands as soon as it is placed has a site only over rocks: give the site `waste_rocks_underneath`, as `smoke/storage.lua` does.
4. **Look** at a site beside its building (`tools/game.sh shot <name> panel`) for each row the mod changes or adds.
5. **Settle each mismatch.** A rule of the game the mod only makes visible is fixed in the general code, whoever's building shows it. What holds for that mod alone is an entry, with its case in `smoke/compat.lua`, proved red without the entry. A mod's own fault is left alone and listed below; one `smoke/defaults.lua` trips on, though no player can see it, is excepted in its `UNSHOWN`.

Done when the mod has its line in the table below, and stays in `smoke/mods.txt` only where it covers what no other there does.

An entry goes by what it uses (a class, a global), checked each time the mods load, and never by a version of the mod.
Its texts are the mod's own (the repo's `docs/agents/strings.md`); When Built adds no string for another mod.
A key it writes into a site is a save key like any other (`docs/save-safety.md`).

## The run beside them

```
tools/game.sh mods on when-built
tools/game.sh verify when-built
tools/game.sh mods off
```

Run each on its own: where `mods on` fails, skip `verify` and do what its message says; `mods off` follows `verify` whatever it gave.
It passes with every case of `compat` run, none on a SKIP line.
An error of another mod's own does not fail it; one naming When Built does.
A mod gone from the Workshop makes `mods on` fail, naming its id: take its line out of `smoke/mods.txt` and of the table below, with its entry and case if it has one, and where nothing else in the list covers the same, look for a mod that does.
Run it after changing `Compat.lua`, the View or what a setting matches, before a release and after a game update.

## What was found

The mods of `smoke/mods.txt`, on game revision 413407.
"Clean" is a site ending as its building, untouched and swept.

| Mod | Covers | Result |
|---|---|---|
| Red Horizon: Content Pack | 21 buildings over most settings | Clean |
| Super buildings | About 70, one per kind: crops, traits, shifts, slots, upgrades, and depots and dumps standing as soon as placed | Clean |
| Tyrrant - Alpha Pack v2 | A range up to 80, on the game's Drone Hub too | Clean |
| Better Depots, MEGA Dumping Site | Depots and a dump standing as soon as placed | Clean, over rocks |
| Helium-3 & Hydrogen | A resource added to the stations' rows, upgrades added to the game's buildings | Clean |
| WW Rehabilitation Center, WW Technical School | Traits | Clean |
| Unlock All Domes, Mega Dome 2 | Dome policies, the trait filter | Clean |
| Shuttle Hub 2.0 | Transport mode, shuttle orders | Clean |
| Automated Food Farm | Crops of a farm class of its own | Clean |
| Auto Pod Recycling Pad | On/Off on a landing pad | Clean |
| WW Outpost Barrack | A home outside every Dome, joining the nearest | Entry. Its site and building share one class: the template's `template_class` is empty once loaded, whatever the mod's file says |
| Nurseries Limit Births | A fourth birth policy | Entry. Its own icon background fails to load on Steam, so the site shows one and the built Dome none |
| Relaunched Fix Pack: Opt-In Modules | Stations with states of their own; upgrades every Train Hub shares | Entry for the Elevator Depot; general rules for the Train Hub (an upgrade already owned has no row, and its panel having no section of its own, neither has a site any train to order). The Train Hub sets its own range as it starts, its range hidden: its site reads another, which nothing shows |

Left on the built Elevator Depot, by choice: each row's target slider and Drone Access.
Not run: the Fix Pack's Station Rows module, which turns itself off on this revision ("Station.SetDesiredAmount unavailable").
