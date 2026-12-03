/** Третья фаза Пепельного Короля: с четверти здоровья гаснут жаровни арены, звучит своя тема; после победы свет возвращается. */
import { expect, test, type Page } from '@playwright/test';
import { openGame, startNewGame, state, teleport, waitForScene } from './helpers';

const A = (page: Page, fn: string, arg?: unknown) =>
  page.evaluate(([f, a]) => new Function('A', 'arg', f)((window as any).__ashen, a), [fn, arg] as const);
const king = 'const g = A.game.scene.getScene("Game"); const k = g.enemies.find(e => e.def.type === "boss");';
const lit = 'const g = A.game.scene.getScene("Game"); return g.braziers.filter(b => b.light.enabled).length;';

test.beforeEach(async ({ page }) => {
  await openGame(page);
  await startNewGame(page);
  await A(page, 'A.cheats.godMode(true); A.cheats.loadLevel(2)');
  await waitForScene(page, 'Game');
  await expect.poll(() => A(page, 'const g = A.game.scene.getScene("Game"); return g.sys.settings.status === 5 && A.state().levelIndex === 2')).toBe(true);
  await page.waitForTimeout(800);
  await teleport(page, 20, 8);
  await expect.poll(async () => (await state(page)).boss?.name, { timeout: 15_000 }).toBe('Пепельный Король');
});

test('с четверти здоровья Король гасит жаровни арены, тьма сгущается', async ({ page }) => {
  const before = (await A(page, lit)) as number;
  const dark0 = (await A(page, 'return A.game.scene.getScene("Game").lighting.darkness')) as number;
  // Вторая фаза — ещё светло.
  expect(await A(page, `${king} k.takeHit(k.hp - k.maxHp * 0.4, k.cx, k.cy - 20); return k.phase`)).toBe(2);
  expect(await A(page, lit)).toBe(before);
  expect(await A(page, `${king} k.takeHit(k.hp - k.maxHp * 0.2, k.cx, k.cy - 20); return k.phase`)).toBe(3);
  await expect.poll(() => A(page, lit)).toBeLessThanOrEqual(before - 4); // шесть жаровен арены
  await expect.poll(() => A(page, 'return A.game.scene.getScene("Game").lighting.darkness')).toBeGreaterThan(dark0 + 0.1);
  const a = (await A(page, 'return A.audio()')) as any;
  expect(a.track ?? a.pendingTrack).toBe('bossFinal');
});

test('после победы над Королём жаровни разгораются снова', async ({ page }) => {
  const before = (await A(page, lit)) as number;
  await A(page, `${king} k.takeHit(k.hp - k.maxHp * 0.4, k.cx, k.cy - 20); k.takeHit(k.hp - k.maxHp * 0.2, k.cx, k.cy - 20);`);
  // Добиваем сразу, пока гаснут не все жаровни: отложенные гашения не должны сработать после победы.
  await expect.poll(() => A(page, lit)).toBeLessThan(before);
  await A(page, 'A.cheats.damageNearestEnemy(99999)');
  await expect.poll(async () => (await state(page)).bossDefeated).toBe(true);
  expect(await A(page, lit)).toBe(before);
  await page.waitForTimeout(1000); // все отложенные гашения уже прошли бы
  expect(await A(page, lit)).toBe(before);
});
