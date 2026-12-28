/* eslint-disable no-console -- command line tool */
// Paper test of the lantern in combat: looks for a lantern state that is always best.
// Throwaway model for phase 2; the real engine replaces it. Run: node tools/paper-test/lantern.mjs
const N = 4000;
function rng(seed) { let a = seed >>> 0; return () => { a = (a + 0x6d2b79f5) | 0; let t = Math.imul(a ^ (a >>> 15), 1 | a); t = (t + Math.imul(t ^ (t >>> 7), 61 | t)) ^ t; return ((t ^ (t >>> 14)) >>> 0) / 4294967296; }; }

export const RULES = {
  fuelPerRound: { shut: 0, low: 1, open: 5 },
  flareCost: 30,
  heroHit: { shut: -0.3, low: 0, open: 0.1 },
  enemyHit: { shut: -0.2, low: -0.05, open: 0.1 },
  // Damage kept after defending: nothing known, general intent, exact target.
  defend: { shut: 0.85, low: 0.35, open: 0.25 },
  heroDamage: 11, weakBonus: 1.35,
};

// parts: integrity to remove a threat ("arm") and to win ("core").
const ENEMIES = {
  bone_guard: { count: 1, core: 46, arm: 20, hit: 0.8, light: 11, heavy: 28, heavyEvery: 3, weak: true, react: {} },
  lamplighter: { count: 1, core: 40, arm: 18, hit: 0.8, light: 10, heavy: 22, heavyEvery: 3, weak: true, steals: true, react: { shut: 0.65 } },
  brood: { count: 1, core: 58, arm: 24, hit: 0.75, light: 9, heavy: 24, heavyEvery: 2, weak: true, react: { open: 0.7, shut: 1.15 } },
  listeners: { count: 3, core: 15, arm: 99, hit: 0.7, light: 6, heavy: 6, heavyEvery: 99, weak: false, react: { open: 1.35, shut: 0.65 } },
};

function fight(type, policy, fuel, r) {
  const E = ENEMIES[type]; const foes = Array.from({ length: E.count }, () => ({ core: E.core, arm: E.arm }));
  let blood = 100, spent = 0, round = 0, stolen = 0, flare = false;
  while (blood > 0 && foes.some((f) => f.core > 0) && round < 40) {
    round++;
    const heavyNow = round % E.heavyEvery === 0;
    let state = policy({ type, round, heavyNow, fuel: fuel - spent });
    if (state === 'flare') { if (flare || fuel - spent < RULES.flareCost) state = 'open'; else { flare = true; spent += RULES.flareCost; } }
    const flaring = state === 'flare'; if (flaring) state = 'open';
    if (E.steals && foes[0].arm > 0 && state === 'open') { state = stolen % 2 ? 'shut' : 'low'; stolen++; spent += Math.min(5, fuel - spent); }
    if (fuel - spent < RULES.fuelPerRound[state]) state = 'shut';
    spent += RULES.fuelPerRound[state];
    const defending = heavyNow && state !== 'shut';
    const f = foes.find((x) => x.core > 0);
    if (!defending || flaring) {
      if (r() < 0.85 + RULES.heroHit[state]) {
        const dmg = RULES.heroDamage * (0.85 + r() * 0.3) * (state === 'open' && E.weak ? RULES.weakBonus : 1);
        if (E.steals && f.arm > 0 && state !== 'shut') f.arm -= dmg; else f.core -= dmg;
      }
    }
    if (flaring) continue;
    for (const foe of foes) if (foe.core > 0 && r() < E.hit + RULES.enemyHit[state]) {
      let d = (heavyNow ? E.heavy : E.light) * (0.85 + r() * 0.3) * (E.react[state] ?? 1);
      if (heavyNow) d *= defending ? RULES.defend[state] : 1;
      blood -= d;
    }
  }
  return { win: blood > 0 && !foes.some((f) => f.core > 0), blood: Math.max(0, blood), spent, round };
}

const POLICIES = {
  'always shut': () => 'shut', 'always low': () => 'low', 'always open': () => 'open',
  'open on heavy': ({ heavyNow }) => (heavyNow ? 'open' : 'low'),
  'reads the enemy': ({ type, heavyNow }) => type === 'listeners' || type === 'lamplighter' ? 'shut' : type === 'brood' ? 'open' : heavyNow ? 'open' : 'low',
  'flare first': ({ round }) => (round === 1 ? 'flare' : 'low'),
};
console.log('enemy        policy            win%  bloodLost  fuel  rounds');
for (const type of Object.keys(ENEMIES)) for (const [name, p] of Object.entries(POLICIES)) {
  const r = rng(7); let w = 0, b = 0, s = 0, n = 0;
  for (let i = 0; i < N; i++) { const x = fight(type, p, 60, r); w += x.win; b += 100 - x.blood; s += x.spent; n += x.round; }
  console.log(type.padEnd(12), name.padEnd(16), String(Math.round((w / N) * 100)).padStart(4), (b / N).toFixed(0).padStart(9), (s / N).toFixed(0).padStart(7), (n / N).toFixed(1).padStart(6));
}
// Expedition: all four fights, 60 fuel in total, 35 blood treated between fights.
console.log('\nexpedition of four fights, 60 fuel');
for (const [name, p] of Object.entries(POLICIES)) {
  const r = rng(11); let ok = 0, fuelLeft = 0;
  for (let i = 0; i < N; i++) {
    let fuel = 60, blood = 100, alive = true;
    for (const type of Object.keys(ENEMIES).sort(() => r() - 0.5)) {
      const x = fight(type, p, fuel, r); fuel -= x.spent; blood -= 100 - x.blood; if (blood <= 0 || !x.win) { alive = false; break; } blood = Math.min(100, blood + 35);
    }
    if (alive) { ok++; fuelLeft += fuel; }
  }
  console.log(name.padEnd(16), String(Math.round((ok / N) * 100)).padStart(4) + '%', 'fuel left', ok ? (fuelLeft / ok).toFixed(0) : '-');
}
