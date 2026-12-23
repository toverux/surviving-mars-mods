#!/usr/bin/env bun
// The shared library's copies. Its source, lib/Lib*.lua, is copied unchanged into each mod's
// mod/Code/ (the game loads no code from a subfolder), each copy listed at the head of the mod's
// code lists, mod/metadata.lua's code (what the game loads, in order) and mod/items.lua's
// ModItemCode entries (what the Mod Editor rebuilds it from on save), so it loads before the mod's
// own files. [mod] is a folder name under mods/, every mod when none.
//
//   bun tools/lib.ts [mod]           writes the copies and their code list entries.
//   bun tools/lib.ts --check [mod]   fails on a copy differing from the source, a Lib*.lua with
//                                    no source, a code list not opening with the copies, or two
//                                    code lists naming different files.
//
// Prints what it did or found; exit 1 on a failure.

import { existsSync, readdirSync, readFileSync, writeFileSync } from 'node:fs';
import { join } from 'node:path';

import { type Mod, shown, some } from './mods.ts';

const SOURCE = join(import.meta.dir, '..', 'lib');

export const isLib = (name: string) => /^Lib.*\.lua$/.test(name);

const NAMES = readdirSync(SOURCE).filter(isLib).sort();

const code = (mod: Mod) => join(mod.payload, 'Code');

// A mod's Lib*.lua with no source in lib/: a removed library file, or a mod file in its prefix.
const strays = (mod: Mod) =>
  readdirSync(code(mod)).filter(name => isLib(name) && !NAMES.includes(name));

const metadataEntry = (name: string) => `\t\t"Code/${name}",\n`;

const itemsEntry = (name: string) =>
  `\tPlaceObj('ModItemCode', { 'name', "${name.slice(0, -'.lua'.length)}", 'CodeFileName', "Code/${name}" }),\n`;

// The code lists, each with the library's entries removed and the place they go.
const LISTS = [
  {
    file: 'metadata.lua',
    head: /^\t'code', \{\n/m,
    entry: metadataEntry,
    own: /^\t\t"Code\/Lib[^"]*\.lua",\n/gm,
  },
  {
    file: 'items.lua',
    head: /^return \{\n/m,
    entry: itemsEntry,
    own: /^\tPlaceObj\('ModItemCode', \{ 'name', "[^"]*", 'CodeFileName', "Code\/Lib[^"]*\.lua" \}\),\n/gm,
  },
];

function expected(list: (typeof LISTS)[number], content: string): string | undefined {
  const stripped = content.replace(list.own, '');
  const head = stripped.match(list.head);
  if (!head) {
    return;
  }

  const at = head.index! + head[0].length;

  return stripped.slice(0, at) + NAMES.map(list.entry).join('') + stripped.slice(at);
}

function sync(mod: Mod): void {
  for (const name of NAMES) {
    writeFileSync(join(code(mod), name), readFileSync(join(SOURCE, name)));
  }

  for (const list of LISTS) {
    const file = join(mod.payload, list.file);
    const content = expected(list, readFileSync(file, 'utf8'));
    if (content === undefined) {
      console.error(`${shown(file)}: no code list found`);
      process.exitCode = 1;
      continue;
    }

    writeFileSync(file, content);
  }

  console.log(`copied ${NAMES.join(', ')} into ${shown(code(mod))}, listed first`);
}

// The files a code list names, in order.
const listed = (mod: Mod, file: string) =>
  [...readFileSync(join(mod.payload, file), 'utf8').matchAll(/"(Code\/[^"]+\.lua)"/g)].map(
    ([, name]) => name,
  );

function check(mod: Mod): void {
  const problems: string[] = [];

  for (const name of NAMES) {
    const copy = join(code(mod), name);

    if (!existsSync(copy)) {
      problems.push(`${shown(copy)} is missing: run \`mise fix\``);
    } else if (!readFileSync(copy).equals(readFileSync(join(SOURCE, name)))) {
      problems.push(`${shown(copy)} differs from lib/${name}: run \`mise fix\``);
    }
  }

  for (const name of strays(mod)) {
    problems.push(
      `${shown(join(code(mod), name))} has no source in lib/, whose prefix is the library's: ` +
        'rename or delete it',
    );
  }

  for (const list of LISTS) {
    const file = join(mod.payload, list.file);
    const content = readFileSync(file, 'utf8');

    if (expected(list, content) !== content) {
      problems.push(`${shown(file)} does not list the library first: run \`mise fix\``);
    }
  }

  const [loaded, items] = LISTS.map(list => listed(mod, list.file).join(', '));

  if (loaded !== items) {
    problems.push(
      `${shown(mod.payload)}: metadata.lua and items.lua, which the Mod Editor writes the first ` +
        `from, list different code\n  metadata.lua: ${loaded}\n  items.lua: ${items}`,
    );
  }

  console.log(
    problems.length === 0 ? `PASS lib ${mod.folder}`
      : `FAIL lib ${mod.folder}\n${problems.join('\n')}`,
  );

  if (problems.length > 0) {
    process.exitCode = 1;
  }
}

if (import.meta.main) {
  if (process.argv[2] === '--check') {
    some(process.argv[3]).forEach(check);
  } else {
    some(process.argv[2]).forEach(sync);
  }
}
