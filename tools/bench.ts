#!/usr/bin/env bun
// Measures what a mod costs a player: frame time with the mod on against off in the same scene and
// camera, runs interleaved (off, on, off, ..., off) so drift and heat cancel, each on run against
// the off runs either side, the noise as each off run against the next.
//
//   bun tools/bench.ts <mod> [--runs N] [--states on,...]
//
// Refuses to run on battery. Pins the CPU (cpupin performance 2.0GHz 2.0GHz), lifts dxvk.conf's
// frame cap, restarts the game into the fixture, sets hr.MaxFps = 0, builds the mod's scene
// (dev/bench.lua, then mods/<mod>/bench/bench.ts's scene files) and runs its cases. On every exit
// (a failure, a signal, the game gone) it runs cpupin off, writes dxvk.conf back byte for byte and
// stops the game; a run killed outright leaves dxvk.conf's backup, which the next start puts back
// before running cpupin off. --states names the states run against off, each N times (on, 10),
// which the mod's scene defines; the bars hold on alone. An empty --states runs off alone, for a
// game with the mod not loaded. Exit 1 on a failed bar or a failure, 2 on battery.

import { spawnSync } from 'node:child_process';
import { existsSync, readdirSync, readFileSync, renameSync, rmSync, writeFileSync } from 'node:fs';
import { join } from 'node:path';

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
const BACKUP = `${CONF}.bench`;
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

// Evaluates Lua in the game (tools/sm.ts); a string result comes back unquoted.
const sm = async (code: string) =>
  (await exec([...SM, '-'], new Blob([code]))).replace(/^"(.*)"$/s, '$1');

const smFile = (path: string) => exec([...SM, '-f', path]);

function gamePid(): number {
  const pid = spawnSync('pgrep', ['-x', 'Mars.exe'], { encoding: 'utf8' }).stdout.split('\n')[0];

  if (!pid) {
    throw new Error('the game is not running');
  }
  return Number(pid);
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

// GPU use samples, { at, use }, from nvidia-smi every 250 ms while the runs go.
const gpuSamples: { at: number; use: number }[] = [];
let gpuProc: ReturnType<typeof Bun.spawn> | undefined;

async function watchGpu() {
  try {
    gpuProc = Bun.spawn(
      ['nvidia-smi', '--query-gpu=utilization.gpu', '--format=csv,noheader,nounits', '-lms', '250'],
      { stdout: 'pipe' },
    );
    const decoder = new TextDecoder();

    for await (const chunk of gpuProc.stdout as ReadableStream<Uint8Array>) {
      for (const line of decoder.decode(chunk).split('\n').filter(Boolean)) {
        gpuSamples.push({ at: Date.now(), use: Number(line) });
      }
    }
  } catch (error) {
    log(`no GPU use: ${(error as Error).message}`);
  }
}

const pct = (values: number[], p: number) => {
  const s = [...values].sort((a, b) => a - b);
  return s[Math.min(s.length - 1, Math.floor((s.length * p) / 100))]!;
};
const median = (values: number[]) => pct(values, 50);
const mean = (values: number[]) => values.reduce((a, b) => a + b, 0) / values.length;
const ms = (us: number) => (us / 1000).toFixed(2);
const signed = (ratio: number) => `${ratio >= 0 ? '+' : ''}${(ratio * 100).toFixed(1)}%`;

async function run(name: string, state: string, length: number, settle: number): Promise<Run> {
  const pid = gamePid();

  await sm(`SmrBench.Run("${name}", "${state}", ${length}, ${settle}) return true`);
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

// Restarts the game uncapped into the fixture, builds the mod's scene and prints the setup line.
async function prepare() {
  await game('stop');
  await game('start');
  await game('wait', '300');
  await game('fixture');
  await smFile(join(ROOT, 'dev/play.lua'));
  await sm('SmrPlay.Begin("pause") return true');
  await smFile(join(ROOT, 'dev/bench.lua'));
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
  await sm('hr.MaxFps = 0 return true');

  const setup = await sm(
    'local o = EngineOptions return string.format("%dx%d %s, preset %s (shadows %s, '
      + 'upscaling %s)", o.Resolution:x(), o.Resolution:y(), o.FullscreenMode == 0 and '
      + '"windowed" or "fullscreen", o.VideoPreset, o.Shadows, o.Upscaling)',
  );
  const gpu = sh('nvidia-smi', '--query-gpu=name,driver_version', '--format=csv,noheader');

  console.log(
    `${mod.title}, ${new Date().toISOString().slice(0, 10)}: ${setup}; ${gpu}; on mains; `
      + `CPU pinned at 2.0 GHz; frame rate uncapped`,
  );
}

// Runs each case, a shot per state first, and reports it; returns whether every bar passed.
async function measure(): Promise<boolean> {
  const round = STATES.length ? STATES.flatMap(state => [state, 'off']) : ['off'];
  const order = ['off', ...Array.from({ length: ROUNDS }, () => round).flat()];
  let passed = true;

  void watchGpu();
  for (const { name, ms: length = 5000, settle = 1000, bars } of bench.cases) {
    for (const state of ALL) {
      await run(name, state, 0, settle);
      log(`${name} ${state}: ${await game('shot', `bench-${name}-${state}`)}`);
    }

    const runs: Run[] = [];

    for (const [i, state] of order.entries()) {
      const result = await run(name, state, length, settle);

      runs.push(result);
      log(
        `${name} ${state} ${i + 1}/${order.length}: ${ms(median(result.frames))} ms, `
          + `game time ${result.clock}, mod Lua ${result.lua} µs`,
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
  if (existsSync(BACKUP)) {
    renameSync(BACKUP, CONF);
    sh('cpupin', 'off');
    log('a killed run left the frame cap lifted: dxvk.conf put back from its backup, cpupin off');
  }
  if (!existsSync(CONF)) {
    console.error(`no ${CONF}: write its frame cap back first (docs/agents/game.md)`);
    process.exitCode = 1;
    return;
  }

  const conf = readFileSync(CONF);
  const before = governor();
  let restored = false;
  let started = false;

  const restore = () => {
    if (restored) {
      return;
    }
    restored = true;
    gpuProc?.kill();

    const errors: string[] = [];
    const attempt = (what: () => unknown) => {
      try {
        what();
      } catch (error) {
        errors.push((error as Error).message);
      }
    };

    attempt(() => {
      writeFileSync(CONF, conf);
      rmSync(BACKUP, { force: true });
    });
    attempt(() => sh('cpupin', 'off'));
    if (started) {
      attempt(() => sh(join(ROOT, 'tools/game.sh'), 'stop'));
    }

    const back = readFileSync(CONF);

    log(
      `restored: governor ${governor()} (was ${before}); dxvk.conf ${sha(back).slice(0, 12)} `
        + `(was ${sha(conf).slice(0, 12)}, ${back.equals(conf) ? 'identical' : 'DIFFERS'})`,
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
    log(`before: governor ${before}; dxvk.conf ${sha(conf).slice(0, 12)}`);
    writeFileSync(BACKUP, conf);
    writeFileSync(CONF, UNCAPPED);
    sh('cpupin', 'performance', '2.0GHz', '2.0GHz');
    log(`pinned: governor ${governor()}`);
    started = true;
    await prepare();
    process.exitCode = (await measure()) ? 0 : 1;
  } catch (error) {
    log(`FAIL bench: ${(error as Error).message}`);
    process.exitCode = 1;
  } finally {
    restore();
  }
}

await main();
