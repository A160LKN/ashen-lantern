/** Шорткаты и стены-иллюзии: рычаг поднимает решётку навсегда, иллюзорная стена рассыпается от удара. */
import { expect, test, type Page } from '@playwright/test';
import { openGame, startNewGame, state, teleport, waitForScene } from './helpers';

const A = (page: Page, fn: string, arg?: unknown) =>
  page.evaluate(([f, a]) => new Function('A', 'arg', f)((window as any).__ashen, a), [fn, arg] as const);
const game = 'const g = A.game.scene.getScene("Game");';
const frames = (page: Page, n: number) => A(page, 'A.pauseLoop(); A.stepLogic(arg); A.resumeLoop()', n);

async function load(page: Page, index: number): Promise<void> {
  await A(page, `A.cheats.godMode(true); A.cheats.loadLevel(${index})`);
  await waitForScene(page, 'Game');
  await expect.poll(() => A(page, `${game} return g.sys.settings.status === 5 && A.state().levelIndex === ${index}`)).toBe(true);
  await page.waitForTimeout(800);
}

async function restart(page: Page): Promise<void> {
  await A(page, 'A.game.scene.getScene("Game").scene.restart()');
  await expect.poll(() => A(page, `${game} return g.sys.settings.status === 5 && g.time.now > 0`)).toBe(true);
  await frames(page, 5);
}

test.beforeEach(async ({ page }) => {
  await openGame(page);
  await startNewGame(page);
});

test('цитадель: решётку не поднять со стороны святилища, рычаг открывает её навсегда', async ({ page }) => {
  await load(page, 2);
  const gateSolid = `${game} return g.grid.solid[19 * g.grid.w + 6] === 1`;
  expect(await A(page, gateSolid)).toBe(true);
  await teleport(page, 6, 20); // в проходе под решёткой, со стороны святилища
  await expect.poll(async () => (await state(page)).prompt).toBe('Решётка поднимается с другой стороны');
  await page.keyboard.press('KeyE');
  await frames(page, 3);
  expect(await A(page, gateSolid)).toBe(true);

  await teleport(page, 8, 18); // рядом с рычагом в западном крыле
  await expect.poll(async () => (await state(page)).prompt).toBe('Потянуть рычаг');
  await page.keyboard.press('KeyE');
  await expect.poll(() => A(page, gateSolid)).toBe(false);
  expect(await A(page, 'return A.session.data.levels[2].removed.includes("g@6,19")')).toBe(true);

  await restart(page);
  expect(await A(page, gateSolid)).toBe(false);
  expect(await A(page, `${game} return g.gates.length`)).toBe(0);
});

test('склеп: стена-иллюзия рассыпается от удара, за ней кинжал; после перезапуска не возвращается', async ({ page }) => {
  await load(page, 1);
  const wallSolid = `${game} return g.grid.solid[3 * g.grid.w + 9] === 1`;
  expect(await A(page, wallSolid)).toBe(true);
  await A(page, `${game} A.pauseLoop(); g.player.body.reset(8 * 16 + 8, 3 * 16 + 5); g.playerStrike({ angle: 0, combo: 0, heavy: false }); A.stepLogic(2); A.resumeLoop();`);
  expect(await A(page, wallSolid)).toBe(false);
  expect(await A(page, `${game} return g.built.solid.getTileAt(9, 3)`)).toBeNull();
  await teleport(page, 9, 3);
  await frames(page, 2);
  expect(await A(page, `${game} return g.player.x`)).toBeCloseTo(9 * 16 + 8, -1); // клетка стены проходима
  await teleport(page, 10, 3);
  await expect.poll(() => A(page, 'return A.session.data.gear.blades.includes("dagger")')).toBe(true);

  await restart(page);
  expect(await A(page, wallSolid)).toBe(false);
  expect(await A(page, `${game} return g.fakeWalls.length`)).toBe(0);
});
