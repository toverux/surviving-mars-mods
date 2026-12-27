#!/usr/bin/env bun
// Measures what a mod costs a player: frame time with the mod on against off in the same scene and
// camera. Runs alternate (off, on, off, ..., off) so drift and heat cancel: each on run counts
// against the off runs either side, and the noise is each off run against the next.
//
//   bun tools/bench.ts <mod> [--runs N] [--states on,...]
//
// --runs: how often each state runs (10). --states: what runs against off (on), from the mod's
// scene (mods/<mod>/bench/), the bars holding on alone; empty, off alone, the mod not loaded.
// On mains only. Leave the game on the workspace in view, or the run fails. It sets:
// - the CPU: 2.0 GHz (cpupin);
// - dxvk.conf: no frame cap. The engine holds 15 fps instead, but for some 13 s of loading, and a
//   sample lifts that for a few seconds, on a lease: a killed run leaves the game capped;
// - LocalStorage.lua: the reference display mode, 1920x1080 windowed;
// - hr.BackgroundSleepTime: 0, for the window without the focus (docs/agents/game.md);
// - the game's window: above the others.
// Each sample waits for the machine to cool to what the cap keeps it at; the run aborts at CEILING.
// On any exit it stops the game and puts everything back. After an outright kill the next start
// does, but for a frame cap or a display mode changed since.
// Exit 1 on a failed bar or a failure, 2 on battery.

import { spawnSync } from 'node:child_process';
import { existsSync, readdirSync, readFileSync, renameSync, rmSync, writeFileSync } from 'node:fs';
import { basename, join } from 'node:path';

import { one } from './mods.ts';

export interface Bench {
  /** Lua files sent once the fixture runs, relative to the mod's folder. */
  scene: string[];
  cases: {
    name: string;
    /** Real time recorded per run, and waited before it, in ms. */
    ms?: number;
    settle?: number;
    bars: {
      /** The on runs' frame time at most this many percent over the off runs'. */
      cost?: number;
      /** The mod's timed Lua under this many µs a frame. */
      lua?: number;
    };
  }[];
}

interface Run {
  state: string;
  /** The game's time when the sample started and ended. */
  clock: string;
  frames: number[];
  lua: number;
  luaMax: number;
  /** The game's CPU time, all threads, per frame, in ms; the GPU's mean use in percent. */
  cpu: number;
  gpu: number;
}

const ROOT = join(import.meta.dir, '..');
const GAME = join(process.env.HOME!, '.local/share/Steam/steamapps/common/Project Spark');
const CONF = join(GAME, 'dxvk.conf');
const STORAGE = join(
  process.env.HOME!,
  '.local/share/Steam/steamapps/compatdata/3215050/pfx/drive_c/users/steamuser/AppData/Roaming',
  'Surviving Mars Relaunched/LocalStorage.lua',
);
// The files the run rewrites, each backed up beside it meanwhile.
const FILES = [CONF, STORAGE];
const backup = (path: string) => `${path}.bench`;
const MODE = { width: 1920, height: 1080, fullscreen: 0 };
const MODE_LINES = [
  `\t\tFullscreenMode = ${MODE.fullscreen},`,
  `\t\tResolution = point(${MODE.width}, ${MODE.height}),`,
];
// The °C a run aborts at, set for Morgan's Dell laptop (RTX 4070), which long uncapped stretches
// crashed: the GPU, the CPU package and any dell_smm reading.
const CEILING = { GPU: 80, CPU: 90, board: 85 };
// The °C over its steady reading a sensor may start a sample at: they waver by 1 to 2.
const MARGIN = 4;
// The longest wait for that, and how long the steady readings take, in s.
const COOLING = 240;
const STEADY = 20;
// Uncapped time before a sample records, for the GPU's clocks to rise, in ms.
const WARM = 1000;
// The longest wait for a game still launching as the run ends, to stop it, in s.
const LAUNCH = 60;
const CPUFREQ = '/sys/devices/system/cpu/cpu0/cpufreq';
const UNCAPPED = '# tools/bench.ts: no frame cap while it runs, the file restored after.\n'
  + 'dxgi.maxFrameRate = 0\ndxgi.syncInterval = 0\n';

