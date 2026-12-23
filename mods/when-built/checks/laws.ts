#!/usr/bin/env bun
// Tripwire for game updates: every law, policy, game rule, sponsor, and commander the game's code
// names, every one running code of its own, and every kind of effect they have must be a line of
// checks/laws.txt, with what it makes of a site's settings. A new one can change what a building
// ends up as, where its site shows otherwise. A tech gets no line: smoke/wide.sh ends with every
// tech researched.
// It reads names alone: code going through every law (pairs(ActiveLaws)), or taking its id from a
// variable, passes unseen, to look for in an update's diff.
// Prints PASS, or FAIL with the lines to add and those the game no longer has. Exit 1 on FAIL.
// Needs no running game.

import { readdirSync, readFileSync } from 'node:fs';
import { join } from 'node:path';

import { file, files, SOURCE } from '../../../tools/game-source.ts';

// All of the game's own code but its tests and its screens, which show a building and leave it be.
const CODE = /^(Lua|DLC\/\w+\/Code)\/(?!(Dev|UI|X|XDef|XTemplates)\/)/;

const WHO: Record<string, string> = { MissionSponsor: 'sponsor', CommanderProfile: 'commander' };

const who = (kind: string, name?: string, field?: string) =>
  WHO[kind] + (name ? `/${name}` : field ? `.${field}` : '');

// Each way the code names one, a Policy_ id in any, and the name laws.txt gives what it matched.
const READS: [RegExp, (...groups: string[]) => string][] = [
  [/\b(Policy_\w+|(?<=Law(?:s|Defs)(?:\.|\[")|\blaw\.id\s*[=~]=\s*")\w+)/g, law => law],
  [/\b(?:law|self)\.policy\s*[=~]=\s*"(\w+)/g, policy => `policy/${policy}`],
  [/\bGetActiveLawOfPolicy\("(\w+)/g, policy => `policy/${policy}`],
  [/\bfind(?:_value)?\(ActiveLaws, "policy", "(\w+)/g, policy => `policy/${policy}`],
  [/\bPolicyDefs\.(\w+)/g, policy => `policy/${policy}`],
  [/\b(?:IsGameRuleActive|GetGameRuleParam)\("(\w+)/g, rule => `rule/${rule}`],
  [/\bGameRuleDefs\.(\w+)/g, rule => `rule/${rule}`],
  [
    /\bGame(?:\.|, ")id(MissionSponsor|CommanderProfile)\b(?:"\))?(?:\s*[=~]=\s*"(\w+))?/g,
    (kind, value) => who(kind, value),
  ],
  [/\b(MissionSponsor|CommanderProfile)s(?:\.|\[")(\w+)/g, (kind, name) => who(kind, name)],
  [
    // The preset whole, a field of it, or its id beside a value.
    /\bGet(MissionSponsor|CommanderProfile)\(\)(?:[.:](\w+)(?:\s*[=~]=\s*"?(\w+))?)?/g,
    (kind, field, value) => who(kind, field === 'id' ? value : undefined, field),
  ],
];

// The presets a new game's screen offers to mean none chosen.
const PLACEHOLDERS = /\/(None|random)$/;

// Code with each local standing for the active laws, the sponsor, or the commander written out as
// what it holds, to the end of its function.
function spelled(text: string): string {
  const held = /^\s*local (\w+) = (ActiveLaws|Get(?:MissionSponsor|CommanderProfile)\(\))\s*$/m;

  return text
    .split(/(?<=\nend\b)/)
    .map(part => {
      for (let local = part.match(held); local; local = part.match(held)) {
        const [line, name, value] = local;
        const at = local.index! + line.length;

        part =
          part.slice(0, local.index) +
          `\n${value}` +
          part.slice(at).replaceAll(new RegExp(`(?<![.\\w])${name}\\b`, 'g'), value!);
      }

      return part;
    })
    .join('');
}

// The presets of each: a DLC's among the game's code files, the game's own in Data/.
const PRESETS = /\/(LawDef\/[^/]+|GameRuleDef|MissionSponsorPreset|CommanderProfilePreset)\.lua$/;
const presets = [
  ...files.keys(),
  ...readdirSync(join(SOURCE, 'Data'), { recursive: true, encoding: 'utf8' }).map(
    name => `Data/${name}`,
  ),
].filter(path => PRESETS.test(path));

const found = new Set<string>();

for (const [path, text] of files) {
  if (!CODE.test(path)) {
    continue;
  }

  const code = spelled(text);

  for (const [pattern, name] of READS) {
    for (const [, ...groups] of code.matchAll(pattern)) {
      const read = name(...groups);

      if (!PLACEHOLDERS.test(read)) {
        found.add(`${path} ${read}`);
      }
    }
  }
}

for (const path of presets) {
  for (const preset of file(path).split(/^(?=PlaceObj\()/m)) {
    const id = preset.match(/^\tid = "(\w+)"/m)?.[1];

    for (const [, effect] of preset.matchAll(/PlaceObj\('((?:Law)?Effect\w+)'/g)) {
      found.add(`effect ${effect}`);
    }

    if (id && /PlaceObj\('(LawEffectCode|Effect_Code|MsgReaction|ScriptProgram)'/.test(preset)) {
      found.add(`code ${id}`);
    }
  }
}

// Each line's names, under its file, or its folder ending in a slash, which holds every file in it.
const listed = new Set<string>();

for (const line of readFileSync(join(import.meta.dir, 'laws.txt'), 'utf8').split('\n')) {
  const [, where, names] = line.match(/^([^#].*?(?:\.lua|\/)|effect|code) ([^:]+): .+$/) ?? [];

  for (const name of names?.split(' ') ?? []) {
    listed.add(`${where} ${name}`);
  }
}

const inFolder = (entry: string) => entry.replace(/[^/]+\.lua /, ' ');
const used = new Set([...found].map(entry => (listed.has(entry) ? entry : inFolder(entry))));

const missing = [...found].filter(entry => !listed.has(entry) && !listed.has(inFolder(entry)));
const stale = [...listed].filter(entry => !used.has(entry));

if (found.size === 0) {
  console.log(`FAIL laws: no law found under ${SOURCE}`);
  process.exitCode = 1;
} else if (missing.length > 0 || stale.length > 0) {
  const lines = [
    ...missing.sort().map(
      entry =>
        `new to the game, not in checks/laws.txt: ${entry}: read what it does to a building's ` +
        'settings, give it a condition in smoke/contexts.lua if it moves one, then list it',
    ),
    ...stale.sort().map(entry => `checks/laws.txt lists ${entry}, which the game no longer has`),
  ];
  console.log(`FAIL laws\n${lines.join('\n')}`);
  process.exitCode = 1;
} else {
  console.log(`PASS laws: ${found.size} reads of laws, game rules, sponsors, and commanders`);
}
