#!/usr/bin/env bun
// Tripwire for game updates: the game's train motion and the station and tunnel classes the station
// facts rest on (mod/Code/Driver.lua, Decision.lua), read in the game's source (ModTools/Src).
// Each pin's message says what to change.
// Prints PASS, or FAIL with what to change. Exit 1 on FAIL. Needs no running game.

import { readFileSync } from 'node:fs';
import { join } from 'node:path';

import { body, file, files } from '../../../tools/game-source.ts';

const ENGINE = 'Lua/Trains/TrainEngine.lua';
const TRAIN = 'Lua/Units/Train.lua';
const DRIVER = 'mod/Code/Driver.lua';

// Each class's parents, from every `DefineClass.name = { __parents = { ... } }` of the game.
const parents = new Map<string, string[]>();

for (const text of files.values()) {
  for (const match of text.matchAll(/DefineClass\.(\w+)\s*=\s*\{\s*__parents\s*=\s*\{([^}]*)\}/g)) {
    parents.set(match[1]!, [...match[2]!.matchAll(/"(\w+)"/g)].map(m => m[1]!));
  }
}

/** Whether class name is base or built from it. */
function kind(name: string, base: string): boolean {
  return name === base || (parents.get(name) ?? []).some(parent => kind(parent, base));
}