const args = process.argv.slice(2);
const mod = one(args[0]);
const flag = (name: string) => {
  const at = args.indexOf(name);

  return at >= 0 ? args[at + 1] : undefined;
};
const ROUNDS = Number(flag('--runs') ?? 10);
const STATES = (flag('--states') ?? 'on').split(',').filter(Boolean);
const ALL = ['off', ...STATES];
const bench: Bench = (await import(join(mod.dir, 'bench/bench.ts'))).default;
const LENGTH = 4000;
// The longest uncapped stretch, in ms, which dev/bench.lua enforces: 500 for a sample's overhead.
const LONGEST = WARM + Math.max(...bench.cases.map(({ ms: length = LENGTH }) => length)) + 500;

const read = (path: string) => readFileSync(path, 'utf8').trim();
const sleep = Bun.sleep;
const log = (line: string) => process.stderr.write(`${line}\n`);

function onMains(): boolean {
  const dir = '/sys/class/power_supply';

  return readdirSync(dir).some(
    name => existsSync(join(dir, name, 'online')) && read(join(dir, name, 'type')) === 'Mains'
      && read(join(dir, name, 'online')) === '1',
  );
}

const governor = () =>
  `${read(join(CPUFREQ, 'scaling_governor'))} ${read(join(CPUFREQ, 'scaling_min_freq'))}-`
  + `${read(join(CPUFREQ, 'scaling_max_freq'))} kHz`;

const sha = (bytes: Buffer) => new Bun.CryptoHasher('sha256').update(bytes).digest('hex');

// The first and last lines of LocalStorage.lua's engine options.
function optionsBlock(lines: string[]): [number, number] {
  const from = lines.indexOf('\tOptions = {');
  const to = lines.indexOf('\t},', from);

  if (from < 0 || to < 0) {
    throw new Error(`${STORAGE}: no Options table to set the display mode in`);
  }
  return [from, to];
}

const isMode = (line: string) => /^\t\t(Resolution|FullscreenMode) = /.test(line);

// The options' lines that set the display mode.
function modeLines(storage: string): string[] {
  const lines = storage.split('\n');
  const [from, to] = optionsBlock(lines);

  return lines.slice(from + 1, to).filter(isMode);
}

// The display mode they give, as "1920x1080 windowed".
function modeIn(storage: string): string {
  const mode = modeLines(storage).join('\n');
  const size = /Resolution = point\((\d+), (\d+)\)/.exec(mode);
  const fullscreen = /FullscreenMode = (\d+)/.exec(mode)?.[1];
  const kind = fullscreen === undefined
    ? 'default mode'
    : fullscreen === '0'
    ? 'windowed'
    : 'fullscreen';

  return `${size ? `${size[1]}x${size[2]}` : 'default size'} ${kind}`;
}

// LocalStorage.lua with mode, as modeLines, in place of its own.
function withMode(storage: string, mode: string[]): string {
  const lines = storage.split('\n');
  const [from, to] = optionsBlock(lines);
  const kept = lines.slice(from + 1, to).filter(line => !isMode(line));

  return [...lines.slice(0, from + 1), ...kept, ...mode, ...lines.slice(to)].join('\n');
}

// Puts back what a killed run left, with the game stopped; returns what it did. The game may have
// been played since: a cap or a mode no longer the run's stays, and so does every other option.
function recover(): string[] {
  const done: string[] = [];
  const settle = (what: string, stale: boolean, putBack: () => void) => {
    if (stale) {
      putBack();
    }
    done.push(`${what} ${stale ? 'put back' : 'changed since, kept'}`);
  };
  const left = FILES.filter(path => existsSync(backup(path)));

  for (const path of left) {
    if (!existsSync(path)) {
      renameSync(backup(path), path);
      done.push(`${basename(path)} put back whole`);
      continue;
    }

    const was = readFileSync(backup(path), 'utf8');

    if (path === CONF) {
      settle('frame cap', readFileSync(CONF, 'utf8') === UNCAPPED, () => writeFileSync(CONF, was));
    } else {
      const now = readFileSync(STORAGE, 'utf8');

      settle('display mode', modeLines(now).sort().join() === MODE_LINES.join(), () =>
        writeFileSync(STORAGE, withMode(now, modeLines(was))));
    }
    rmSync(backup(path));
  }

  return done;
}

