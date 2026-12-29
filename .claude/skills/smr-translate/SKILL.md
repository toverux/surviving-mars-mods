---
name: smr-translate
description: Have the user edit a mod's new English strings, then translate them into every language table of its `mods/<mod>/mod/Localization/`.
argument-hint: <mod>
disable-model-invocation: true
---

# Translating a mod's strings

`<mod>` is the mod's folder under `mods/`, given as the argument; with none, stop and ask which, listing `bun tools/mods.ts`.
Its id is the second column of `bun tools/mods.ts <mod>`.

Every change to a `T(<block>xxx, "English")` string, `<block>` the `stringBlock` of `mods/<mod>/manifest.json`, reaches every language table of `mods/<mod>/mod/Localization/` in the same change: a string added or reworded is translated, a string removed is removed.
`bun tools/strings.ts` owns the tables' shape; the translator fills only their Translation column.

## 1. The strings owed

```
bun tools/strings.ts <mod> <Language>
```

Run it for each language already in `mods/<mod>/mod/Localization/`, or for the one being added (a name the game ships under `Local/`: `French`, `Schinese`, ...).
It adds new strings with an empty Translation, clears the translation of a string whose English changed, and drops removed ones.
Every row with an empty Translation is owed.

## 2. The user edits the English

With nothing owed and no option text new, skip this step.

Write `.scratch/strings-<mod>.txt`: every owed string once, as its id and where it shows on one line, then its English below, tags verbatim and line breaks real.
End it with the texts of the mod's options (`mod/items.lua`: names, help, choices) that are new or reworded since the mod's last release tag, under a heading saying they stay in English, as the game translates no mod option.
Link the file by its absolute path, say to edit it in place and answer "go", and **end the turn**: every later step works from the English the user settles here.

On "go", read the file against the code's texts:

- Fix a typo on the spot: spelling, grammar, punctuation, a `docs/agents/strings.md` rule of form.
- Ask about anything whose fix is the user's choice, all of it in one message, each with the fix you recommend, and wait for the answers: a tag lost or altered, a sentence that is no longer true of what the mod does or can be read two ways, a thing named otherwise than in the game or the mod's other strings, a string emptied or missing, an option's choice renamed (its label is the value players' settings store).

Then write the settled texts into the code, and into every smoke case and check that expects the old wording, and run step 1's command again for every language.
Done when each text in the code is the settled one; tell the user the typos fixed, old and new.

## 3. The game's terms

The game's strings are one table per language, `ID,Text,Translation,...`: unpack each with `python3 art/fpk.py "<game>/Local/<Language>.fpk" extract <dir> ""` into `<dir>/CurrentLanguage/Game.csv`.

- A mod string identical to a game string takes the game's id instead, `T(<game id>, "English")`: the game translates it in every language, and `strings.ts` leaves it out of the tables. Search the Text column for each new string's exact text first.
- Where a string points the player at something the game names (a building, a resource, a policy, a panel's row), the translation uses the game's term in that language, as the game writes it: find the term's row by its English Text, and read its Translation.

## 4. One translator per language

One agent per language, default model, in parallel, the briefing in the prompt.
With five owed strings or fewer per language, one agent takes every language, the briefing holding for each:

- Where each string shows, read from the mod's code: an infopanel row's name, its rollover text, a hint line (`<left_click> Toggle`), a notification, a log line; how narrow a row name is.
- The `<...>` tags, verbatim, and what each shows.
- The table's voice and terms: the agent reads the whole table first.
- The game's terms from step 3, and two sections of [`languages.md`](languages.md) pasted whole: Every language, and the language's own.
- Idiomatic prose, never word-for-word English; the `humanizer` skill over the longer strings.
- Write the owed rows only, through `bun tools/strings.ts <mod> --set <Language> <file.json>`, the file holding `{"<id>": "<translation>"}`.
- Report: the choices worth a second look.

Done when `bun tools/strings.ts --check <mod>` passes: it checks each translation's tags and typography too, and a **Banned** line added to [`languages.md`](languages.md) goes into its `typography` check.

## 5. Cross-review

Every new translation is read again by a second model and argued to agreement.
With the `codex` CLI installed (`codex --version` answers), the reviewer is Codex: [`codex-review.md`](codex-review.md) has the model probe, the commands and Codex's known turns; probe the model before dispatching.
Without it, the reviewer is a fresh agent per language, briefed as in step 4.
With five owed strings or fewer per language, one reviewer and one moderator take every language.
Otherwise, one moderator agent per language, in parallel, each with its own scratch directory.
A moderator judges each finding on the merits, applies what is right, disputes the rest with reasons, and resumes the same reviewer until no disagreement is open.

Done when each moderator reports no open disagreement and step 4's checks still pass.

## 6. See it in the game

For a new language, and wherever a translation is longer than its English in a row name or a hint line: switch the game to that language, reopen the panel showing the string, and look at `bash tools/game.sh shot <name> panel`.
Switch from the bridge with `ModItemLocTable:new({ language = L, filename = "Mod/<id>/Localization/L.csv", mod = <the mod in ModsLoaded> }):TestModItem()`: it saves the language and reloads the tables live, outlasting `sm.ts`'s reply, so poll `GetLanguage()`.
Set the game back to English after: the same call with `English`, then `ApplyLanguageOption()`. Before a restart, wait until `IsValidThread(SaveAccountStorageThread)` is false: the language is saved about 5 s after the switch. The switch also rewrites the mod's `mod/metadata.lua` (same content, keys moved), so restore it from git.

Once every step is done and `mise check <mod>` passes, delete `.scratch/strings-<mod>.txt`.
