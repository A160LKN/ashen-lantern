/**
 * Скриншоты для Steam: реальная игра, состояния выставляются тестовым API (`?test`), без подрисовки.
 * Герой бессмертен, чтобы кадр не испортила смерть; интерфейс — как у игрока.
 */
import { expect, test, type Page } from '@playwright/test';
import { openGame, startNewGame, state, teleport, waitForScene } from '../e2e/helpers';

const A = (page: Page, fn: string, arg?: unknown) =>
  page.evaluate(([f, a]) => new Function('A', 'arg', f)((window as any).__ashen, a), [fn, arg] as const);

const g = 'const g = A.game.scene.getScene("Game");';
/** Поставить героя рядом с врагом нужного типа (dx, dy — смещение в пикселях мира). */
const nearEnemy = (type: string, dx: number, dy: number) => `${g}
  const e = g.enemies.filter((x) => x.def.type === '${type}').sort((a, b) => Math.hypot(a.cx - g.player.x, a.cy - g.player.y) - Math.hypot(b.cx - g.player.x, b.cy - g.player.y))[0];
  g.player.body.reset(e.cx + (${dx}), e.cy + (${dy}));`;

async function setup(page: Page, lang: string, level: number): Promise<void> {
  await openGame(page);
  await A(page, 'A.session.settings.lang = arg; A.setLang(arg)', lang);
  await startNewGame(page);
  await A(page, 'A.cheats.godMode(true)');
  if (level > 0) {
    await A(page, 'A.cheats.loadLevel(arg)', level);
    await waitForScene(page, 'Game');
    await expect.poll(() => A(page, `${g} return g.sys.settings.status === 5 && A.state().levelIndex === arg`, level)).toBe(true);
  }
  // Заставка с названием главы гаснет.
  await page.waitForTimeout(4500);
}

async function shot(page: Page, lang: string, name: string): Promise<void> {
  await page.screenshot({ path: `docs/release/screenshots/${lang}/${name}.png` });
}

for (const lang of ['ru', 'en']) {
  test.describe(lang, () => {
    test('01 парирование и ромб «добей» — Пепельный рыцарь', async ({ page }) => {
      await setup(page, lang, 2);
      await A(page, nearEnemy('ashknight', -26, 2));
      await page.waitForTimeout(900);
      await A(page, `${g} const e = g.enemies.filter((x) => x.def.type === 'ashknight').sort((a, b) => Math.hypot(a.cx - g.player.x, a.cy - g.player.y) - Math.hypot(b.cx - g.player.x, b.cy - g.player.y))[0]; e.breakPosture();`);
      await page.waitForTimeout(250);
      await shot(page, lang, '01-knight-riposte');
    });

    test('02 Пепельный Король, огненные кольца', async ({ page }) => {
      await setup(page, lang, 2);
      await teleport(page, 20, 8);
      await expect.poll(async () => (await state(page)).boss?.name, { timeout: 15_000 }).toBeTruthy();
      await A(page, `${g} const k = g.enemies.find((e) => e.def.type === 'boss'); k.takeHit(k.hp - k.maxHp * 0.45, k.cx, k.cy - 20);`);
      await page.waitForTimeout(3200);
      await shot(page, lang, '02-ash-king');
    });

    test('03 склеп во тьме — Фонарщик-отступник', async ({ page }) => {
      await setup(page, lang, 1);
      await A(page, `${nearEnemy('lamplighter', -34, 4)} const f = g.enemies.filter((x) => x.def.type === 'lamplighter').sort((a, b) => Math.hypot(a.cx - g.player.x, a.cy - g.player.y) - Math.hypot(b.cx - g.player.x, b.cy - g.player.y))[0]; f.castCd = 0;`);
      await page.waitForTimeout(700);
      await shot(page, lang, '03-crypt-lamplighter');
    });

    test('04 Хор Летописцев', async ({ page }) => {
      await setup(page, lang, 1);
      await teleport(page, 20, 13);
      await page.waitForTimeout(1300);
      await shot(page, lang, '04-choir');
    });

    test('05 Матка Тлени в лесу', async ({ page }) => {
      await setup(page, lang, 0);
      await A(page, nearEnemy('broodmother', -46, 26));
      await page.waitForTimeout(1100);
      await shot(page, lang, '05-broodmother');
    });

    test('06 святилище: отдых и улучшения', async ({ page }) => {
      await setup(page, lang, 0);
      await A(page, 'A.cheats.give("coins", 60)');
      await teleport(page, 6, 13);
      await expect.poll(async () => (await state(page)).prompt).not.toBe('');
      await page.waitForTimeout(300);
      await page.keyboard.press('KeyE');
      await expect.poll(() => A(page, 'return A.activeScenes().includes("Shop")'), { timeout: 15_000 }).toBe(true);
      await page.waitForTimeout(700);
      await shot(page, lang, '06-shrine');
    });
  });
}
