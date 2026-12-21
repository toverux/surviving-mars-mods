#!/usr/bin/env bun
// Tripwire for game updates: the bridge's ShowPopupNotification (dev/DevBridge/Code/DevBridge.lua)
// is a copy of the game's, answering each popup with its last choice, and it sets
// config.SkipPromptLoadAnyway, which the game's LoadAnyway reads. The game's functions it copies,
// signals through or switches off are pinned by a hash of their text (ModTools/Src).
// Prints PASS, or FAIL with what to change. Exit 1 on FAIL. Needs no running game.

import { createHash } from 'node:crypto';

import { body } from '../../tools/game-source.ts';

const POPUP = 'Lua/UI/PopupNotification.lua';
const LOAD = 'CommonLua/SavegameMetadata.lua';
const HASH = 'bff162cd5a955a52';

const text = [
  ...['ShowPopupNotification', 'WaitPopupNotification', 'SignalPopupResult', 'CreatePopupActions']
    .map(name => body(POPUP, name)),
  body(LOAD, 'LoadAnyway'),
].join('\n');

const hash = createHash('sha256').update(text).digest('hex').slice(0, 16);

console.log(
  hash === HASH
    ? 'PASS popup'
    : `FAIL popup\nthe game's ShowPopupNotification, WaitPopupNotification, SignalPopupResult or `
      + `CreatePopupActions (${POPUP}), or LoadAnyway (${LOAD}), changed: bring the bridge's copy `
      + `and its config.SkipPromptLoadAnyway in dev/DevBridge/Code/DevBridge.lua in line, `
      + `then set HASH in dev/checks/popup.ts to ${hash}`,
);
process.exitCode = hash === HASH ? 0 : 1;
