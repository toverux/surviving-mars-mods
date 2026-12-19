#!/usr/bin/env bun
// Tripwire for game updates: the game's mod options code the mod's options rest on (mod/items.lua,
// M.Settings in mod/Code/Decision.lua, M.Refresh and M.HookOptions in mod/Code/Driver.lua), read in
// the game's source (ModTools/Src). Each pin's message says what to change.
// Prints PASS, or FAIL with what to change. Exit 1 on FAIL. Needs no running game.

import { body, file } from '../../../tools/game-source.ts';

const MOD = 'CommonLua/Modding/Mod.lua';
const DIALOG = 'Lua/XDef/OptionsContentWindow.generated.lua';
const DRIVER = 'mod/Code/Driver.lua';

const pins: [boolean, string][] = [
  [
    /rawset\(self, id, value\)/.test(body(MOD, 'ModOptionsObject:SetProperty')),
    'ModOptionsObject:SetProperty no longer sets the option in place: the mod hooks it to refresh '
      + `the trains while the dialog is open (M.HookOptions, ${DRIVER})`,
  ],
  [
    /mod\.options:SetProperty\(prop\.id, original_value\)/.test(body(MOD, 'CancelModOptions'))
      && /mod\.options:SetProperty\(prop\.id, default_value\)/.test(body(MOD, 'ResetModOptions'))
      && /SetProperty\(prop_meta\.context_override or GetDialogContext\(self\), prop_meta\.id/
        .test(file(DIALOG))
      && /SetProperty\(obj, self\.BindTo, self\.Scroll\)/
        .test(body('CommonLua/X/XScroll.lua', 'XScroll:ScrollTo'))
      && /SetProperty\(obj, id, value\)/
        .test(body('Lua/XDef/PropBool.generated.lua', 'PropBool:OnMouseButtonDown')),
    'the options dialog no longer sets the mod\'s options through SetProperty on a toggle, a '
      + 'slider, a choice, a cancel or a reset: refresh the trains another way '
      + `(M.HookOptions, ${DRIVER})`,
  ],
  [
    /CreateMarsRenameControl\([\s\S]*?obj:SetProperty\(prop_meta\.id, numeric_value\)/
      .test(file(DIALOG)),
    'a number typed on the gamepad no longer goes through SetProperty: the mod clamps the value it '
      + 'reads (M.Settings, mod/Code/Decision.lua) and refreshes on SetProperty '
      + `(M.HookOptions, ${DRIVER})`,
  ],
  [
    /Msg\("ApplyModOptions", mod\.id\)/.test(body(MOD, 'ApplyModOptions')),
    `ApplyModOptions no longer sends its message: the mod refreshes the trains on it (${DRIVER})`,
  ],
  [
    /rawset\(self\.options, id, default_value\)/.test(body(MOD, 'ModDef:LoadOptions'))
      && /next\(self\.default_options\)/.test(body(MOD, 'ModDef:HasOptions')),
    'the game no longer reads a mod\'s options from its metadata\'s default_options and sets every '
      + 'one on the options object: the mod lists them in mod/metadata.lua and reads the object '
      + `(M.Refresh, ${DRIVER})`,
  ],
  [
    /name = T\(display_name\),/.test(body(MOD, 'ModItemOption:GetOptionMeta'))
      && /help = self\.Help,/.test(body(MOD, 'ModItemOption:GetOptionMeta'))
      && /\{ text = T\(item\), value = item \}/
        .test(body(MOD, 'ModItemOptionChoice:GetOptionMeta')),
    'a mod option\'s name, description and choice labels may now take a T string, or a choice no '
      + 'longer stores its label: see whether mod/items.lua\'s English texts can be translated, '
      + 'keeping every stored value',
  ],
];

const failures = pins.filter(([holds]) => !holds).map(([, message]) => message);

console.log(failures.length === 0 ? 'PASS options' : `FAIL options\n${failures.join('\n')}`);
process.exitCode = failures.length === 0 ? 0 : 1;