function sh(command: string, ...rest: string[]): string {
  const out = spawnSync(command, rest, { encoding: 'utf8' });

  if (out.status !== 0) {
    throw new Error(`${command} ${rest.join(' ')}: ${out.stderr.trim() || out.stdout.trim()}`);
  }
  return out.stdout.trim();
}

// Runs a command to its end; returns its trimmed stdout, throws with its stderr on a failure.
async function exec(command: string[], stdin?: Blob): Promise<string> {
  const proc = Bun.spawn(command, { stdin: stdin ?? 'ignore', stderr: 'pipe' });
  const [out, err, status] = await Promise.all([
    new Response(proc.stdout).text(),
    new Response(proc.stderr).text(),
    proc.exited,
  ]);

  if (status !== 0) {
    const shown = command.map(part => part.split('/').pop()).join(' ');

    throw new Error(`${shown}: ${err.trim() || out.trim()}`);
  }
  return out.trim();
}

const game = (...rest: string[]) => exec([join(ROOT, 'tools/game.sh'), ...rest]);
const SM = ['bun', join(ROOT, 'tools/sm.ts')];

let asked: Promise<unknown> = Promise.resolve();

// Evaluates Lua in the game, one request at a time, all the bridge holds; unquotes a string result.
function sm(code: string): Promise<string> {
  const reply = asked.then(async () =>
    (await exec([...SM, '-'], new Blob([code]))).replace(/^"(.*)"$/s, '$1'));

  asked = reply.catch(() => {});

  return reply;
}

const smFile = (path: string) => exec([...SM, '-f', path]);

const pids = () => spawnSync('pgrep', ['-x', 'Mars.exe'], { encoding: 'utf8' }).stdout;
const isRunning = () => pids() !== '';

function gamePid(): number {
  const pid = pids().split('\n')[0];

  if (!pid) {
    throw new Error('the game is not running');
  }
  return Number(pid);
}

const xprop = (...rest: string[]) => spawnSync('xprop', rest, { encoding: 'utf8' }).stdout;

// The game's window and its workspace, undefined while there is none.
function gameWindow() {
  const lines = spawnSync('wmctrl', ['-lx'], { encoding: 'utf8' }).stdout.split('\n');
  const line = lines.find(text => text.includes(' steam_app_3215050.'));
  const [id, desktop] = line?.split(/\s+/) ?? [];

  return id ? { id, desktop: Number(desktop) } : undefined;
}

let pin: ReturnType<typeof setInterval> | undefined;

// Keeps the game's window above the others: the desktop paces the frames of a covered one.
function keepAbove() {
  pin = setInterval(() => {
    const window = gameWindow();

    if (window && !xprop('-id', window.id, '_NET_WM_STATE').includes('_NET_WM_STATE_ABOVE')) {
      spawnSync('wmctrl', ['-i', '-r', window.id, '-b', 'add,above']);
      log("the game's window pinned above the others");
    }
  }, 2000);
}

// Fails where the pin cannot help: the window minimised, or on another workspace.
function checkShown() {
  const window = gameWindow();
  // GNOME sets it at the first change of workspace.
  const desktop = Number(xprop('-root', '_NET_CURRENT_DESKTOP').split('=')[1] ?? 0);
  const away = window && window.desktop !== desktop && window.desktop !== -1;

  if (!window || away || xprop('-id', window.id, '_NET_WM_STATE').includes('_HIDDEN')) {
    throw new Error("the game's window is minimised or on another workspace, its frames held back");
  }
}