// The station and tunnel kinds a player builds: every building template of either.
const kinds = [...files.keys()]
  .filter(path => path.includes('/BuildingTemplate/') && path.endsWith('.generated.lua'))
  .flatMap(path => [...file(path).matchAll(/^DefineClass\.(\w+) = \{/gm)].map(m => m[1]!))
  .filter(name => kind(name, 'Station') || kind(name, 'TrackTunnelBase'));

const decision = readFileSync(join(import.meta.dir, '../mod/Code/Decision.lua'), 'utf8');
const ruled = new Set(
  [...(decision.match(/^M\.STATIONS = \{\n([\s\S]*?)^\}/m)?.[1] ?? '').matchAll(/^ {2}(\w+) = /gm)]
    .map(m => m[1]!)
    .filter(name => name !== 'default'),
);

/** Whether the class defines its own method. */
const defines = (path: string, method: string) =>
  new RegExp(`^function ${method.replace('.', '[:.]')}\\(`, 'm').test(file(path));

const pins: [boolean, string][] = [
  [
    defines(TRAIN, 'Train.Step') && defines(TRAIN, 'Train.DepartPlatform')
      && defines(TRAIN, 'Train.GotoStation') && defines(ENGINE, 'TrainEngine.Flush')
      && defines(ENGINE, 'TrainEngine.ReverseInPlace') && !defines(TRAIN, 'Train.Flush')
      && !defines(TRAIN, 'Train.ReverseInPlace'),
    'a motion hook\'s method moved to another class: hook each on the class that defines it '
      + `(MOTION and the ReverseInPlace hook, ${DRIVER})`,
  ],
  [
    /TrainEngine\.Step\(self\)/.test(body(TRAIN, 'Train:Step'))
      && /self:Walk\(1\)/.test(body(ENGINE, 'TrainEngine:Flush'))
      && /self:Step\(\)/.test(body(ENGINE, 'TrainEngine:Walk')),
    'a hex is no longer one Train:Step, or Flush no longer walks its steps out before it returns: '
      + `the driver reads a train moving after each Step and standing after Flush (${DRIVER})`,
  ],
  [
    /self:Flush\(\)[\s\S]*Sleep\(platform_stop_time\)[\s\S]*self:StartWindow\(/
      .test(body(ENGINE, 'TrainEngine:DepartPlatform'))
      && /self:Flush\(\)[\s\S]*return self\.station/.test(body(ENGINE, 'TrainEngine:GotoStation'))
      && /TrainEngine\.GotoStation\(self/.test(body(TRAIN, 'Train:GotoStation')),
    'DepartPlatform no longer returns as the train sets off, or GotoStation as it stands at its '
      + `station: the driver reads them as moving and standing (MOTION, ${DRIVER})`,
  ],
  [
    /table\.reverse\(train_units\)/.test(body(ENGINE, 'TrainEngine:ReverseInPlace')),
    'ReverseInPlace no longer reorders train_units, its new lead first: the driver re-dresses a '
      + `train whose first unit changed (M.Update, ${DRIVER})`,
  ],
  [
    /drive_path = false,\n\tdrive_idx = 1,/.test(file(ENGINE))
      && /from drive_path\[drive_idx\] on/.test(file(ENGINE))
      && /point_unpack\(path\[2\]\)/.test(body(ENGINE, 'TrainEngine:GotoStation')),
    'drive_path is no longer the route of map hexes GotoStation drives from drive_path[drive_idx] '
      + `on: the driver reads the stations ahead and behind on it (Ahead, Behind, ${DRIVER})`,
  ],
  [
    /\n\tstation = false,/.test(file(ENGINE)) && /\n\twait_start = false,/.test(file(ENGINE)),
    'a train no longer keeps station (at a platform) and wait_start (held at a signal): the '
      + `driver reads a train first seen as standing from them (State, ${DRIVER})`,
  ],
  [
    /local station = path_end_station\(path\)\n\tself\.station = station/
      .test(body(ENGINE, 'TrainEngine:GotoStation'))
      && /self:DriveThrough\(path_end_station\(path\)\)/
        .test(body(ENGINE, 'TrainEngine:GotoStation'))
      && /self\.current_station = station/.test(body(TRAIN, 'Train:GotoStation')),
    'a train no longer stops only at the station its route ends at, or no longer keeps the one it '
      + `last stood at in current_station: the driver reads a stop from them (Stops, ${DRIVER})`,
  ],
  [
    /return node and node\.merge_parent or node/
      .test(body('Lua/Trains/TrainSemaphore.lua', 'TrainNodeAt')),
    'TrainNodeAt(map, q, r) no longer returns the station, tunnel or junction at a hex, a merged '
      + `part as its parent: the driver's hex test reads it (NodeAt, ${DRIVER})`,
  ],
  [
    kinds.length > 0 && kinds.every(name => ruled.has(name))
      && [...ruled].every(name => kinds.includes(name)),
    `the station and tunnel kinds are now ${kinds.join(', ')}: give each its rule, and drop a `
      + 'gone one (M.STATIONS, mod/Code/Decision.lua), at an art checkpoint',
  ],
  [
    !kind('TrackJunction', 'Station') && !kind('TrackJunction', 'TrackTunnelBase'),
    'a junction is now a station or tunnel class: the hex test must leave it out '
      + `(NodeAt, ${DRIVER})`,
  ],
  [
    defines(TRAIN, 'Train.TraverseTunnel') && defines(TRAIN, 'Train.OnTransferToMapDone')
      && /self:TraverseTunnel\(path\[idx\], path\[idx \+ 1\]\)/
        .test(body(ENGINE, 'TrainEngine:GotoStation'))
      && /obj:TransferToMap\(dest_map, pos\)[\s\S]*self:TransferToMap\(dest_map, pos\)/
        .test(body(ENGINE, 'TrainEngine:TraverseTunnel')),
    'a train no longer crosses a tunnel in one Train:TraverseTunnel, its units moved to the other '
      + 'map before the train, whose OnTransferToMapDone then runs: the driver brings a train up '
      + `to date for its new map after both (the Tunnel and Transfer hooks, ${DRIVER})`,
  ],
  [
    /Msg\("CurrentMapChangeDone", map_slot, map\)/
      .test(body('CommonLua/Core/map.lua', 'ChangeCurrentMapSlot')),
    'a switch to another map no longer sends CurrentMapChangeDone: bring that map\'s trains up '
      + `to date on what it sends (${DRIVER})`,
  ],
];

const failures = pins.filter(([holds]) => !holds).map(([, message]) => message);

console.log(failures.length === 0 ? 'PASS stations' : `FAIL stations\n${failures.join('\n')}`);
process.exitCode = failures.length === 0 ? 0 : 1;
