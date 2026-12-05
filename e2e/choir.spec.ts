/** Мини-босс главы II «Хор Летописцев»: общий пробуждение и полоса, удары по очереди, парирование оглушает всех, награда. */
import { expect, test, type Page } from '@playwright/test';
import { openGame, startNewGame, state, teleport, waitForScene } from './helpers';

const A = (page: Page, fn: string, arg?: unknown) =>
  page.evaluate(([f, a]) => new Function('A', 'arg', f)((window as any).__ashen, a), [fn, arg] as const);
const game = 'const g = A.game.scene.getScene("Game");';
const choir = `${game} const ms = g.enemies.filter(e => e.def.type === 'chronicler');`;
const frames = (page: Page, n: number) => A(page, 'A.pauseLoop(); A.stepLogic(arg); A.resumeLoop()', n);

test.beforeEach(async ({ page }) => {
  await openGame(page);
  await startNewGame(page);
  await A(page, 'A.cheats.godMode(true); A.cheats.loadLevel(1)');
  await waitForScene(page, 'Game');
  await expect
    .poll(() => A(page, `${choir} return g.sys.settings.status === 5 && A.state().levelIndex === 1 && ms.length`))
    .toBe(3);
  await page.waitForTimeout(800);
  await teleport(page, 20, 13); // хор — в верхнем зале склепа (20,10)
  await frames(page, 10);
});

test('хор просыпается целиком и показывает общую полосу здоровья', async ({ page }) => {
  const s = await state(page);
  expect(s.boss?.name).toBe('Хор Летописцев');
  expect(s.boss?.max).toBeGreaterThan(100);
  expect(await A(page, `${choir} return ms.every(m => m.aiState !== 'idle' && m.aiState !== 'patrol')`)).toBe(true);
});

test('летописцы бьют строго по очереди', async ({ page }) => {
  const r = (await A(page, `${choir} A.pauseLoop();
    let most = 0; const who = new Set();
    for (let i = 0; i < 480; i++) {
      A.stepLogic(1);
      const atk = ms.filter(m => !m.dead && m.aiState === 'attack');
      most = Math.max(most, atk.length);
      atk.forEach(m => who.add(ms.indexOf(m)));
    }
    A.resumeLoop();
    return { most, voices: who.size };`)) as { most: number; voices: number };
  expect(r.most).toBe(1);
  expect(r.voices).toBeGreaterThanOrEqual(2);
});

test('парирование одного голоса оглушает весь хор', async ({ page }) => {
  const states = await A(page, `${choir} A.pauseLoop();
    const m = ms[0];
    g.player.facing = m.cx < g.player.x ? 'left' : 'right';
    g.player.guardTime = 0;
    g.damagePlayer(10, m.cx, m.cy, { source: m });
    const out = ms.map(x => x.aiState);
    A.resumeLoop(); return out;`);
  expect(states).toEqual(['stagger', 'stagger', 'stagger']);
});

test('победа: осколок сосуда, достижение, хор не возрождается', async ({ page }) => {
  await A(page, `${choir} for (const m of ms) { if (m.takeHit(99999, g.player.x, g.player.y)) g.killEnemy(m); }`);
  await frames(page, 30);
  expect((await state(page)).boss).toBeNull();
  expect(await A(page, 'return !!A.session.profile.unlocked.silence')).toBe(true);
  const flask0 = (await state(page)).flaskMax;
  // Подбираем только сосуд: герой не идёт к нему, иначе мог бы заодно подобрать лежащий рядом фонарь Хора.
  await A(page, `${game} const p = g.items.group.getChildren().find(c => c.getData('kind') === 'vessel' && String(c.getData('id')).startsWith('vessel-C')); p.setData('readyAt', 0); g.items.collect(p)`);
  await frames(page, 5);
  expect((await state(page)).flaskMax).toBe(flask0 + 1);
  await A(page, 'A.game.scene.getScene("Game").scene.restart()');
  await expect.poll(() => A(page, `${game} return g.sys.settings.status === 5`)).toBe(true);
  await frames(page, 5);
  expect((await state(page)).enemies.some((e: any) => e.type === 'chronicler')).toBe(false);
  // Фонарь Хора не подобран до перезапуска — он ждёт на месте, а сосуд второй раз не появляется.
  const drops = await A(page, `${game} return g.items.group.getChildren().map(c => String(c.getData('id')))`);
  expect(drops.filter((id: string) => id.startsWith('gear-C'))).toHaveLength(1);
  expect(drops.filter((id: string) => id.startsWith('vessel-C'))).toHaveLength(0);
  await A(page, `${game} const p = g.items.group.getChildren().find(c => String(c.getData('id')).startsWith('gear-C')); g.player.body.reset(p.x, p.y - 3)`);
  await frames(page, 5);
  expect(await A(page, 'return A.session.data.gear.lanterns')).toEqual(['old', 'choir']);
});
