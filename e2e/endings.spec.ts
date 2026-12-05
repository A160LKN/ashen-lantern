/** Концовка «Пепельный Покой»: пустой трон после победы над Королём, выбор в оверлее, свой экран финала. */
import { expect, test, type Page } from '@playwright/test';
import { openGame, startNewGame, state, teleport, waitForScene } from './helpers';

const A = (page: Page, fn: string, arg?: unknown) =>
  page.evaluate(([f, a]) => new Function('A', 'arg', f)((window as any).__ashen, a), [fn, arg] as const);
const game = 'const g = A.game.scene.getScene("Game");';
const texts = (page: Page, scene: string) =>
  A(page, `return A.game.scene.getScene(arg).children.list.filter(o => o.type === 'Text').map(o => o.text)`, scene) as Promise<string[]>;

let errors: string[] = [];

test.beforeEach(async ({ page }) => {
  test.setTimeout(100_000);
  errors = await openGame(page);
  await startNewGame(page);
  await A(page, 'A.cheats.godMode(true); A.cheats.loadLevel(2, { bossDefeated: true })');
  await waitForScene(page, 'Game');
  await expect.poll(() => A(page, `${game} return g.sys.settings.status === 5 && A.state().levelIndex === 2`)).toBe(true);
  await page.waitForTimeout(800);
  await teleport(page, 20, 6); // перед троном (20,5)
  await expect.poll(async () => (await state(page)).prompt).toBe('Пустой трон');
});

// Исключение в отложенном вызове финала проявилось бы лишь тайм-аутом — показываем ошибки страницы явно.
test.afterEach(() => {
  expect(errors, 'ошибки на странице').toEqual([]);
});

test('у трона можно передумать: «Отойти» в фокусе по умолчанию', async ({ page }) => {
  await page.keyboard.press('KeyE');
  await waitForScene(page, 'Throne');
  expect(await texts(page, 'Throne')).toContain('ПУСТОЙ ТРОН');
  await page.waitForTimeout(300);
  await page.keyboard.press('Enter'); // первая кнопка — «Отойти от трона»
  await expect.poll(() => A(page, 'return A.activeScenes()')).not.toContain('Throne');
  await page.waitForTimeout(400);
  expect(await A(page, 'return A.activeScenes()')).not.toContain('Victory');
  expect((await state(page)).oil).toBeGreaterThan(0);
});

test('погасить фонарь: тьма, свой финал, достижение; трон помнит выбор', async ({ page }) => {
  await page.keyboard.press('KeyE');
  await waitForScene(page, 'Throne');
  await page.waitForTimeout(300);
  await page.keyboard.press('ArrowDown');
  await page.keyboard.press('Enter');
  await expect.poll(() => A(page, `${game} return g.playerLight.radius`)).toBeLessThan(10);
  // Экран финала открывается через 3 с игрового времени. На перегруженной машине CI часы игры идут в разы
  // медленнее реальных, поэтому время игры прокручивается шагами логики, а не ожиданием.
  await expect.poll(() => A(page, 'A.pauseLoop(); A.stepLogic(90); A.resumeLoop(); return A.activeScenes()'), { timeout: 40_000 }).toContain('Victory');
  expect(await texts(page, 'Victory')).toContain('ПЕПЕЛЬНЫЙ ПОКОЙ');
  expect(await A(page, 'return !!A.session.profile.unlocked.ashen_peace')).toBe(true);
  expect(await A(page, 'return A.session.data.levels[2].removed.includes("ending-ash")')).toBe(true);
  expect(await A(page, 'return A.session.profile.wins')).toBe(1);
});
