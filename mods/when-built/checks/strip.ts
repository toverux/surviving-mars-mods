#!/usr/bin/env bun
// Tripwire for game updates: the images the mod's header copies or borrows, read in the game's
// packs by art/strip.py --check: the strip's hexes and how a hovered button's outline and face
// change, which the images of the mod's own buttons repeat, and the main header's images, which the
// When Built bar shows.
// Prints PASS, or FAIL with what to change. Exit 1 on FAIL. Needs no running game.

import { join } from 'node:path';

const script = join(import.meta.dir, '../art/strip.py');
const { exitCode } = Bun.spawnSync(['python3', script, '--check'], {
  stdout: 'inherit',
  stderr: 'inherit',
});

if (exitCode !== 0) {
  process.exitCode = 1;
}
