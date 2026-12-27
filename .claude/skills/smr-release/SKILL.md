---
name: smr-release
description: Release a new version of a mod: check it, write its change note, upload it to Paradox Mods and Steam Workshop through the game, commit, tag, and publish the GitHub release.
argument-hint: <mod>
disable-model-invocation: true
---

# Release a version of a mod

`<mod>` is the mod's folder under `mods/`, given as the argument; with none, stop and ask which, listing `bun tools/mods.ts`.
Its id and title are the second and third columns of `bun tools/mods.ts <mod>`.

Invoking this skill is the go-ahead to upload that `AGENTS.md` (Boundaries) asks for.
The uploads run through the game's Mod Editor, driven from the bridge by [`dev/release.lua`](../../../dev/release.lua); its header says what it adjusts in memory and why.

## 1. Preflight

```
git switch main && git pull --rebase
git status -s
git describe --tags --abbrev=0 --match '<mod>/v*'
git log --oneline <last tag>..HEAD -- mods/<mod>/
```

When Built's releases before the move to `mods/` are tagged `v<version>`: until it has a `when-built/v*` tag, its last tag is the newest `v*` one.
The release goes out from `main`, on a clean tree, at the pushed tip.
Stop and ask the user where the tree is dirty or the branch has diverged.

## 2. Verify

```
tools/game.sh verify <mod> --wide
```

It must pass whole.
Where the mod has a `mods/<mod>/smoke/mods.txt`, it must also pass beside those mods: the run its `docs/compatibility.md` gives, "The run beside them", to the bar set there.
A language table `mise check` finds stale or untranslated goes to `/smr-translate <mod>`, which only the user can run: ask for it, and resume here once it is done.

## 3. Choose the version

The game shows `<major>.<minor>-<revision>` (`version_major`, `version_minor`, `version` in `mods/<mod>/mod/metadata.lua`).
Every release adds 1 to `'version'` by hand; a new capability the player can see also adds 1 to `version_minor`.
The file's version is the one the stores, the commit and the tag carry: the Mod Editor bumps it only in memory, after Paradox has read it.

## 4. Write the change note

`'last_changes'` in `mods/<mod>/mod/metadata.lua` is the note both stores show, replaced whole each release.
Read the full commit messages (`git log <last tag>..HEAD -- mods/<mod>/`) and rule on every commit: it earns a line, or the player cannot see it.
One line per visible change, in the player's words, by the rules of `hof-release`'s changelog step (`~/Documents/Dev/HallOfFame/.agents/skills/hof-release/SKILL.md`, step 5); plain text, lines joined by `\n`.
With more than one change, the note is a bullet list, each line starting with `- `; a single change is a plain line.

## 5. Gate: the user reviews

Show the version and the note, then stop and wait.
Re-read `mods/<mod>/mod/metadata.lua` when the user hands back: their text is what ships.

## 6. Upload

The stores get `mods/<mod>/mod/` as it is on disk: `mise check:payload <mod>` stops here on a generated payload missing or stale since step 2.

```
mise check:payload <mod>
cp mods/<mod>/mod/metadata.lua mods/<mod>/mod/items.lua /tmp/
tools/game.sh restart && tools/game.sh wait
bun tools/sm.ts -f dev/release.lua
bun tools/sm.ts 'return SmrRelease.open("<id>")'
timeout 180 bash -c 'until bun tools/sm.ts "return SmrRelease.editor and [[open]]" | grep open; do sleep 5; done' &&
  bun tools/sm.ts 'return SmrRelease.upload("paradox")'
```

The Mod Editor takes up to a minute to open. Exit 124 means it never did, and nothing was sent: read `tools/game.sh log` before trying again. An upload whose answer got lost may have started: read the signals below before sending another.

The driver answers each upload's confirmation itself; the game logs a failure only, so each store's success is read from its own signal below.
Paradox has succeeded when `SmrRelease.state()`'s `pdx_version` went up; `tools/game.sh log 'was not uploaded'` shows a failure, its reason only in the editor's dialog.

Paradox's upload then saved the mod, rewriting `mods/<mod>/mod/metadata.lua` and `mods/<mod>/mod/items.lua` from memory, Paradox's adjustments included.
Steam packs the files from disk: restore both from `/tmp/` and copy `state()`'s `pdx_version` into `mods/<mod>/mod/metadata.lua`, so `git diff mods/<mod>/mod/` shows only the version, the note and `pdx_version`.
Then Steam, last, so no later upload clears the screenshots it is still sending.
It sends copies of the screenshots named for the version (`dev/release.lua` says why), which `upload` names until they exist:

```
v=$(grep -oP "^\t'version', \K\d+" mods/<mod>/mod/metadata.lua)
up="$HOME/.local/share/Steam/steamapps/compatdata/3215050/pfx/drive_c/users/steamuser/AppData/Roaming/Surviving Mars Relaunched/<id>Upload"
rm -rf "$up" && mkdir -p "$up"
for f in mods/<mod>/mod/Images/screenshot-*.jpg; do cp "$f" "$up/$(basename "$f" .jpg)-$v.jpg"; done
bun tools/sm.ts 'return SmrRelease.upload("steam")'
```

Steam has succeeded when the item's `time_updated` moved (`ISteamRemoteStorage/GetPublishedFileDetails` for the `steam_id` in `mods/<mod>/mod/metadata.lua`).
Keep the game running until every image on the item's Workshop page answers 200: Steam takes them from the game while it runs.
Then `tools/game.sh stop` and `mise check`.

## 7. Commit, tag, and publish the GitHub release

With `<version>` as the file's (e.g. `1.01-012`):

```
git add mods/<mod>/mod/metadata.lua
git commit -m "chore(<mod>/store): release version <version>"
git push
gh release create "<mod>/v<version>" --title "<title> <version>" --target "$(git rev-parse HEAD)" --notes "<the change note>"
git fetch --tags
```

Report the GitHub release URL, the Workshop page (`https://steamcommunity.com/sharedfiles/filedetails/?id=<steam_id>`) and the Paradox page (`https://mods.paradoxplaza.com/mods/<pdx_id>/Any`).

## 8. Draft the Steam comment

End that report with a comment for the user to post on the Workshop page, in a code block, plain text, and put it on their clipboard with `wl-copy`, again after each rewording.
It is the note told by its author to players, simpler and shorter: open on the version (`Version 1.05 is out.`), give the one to three changes that matter most in plain, casual sentences, with a concrete example where it helps, and fold the rest into a closing line.
State what changed and stop there: a dev's update to people who already have the mod, with no pitch, no question to the reader and no benefit spelled out.
A big release lists its main changes as short `- ` bullets, `<building>: <what you can set>`, and ends by sending readers to the change notes for the rest.

The voice, from When Built 1.05:

```
Version 1.05 is out.

The construction sites will reflect their settings on the model itself: the height of a triboelectric scrubber's ball, an opened stirling generator, a split pipe valve, etc.

I also made a compatibility sweep with pretty much every mod that adds buildings. Overall the mod behaved without issues. A few fixes still for Nurseries Limit Births, Relaunched Fix Pack: Opt-In Modules (Elevator Depot) and WW Outpost Barrack.
```
