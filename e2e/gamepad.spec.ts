/** Геймпад через подменённый Gamepad API: движение стиком, кувырок, пауза, навигация по меню. */
import { expect, test, type Page } from '@playwright/test';
import { openGame, startNewGame, state, teleport, waitForScene } from './helpers';

/** Виртуальный контроллер: window.__pad.buttons[i] / axes. */
async function installPad(page: Page): Promise<void> {
  await page.addInitScript(() => {
    const pad = {
      id: 'Virtual Xbox Controller', index: 0, connected: true, mapping: 'standard', timestamp: 0,
      axes: [0, 0, 0, 0],
      buttons: Array.from({ length: 17 }, () => ({ pressed: false, touched: false, value: 0 })),
    };
    (window as any).__pad = pad;
    Object.defineProperty(navigator, 'getGamepads', { value: () => [pad, null, null, null], configurable: true });
  });
}

const press = (page: Page, i: number, down: boolean) =>
  page.evaluate(([b, d]) => {
    const btn = (window as any).__pad.buttons[b as number];
    btn.pressed = d as boolean;
    btn.value = d ? 1 : 0;
  }, [i, down] as const);

const frames = (page: Page, n: number) =>
  page.evaluate((k) => {
    const a = (window as any).__ashen;
    a.pauseLoop();
    a.stepLogic(k);
    a.resumeLoop();
  }, n);

test.beforeEach(async ({ page }) => {
  await installPad(page);
  await openGame(page);
  await startNewGame(page);
  await teleport(page, 4, 12); // у старта, вдали от врагов
  await frames(page, 3);
});

test('левый стик двигает героя, B касанием — кувырок', async ({ page }) => {
  const a = (await state(page)).player;
  await page.evaluate(() => ((window as any).__pad.axes[0] = 1));
  await frames(page, 30);
  const b = (await state(page)).player;
  expect(b.x - a.x).toBeGreaterThan(30);
  await press(page, 1, true);
  await frames(page, 2);
  await press(page, 1, false);
  await frames(page, 4);
  expect(await page.evaluate(() => (window as any).__ashen.game.scene.getScene('Game').player.pstate)).toBe('roll');
  await page.evaluate(() => ((window as any).__pad.axes[0] = 0));
});

test('Start ставит паузу, B в меню — возврат в игру', async ({ page }) => {
  await press(page, 9, true);
  await frames(page, 2);
  await press(page, 9, false);
  await waitForScene(page, 'Pause');
  await page.waitForTimeout(250); // защита меню от «сквозного» нажатия
  await press(page, 1, true);
  await page.waitForTimeout(100);
  await press(page, 1, false);
  await expect.poll(() => page.evaluate(() => (window as any).__ashen.activeScenes())).not.toContain('Pause');
  await waitForScene(page, 'Game');
});

test('X — глоток из флакона', async ({ page }) => {
  await page.evaluate(() => ((window as any).__ashen.session.data.player.hp = 20));
  await press(page, 2, true);
  await frames(page, 2);
  await press(page, 2, false);
  await frames(page, 45);
  const s = await state(page);
  expect(s.hp).toBeGreaterThan(20);
  expect(s.inventory.potions).toBe(2);
});
