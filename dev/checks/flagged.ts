#!/usr/bin/env bun
// Tripwire for game updates: the bridge wraps the game's ReportModLuaError
// (dev/DevBridge/Code/DevBridge.lua) to keep smoke's injected errors from raising the Mod Flagged
// box. It and the handler that calls it by name with the mod and the error are pinned by a hash of
// their text (ModTools/Src).
// Prints PASS, or FAIL with what to change. Exit 1 on FAIL. Needs no running game.

import { body, digest } from '../../tools/game-source.ts';

const MOD = 'CommonLua/Modding/Mod.lua';
const HASH = '62d8641376cfe27c';

const hash = digest(...['ReportModLuaError', 'OnMsg.OnLuaError'].map(name => body(MOD, name)));

console.log(
  hash === HASH
    ? 'PASS flagged'
    : `FAIL flagged\nthe game's ReportModLuaError or OnMsg.OnLuaError (${MOD}) changed: bring the `
      + `bridge's wrap in dev/DevBridge/Code/DevBridge.lua in line, `
      + `then set HASH in dev/checks/flagged.ts to ${hash}`,
);
process.exitCode = hash === HASH ? 0 : 1;
