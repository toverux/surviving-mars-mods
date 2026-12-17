// Train Lights' benchmark (tools/bench.ts): the scene is bench/scene.lua. The bars are the spec's,
// the day one the user's.
import type { Bench } from '../../../tools/bench.ts';

export default {
  scene: ['smoke/line.lua', 'bench/scene.lua'],
  cases: [
    { name: 'day', bars: { cost: 0.5 } },
    { name: 'night', bars: { cost: 5, lua: 100 } },
    { name: 'dusk', settle: 2000, ms: 4500, bars: { lua: 100 } },
  ],
} satisfies Bench;
