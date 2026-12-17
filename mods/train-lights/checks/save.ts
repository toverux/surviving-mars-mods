#!/usr/bin/env bun
// Tripwire for game updates: the game's save code the save bracket rests on (AGENTS.md, Save
// safety), read in the game's source (ModTools/Src). Whether the bracket runs inside a real save is
// smoke's (smoke/save.lua).
// Prints PASS, or FAIL with what to change. Exit 1 on FAIL. Needs no running game.

import { body, file, files } from '../../../tools/game-source.ts';

const SAVEGAME = 'CommonLua/Savegame.lua';
const MOD = 'CommonLua/Modding/Mod.lua';
const PERSIST = 'CommonLua/Core/persist.lua';

/** The entries of a `name = { ... }` table in a file, up to its first closing brace. */
function table(path: string, name: string): string {
  const text = file(path);
  const start = text.indexOf(`\n${name} = {`);

  return start < 0 ? '' : text.slice(start, text.indexOf('\n}', start));
}

/** Lua text without its comments. */
const code = (text: string) => text.replace(/--\[(=*)\[[\s\S]*?\]\1\]/g, '').replace(/--.*$/gm, '');

/** The number of matches of a pattern in the game's code. */
const count = (pattern: RegExp) =>
  [...files.values()]
    .map(text => code(text).match(pattern)?.length ?? 0)
    .reduce((sum, n) => sum + n, 0);

const blacklist = table(MOD, 'ModEnvBlacklist');
const writeBlacklist = table(MOD, 'ModEnvWriteBlacklist');

const pins: [boolean, string][] = [
  [
    count(/(?<!function |[.:\w])EngineSaveGame\(/g) === 1
      && /\bEngineSaveGame\(/.test(body(SAVEGAME, 'PersistGame')),
    'EngineSaveGame is no longer called from PersistGame alone: a save path skipping PersistGame '
      + 'writes the lit entities; bracket that path too (mod/Code/Save.lua)',
  ],
  [
    count(/(?<!function )\bPersistGame\b(?!\s*\()/g) === 0,
    'the game now uses PersistGame other than by calling it, which may call the game\'s own past '
      + 'the wrapper: bracket that caller too (mod/Code/Save.lua)',
  ],
  [
    /for obj in pairs\(ObjsToDeleteOnLoadGame\) do\s+DoneObject\(obj\)/
      .test(body(PERSIST, 'OnMsg.PersistPostLoad'))
      && /ObjsToDeleteOnLoadGame\[obj\] = true/.test(body(PERSIST, 'DeleteOnLoadGame')),
    'the game no longer deletes DeleteOnLoadGame objects on load: saves keep the lit copies and the '
      + 'lights, which load without the mod as grey cubes; delete them another way (mod/Code/Save.lua)',
  ],
  [
    blacklist !== '' && writeBlacklist !== ''
      && !/\bPersistGame\b/.test(blacklist) && !/\bPersistGame\b/.test(writeBlacklist),
    'mods can no longer replace the PersistGame global: the bracket is off and the trains keep '
      + 'their stock entities; find another way to keep lit entities out of a save',
  ],
];

const failures = pins.filter(([holds]) => !holds).map(([, message]) => message);

console.log(failures.length === 0 ? 'PASS save' : `FAIL save\n${failures.join('\n')}`);
process.exitCode = failures.length === 0 ? 0 : 1;
