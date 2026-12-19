#!/usr/bin/env bun
// Tripwire for game updates: the game's rules the lamps rest on (mod/Code/Decision.lua, Driver.lua,
// Dresser.lua): hours, storms, map kinds and the night pass, read in the game's source
// (ModTools/Src). Each pin's message says what to change.
// Prints PASS, or FAIL with what to change. Exit 1 on FAIL. Needs no running game.

import { body, file } from '../../../tools/game-source.ts';

const ENGINE = 'Lua/Trains/TrainEngine.lua';
const TRAIN = 'Lua/Units/Train.lua';
const STORM = 'Lua/DustStorm.lua';
const NIGHT = 'Lua/NightLightObjects.lua';
const DRIVER = 'mod/Code/Driver.lua';

/** The text of a `DefineClass.name = { ... }` block, up to its closing brace at a line start. */
function define(path: string, name: string): string {
  const text = file(path);
  const start = text.indexOf(`DefineClass.${name} = {`);

  return start < 0 ? '' : text.slice(start, text.indexOf('\n}', start));
}

// Each day-cycle lightmodel list: its presets by id, with their time and night flag.
const presets = new Map<string, { time: number; night: boolean }>();

for (const block of file('Data/LightmodelPreset.lua').split("PlaceObj('LightmodelPreset'")) {
  const id = block.match(/\n\tid = "(\w+)"/)?.[1];

  if (id) {
    presets.set(id, {
      time: Number(block.match(/\n\ttime = (\d+)/)?.[1] ?? -1),
      night: /\n\tnight = true/.test(block),
    });
  }
}

const dusks = [...presets.keys()].filter(id => id.endsWith('_Dusk'));
const night = dusks.length > 0
  && dusks.every(dusk => {
    const morning = presets.get(dusk.replace(/_Dusk$/, '_Morning'));
    const { time, night } = presets.get(dusk)!;

    return time === 1170 && night && morning?.time === 300 && !morning.night;
  });

