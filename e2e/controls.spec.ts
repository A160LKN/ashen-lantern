/** Переназначение клавиш: экран «Управление», обмен при конфликте, сохранение, действие в игре и подсказки. */
import { expect, test, type Page } from '@playwright/test';
import { openGame, startNewGame, teleport, waitForScene } from './helpers';

const A = (page: Page, fn: string, arg?: unknown) =>
  page.evaluate(([f, a]) => new Function('A', 'arg', f)((window as any).__ashen, a), [fn, arg] as const);
const game = 'const g = A.game.scene.getScene("Game");';
const bindings = (page: Page) => A(page, 'return A.session.settings.bindings') as Promise<Record<string, string>>;

async function press(page: Page, key: string, times = 1): Promise<void> {
  for (let i = 0; i < times; i++) {
    await page.keyboard.press(key);
    await page.waitForTimeout(40);
  }
}

/** Пауза → Настройки → Управление. */
async function openControls(page: Page): Promise<void> {
  await press(page, 'Escape');
  await waitForScene(page, 'Pause');
  await page.waitForTimeout(250);
  await press(page, 'ArrowDown', 3);
  await press(page, 'Enter');
  await waitForScene(page, 'Settings');
  await page.waitForTimeout(250);
  await press(page, 'ArrowDown', 8); // после строк «Полный экран» и «Язык»
  await press(page, 'Enter');
  await waitForScene(page, 'Controls');
  await page.waitForTimeout(250);
}

/** Выбрать строку действия (индекс в списке) и нажать новую клавишу. */
async function rebindRow(page: Page, row: number, key: string): Promise<void> {
  const idx = (await A(page, 'return A.game.scene.getScene("Controls").list.index')) as number;
  await press(page, row > idx ? 'ArrowDown' : 'ArrowUp', Math.abs(row - idx));
  await press(page, 'Enter');
  await expect.poll(() => A(page, 'return A.game.scene.getScene("Controls").listening')).not.toBeNull();
  await press(page, key);
  await expect.poll(() => A(page, 'return A.game.scene.getScene("Controls").listening')).toBeNull();
}

async function closeAll(page: Page): Promise<void> {
  for (const s of ['Controls', 'Settings', 'Pause']) {
    await press(page, 'Escape');
    await expect.poll(() => A(page, `return A.activeScenes().includes("${s}")`)).toBe(false);
  }
}

/** Прокрутить игровое время шагами логики: на медленной машине CI часы игры идут в разы медленнее реальных. */
const advance = (page: Page, n = 20) => A(page, 'A.pauseLoop(); A.stepLogic(arg); A.resumeLoop()', n);

test.beforeEach(async ({ page }) => {
  // Пауза → Настройки → Управление и обратно — много экранов; на CI это близко к минуте.
  test.setTimeout(120_000);
  await openGame(page);
  await startNewGame(page);
});

test('флакон на G: новая клавиша работает, старая — нет; привязка переживает перезагрузку', async ({ page }) => {
  await openControls(page);
  await rebindRow(page, 9, 'KeyG'); // «Флакон Угля»
  expect((await bindings(page)).drink).toBe('KeyG');
  // Esc во время ожидания — отмена, экран не закрывается.
  await press(page, 'Enter');
  await press(page, 'Escape');
  expect(await A(page, 'return A.activeScenes()')).toContain('Controls');
  expect((await bindings(page)).drink).toBe('KeyG');
  await closeAll(page);

  await A(page, `${game} A.session.data.player.hp = 20;`);
  const potions = (await A(page, 'return A.session.data.inventory.potions')) as number;
  await press(page, 'KeyQ');
  await page.waitForTimeout(300);
  expect(await A(page, 'return A.session.data.inventory.potions')).toBe(potions);
  await press(page, 'KeyG');
  await expect.poll(async () => {
    await advance(page);
    return A(page, 'return A.session.data.inventory.potions');
  }).toBe(potions - 1);
  // Подсказка в HUD показывает новую клавишу.
  expect(await A(page, 'return A.game.scene.getScene("UI").drinkKey.label')).toBe('G');

  await page.reload();
  await page.waitForFunction(() => !!(window as any).__ashen);
  expect((await bindings(page)).drink).toBe('KeyG');
});

test('конфликт: удар на F меняет местами с защитой; сброс возвращает всё', async ({ page }) => {
  await openControls(page);
  await rebindRow(page, 4, 'KeyF'); // «Удар»
  const b = await bindings(page);
  expect(b.attack).toBe('KeyF');
  expect(b.guard).toBe('Space');
  expect(await A(page, 'return A.game.scene.getScene("Controls").children.list.some((c) => c.text && c.text.startsWith("Клавиши обменялись"))')).toBe(true);
  // Нельзя назначить Enter: привязка не меняется, ожидание продолжается до допустимой клавиши.
  await press(page, 'Enter');
  await press(page, 'Enter');
  expect(await A(page, 'return A.game.scene.getScene("Controls").listening')).toBe('attack');
  await press(page, 'Escape');
  // «По умолчанию» — предпоследняя кнопка списка.
  await press(page, 'ArrowDown', 7);
  await press(page, 'Enter');
  expect(await bindings(page)).toEqual({
    up: 'KeyW', down: 'KeyS', left: 'KeyA', right: 'KeyD', attack: 'Space', heavy: 'KeyR', guard: 'KeyF',
    roll: 'ShiftLeft', interact: 'KeyE', drink: 'KeyQ', inventory: 'KeyI',
  });
});

test('движение и взаимодействие на новых клавишах; подсказка у объекта следует привязке', async ({ page }) => {
  await openControls(page);
  await rebindRow(page, 0, 'KeyI'); // «Вверх» на I: меняется с инвентарём
  await rebindRow(page, 8, 'KeyT'); // «Взаимодействие»
  const b = await bindings(page);
  expect(b.up).toBe('KeyI');
  expect(b.inventory).toBe('KeyW');
  await closeAll(page);

  await teleport(page, 6, 13);
  await page.waitForTimeout(300);
  const y0 = (await A(page, `${game} return g.player.y`)) as number;
  await page.keyboard.down('KeyI');
  await page.waitForTimeout(400);
  await page.keyboard.up('KeyI');
  expect(await A(page, 'return A.activeScenes().includes("Inventory")')).toBe(false);
  expect((await A(page, `${game} return g.player.y`)) as number).toBeLessThan(y0 - 8);

  // Святилище S в лесу (6,14): подсказка HUD показывает T, колпачок над объектом пустой.
  await teleport(page, 6, 13);
  await expect.poll(() => A(page, 'return A.state().prompt')).not.toBe('');
  expect(await A(page, 'return A.game.scene.getScene("UI").promptKey.label')).toBe('T');
  expect(await A(page, `${game} return g.promptIcon.texture.key`)).toBe('key-blank');
  await press(page, 'KeyT');
  await expect.poll(async () => {
    await advance(page);
    return A(page, 'return A.activeScenes().some((s) => s === "Shop")');
  }, { timeout: 30_000 }).toBe(true);
});
