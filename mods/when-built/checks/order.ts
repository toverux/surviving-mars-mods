#!/usr/bin/env bun
// Tripwire for game updates: SETTINGS (mod/Code/Settings.lua) lists its entries in the order the
// game's building panel creates their controls, which is the order it shows them in.
// The panel is ipBuilding: its Init creates every control in turn, an InfopanelButton going to the
// panel's top strip and a section to the list under it, some through a class of their own
// (Lua/XDef). This check walks that Init, finds the control each setting names (strip, section),
// and compares the two orders, the strip's and the sections'.
// The panel of a dumping site, ipWasteRockSite, holds one of each, so no order to compare.
// That of a switch or valve, ipSwitch, is walked for its button alone: it shares none with
// ipBuilding.
// A rocket's panel has an order of its own, compared with ROCKET_ROWS.
// Prints PASS, or FAIL with what to change. Exit 1 on FAIL. Needs no running game.

import { body, file, isKind, xdefs } from '../../../tools/game-source.ts';
import { entries, SETTINGS_FILE, settingsSource } from './lib/settings.ts';

type Kind = 'strip' | 'section';

interface Control {
  kind: Kind;
  /** The panel classes it is created through, from the building's panel down to its own. */
  classes: string[];
  /** The source creating it, where the method its click calls is named. */
  text: string;
  /** The building's own panel class (customX) it belongs to: a building has one at most. */
  custom?: string;
}

interface Setting {
  key: string;
  toggle?: string;
  strip: string[];
  section: string[];
  /** Whether the mod draws a control for it. */
  drawn: boolean;
  /** Whether the strip button is the mod's own, with no counterpart in the game. */
  own: boolean;
}

// What tells apart, among the controls one class creates, that of a setting with no toggle.
const MARKS: Record<string, string> = {
  priority: ':TogglePriority(',
  specialization: 'OpenInfopanelItems(',
  rover_construction_class: 'OpenInfopanelItems(',
  construction_queue: '"ConstructDrone"',
  queued_shuttles_for_construction: '"QueueConstructShuttle"',
  trains_in_construction: '"ConstructTrain"',
  traits_filter: '"OpenFilterTraits"',
  harvest_type: 'Update(self, ResolvePropObj(',
  UIRange: '"<SelectionRadiusScale>"',
  work_radius: '"Service Area"',
};

// The same for the section of a setting that has a strip button too.
const SECTION_MARKS: Record<string, string> = {
  construction_queue: 'T(408,',
  queued_shuttles_for_construction: 'T(726161435938,',
  trains_in_construction: 'T(14557,',
};

const failures: string[] = [];

// The classes every control of the panel is, or is built from.
const BASES: Record<string, Kind> = {
  InfopanelButton: 'strip',
  InfopanelSection: 'section',
  InfopanelActiveSection: 'section',
};

const kindOf = (name: string) =>
  Object.entries(BASES).find(([base]) => isKind(name, base))?.[1];

/** The controls a class's Init creates, in turn. */
function created(name: string, outer: string[] = [], custom?: string): Control[] {
  const path = xdefs.get(name);

  if (!path || outer.includes(name)) {
    return [];
  }

  const classes = [...outer, name];
  const init = body(path, `${name}:Init`);

  // Every building's own class goes where sectionCustom creates it, by the building's name.
  if (name === 'sectionCustom') {
    if (!init.includes('XDefs["custom" .. context.class]')) {
      failures.push(
        "sectionCustom no longer creates the class named after the building (XDefs['custom' .. " +
          'its class]): check how checks/order.ts finds the custom classes',
      );
    }

    return [...xdefs.keys()]
      .filter(own => own.startsWith('custom'))
      .sort()
      .flatMap(own => ownControls(own, classes, own));
  }

  return [...init.matchAll(/^(\t*)[^\n]*?\b(\w+):new\(/gm)].flatMap(match => {
    const [, indent, child] = match;
    const kind = BASES[child!];

    if (!kind) {
      return ownControls(child!, classes, custom);
    }

    const rest = init.slice(match.index);
    const end = rest.indexOf(`\n${indent}}, `);
    const text = end < 0 ? rest : rest.slice(0, end);

    return [{ kind, classes, text, custom }];
  });
}

/** A class's controls: itself, where it is one, then those its Init creates. */
function ownControls(name: string, outer: string[], custom?: string): Control[] {
  const kind = xdefs.has(name) ? kindOf(name) : undefined;
  const self: Control[] = kind
    ? [{ kind, classes: [...outer, name], text: file(xdefs.get(name)!), custom }]
    : [];

  return [...self, ...created(name, outer, custom)];
}

const controls = ['ipBuilding', 'ipSwitch'].flatMap(panel => created(panel));

// A panel class or a list of them.
const names = (value: string | undefined) =>
  [...(value ?? '').matchAll(/"(\w+)"/g)].map(match => match[1]!);

const settings: Setting[] = entries.map(({ key, toggle, text }) => ({
  key,
  toggle,
  strip: names(text.match(/\bstrip = ("\w+"|\{[^}]*\})/)?.[1]),
  section: names(text.match(/\bsection = ("\w+"|\{[^}]*\})/)?.[1]),
  drawn: /\b(?:button|row) = /.test(text),
  own: /\bstrip = true\b/.test(text),
}));

