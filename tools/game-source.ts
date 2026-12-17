// The game's Lua source as the installed game ships it (<game>/ModTools/Src), read once on import:
// what a mod's checks/ pin a game rule against. A path is relative to that folder, as in
// 'Lua/Buildings/Station.lua'.
//
//   import { body, file, params } from '../../../tools/game-source.ts';

import { readdirSync, readFileSync } from 'node:fs';
import { join } from 'node:path';

export const SOURCE = join(
  process.env.HOME!,
  '.local/share/Steam/steamapps/common/Project Spark/ModTools/Src',
);

/** Every Lua file of the game's code folders, by path. */
export const files = new Map<string, string>();

for (const dir of ['Lua', 'DLC', 'CommonLua']) {
  for (const name of readdirSync(join(SOURCE, dir), { recursive: true, encoding: 'utf8' })) {
    if (name.endsWith('.lua')) {
      files.set(join(dir, name), readFileSync(join(SOURCE, dir, name), 'utf8'));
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
    return readFileSync(join(SOURCE, path), 'utf8');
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