const pins: [boolean, string][] = [
  [
    night,
    'the game\'s night no longer runs from 19:30 (Dusk) to 05:00 (Morning) on every day-cycle '
      + 'lightmodel list: retune the hour options\' defaults and lists around it (M.OPTIONS, '
      + 'mod/Code/Decision.lua, and mod/items.lua) at an art checkpoint',
  ],
  [
    /\bentity = "TrainEngine"/.test(define(ENGINE, 'TrainLocomotive'))
      && /\bentity = "TrainCarPassenger"/.test(define(ENGINE, 'TrainCarPassenger')),
    'the train units\' entities changed: the lit entities copy TrainEngine and TrainCarPassenger; '
      + 'rebuild them from the new ones (art/payload.py UNITS)',
  ],
  [
    /\bentity = "TrainCar"/.test(define(ENGINE, 'TrainCar'))
      && /car_class = passenger and "TrainCarPassenger" or "TrainCar"/
        .test(body(ENGINE, 'TrainEngine:GameInit')),
    'a freight train\'s cars are no longer TrainCar units wearing the TrainCar entity, which the '
      + 'dresser knows and leaves as drawn: name the new ones in KNOWN (mod/Code/Dresser.lua), or '
      + 'they log as another mod\'s',
  ],
  [
    /place_unit\("TrainLocomotive"\)[\s\S]*car_class = passenger and "TrainCarPassenger"/
      .test(body(ENGINE, 'TrainEngine:GameInit'))
      && /train_units = false, -- [^\n]*the lead unit first/.test(file(ENGINE)),
    'a train is no longer a TrainLocomotive at each end of its cars, train_units lead first: '
      + 'the dresser places the head lamps on train_units[1] and the tail lamps on the last '
      + '(mod/Code/Dresser.lua)',
  ],
  [
    /self:OnTrainComposed\(\)/.test(body(ENGINE, 'TrainEngine:GameInit'))
      && body(TRAIN, 'Train:OnTrainComposed') !== '',
    'Train:OnTrainComposed is no longer called when a train is built: hook what is '
      + '(mod/Code/Driver.lua)',
  ],
  [
    /self\.city:AddToLabel\("Train", self\)/.test(body(TRAIN, 'Train:AddToCityLabels')),
    'a train no longer joins the "Train" label: the driver lists the trains from it '
      + '(M.UpdateAll, mod/Code/Driver.lua)',
  ],
  [
    /^function Train:Done\(done_map\)/m.test(file(TRAIN)),
    'Train:Done(done_map) changed: the driver forgets a removed train there (mod/Code/Driver.lua)',
  ],
  [
    ![ENGINE, TRAIN].some(path =>
      /:(ChangeEntity|SetSIModulation|SetCastLightShadow)\(/.test(file(path))
    ),
    'the game now sets a train unit\'s entity, SI modulation or light-shadow flag itself: the '
      + 'dress must follow it or step aside (mod/Code/Dresser.lua)',
  ],
  [
    /SetObjectPaletteRecursive\(engine,[\s\S]*SetObjectPaletteRecursive\(car,/
      .test(body(TRAIN, 'Train:UpdatePalette'))
      && /"Train", Train\.UpdatePalette/.test(body('Lua/ColonyColorScheme.lua', 'ReapplyPalettes')),
    'a theme or skin no longer repaints every train unit through Train:UpdatePalette, which the '
      + 'dresser calls after an entity change: repaint the lit units another way '
      + '(mod/Code/Dresser.lua)',
  ],
  [
    /return UIColony\.hour, UIColony\.minute/.test(body('Lua/Colony.lua', 'GetTimeOfDay'))
      && /Msg\("NewMinute", hour, minute\)/.test(file('Lua/DayTime.lua')),
    'the clock no longer comes from GetTimeOfDay with a NewMinute message each game minute: the '
      + 'driver reads both (mod/Code/Driver.lua)',
  ],
  [
    /return \(MainMap == map\) and g_DustStorm/.test(body(STORM, 'HasDustStorm'))
      && /g_DustStorm = \{[^}]*start_time = GameTime\(\),[\s\S]*Msg\("DustStorm", map\)/
        .test(body(STORM, 'InitStartedDustStorm'))
      && /g_DustStorm = false[\s\S]*Msg\("DustStormEnded", map\)/
        .test(body(STORM, 'EndDustStorm')),
    'a dust storm is no longer HasDustStorm(map) returning g_DustStorm with its start_time, '
      + 'set before the DustStorm message and cleared before DustStormEnded: the driver reads '
      + `them (Weather, ${DRIVER})`,
  ],
  [
    /g_DustStorm = \{\s*type = storm_type,/.test(body(STORM, 'InitStartedDustStorm'))
      && /g_DustStorm\.type == "great"/.test(body(STORM, 'DustStormLoop')),
    'a dust storm\'s type is no longer g_DustStorm.type, "great" for a great storm: the driver '
      + `reads it (Weather, ${DRIVER}) and the decision lights a great storm as at night `
      + '(M.STORMS, mod/Code/Decision.lua)',
  ],
  [
    /group = "MapEnvironment",\n\tid = "Underground",/.test(file('Data/GameStateDef.lua'))
      && /mapdata:GetEnvironment\(\)/.test(body('Lua/MapData.lua', 'GetEnvironment')),
    'the underground is no longer the map GetEnvironment reads "Underground" from: the driver '
      + `lights every lamp there (MapKind, ${DRIVER})`,
  ],
  [
    ['Asteroid_DayEternal', 'Asteroid_NightEternal', 'Asteroid_DayNight'].every(list =>
      file('DLC/alan/Presets/AsteroidTraitPreset.lua').includes(`lightmodel_list = "${list}"`)
    )
      && /LightmodelListNames\.normal = list_name/
        .test(body('Lua/Lightmodel.lua', 'SetNormalLightmodelList')),
    'an asteroid\'s light trait no longer sets its normal lightmodel list to Asteroid_DayEternal, '
      + 'Asteroid_NightEternal or Asteroid_DayNight: the driver reads the asteroid\'s kind from it '
      + `(ASTEROIDS, ${DRIVER})`,
  ],
  [
    /NightLightSpecs\[obj:GetEntity\(\)\]/.test(body(NIGHT, 'GetNightLightObjectsAttaches'))
      && /self:SetSIModulation\(0\)/.test(body(NIGHT, 'NightLightObject:NightLightOffEmissive')),
    'the night pass no longer gathers its objects by their entity (NightLightSpecs) once, at the '
      + 'lightmodel change, or no longer writes SI modulation: a unit dressed inside its quarter '
      + 'hour may be written over; rerun smoke/night.lua, and hook NightLightOnEmissive and '
      + 'NightLightOffEmissive, filtered to dressed units, if it fails',
  ],
];

const failures = pins.filter(([holds]) => !holds).map(([, message]) => message);

console.log(failures.length === 0 ? 'PASS lamps' : `FAIL lamps\n${failures.join('\n')}`);
process.exitCode = failures.length === 0 ? 0 : 1;
