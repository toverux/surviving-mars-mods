# Writing a mod's code

The rules for every mod's Lua and for the shared library in `lib/`.

## The code

- Reuse before copying: take a value, look, condition or text from the game's getters, its controls (`Lua/XDef/`) or its class methods, and apply through the setter its UI calls: a subclass or DLC overrides what a copy misses (`FungalFarmBase`'s crop texts). Copy only what is out of reach: an `Init`/`GameInit` value, code inline in a section or file-local, a method with side effects or reading state the mod's object lacks.
- A `PlayFX` call in the game's source may play nothing: check that `FXRules` has its name in the running game before copying it.
- Check a rule against what else moves its value: laws (`ActiveLaws`, and a `LawDef` `OnStart`, which reaches built buildings, never sites) and a DLC overriding the method or adding a state (alan's Robots shifts). Give each interaction a case in the mod's `smoke/`, one for a fallback path also checking the condition that sends it there; pin a copied rule in the mod's `checks/`, reading the game's source through `tools/game-source.ts`.
- A building template with `Obsolete = true` never reaches `BuildingTemplates`, so no player builds it (the Fungi and Meat storages): check the flag before counting a class's templates.
- Run mod code the game calls under `M.Guard`, and return the game's own result from every hook; a hook answering in the game's place (When Built's range preview) falls back to it.
- Never use `CurrentModPath`: it breaks on Steam and Paradox installs.
- At hh:00 `NewMinute` fires before `NewHour` sets `UIColony.hour`: read the time from the handler's arguments, not `GetTimeOfDay()`.
- `table.is_subset` compares keys, never values: compare two maps with `table.equal_values`.
- The game's `/` on two integers gives a truncated integer (`7 / 2` is 3), and `SetSIModulation` and `SetOpacity` ignore a float, 75.0 included, without an error: keep what reaches them an integer.
- A mod option slider's gamepad entry applies no range or step and cuts the text at its first period, so `8e1` arrives as the float 80.0: clamp and floor the number the mod reads.
- The sandbox (`ModEnvBlacklist`, `CommonLua/Modding/Mod.lua`) has no `io`, `load`, `dofile`, sockets or async file I/O; the bridge runs in it too. It reads a file the shell drops in `%AppData%` at `AppData/...`; `UIL.MeasureImage` caches a hit, so it cannot tell a file was deleted. A mod assigning a game global (`X = f`, nil included) replaces the game's own, unless `ModEnvBlacklist` (whose names also read as nil) or `ModEnvWriteBlacklist` names it. A case fakes a missing global by setting it to nil and back, a class method with `SmrPlay.Without`, on each class holding a copy of it, another class field by `rawset` to nil, then a metatable whose `__index` raises on it. A global the bridge sets, even with `rawset(_G, ...)`, stays in the bridge's own env, out of a mod's `rawget(_G, ...)`: a scratch target a mod's code must reach goes on a class field, removed after. A `rawset(_G, ...)` over a game global's name replaces it for the bridge alone, so a fault injected that way never reaches the game or a mod: assign it plainly (`X = f`). The game's `#nil` is 0, not an error. `assert` is only a statement, and a failing one only logs and runs on: raise with `error(...)`, which also makes `sm.ts` exit 1. `local x = assert(...)` fails to compile ("unexpected symbol"), so check with `if not x then`.
- Indent with 2 spaces, lines within 100 columns (`.editorconfig`): StyLua lays out the Lua code, comments and the other languages are wrapped by hand. A `T` call's string stays whole on one line: `tools/strings.ts` reads it.

## The shared library

`lib/Lib*.lua` is the machinery every mod starts from.

- Edit `lib/`, never a copy: `mise fix` copies it into each mod's `mod/Code/`, listed first in its `metadata.lua` and `items.lua`, and the copies are committed so each mod ships standalone. The `Lib` prefix in `mod/Code/` is the library's: never name a mod's own file with it.
- It holds what any mod needs and nothing of one mod: no `T` string (a string id would be one mod's in every other's), no mod's concept.
- It creates the mod's one global, its namespace, the table named `CurrentModId` (`WhenBuilt`); every other file reads it (`local M = WhenBuilt`) and defines no other global. A global created outside startup asserts, so a new mod's first load is a restart.
- It gives the namespace: `Log` (lines start with the mod's title and a colon), `Guard` and `Guarded`, the health records (`disabled`, `hook_problems`, `failures`), `Banner` (the load banner, logging `disabled`), `Hook` and `AddMethod`, and `After`, a wrap for `Hook` that runs the hook once the game's method returns.
- `Hook` and `AddMethod` write each key on a game class as the mod's id plus the name given, and return it, so two mods' copies never share one. That key is what a released mod leaves on the class: keep a released name.
- `Hook` wraps a class method once and survives both load orders: at startup mods run before classes are built (the built class is a new table; combined methods like `Init` are its own), a reload after. The wrapper calls the `hook` it is given, which reaches the hook through the class global. A wrapper a reload adds, or a renamed hook, reaches subclasses only after a restart. The game's `ReloadLua` puts back each game global a mod wrapped: put the wrapper on again whenever the global is not the stored one.
- A save keeps a game-time thread's whole stack, a wrapper's frame included, and restores it on load, with or without the mod. A wrap of a method that can yield (`Sleep`, a train's `Step`) holds no C function across the original's call, which the save turns into one returning nothing; `After` does so, a hand-written wrap must too; a wrap reached only under `procall` (a `Msg` handler, a `Guard`'s first call) cannot yield and needs none of this. The hook a wrapper calls may be gone after such a load: `Hook`'s `hook` then does nothing.
- `AddMethod` leaves a method the game or another mod already defines, as a hook problem: name an added method so no other mod would.
- A missing hook target is a hook problem, in `disabled` and the banner, never an error.
