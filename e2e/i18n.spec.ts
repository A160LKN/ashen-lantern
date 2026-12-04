/** Локализация: язык по системе, переключение в настройках, английский интерфейс в меню, HUD и диалогах. */
import { expect, test, type Page } from '@playwright/test';
import { openGame, startNewGame, teleport, unlockMenu, waitForScene } from './helpers';

const A = (page: Page, fn: string, arg?: unknown) =>
  page.evaluate(([f, a]) => new Function('A', 'arg', f)((window as any).__ashen, a), [fn, arg] as const);
const texts = (page: Page, scene: string) =>
  A(page, `return A.game.scene.getScene("${scene}").children.list.flatMap((c) => c.list ? c.list : [c]).filter((c) => c.text).map((c) => c.text)`) as Promise<string[]>;
const missing = (page: Page) => A(page, 'return [...A.i18nMissing]') as Promise<string[]>;

async function press(page: Page, key: string, times = 1): Promise<void> {
  for (let i = 0; i < times; i++) {
    await page.keyboard.press(key);
    await page.waitForTimeout(40);
  }
}

test('переключение языка в настройках перестраивает меню; выбор сохраняется', async ({ page }) => {
  await openGame(page);
  await unlockMenu(page);
  expect(await texts(page, 'Menu')).toContain('Новая игра');
  await press(page, 'ArrowDown', 2); // фокус на «Новая игра» («Продолжить» неактивна) → «Настройки»
  await press(page, 'Enter');
  await waitForScene(page, 'Settings');
  await page.waitForTimeout(250);
  await press(page, 'ArrowDown', 6); // «Язык / Language»
  await press(page, 'ArrowRight');
  await expect.poll(() => A(page, 'return A.session.settings.lang')).toBe('en');
  await expect.poll(() => texts(page, 'Settings')).toContain('SETTINGS');
  await page.waitForTimeout(250); // перестроенный экран игнорирует ввод первые 150 мс
  await press(page, 'Escape');
  await expect.poll(() => texts(page, 'Menu')).toContain('New Game');
  expect(await texts(page, 'Menu')).toContain('ASHEN LANTERN');

  await page.reload();
  await page.waitForFunction(() => !!(window as any).__ashen);
  expect(await A(page, 'return A.session.settings.lang')).toBe('en');
});

test('английский: игра, подсказки, диалог, инвентарь — без строк без перевода', async ({ page }) => {
  await openGame(page);
  await A(page, 'A.session.settings.lang = "en"; A.setLang("en")');
  await startNewGame(page);
  await A(page, 'A.cheats.godMode(true)');
  expect(await texts(page, 'UI')).toContain('QUESTS');
  await teleport(page, 6, 13); // святилище
  await expect.poll(() => A(page, 'return A.state().prompt')).toBe('Rest at the shrine');
  // Хранитель: диалог по-английски.
  const npc = (await A(page, 'const g = A.game.scene.getScene("Game"); const n = g.interactables.find((i) => i.label().startsWith("Talk")); return [Math.floor(n.x / 16), Math.floor(n.y / 16)]')) as [number, number];
  await teleport(page, npc[0], npc[1] + 1);
  await expect.poll(() => A(page, 'return A.state().prompt')).toBe('Talk: The Old Keeper');
  await press(page, 'KeyE');
  await expect.poll(() => A(page, 'return A.game.scene.getScene("UI").dialogName.text')).toBe('The Old Keeper');
  for (let i = 0; i < 30 && (await A(page, 'return A.game.scene.getScene("Game").dialogOpen')); i++) await press(page, 'KeyE');
  await expect.poll(() => A(page, 'return A.game.scene.getScene("Game").dialogOpen')).toBe(false);
  await page.waitForTimeout(200);
  await press(page, 'KeyI');
  await waitForScene(page, 'Inventory');
  await page.waitForTimeout(250); // новый оверлей игнорирует ввод первые 150 мс
  expect(await texts(page, 'Inventory')).toEqual(expect.arrayContaining(['EQUIPMENT & JOURNAL', 'Ember Flask', 'Bearer\'s Sword']));
  await press(page, 'Escape');
  await expect.poll(() => A(page, 'return A.activeScenes().includes("Inventory")')).toBe(false);
  await page.waitForTimeout(300);
  await press(page, 'Escape');
  await waitForScene(page, 'Pause');
  await page.waitForTimeout(250);
  expect(await texts(page, 'Pause')).toEqual(expect.arrayContaining(['PAUSE', 'Main Menu']));
  expect(await missing(page)).toEqual([]);
});
