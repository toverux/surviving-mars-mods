---
name: smr-save-safety
description: Run a mod's two save-safety loads in the game: a save from the previous release loaded in the new code, and a save written with the mod loaded without it. Use before calling done a change to what a mod writes into a save.
argument-hint: <mod>
---

# Save-safety loads

`<mod>` is the mod's folder under `mods/`, given as the argument; with none, stop and ask which, listing `bun tools/mods.ts`.
Its id is the second column of `bun tools/mods.ts <mod>`.
Read the "Save safety" section of `mods/<mod>/AGENTS.md` first: it gives the mod's **stage** (placing what the mod writes into a save), its **check** (what proves a loaded save kept it) and its **without the mod** condition (what a save shows once the mod is gone); a mod with no such section writes nothing to test.

Both loads restart the game, so they take the game every session on this repo shares: with another session at work, ask the user first (`docs/agents/game.md`).
Keep the scratch scripts in `/tmp`; placement traps are in [`docs/solutions/test-placements-from-the-bridge.md`](../../../docs/solutions/test-placements-from-the-bridge.md).

## 1. The previous release's save

1. `git worktree add /tmp/<dir> <previous release tag>` (`<mod>/v*`, or `v*` for When Built's releases before the move to `mods/`), and point the mod's link at its payload: `tools/game.sh link <mod> /tmp/<dir>/<payload>`, the payload being `mod/` in a release made before the move to `mods/`, `mods/<mod>/mod/` after.
2. `game.sh stop`, `start`, `wait`, `fixture`; confirm `ModsLoaded` holds the release's code, then run the stage as the tag's files define it, and `game.sh save <name>`.
3. Point the link back at the repo's payload (`tools/game.sh link`), restart, `game.sh load` the save.
4. Load the play harness (`bun tools/sm.ts -f dev/play.lua`), call `SmrPlay.Begin("pause")`, then run the check. Done when it passes and `game.sh errors` is empty.

## 2. A save loaded without the mod

1. `game.sh fixture`, run the current stage, `game.sh save <name>`.
2. Disable the mod from the bridge: `d = g_ModManager:GetAllModData("<ModId>")[1]`, `g_ModManager.active_playset:SetModEnabled(d, false)`, then `g_ModManager:AsyncApplyPlayset()` in a real-time thread. It waits on the game's restart question, a `ModManagerPromptQuestion` on `terminal.desktop`: `Close("cancel")` it. The playset persists once that call returns: wait for it, then restart.
3. `game.sh load` the save: the bridge skips the missing-mod question, and the log names the mod after `Load anyway`.
4. Done when the mod's **without the mod** condition holds and `game.sh errors` is empty.

## 3. Restore

Enable the mod the same way, restart, `git worktree remove --force /tmp/<dir>`, and record both outcomes where the work is tracked.
