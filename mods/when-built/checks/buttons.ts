#!/usr/bin/env bun
// Tripwire for game updates: every infopanel button action the game ships (OnPressParam in its XDef
// source, ModTools/Src) must be a SETTINGS toggle (mod/Code/Settings.lua) or a line of
// checks/buttons.txt with its reason. Prints PASS, or FAIL with the actions to look at and the
// skip lines naming an action the game lacks. Exit 1 on FAIL. Needs no running game.

import { readFileSync } from 'node:fs';
import { join } from 'node:path';

import { file, SOURCE, xdefs } from '../../../tools/game-source.ts';
import { entries } from './lib/settings.ts';

const actions = new Set<string>();

for (const path of xdefs.values()) {
  for (const match of file(path).matchAll(/OnPressParam = "(\w+)"/g)) {
    actions.add(match[1]!);
  }
}

const toggles = new Set(entries.map(({ toggle }) => toggle));

const skipped = new Map<string, string>();

for (const line of readFileSync(join(import.meta.dir, 'buttons.txt'), 'utf8').split('\n')) {
  const match = line.match(/^(\w+): (.+)$/);

  if (match) {
    skipped.set(match[1]!, match[2]!);
  }
}

const uncovered = [...actions]
  .filter(action => !toggles.has(action) && !skipped.has(action))
  .sort();
const stale = [...skipped.keys()].filter(action => !actions.has(action)).sort();

if (actions.size === 0) {
  console.log(`FAIL buttons: no OnPressParam found under ${SOURCE}`);
  process.exitCode = 1;
} else if (uncovered.length > 0 || stale.length > 0) {
  const lines = [
    ...uncovered.map(
      action => `new button action, not a setting nor in checks/buttons.txt: ${action}`,
    ),
    ...stale.map(
      action => `checks/buttons.txt lists ${action}, which the game no longer has`,
    ),
  ];
  console.log(`FAIL buttons\n${lines.join('\n')}`);
  process.exitCode = 1;
} else {
  console.log(`PASS buttons: ${actions.size} actions, ${actions.size - skipped.size} settings`);
}
