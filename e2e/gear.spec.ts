/** Снаряжение как билды: находки на картах, выбор в инвентаре, влияние на бой, миграция старых сохранений. */
import { expect, test, type Page } from '@playwright/test';
import { openGame, startNewGame, teleport, unlockMenu, waitForMenuReady, waitForScene } from './helpers';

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

/** Лёгкий удар с полной выносливостью: сколько выносливости ушло и через сколько кадров удар закончился. */
const swing = (page: Page) =>
  A(page, `${game} A.pauseLoop();
    const p = g.player; p.stamina = p.maxStamina; const st0 = p.stamina;
    p.startAttack(0, 0); A.stepLogic(1);
    const spent = st0 - p.stamina;
    let n = 1; while (p.pstate === 'attack' && n < 200) { A.stepLogic(1); n++; }
    A.resumeLoop(); return { spent, frames: n };`) as Promise<{ spent: number; frames: number }>;

test.beforeEach(async ({ page }) => {
  await openGame(page);
  await startNewGame(page);
});

test('кинжал за стеной-иллюзией склепа: подбор, выбор в инвентаре, удары быстрее и дешевле', async ({ page }) => {
  await load(page, 1);
  await frames(page, 2);
  const sword = await swing(page);
  expect(await A(page, `${game} return g.items.group.getChildren().some((s) => s.getData('kind') === 'gear')`)).toBe(true);

  await teleport(page, 10, 3);
  await expect.poll(() => A(page, 'return A.session.data.gear.blades')).toEqual(['sword', 'dagger']);
  expect(await A(page, 'return A.session.data.levels[1].removed.includes("1@10,3")')).toBe(true);
  expect(await A(page, 'return A.session.data.gear.blade')).toBe('sword'); // находка не экипируется сама

  // Инвентарь: при полном здоровье «выпить» неактивно, фокус сразу на клинке.
  await page.keyboard.press('KeyI');
  await waitForScene(page, 'Inventory');
  await page.waitForTimeout(250);
  await page.keyboard.press('Enter');
  await expect.poll(() => A(page, 'return A.session.data.gear.blade')).toBe('dagger');
  await page.keyboard.press('Escape');
  await expect.poll(() => A(page, 'return A.activeScenes().includes("Inventory")')).toBe(false);

  await frames(page, 2);
  expect(await A(page, `${game} return g.player.blade`)).toEqual({ speed: 0.75, stamina: 0.65 });
  const dagger = await swing(page);
  expect(dagger.spent).toBeLessThan(sword.spent);
  expect(dagger.frames).toBeLessThan(sword.frames);
});

test('фонарь Хора расширяет окно парирования, ржавый бережёт масло', async ({ page }) => {
  await load(page, 0);
  await frames(page, 2);
  const base = (await A(page, `${game} return g.player.parryWindow`)) as number;
  await A(page, 'const d = A.session.data; d.gear.lanterns.push("choir", "rusty"); d.gear.lantern = "choir";');
  await frames(page, 2);
  expect(await A(page, `${game} return g.player.parryWindow`)).toBe(base + 60);

  const drain = async () => {
    await A(page, `${game} A.session.data.player.oil = 80;`);
    await frames(page, 300);
    return 80 - ((await A(page, 'return A.session.data.player.oil')) as number);
  };
  await A(page, 'A.session.data.gear.lantern = "old"');
  const oldDrain = await drain();
  await A(page, 'A.session.data.gear.lantern = "rusty"');
  const rustyDrain = await drain();
  expect(oldDrain).toBeGreaterThan(0);
  expect(rustyDrain / oldDrain).toBeCloseTo(0.5, 1);
});

test('старое сохранение v3 загружается: снаряжение по умолчанию', async ({ page }) => {
  await expect.poll(() => page.evaluate(() => localStorage.getItem('ashen-lantern.save.0') !== null)).toBe(true);
  await page.evaluate(() => {
    const env = JSON.parse(localStorage.getItem('ashen-lantern.save.0')!);
    delete env.data.gear;
    const json = JSON.stringify(env.data);
    let h = 5381;
    for (let i = 0; i < json.length; i++) h = ((h << 5) + h + json.charCodeAt(i)) | 0;
    env.version = 3;
    env.checksum = (h >>> 0).toString(16).padStart(8, '0');
    localStorage.setItem('ashen-lantern.save.0', JSON.stringify(env));
  });
  await page.reload();
  await waitForMenuReady(page);
  await unlockMenu(page);
  await page.keyboard.press('Enter'); // «Продолжить»
  await waitForScene(page, 'Game');
  expect(await A(page, 'return A.session.data.gear')).toEqual({ blade: 'sword', lantern: 'old', blades: ['sword'], lanterns: ['old'] });
});
