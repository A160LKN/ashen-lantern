/** Пепельный рыцарь (глава III): щит спереди держит лёгкие удары, тяжёлый выбивает, со спины — бонус. */
import { expect, test, type Page } from '@playwright/test';
import { openGame, startNewGame, waitForScene } from './helpers';

const A = (page: Page, fn: string, arg?: unknown) =>
  page.evaluate(([f, a]) => new Function('A', 'arg', f)((window as any).__ashen, a), [fn, arg] as const);

/** Ставит героя слева от рыцаря у старта цитадели, поворачивает щит и бьёт вправо. */
const strike = (page: Page, o: { rel: number; heavy: boolean }) =>
  A(
    page,
    `A.pauseLoop();
    const g = A.game.scene.getScene("Game");
    const k = g.enemies.filter(e => e.def.type === 'ashknight').sort((a, b) => Math.hypot(a.cx - 72, a.cy - 389) - Math.hypot(b.cx - 72, b.cy - 389))[0];
    k.fsm.set('idle'); k.shieldDown = 0; k.posture.value = 0; k.hp = k.maxHp;
    g.player.body.reset(k.cx - 14, k.cy - 1);
    // Щит относительно направления на героя: 0 — смотрит на героя, π — спиной, π/2 — боком.
    k.shieldAngle = Math.atan2(g.player.feetY - 4 - k.cy, g.player.x - k.cx) + arg.rel;
    const hp0 = k.hp;
    // Первые два вызова — шанс крита и разброс урона: без крита, множитель 1. Дальше — настоящий генератор
    // (Phaser строит из него ключи текстур надписей, постоянное значение их бы склеило).
    const rnd = Math.random; let n = 0; Math.random = () => (n++ < 2 ? 0.5 : rnd());
    g.playerStrike({ angle: 0, combo: 0, heavy: arg.heavy });
    Math.random = rnd;
    const r = { lost: hp0 - k.hp, posture: k.posture.value, down: k.shieldDown, state: k.aiState };
    A.resumeLoop();
    return r;`,
    o,
  ) as Promise<{ lost: number; posture: number; down: number; state: string }>;

test.beforeEach(async ({ page }) => {
  await openGame(page);
  await startNewGame(page);
  await A(page, 'A.cheats.godMode(true); A.cheats.loadLevel(2)');
  await waitForScene(page, 'Game');
  // Ждём, пока перезапущенная сцена полностью встанет (статус RUNNING = 5) и уровень — цитадель.
  await expect
    .poll(() =>
      A(page, 'const g = A.game.scene.getScene("Game"); return g.sys.settings.status === 5 && A.state().levelIndex === 2 && g.enemies.filter(e => e.def.type === "ashknight").length'),
    )
    .toBe(3);
  await page.waitForTimeout(800); // затемнение при входе на уровень
});

test('лёгкий удар в щит не ранит, но копит стойку', async ({ page }) => {
  const r = await strike(page, { rel: 0, heavy: false });
  expect(r.lost).toBe(0);
  expect(r.posture).toBeGreaterThan(0);
  expect(r.down).toBe(0);
});

test('тяжёлый удар выбивает щит и проходит с уменьшенным уроном', async ({ page }) => {
  const r = await strike(page, { rel: 0, heavy: true });
  expect(r.lost).toBeGreaterThan(0);
  expect(r.down).toBeGreaterThan(2000);
  // Пока щит выбит, лёгкий удар спереди проходит.
  const again = (await A(page, `const g = A.game.scene.getScene("Game");
    const k = g.enemies.find(e => e.def.type === 'ashknight' && e.shieldDown > 0);
    k.fsm.set('idle'); const hp0 = k.hp; g.player.body.reset(k.cx - 14, k.cy - 1);
    g.playerStrike({ angle: 0, combo: 0, heavy: false }); return hp0 - k.hp;`)) as number;
  expect(again).toBeGreaterThan(0);
});

test('удар со спины сильнее удара в незащищённый бок', async ({ page }) => {
  const back = await strike(page, { rel: Math.PI, heavy: false });
  const side = await strike(page, { rel: Math.PI / 2, heavy: false });
  expect(side.lost).toBeGreaterThan(0);
  expect(back.lost).toBeGreaterThan(side.lost * 1.1);
  expect(back.posture).toBeGreaterThan(side.posture);
});