// Asks probe every interval ms until it returns a value, failing once the game is gone or after
// tries asks.
async function poll<T>(what: string, tries: number, interval: number, probe: () => Promise<T>) {
  for (let i = 0; i < tries; i++) {
    const value = await probe();

    if (value !== undefined) {
      return value;
    }
    gamePid();
    await sleep(interval);
  }
  throw new Error(`${what}: no result`);
}

// The game's CPU time, every thread, in ms.
function cpuTime(pid: number): number {
  const path = `/proc/${pid}/stat`;

  if (!existsSync(path)) {
    throw new Error('the game stopped');
  }

  const stat = readFileSync(path, 'utf8');
  const fields = stat.slice(stat.lastIndexOf(')') + 2).split(' ');

  return ((Number(fields[11]) + Number(fields[12])) * 1000) / 100;
}

// nvidia-smi's readings, every 250 ms.
const gpuSamples: { at: number; use: number; heat: number }[] = [];
let gpuProc: ReturnType<typeof Bun.spawn> | undefined;

async function watchGpu() {
  const query = '--query-gpu=utilization.gpu,temperature.gpu';

  gpuProc = Bun.spawn(['nvidia-smi', query, '--format=csv,noheader,nounits', '-lms', '250'], {
    stdout: 'pipe',
  });

  const decoder = new TextDecoder();

  for await (const chunk of gpuProc.stdout as ReadableStream<Uint8Array>) {
    for (const line of decoder.decode(chunk).split('\n').filter(Boolean)) {
      const [use, heat] = line.split(',').map(Number);

      // An unreadable temperature is no sample: watchHeat fails without new ones.
      if (Number.isFinite(heat)) {
        gpuSamples.push({ at: Date.now(), use: use!, heat: heat! });
      }
    }
  }
}

// The temperature files of the CPU package and dell_smm, by the name shown.
function sensorFiles(): Map<string, string> {
  const dir = '/sys/class/hwmon';
  const files = new Map<string, string>();

  for (const chip of readdirSync(dir).map(name => join(dir, name))) {
    const name = read(join(chip, 'name'));

    for (const file of readdirSync(chip).filter(file => /^temp\d+_input$/.test(file))) {
      const label = join(chip, file.replace('_input', '_label'));

      if (name === 'dell_smm') {
        files.set(`dell_smm ${file.slice(0, -6)}`, join(chip, file));
      } else if (name === 'coretemp' && read(label).startsWith('Package')) {
        files.set('CPU', join(chip, file));
      }
    }
  }
  if (!files.has('CPU') || files.size < 2) {
    throw new Error('no CPU package or dell_smm temperature to watch');
  }
  return files;
}

type Heat = Map<string, number>;

// One reading a second, the latest last.
const heats: Heat[] = [];
let heatTimer: ReturnType<typeof setInterval> | undefined;

const ceilingOf = (name: string) =>
  name === 'GPU' ? CEILING.GPU : name === 'CPU' ? CEILING.CPU : CEILING.board;

let sensors = new Map<string, string>();
// Whether a sample runs. dell_smm waits for its end: reading it stalls the machine about 20 ms.
let sampling = false;

// Reads the temperatures; throws at a ceiling.
function takeHeat() {
  const heat: Heat = new Map([['GPU', gpuSamples.at(-1)?.heat ?? NaN]]);
  const last = heats.at(-1);

  for (const [name, file] of sensors) {
    const held = sampling && name !== 'CPU' ? last?.get(name) : undefined;

    heat.set(name, held ?? Number(read(file)) / 1000);
  }
  heats.push(heat);
  for (const [name, value] of heat) {
    if (value >= ceilingOf(name)) {
      throw new Error(`too hot: ${name} at ${value} °C, its ceiling ${ceilingOf(name)} °C`);
    }
  }
}

