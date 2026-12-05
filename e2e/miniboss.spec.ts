/** Мини-босс главы I «Матка Тлени»: пробуждение, удар по площади, отпочкование, награда, не возрождается. */
import { expect, test, type Page } from '@playwright/test';
import { openGame, startNewGame, state, teleport } from './helpers';

const A = (page: Page, fn: string, arg?: unknown) =>
  page.evaluate(([f, a]) => new Function('A', 'arg', f)((window as any).__ashen, a), [fn, arg] as const);
const game = 'const g = A.game.scene.getScene("Game");';
const frames = (page: Page, n: number) => A(page, 'A.pauseLoop(); A.stepLogic(arg); A.resumeLoop()', n);
const mother = `${game} const m = g.enemies.find(e => e.def.type === 'broodmother');`;

test.beforeEach(async ({ page }) => {
  await openGame(page);
  await startNewGame(page);
  await A(page, 'A.cheats.godMode(true)');
});

test('Матка Тлени просыпается, когда видит героя, и показывает полосу здоровья', async ({ page }) => {
  expect(await A(page, `${mother} return m.aiState`)).toBe('idle');
  await teleport(page, 24, 18);
  await frames(page, 10);
  expect((await state(page)).boss?.name).toBe('Матка Тлени');
  expect(await A(page, `${mother} return m.activated`)).toBe(true);
});

test('удар по площади нельзя парировать: в окне парирования он только блокируется', async ({ page }) => {
  await A(page, 'A.cheats.godMode(false)');
  await teleport(page, 24, 18);
  await frames(page, 5);
  const r = (await A(page, `${mother}
    g.player.facing = 'right';
    g.player.guardTime = 0; // защита только поднята — окно парирования открыто
    const st0 = g.player.stamina;
    const ok = g.damagePlayer(14, m.cx, m.cy, { parryable: false, source: m });
    return { ok, spent: st0 - g.player.stamina, posture: m.posture.value, state: m.aiState };`)) as any;
  expect(r.ok).toBe(true);
  expect(r.spent).toBeGreaterThan(20); // удар принят на щит
  expect(r.posture).toBe(0); // парирования не было — стойка Матки цела
  expect(r.state).not.toBe('stagger');
  // Тот же удар, но парируемый, — бьёт по стойке.
  const p = (await A(page, `${mother}
    g.player.guardTime = 0;
    g.player.invuln = 0;
    g.damagePlayer(14, m.cx, m.cy, { source: m });
    return m.posture.value;`)) as number;
  expect(p).toBeGreaterThan(0);
});

test('сломанная стойка — оглушение и два новых слизня', async ({ page }) => {
  await teleport(page, 24, 18);
  await frames(page, 5);
  const before = (await state(page)).enemies.filter((e: any) => e.type === 'slime').length;
  await A(page, `${mother} m.breakPosture()`);
  await frames(page, 2);
  const s = await state(page);
  expect(s.enemies.find((e: any) => e.type === 'broodmother').state).toBe('stagger');
  expect(s.enemies.filter((e: any) => e.type === 'slime').length).toBe(before + 2);
});

test('победа: осколок сосуда, достижение, после перезапуска не возрождается', async ({ page }) => {
  await teleport(page, 24, 18);
  await frames(page, 5);
  await A(page, `${mother} const killed = m.takeHit(99999, g.player.x, g.player.y); if (killed) g.killEnemy(m);`);
  await frames(page, 30);
  expect((await state(page)).boss).toBeNull();
  expect(await A(page, 'return !!A.session.profile.unlocked.broodbane')).toBe(true);
  await A(page, `${game} const p = g.items.group.getChildren().find(c => c.getData('kind') === 'vessel' && String(c.getData('id')).startsWith('vessel-M')); g.player.body.reset(p.x, p.y - 3)`);
  await frames(page, 5);
  expect((await state(page)).flaskMax).toBe(4);
  await A(page, 'A.game.scene.getScene("Game").scene.restart()');
  await frames(page, 5);
  expect((await state(page)).enemies.some((e: any) => e.type === 'broodmother')).toBe(false);
});

test('несобранный осколок сосуда Матки ждёт на месте после перезапуска; подбирается один раз', async ({ page }) => {
  await teleport(page, 24, 18);
  await frames(page, 5);
  await A(page, `${mother} const killed = m.takeHit(99999, g.player.x, g.player.y); if (killed) g.killEnemy(m);`);
  await frames(page, 10);
  await A(page, 'A.game.scene.getScene("Game").scene.restart()');
  await expect.poll(() => A(page, `${game} return g.sys.settings.status === 5`)).toBe(true);
  await frames(page, 5);
  const vessel = `${game} return g.items.group.getChildren().filter(c => String(c.getData('id')).startsWith('vessel-M')).length`;
  expect(await A(page, vessel)).toBe(1);
  await A(page, `${game} const p = g.items.group.getChildren().find(c => String(c.getData('id')).startsWith('vessel-M')); p.setData('readyAt', 0); g.items.collect(p)`);
  expect((await state(page)).flaskMax).toBe(4);
  await A(page, 'A.game.scene.getScene("Game").scene.restart()');
  await expect.poll(() => A(page, `${game} return g.sys.settings.status === 5`)).toBe(true);
  await frames(page, 5);
  expect(await A(page, vessel)).toBe(0);
});
