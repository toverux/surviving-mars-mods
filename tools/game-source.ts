// The game's Lua source as the installed game ships it (<game>/ModTools/Src), read once on import:
// what a mod's checks/ pin a game rule against. A path is relative to that folder, as in
// 'Lua/Buildings/Station.lua'. Every text comes with LF line endings, where the game mixes in CRLF.
//
//   import { body, file, isKind, params } from '../../../tools/game-source.ts';

import { createHash } from 'node:crypto';
import { readdirSync, readFileSync } from 'node:fs';
import { join } from 'node:path';

export const SOURCE = join(
  process.env.HOME!,
  '.local/share/Steam/steamapps/common/Project Spark/ModTools/Src',
);

const read = (path: string) => readFileSync(join(SOURCE, path), 'utf8').replaceAll('\r', '');

/** Every Lua file of the game's code folders, by path. */
export const files = new Map<string, string>();

for (const dir of ['Lua', 'DLC', 'CommonLua']) {
  for (const name of readdirSync(join(SOURCE, dir), { recursive: true, encoding: 'utf8' })) {
    if (name.endsWith('.lua')) {
      files.set(join(dir, name), read(join(dir, name)));
    }
  }
}

/**
 * A file's text, empty when the game no longer has it, so a pin on it fails. A file outside the
 * code folders (a preset in Data/) is read from disk, and stays out of `files`.
 */
export function file(path: string): string {
  const text = files.get(path);
  if (text !== undefined) {
    return text;
  }

  try {
    return read(path);
  } catch {
    return '';
  }
}

/** The text of `function name(...)` in a file, up to its closing `end` at a line start. */
export function body(path: string, name: string): string {
  const text = file(path);
  const start = text.indexOf(`function ${name}(`);

  return start < 0 ? '' : text.slice(start, text.indexOf('\nend', start));
}

/** A short hash pinning texts a mod or the bridge follows whole. */
export const digest = (...texts: string[]) =>
  createHash('sha256').update(texts.join('\n')).digest('hex').slice(0, 16);

/** The game's panel classes (XDefs), each a generated file of its own: its path, by class. */
export const xdefs = new Map<string, string>();

for (const path of files.keys()) {
  const name = path.match(/^(?:Lua|DLC\/[^/]+\/Code)\/XDef\/(\w+)\.generated\.lua$/)?.[1];

  if (!name) {
    continue;
  }

  // A second file would hide the first from every check.
  if (xdefs.has(name)) {
    throw new Error(
      `two files define the panel class ${name}, ${xdefs.get(name)} and ${path}: xdefs ` +
        '(tools/game-source.ts) keeps one file per class, so give it both',
    );
  }

  xdefs.set(name, path);
}

// Each class's parents, from every `DefineClass.name = { __parents = { ... } }` of the game.
const parents = new Map<string, string[]>();

for (const text of files.values()) {
  for (const match of text.matchAll(/DefineClass\.(\w+)\s*=\s*\{\s*__parents\s*=\s*\{([^}]*)\}/g)) {
    parents.set(match[1]!, [...match[2]!.matchAll(/"(\w+)"/g)].map(m => m[1]!));
  }
}

/** Whether the game's class name is base or built from it. */
export function isKind(name: string, base: string): boolean {
  return name === base || (parents.get(name) ?? []).some(parent => isKind(parent, base));
}

const definitions = new Map<string, string[][]>();

for (const text of files.values()) {
  for (const match of text.matchAll(/function\s+\w+[:.](\w+)\s*\(([^)]*)\)/g)) {
    const list = definitions.get(match[1]!) ?? [];
    list.push(match[2]!.split(',').map(param => param.trim()));
    definitions.set(match[1]!, list);
  }
}

/** The parameter lists of every `function Class:name(...)` the game defines, or undefined. */
export const params = (name: string) => definitions.get(name);