// Reads the temperatures every second; its promise only ever fails, at a ceiling or on no reading.
function watchHeat(): Promise<never> {
  sensors = sensorFiles();

  return new Promise((_, reject) => {
    const from = Date.now();

    watchGpu().then(() => reject(new Error('nvidia-smi ended: no GPU temperature')), reject);
    heatTimer = setInterval(() => {
      try {
        if (Date.now() - (gpuSamples.at(-1)?.at ?? from) > 3000) {
          throw new Error('no GPU temperature for 3 s');
        }
        takeHeat();
      } catch (error) {
        reject(error);
      }
    }, 1000);
  });
}

// Each temperature's figure over some readings.
const over = (readings: Heat[], figure: (values: number[]) => number): Heat =>
  new Map([...(readings[0]?.keys() ?? [])].map(name => [
    name,
    figure(readings.map(heat => heat.get(name)!)),
  ]));

const peakOf = (readings: Heat[]) => over(readings, values => Math.max(...values));

// "GPU 57, CPU 66, dell_smm 62", the last its hottest.
function shownHeat(heat: Heat): string {
  const board = [...heat].filter(([name]) => name.startsWith('dell_smm')).map(([, value]) => value);

  return `GPU ${heat.get('GPU')}, CPU ${heat.get('CPU')}, dell_smm ${Math.max(...board)}`;
}

let steady: Heat = new Map();

// The temperatures of the capped scene, which each sample starts from.
async function measureSteady() {
  await sleep(STEADY * 1000);
  steady = over(heats.slice(-STEADY), median);
  log(`steady at the cap: ${[...steady].map(([name, value]) => `${name} ${value}`).join(', ')} °C`);
}

// Waits for every temperature to be within MARGIN of steady, over 3 s for the spikes; returns the
// seconds waited.
async function cooled(): Promise<number> {
  for (let waited = 0; waited <= COOLING; waited++) {
    const now = over(heats.slice(-3), median);

    if ([...steady].every(([name, value]) => now.get(name)! <= value + MARGIN)) {
      return waited;
    }
    await sleep(1000);
  }
  throw new Error(`the machine did not cool in ${COOLING} s: ${shownHeat(heats.at(-1)!)} °C, from `
    + `${shownHeat(steady)} at the cap`);
}

const pct = (values: number[], p: number) => {
  const s = [...values].sort((a, b) => a - b);
  return s[Math.min(s.length - 1, Math.floor((s.length * p) / 100))]!;
};
const median = (values: number[]) => pct(values, 50);
const mean = (values: number[]) => values.reduce((a, b) => a + b, 0) / values.length;
const ms = (us: number) => (us / 1000).toFixed(2);
const signed = (ratio: number) => `${ratio >= 0 ? '+' : ''}${(ratio * 100).toFixed(1)}%`;

// Puts a case and a state on the scene and samples length ms, none for 0, renewing the lease.
async function run(name: string, state: string, length: number, settle: number): Promise<Run> {
  const renewal = length
    ? setInterval(() => sm('SmrBench.Renew() return true').catch(() => {}), 1000)
    : undefined;

  sampling = length > 0;
  try {
    return await sample(name, state, length, settle);
  } finally {
    clearInterval(renewal);
    sampling = false;
    await asked;
  }
}

async function sample(name: string, state: string, length: number, settle: number): Promise<Run> {
  const pid = gamePid();

  await sm(`SmrBench.Run("${name}", "${state}", ${length}, ${settle}, ${WARM}) return true`);
  await sleep(settle + 200);
  const [cpuFrom, from] = [cpuTime(pid), Date.now()];
  await sleep(Math.max(0, length - 400));
  const [cpuTo, to] = [cpuTime(pid), Date.now()];
  // The first ask comes after the sample ends, which the bridge's pickup delays.
  await sleep(600);

  const reply = await poll(`${name} ${state}`, 50, 200, async () =>
    (await sm(
      'local r = SmrBench.result return not r and "" or r.error and "error " .. r.error'
        + ' or r.lua .. " " .. r.lua_max .. " " .. r.clock .. "|" .. r.frames',
    )) || undefined);

  if (reply.startsWith('error ')) {
    throw new Error(`${name} ${state}: ${reply.slice(6)}`);
  }

  checkShown();

  const [lua, frames] = reply.split('|');
  const [total, longest, clock] = lua!.split(' ');
  const times = frames!.split(' ').map(Number);
  const gpu = gpuSamples.filter(s => s.at >= from && s.at <= to).map(s => s.use);

  return {
    state,
    clock: clock!,
    frames: times,
    lua: Number(total),
    luaMax: Number(longest),
    cpu: ((cpuTo - cpuFrom) / (to - from)) * (mean(times) / 1000),
    gpu: gpu.length ? mean(gpu) : NaN,
  };
}

