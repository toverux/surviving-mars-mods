// The game's mod options code every mod with options rests on, read in its source: what a mod's
// checks/ pin, each with its own message.
//
//   import { appliesByMessage, readsDefaults } from '../../../tools/mod-options.ts';

import { body } from './game-source.ts';

const MOD = 'CommonLua/Modding/Mod.lua';

/** Whether the options applied, and a mod's load, send ApplyModOptions with the mod's id. */
export const appliesByMessage =
  /Msg\("ApplyModOptions", mod\.id\)/.test(body(MOD, 'ApplyModOptions'))
  && /Msg\("ApplyModOptions", self\.id\)/.test(body(MOD, 'ModDef:LoadOptions'));

/** Whether a mod's metadata lists its options in default_options, set on its options object. */
export const readsDefaults =
  /rawset\(self\.options, id, default_value\)/.test(body(MOD, 'ModDef:LoadOptions'))
  && /next\(self\.default_options\)/.test(body(MOD, 'ModDef:HasOptions'));

/** Whether an option's texts are plain English ones, a choice storing its label. */
export const takesPlainTexts =
  /name = T\(display_name\),/.test(body(MOD, 'ModItemOption:GetOptionMeta'))
  && /help = self\.Help,/.test(body(MOD, 'ModItemOption:GetOptionMeta'))
  && /\{ text = T\(item\), value = item \}/.test(body(MOD, 'ModItemOptionChoice:GetOptionMeta'));
