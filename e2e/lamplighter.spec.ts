/** Фонарщик-отступник (глава II): аура тускнеющего света, гашение и его прерывание ударом. */
import { expect, test, type Page } from '@playwright/test';
import { openGame, startNewGame, waitForScene } from './helpers';

const A = (page: Page, fn: string, arg?: unknown) =>
  page.evaluate(([f, a]) => new Function('A', 'arg', f)((window as any).__ashen, a), [fn, arg] as const);

/** Ближайший к герою отступник; герой — вплотную слева от него. Цикл заморожен до resume. */
const near = `A.pauseLoop();
  const g = A.game.scene.getScene("Game");
  const f = g.enemies.filter(e => e.def.type === 'lamplighter').sort((a, b) => Math.hypot(a.cx - g.player.x, a.cy - g.player.y) - Math.hypot(b.cx - g.player.x, b.cy - g.player.y))[0];
  g.player.body.reset(f.cx - 14, f.cy - 1);`;

test.beforeEach(async ({ page }) => {
  await openGame(page);
  await startNewGame(page);
  await A(page, 'A.cheats.godMode(true); A.cheats.loadLevel(1)');
  await waitForScene(page, 'Game');
  await expect
    .poll(() =>
      A(page, 'const g = A.game.scene.getScene("Game"); return g.sys.settings.status === 5 && A.state().levelIndex === 1 && g.enemies.filter(e => e.def.type === "lamplighter").length'),
    )
    .toBe(2);
  await page.waitForTimeout(800);
});

test('рядом с отступником фонарь героя тускнеет', async ({ page }) => {
  const far = (await A(page, 'A.pauseLoop(); A.stepLogic(2); const r = A.game.scene.getScene("Game").playerLight.radius; A.resumeLoop(); return r')) as number;
  const close = (await A(page, `${near} f.castCd = 99999; A.stepLogic(2); const r = g.playerLight.radius; A.resumeLoop(); return r`)) as number;
  expect(close).toBeLessThan(far * 0.6);
});

test('гашение: после замаха свет героя почти гаснет на несколько секунд', async ({ page }) => {
  const r = (await A(page, `${near} f.castCd = 0; f.fsm.set('cast'); A.stepLogic(60);
    const out = { snuff: g.snuffLeft, radius: g.playerLight.radius, state: f.aiState };
    A.resumeLoop(); return out;`)) as { snuff: number; radius: number; state: string };
  expect(r.state).not.toBe('cast');
  expect(r.snuff).toBeGreaterThan(2500);
  expect(r.radius).toBeLessThan(20);
});

test('удар во время замаха сбивает гашение', async ({ page }) => {
  const r = (await A(page, `${near} f.fsm.set('cast'); A.stepLogic(10);
    g.playerStrike({ angle: 0, combo: 0, heavy: false });
    const hitState = f.aiState;
    A.stepLogic(60);
    const out = { hitState, snuff: g.snuffLeft };
    A.resumeLoop(); return out;`)) as { hitState: string; snuff: number };
  expect(r.hitState).not.toBe('cast');
  expect(r.snuff).toBe(0);
});