// One line per state, then each state against off, then each bar's PASS or FAIL line; returns
// whether every bar passed. runs alternate off and another state, off first and last.
function report(name: string, runs: Run[], bars: Bench['cases'][number]['bars']): boolean {
  const at = (i: number) => median(runs[i]!.frames);
  const offs = runs.flatMap((r, i) => (r.state === 'off' ? [at(i)] : []));
  const noise = median(offs.slice(1).map((next, i) => Math.abs(next / offs[i]! - 1)));
  const results = new Map<string, { cost: number; lua: number }>();

  // Each figure is the median run's, the worst frame the worst of every run.
  for (const state of ALL) {
    const own = runs.filter(r => r.state === state);
    const each = (figure: (run: Run) => number) => median(own.map(figure));

    console.log(
      `${name.padEnd(6)} ${state.padEnd(10)} ${String(own.length).padStart(2)} runs  median `
        + `${ms(each(r => median(r.frames)))} ms  p99 ${ms(each(r => pct(r.frames, 99)))} ms  `
        + `worst ${ms(Math.max(...own.flatMap(r => r.frames)))} ms  CPU `
        + `${each(r => r.cpu).toFixed(1)} ms/frame  GPU ${Math.round(each(r => r.gpu))}%`,
    );
  }

  for (const state of STATES) {
    const indices = runs.flatMap((r, i) => (r.state === state ? [i] : []));
    const costs = indices.map(i => at(i) / ((at(i - 1) + at(i + 1)) / 2) - 1);
    const cost = median(costs);
    const frames = indices.reduce((n, i) => n + runs[i]!.frames.length, 0);
    const lua = indices.reduce((n, i) => n + runs[i]!.lua, 0) / frames;
    const luaMax = Math.max(...indices.map(i => runs[i]!.luaMax));

    results.set(state, { cost, lua });
    console.log(
      `${name.padEnd(6)} ${state} against off ${signed(cost)} (runs ${signed(Math.min(...costs))} `
        + `to ${signed(Math.max(...costs))}), noise ±${(noise * 100).toFixed(1)}%; mod Lua `
        + `${lua.toFixed(1)} µs/frame, longest call ${luaMax} µs`,
    );
  }

  const gpu = mean(runs.map(r => r.gpu).filter(Number.isFinite));

  console.log(`${name.padEnd(6)} ${gpu >= 95 ? 'GPU' : 'CPU'}-bound: GPU ${Math.round(gpu)}%`);

  const on = results.get('on');

  if (!on) {
    return true;
  }

  const checks: [boolean, string][] = [];

  if (bars.cost !== undefined) {
    checks.push([on.cost <= bars.cost / 100, `frame time ≤ +${bars.cost}%: ${signed(on.cost)}`]);
  }
  if (bars.lua !== undefined) {
    checks.push([on.lua < bars.lua, `mod Lua < ${bars.lua} µs/frame: ${on.lua.toFixed(1)} µs`]);
  }
  for (const [ok, what] of checks) {
    console.log(`${ok ? 'PASS' : 'FAIL'} ${name}: ${what}`);
  }

  return checks.every(([ok]) => ok);
}

let capProc: ReturnType<typeof Bun.spawn> | undefined;

