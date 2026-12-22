// The mod's SETTINGS table (mod/Code/Settings.lua) as its checks read it: one entry per setting, in
// the table's order. A check matches the other fields it needs in the entry's text.

import { readFileSync } from 'node:fs';
import { join } from 'node:path';

interface Entry {
  key: string;
  toggle?: string;
  /** The entry's source, from its key on. */
  text: string;
}

/** The table's file, from the mod's folder. */
export const SETTINGS_FILE = 'mod/Code/Settings.lua';

export const settingsSource = readFileSync(join(import.meta.dir, '../..', SETTINGS_FILE), 'utf8');

export const entries: Entry[] = settingsSource
  .split(/\bkey = "/)
  .slice(1)
  .map(text => ({
    key: text.match(/^(\w+)"/)![1]!,
    toggle: text.match(/\btoggle = "(\w+)"/)?.[1],
    text,
  }));