/** Where the game creates a setting's controls of a kind: indices in controls, and the class. */
function positions(setting: Setting, kind: Kind): { at: number; place: string }[] {
  // A setting the game shows in both places has its toggle on the strip button.
  const both = kind === 'section' && setting.strip.length > 0;
  const toggle = both ? undefined : setting.toggle;
  const mark = toggle ?? (both ? SECTION_MARKS : MARKS)[setting.key];

  return setting[kind].flatMap(name => {
    const own = controls.flatMap((control, i) =>
      control.kind === kind &&
      control.classes.includes(name) &&
      // A building's own class creating a shared one (customElevator) does so for that building
      // alone: a setting naming the shared class means the panel's.
      (!control.custom || control.custom === name)
        ? [i]
        : [],
    );

    // The mark says which of the class's controls is the setting's, or that none is any more.
    const at = mark ? own.find(i => controls[i]!.text.includes(mark)) : own[0];

    if (at === undefined) {
      const what = kind === 'strip' ? 'strip button' : 'section';
      const place = `name the class that creates it in ${kind} of its entry, ${SETTINGS_FILE}`;
      const call = toggle
        ? `toggle of its entry, ${SETTINGS_FILE}`
        : `its line of ${both ? 'SECTION_MARKS' : 'MARKS'}, checks/order.ts`;

      failures.push(
        own.length === 0
          ? `the game's panel no longer creates the ${what} of ${setting.key} in ${name}: ${place}`
          : `no ${what} the game's panel creates in ${name} has ${mark} any more, the call of ` +
              `${setting.key}: if the game renamed the call, change ${call}; if the ${what} ` +
              `moved, ${place}`,
      );
      return [];
    }

    return [{ at, place: name }];
  });
}

const first = settings[0];

if (!first?.own || settings.some(setting => setting.own && setting !== first)) {
  failures.push(
    `the mod's own strip button (strip = true) is not the first entry of ${SETTINGS_FILE}`,
  );
}

for (const setting of settings) {
  const placed = setting.own || setting.strip.length > 0 || setting.section.length > 0;

  if (placed !== setting.drawn) {
    failures.push(
      setting.drawn
        ? `${setting.key} has a builder (button or row), but does not say where the game shows ` +
            `it: give it strip or section, ${SETTINGS_FILE}`
        : `${setting.key} says where the game shows it, but has no builder (button or ` +
            `row), ${SETTINGS_FILE}`,
    );
  }
}

const counts: string[] = [];

for (const kind of ['strip', 'section'] as const) {
  const placed = settings.flatMap(setting =>
    positions(setting, kind).map(({ at, place }) => ({
      key: setting.key,
      at,
      place,
      places: setting[kind],
      panel: controls[at]!.classes[0],
      custom: controls[at]!.custom,
    })),
  );

  // Two controls no building shows together have no order: those of two panels, or of two
  // buildings' own classes, and a setting's in one of its sections against another's in a section
  // it names too, where the buildings showing that other one show it.
  const together = (a: (typeof placed)[number], b: (typeof placed)[number]) =>
    a.panel === b.panel &&
    !(a.custom && b.custom && a.custom !== b.custom) &&
    !(a.place !== b.place && (a.places.includes(b.place) || b.places.includes(a.place)));

  const what = kind === 'strip' ? 'strip buttons' : 'sections';

  for (const [i, a] of placed.entries()) {
    for (const b of placed.slice(i + 1)) {
      if (a.at > b.at && together(a, b)) {
        failures.push(
          `the game's panel creates its ${what} in another order than SETTINGS lists them: ` +
            `${a.key} (${a.place}) comes after ${b.key} (${b.place}): reorder the entries of ` +
            SETTINGS_FILE,
        );
      }
    }
  }

  counts.push(`${new Set(placed.map(({ key }) => key)).size} ${kind} settings`);
}

// A rocket's own class creates the sections of its settings in an order of its own, which the site
// of a rocket follows (ROCKET_ROWS).
const ROCKET = 'customUniversalRocket';
const rocketControls = controls.filter(({ custom }) => custom === ROCKET);
const rocketRows = [
  ...(settingsSource.match(/M\.ROCKET_ROWS = \{([^}]*)\}/)?.[1] ?? '').matchAll(/"(\w+)"/g),
].map(match => match[1]!);

const rocketPlaces = rocketRows.map(key => {
  const setting = settings.find(entry => entry.key === key);

  return rocketControls.findIndex(
    ({ classes, text }) =>
      setting?.section.some(name => classes.includes(name)) &&
      (!setting.section.includes(ROCKET) || text.includes(setting.toggle ?? '')),
  );
});

if (
  rocketRows.length === 0 ||
  rocketPlaces.some((at, i) => at < 0 || (i > 0 && at <= rocketPlaces[i - 1]!))
) {
  failures.push(
    `a rocket's panel (${ROCKET}) no longer creates the sections of ${rocketRows.join(', ')} in ` +
      `this order: reorder ROCKET_ROWS, ${SETTINGS_FILE}`,
  );
}

if (failures.length > 0) {
  console.log(`FAIL order\n${failures.join('\n')}`);
  process.exitCode = 1;
} else {
  console.log(`PASS order: ${counts.join(', ')} in the order of the game's panel`);
}