// Sends dev/bench.lua, which caps the engine, until the bridge takes it: in one process, which
// outlives a killed run to cap the game it left starting.
async function capEngine() {
  const send = 'until "$@"; do sleep 0.5; done';

  capProc = Bun.spawn(
    ['timeout', '300', 'sh', '-c', send, 'sh', ...SM, '-f', join(ROOT, 'dev/bench.lua')],
    { env: { ...process.env, SM_TIMEOUT_MS: '2000' }, stdout: 'ignore', stderr: 'ignore' },
  );
  if (await capProc.exited) {
    throw new Error('the game never answered');
  }
}

// Starts the game, capped, into the mod's scene, checks its display mode and prints the setup.
async function prepare() {
  await game('start');
  keepAbove();
  await capEngine();
  log(`the game's start: ${shownHeat(heats[0]!)} °C, peak ${shownHeat(peakOf(heats))} °C`);
  await game('wait', '300');
  await game('fixture');
  await smFile(join(ROOT, 'dev/play.lua'));
  await sm('SmrPlay.Begin("pause") return true');
  await sm(`SmrBench.longest = ${LONGEST} return true`);
  for (const file of bench.scene) {
    await smFile(join(mod.dir, file));
  }

  const ready = await poll('the scene', 120, 1000, async () => {
    const state = await sm(
      'return SmrBench.error and "error " .. SmrBench.error or tostring(SmrBench.ready)',
    );

    return state === 'false' ? undefined : state;
  });
  if (ready !== 'true') {
    throw new Error(`the scene: ${ready}`);
  }
  const display = await sm(
    'local w, h = UIL.GetScreenSize():xy() return w .. "x" .. h .. " " .. FullscreenMode()',
  );
  const mode = `${MODE.width}x${MODE.height} ${MODE.fullscreen}`;

  if (display !== mode) {
    throw new Error(`the game shows ${display} (size, fullscreen mode), not the reference ${mode}`);
  }

  const setup = await sm(
    'local o = EngineOptions return string.format("preset %s (shadows %s, upscaling %s)", '
      + 'o.VideoPreset, o.Shadows, o.Upscaling)',
  );
  const gpu = sh('nvidia-smi', '--query-gpu=name,driver_version', '--format=csv,noheader');

  console.log(
    `${mod.title}, ${new Date().toISOString().slice(0, 10)}: ${MODE.width}x${MODE.height} `
      + `windowed, ${setup}; ${gpu}; on mains; CPU pinned at 2.0 GHz; frame rate uncapped during `
      + `samples, at most ${LONGEST / 1000} s at a time`,
  );
}

// Runs each case, a shot per state first, and reports it; returns whether every bar passed.
async function measure(): Promise<boolean> {
  const round = STATES.length ? STATES.flatMap(state => [state, 'off']) : ['off'];
  const order = ['off', ...Array.from({ length: ROUNDS }, () => round).flat()];
  let passed = true;

  await measureSteady();
  for (const { name, ms: length = LENGTH, settle = 1000, bars } of bench.cases) {
    for (const state of ALL) {
      await run(name, state, 0, settle);
      log(`${name} ${state}: ${await game('shot', `bench-${name}-${state}`)}`);
    }

    const runs: Run[] = [];

    for (const [i, state] of order.entries()) {
      const waited = await cooled();
      const from = heats.length - 1;
      const result = await run(name, state, length, settle);

      takeHeat();

      const [start, peak] = [heats[from]!, peakOf(heats.slice(from))];

      runs.push(result);
      log(
        `${name} ${state} ${i + 1}/${order.length}: ${ms(median(result.frames))} ms, `
          + `game time ${result.clock}, mod Lua ${result.lua} µs; ${shownHeat(start)} °C after `
          + `${waited} s, peak ${shownHeat(peak)} °C`,
      );
    }

    passed = report(name, runs, bars) && passed;
  }

  return passed;
}

