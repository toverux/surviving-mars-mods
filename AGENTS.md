<!-- Version: 1.2.0 -->

# AGENTS.md

## Project overview

Surviving Mars: Relaunched mods (repo `toverux/surviving-mars-mods`, checked out as `surviving-mars-mods`), one folder each under `mods/`, sharing the tooling, the dev bridge and a runtime library at the root.
This file holds what is true for any mod.

Mods: `when-built` (When Built, id `WhenBuilt`), `train-lights` (Train Lights, id `TrainLights`: in development), `stub` (Stub, id `SmrStub`: never uploaded, the template a new mod copies).

Before working on a mod, read its `mods/<mod>/AGENTS.md`: its own rules, which this file leaves out.

The shared pieces (`lib/`, `tools/`, `dev/`, `art/`, the `smr-` skills) exist to serve the mods: when a mod needs one to do more or to work differently, change it at the root for every mod rather than working around it in the mod, keeping every other mod's smoke and checks green.
Before hooking a game method, copying or pinning a game rule, or writing a smoke case or art script, check whether another mod under `mods/` already does the same, and read how it does it: reuse what fits, and move what two mods need to the root.

Read first, before:

- driving the game (`game.sh`, `sm.ts`, smoke, saves, screenshots): `docs/agents/game.md`.
- writing a mod's Lua or `lib/`: `docs/agents/code.md`.
- adding or rewording text a mod shows: `docs/agents/strings.md`.
- writing an art script: `art/AGENTS.md`, then the mod's own.

## Standing goals

Bars every change is held to, in a review as much as in the work:

- **Exemplary UI/UX**: what a mod adds to the game's interface reads as the game's own: it looks, hints and behaves as the game's controls beside it do, gamepad included, and nothing is for the player to learn. A change is verified by driving the running game and looking at `game.sh shot`.
- **Exemplary robustness**: game updates and other mods change what a mod relies on. A break disables only the feature it hits, with one log line, a hook falls back to the game's own result, and the rest keeps working.
- **Exemplary code shape**: the code reads as if built for each change from the start. What is in the way is rewritten or removed, never wrapped; a compatibility path stays only where a released save obliges it.
- **Pinned assumptions**: a game behaviour a mod relies on, which an update could change with no error, gets a check that fails when it does and says what to change, as When Built's `checks/buttons.ts` does for button actions.

## Repository structure

[mise-en-place](https://mise.jdx.dev) holds the tools and tasks; the mods are Lua 5.3 in the game's mod sandbox (StyLua), the tools bun, the art scripts Python 3.

- `mods/<mod>/`: one mod, its folder name the `<mod>` every tool takes.
  - `manifest.json`: its string-id block (`stringBlock`, nine digits under the repo's `594802`).
  - `mod/`: its payload, linked as `Mods/<ModId>` and uploaded; its `metadata.lua` gives the id and title the tools read, and lists its code files in load order.
  - `smoke/`: its in-game test, `sequence.sh` the steps `game.sh smoke` runs, `wide.sh` those its `--wide` adds. `checks/*.ts`: its own `mise check` checks. `bench/`: its benchmark, `testmap/`: its test map's scenes, where it has them (`docs/agents/game.md`).
  - `art/`: the scripts behind every image in `mod/Images/`. `store/`: the store page texts; edit them, not their copy in `mod/metadata.lua`, and carry each description edit to `README.md`, the same text in Markdown.
  - `README.md`; `.claude/skills/`: its own skills; `AGENTS.md`: what the mod is, then its Glossary, Structure, Commits, Code, Save safety, Benchmark, Test map, Decisions and After a game update (the steps `/smr-game-update` runs for it) sections, each only where the mod has some; `docs/`: what one of those sections points at.
- `dev/`: the bridge (`DevBridge/`, mod `SmrDevBridge`, never published), the fixture, the test map builder (`testmap/`), the play harness and the release driver (`docs/agents/game.md`); `checks/`: the `mise check` pins of game rules the bridge and harness copy.
- `lib/`: the shared library's source, which every mod ships a copy of (`docs/agents/code.md`).
- `tools/`: the shared tools, each taking a `<mod>` (`mods.ts` reads a mod's facts), `game-source.ts`, the game's Lua source a mod's `checks/` pin rules against, and `mod-options.ts`, the game's mod option rules every mod with options pins. `art/`: the game-pack scripts every mod's art reads from, and the capture tools its store images start from.
- `docs/adr/`, `docs/solutions/`: decisions and learnings, a record about one mod naming its folder in its `area`; search them before diagnosing or re-deciding. `docs/agents/`: the docs this file points at, and `cantrips-loop.md`, where the cantrips skills keep specs and tickets.

Outside the repo:

- Game: `~/.local/share/Steam/steamapps/common/Project Spark/` (appid 3215050, Proton). Its Lua source, the API reference: `<game>/ModTools/Src/`; modding docs: `<game>/ModTools/Docs/*.md.html`.
- `~/Documents/Dev/smr-source`: the game's Lua, one commit per game version: diff two to see what an update changed.
- `%AppData%`: `~/.local/share/Steam/steamapps/compatdata/3215050/pfx/drive_c/users/steamuser/AppData/Roaming/Surviving Mars Relaunched/`: `Mods/` (this repo's mods symlinked), `logs/`.

## Commands

- `mise check [mod]`: every read-only check, no game; `mise fix [mod]` formats the Lua and copies the store texts and the library. With no mod, each acts on every mod; `mise tasks` lists what they run.
- `bun tools/sm.ts` and `tools/game.sh` drive the game: `docs/agents/game.md`.
- `mise images:optimize`: every mod's PNGs, after an art script rewrites an image.
- `mise build [mod]`: a mod's generated payload, `mods/<mod>/art/payload.py` built from the game's packs into `mod/` and kept out of git; a no-op while current, and `mise check` fails until it is. Smoke checks it, `verify` builds it.

Run `mise fix` and `game.sh smoke` after a change, `game.sh verify` before a commit; a change the game never loads (art, store texts, docs) needs `mise fix` and `mise check` only.
A commit message is a Conventional Commit, scoped `<mod>/<area>` inside one mod, the areas listed in its `AGENTS.md`, and `<mod>` alone across several of its areas or outside them (its README). A shared thing takes a root scope: `tools`, `bridge`, `play`, `testmap` (the builder), `smoke` (the harness), `lib`, `art` (the game-pack scripts and capture tools), `agents` (the root agent files and docs, skills, loop config). A commit spanning mods, or a mod and the root, is scopeless; so is a root README, ADR or solution change, a `docs:`.
A release (upload to the stores): `/smr-release <mod>`, which only the user can run.

## Save safety

What a mod writes into a save stays harmless without the mod and readable by every later release.

- Without the mod, a save loads after the game's missing-mod warning.
- A key a mod writes keeps its name and value shape across releases; a release reads every shape an earlier one wrote.
- A change to what a mod writes is done when the game has shown a save written with the mod loading without it, and one from the previous release loading in the new code: `/smr-save-safety <mod>`, with the stage and check its `AGENTS.md` gives in its Save safety section.

## Boundaries

Never commit secrets, or edit a generated file by hand (a mod's `mod/Localization/*.csv` outside its Translation column).

Ask first before:

- Uploading a mod (Steam Workshop, Paradox Mods): every player sees the page.
- Changing the name or value shape of a key a released mod writes into a save.
