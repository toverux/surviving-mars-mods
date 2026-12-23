---
name: smr-game-update
description: Bring every mod in line with a new game version, from the game's source diff to the vanilla logic a mod can stop copying.
disable-model-invocation: true
---

# After a game update

The mods hook into the game's code and copy some of its rules; a patch can move either with no error until a player reaches it.
Go through every step, in order, and report each item as unchanged, updated, or broken with what broke.

## 1. The game's source, mirrored

With the tree of `~/Documents/Dev/smr-source` clean (a refresh stages and commits everything; its `AGENTS.md` says how it works):

```
python3 ~/Documents/Dev/smr-source/refresh.py
```

It commits the installed version where the mirror lacks it.
A line `ModTools/Src misses or differs from the packs` means the source the repo's checks read (each mod's `checks/`, `tools/strings.ts`) lags the code the game runs: report it to the user before going on, since every check below would read stale code.

The update's diff is the one between the last two version commits (`git log --oneline` in the mirror); `git diff <previous> <new> --stat` lists its files.

## 2. The shared tooling

Run `mise check` and keep its failures: each is a rule the update changed, naming the code to look at. Settle those of `dev/checks/` here and a mod's in step 4, setting a pin's hash only once its copy follows the change.

Account for every changed file of `src/`: either nothing of it reaches the repo, or each change that does is checked against the code it reaches.
A file reaches the shared tooling when `dev/` or `tools/` names a class, method, field, preset or text id it defines or changes: fix what breaks in this run.
Files reaching a mod are its own steps' (step 4).

## 3. Around the mods

- **Revision.** Set `lua_revision` and `saved_with_revision` in every `mods/<mod>/mod/metadata.lua` and in `dev/DevBridge/metadata.lua` to the new `LuaRevision` (`src/Lua/Config/_LuaRevision.lua` in the mirror).
- **Frame cap.** `dxvk.conf` still sits beside `Mars.exe`, holding `dxgi.maxFrameRate = 15`; write it again when the update removed it.
- **Game art.** `art/unpack.sh`: the game's fonts and UI icons the mods' art scripts read.

## 4. Each mod's steps

For each mod of `bun tools/mods.ts`, in that order: read `mods/<mod>/AGENTS.md` and run its "After a game update" steps against the diff, reporting each item.
A mod whose `AGENTS.md` has no such section has none to run.

## 5. The checks

```
tools/game.sh verify --wide
```

Done when it passes after every fix of steps 2 to 4.