async function main() {
  if (!onMains()) {
    console.error('on battery: plug the laptop in, the benchmark runs on mains only');
    process.exitCode = 2;
    return;
  }

  // Stopped first: the game writes LocalStorage.lua.
  sh(join(ROOT, 'tools/game.sh'), 'stop');

  // The CPU first: recover deletes the backups, a killed run's only trace.
  if (FILES.some(path => existsSync(backup(path)))) {
    sh('cpupin', 'off');
    log(`after a killed run: cpupin off; ${recover().join('; ')}`);
  }
  if (!existsSync(CONF)) {
    console.error(`no ${CONF}: write its frame cap back first (docs/agents/game.md)`);
    process.exitCode = 1;
    return;
  }
  if (!existsSync(STORAGE)) {
    console.error(`no ${STORAGE}: start the game once, which writes it`);
    process.exitCode = 1;
    return;
  }

  const saved = new Map(FILES.map(path => [path, readFileSync(path)]));
  const before = governor();
  const modeOf = () => {
    try {
      return modeIn(readFileSync(STORAGE, 'utf8'));
    } catch (error) {
      return (error as Error).message;
    }
  };
  const mode = modeOf();
  let restored = false;
  let started = false;

  const restore = () => {
    if (restored) {
      return;
    }
    restored = true;
    gpuProc?.kill();
    clearInterval(heatTimer);
    clearInterval(pin);
    capProc?.kill();

    const errors: string[] = [];
    const attempt = (what: () => unknown) => {
      try {
        what();
      } catch (error) {
        errors.push((error as Error).message);
      }
    };

    // The cap first, for a game still starting to read. Then the CPU, ahead of the wait to stop
    // that game: a kill meanwhile leaves the backups.
    attempt(() => writeFileSync(CONF, saved.get(CONF)!));
    attempt(() => sh('cpupin', 'off'));
    if (started) {
      for (let i = 0; capProc?.exitCode !== 0 && !isRunning() && i < LAUNCH; i++) {
        Bun.sleepSync(1000);
      }
      attempt(() => sh(join(ROOT, 'tools/game.sh'), 'stop'));
    }
    for (const [path, bytes] of saved) {
      attempt(() => {
        writeFileSync(path, bytes);
        rmSync(backup(path), { force: true });
      });
    }

    const files = FILES.map(path => {
      const back = readFileSync(path);
      const was = saved.get(path)!;

      return `${basename(path)} ${sha(back).slice(0, 12)} (was ${sha(was).slice(0, 12)}, `
        + `${back.equals(was) ? 'identical' : 'DIFFERS'})`;
    });

    log(
      `restored: governor ${governor()} (was ${before}); ${files.join('; ')}; display mode `
        + `${modeOf()} (was ${mode})`,
    );
    for (const error of errors) {
      log(`restore failed: ${error}`);
    }
  };

  for (const signal of ['SIGINT', 'SIGTERM', 'SIGHUP'] as const) {
    process.on(signal, () => {
      log(`${signal}: stopping`);
      restore();
      process.exitCode = 130;
      process.exit();
    });
  }

  try {
    const files = FILES.map(path => `${basename(path)} ${sha(saved.get(path)!).slice(0, 12)}`);

    log(`before: governor ${before}; ${files.join('; ')}; display mode ${mode}`);

    const storage = withMode(saved.get(STORAGE)!.toString('utf8'), MODE_LINES);

    for (const [path, bytes] of saved) {
      writeFileSync(backup(path), bytes);
    }
    writeFileSync(CONF, UNCAPPED);
    writeFileSync(STORAGE, storage);
    sh('cpupin', 'performance', '2.0GHz', '2.0GHz');
    log(`pinned: governor ${governor()}; display mode ${modeOf()}`);
    started = true;

    const passed = await Promise.race([watchHeat(), prepare().then(measure)]);

    process.exitCode = passed ? 0 : 1;
  } catch (error) {
    log(`FAIL bench: ${(error as Error).message}`);
    process.exitCode = 1;
    // The cap first: the game can take a while to stop.
    await Promise.race([exec([...SM, 'SmrBench.Cap()']).catch(() => {}), sleep(2000)]);
  } finally {
    restore();
  }
  // What the failure left running ends with it.
  process.exit();
}

await main();
