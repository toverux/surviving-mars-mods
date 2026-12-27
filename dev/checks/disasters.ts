#!/usr/bin/env bun
// Tripwire for game updates: pins each line of the game that reads the NoDisasters rule, and what
// ApplyDisasterRule (dev/play.lua) restarts to follow it: the schedulers, by name, and the dust
// devil markers' threads. It leaves out the toxic rain, which only a partly terraformed colony has,
// the dust storm's savegame fixup and the new game menu.
// Prints PASS, or FAIL with what to change. Exit 1 on FAIL. Needs no running game.

import { readFileSync } from 'node:fs';
import { join } from 'node:path';

import { body, digest, files } from '../../tools/game-source.ts';

const HASH = '71249f0e50293f0c';

const play = readFileSync(join(import.meta.dir, '../play.lua'), 'utf8');
const table = /\nlocal DISASTERS = \{\n(.*?)\n\}/s.exec(play)?.[1] ?? '';
const names = [
  ...[...table.matchAll(/^ {2}(\w+) = /gm)].map(match => match[1]!),
  ...[...play.matchAll(/ObjRepeatRestart\(\w+, "(\w+)"\)/g)].map(match => match[1]!),
];
const globals = [...table.matchAll(/"(\w+)"/g)].map(match => match[1]!);

const source = [...files.values()].join('\n');
const gone = [
  ...names.filter(name => !source.includes(`MapGameTimeRepeat("${name}"`)),
  ...globals.filter(name => !source.includes(`GameVar("${name}"`)),
];
const readers = [...files]
  .flatMap(([path, text]) =>
    text.split('\n').filter(line => line.includes('IsGameRuleActive("NoDisasters")'))
      .map(line => `${path}: ${line.trim()}`))
  .sort();
const hash = digest(
  ...readers,
  ...[
    'OnMsg.DisasterSettingsApplied',
    'RestartDustDevilMarkerThread',
    'CreateDustDevilMarkerThread',
  ].map(name => body('Lua/DustDevils.lua', name)),
);
const ok = names.length > 1 && !gone.length && hash === HASH;

console.log(
  ok
    ? 'PASS disasters'
    : `FAIL disasters\n${gone.length ? `no longer in the game: ${gone.join(', ')}\n` : ''}`
      + `the game's readers of the NoDisasters rule:\n${readers.join('\n')}\n`
      + 'one of them, or what starts the dust devil markers (Lua/DustDevils.lua), changed: '
      + 'bring DISASTERS and ApplyDisasterRule in dev/play.lua in line, then set HASH in '
      + `dev/checks/disasters.ts to ${hash}`,
);
process.exitCode = ok ? 0 : 1;
