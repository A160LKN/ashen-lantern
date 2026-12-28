/**
 * Soulslike-механики: кувырок, защита и парирование, стойка и рипост, тяжёлый удар,
 * отголосок после гибели, отдых у святилища. Время игровое: кадры прогоняются синхронно.
 */
import { expect, test, type Page } from '@playwright/test';
import { openGame, startNewGame, state, stepUntilScene, teleport } from './helpers';

const A = (page: Page, fn: string, arg?: unknown) =>
  page.evaluate(([f, a]) => new Function('A', 'arg', f)((window as any).__ashen, a), [fn, arg] as const);
const game = 'const g = A.game.scene.getScene("Game");';

async function frames(page: Page, n: number): Promise<void> {
  await A(page, 'A.pauseLoop(); A.stepLogic(arg); A.resumeLoop()', n);
}

test.beforeEach(async ({ page }) => {
  await openGame(page);
  await startNewGame(page);
  await teleport(page, 6, 18); // открытая поляна у старта
  await frames(page, 3);
});

test('кувырок: короткий Shift, расход выносливости, неуязвимость в середине', async ({ page }) => {
  const x0 = (await state(page)).player.x;
  await A(page, 'A.pauseLoop()');
  await page.keyboard.down('KeyD');
  await page.keyboard.down('ShiftLeft');
  await A(page, 'A.stepLogic(2)');
  await page.keyboard.up('ShiftLeft');
  await A(page, 'A.stepLogic(6)');
  expect(await A(page, `${game} return g.player.pstate`)).toBe('roll');
  expect(await A(page, `${game} return g.player.untouchable`)).toBe(true);
  // Удар во время кадров неуязвимости не проходит.
  expect(await A(page, `${game} return g.damagePlayer(10, g.player.x + 8, g.player.y)`)).toBe(false);
  expect((await state(page)).hp).toBe(60);
  await A(page, 'A.stepLogic(20)');
  await page.keyboard.up('KeyD');
  await A(page, 'A.stepLogic(2); A.resumeLoop()');
  expect(await A(page, `${game} return g.player.pstate`)).toBe('move');
  expect((await state(page)).player.x - x0).toBeGreaterThan(35);
  expect(await A(page, `${game} return g.player.stamina`)).toBeLessThan(90);
});

test('удержание Shift — бег, а не кувырок', async ({ page }) => {
  await A(page, 'A.pauseLoop()');
  await page.keyboard.down('KeyD');
  await page.keyboard.down('ShiftLeft');
  await A(page, 'A.stepLogic(30)');
  expect(await A(page, `${game} return g.player.pstate`)).toBe('move');
  await page.keyboard.up('ShiftLeft');
  await page.keyboard.up('KeyD');
  await A(page, 'A.stepLogic(5); A.resumeLoop()');
  expect(await A(page, `${game} return g.player.pstate`)).not.toBe('roll');
});

test('долгое удержание Shift не превращается в кувырок, даже если часы сцены прыгнули назад', async ({ page }) => {
  // Регрессия: длительность нажатия считалась по часам сцены; после прыжка часов (свёрнутая вкладка,
  // ускоренные кадры) отпускание Shift засчитывалось как касание — лишний кувырок и −18 выносливости.
  await A(page, 'A.pauseLoop()');
  await page.keyboard.down('ShiftLeft');
  await page.keyboard.down('KeyD');
  await A(page, 'A.stepLogic(30)');
  await page.keyboard.up('KeyD');
  await A(page, `${game} g.time.now -= 2000;`);
  const st = (await A(page, `${game} return g.player.stamina`)) as number;
  await page.keyboard.up('ShiftLeft');
  await A(page, 'A.stepLogic(4); A.resumeLoop()');
  expect(await A(page, `${game} return g.player.pstate`)).not.toBe('roll');
  expect((await A(page, `${game} return g.player.stamina`)) as number).toBeGreaterThanOrEqual(st - 1);
});

test('защита: блок спереди тратит выносливость, урон почти не проходит', async ({ page }) => {
  await A(page, 'A.pauseLoop()');
  await page.keyboard.down('KeyF');
  await A(page, 'A.stepLogic(20)'); // окно парирования прошло
  // Герой смотрит вниз — бьём снизу.
  const blocked = await A(page, `${game} return g.damagePlayer(20, g.player.x, g.player.feetY + 12)`);
  await page.keyboard.up('KeyF');
  await A(page, 'A.stepLogic(2); A.resumeLoop()');
  expect(blocked).toBe(true);
  const s = await state(page);
  expect(s.hp).toBeGreaterThanOrEqual(57);
  expect(await A(page, `${game} return g.player.stamina`)).toBeLessThan(70);
});

test('удар со спины проходит сквозь защиту', async ({ page }) => {
  await A(page, 'A.pauseLoop()');
  await page.keyboard.down('KeyF');
  await A(page, 'A.stepLogic(20)');
  await A(page, `${game} g.damagePlayer(20, g.player.x, g.player.feetY - 14)`);
  await page.keyboard.up('KeyF');
  await A(page, 'A.stepLogic(2); A.resumeLoop()');
  expect((await state(page)).hp).toBeLessThan(45);
});

test('парирование ломает стойку скелета, рипост наносит тройной урон', async ({ page }) => {
  const r = await A(page, `${game}
    const e = g.enemies.find(e => e.def.type === 'skeleton');
    g.player.body.reset(e.cx, e.cy - 14); // герой над скелетом, смотрит вниз
    g.player.facing = 'down';
    return { hp: e.hp };`) as { hp: number };
  await A(page, 'A.pauseLoop()');
  await page.keyboard.down('KeyF');
  await A(page, 'A.stepLogic(2)');
  await A(page, `${game} const e = g.enemies.find(e => e.def.type === 'skeleton'); g.damagePlayer(12, e.cx, e.cy, { source: e })`);
  await page.keyboard.up('KeyF');
  await A(page, 'A.stepLogic(10)');
  expect(await A(page, `${game} return g.enemies.find(e => e.def.type === 'skeleton').aiState`)).toBe('stagger');
  expect((await state(page)).hp).toBe(60);
  // Рипост: удар вниз по оглушённому врагу.
  await A(page, `${game} g.inp.pointer('left', Math.PI / 2);`);
  await A(page, 'A.stepLogic(20); A.resumeLoop()');
  const after = await A(page, `${game} const e = g.enemies.find(e => e.def.type === 'skeleton'); return e ? { hp: e.hp, st: e.aiState } : null`) as { hp: number; st: string } | null;
  // Базовый урон 10 → рипост 27–33: скелет (40 HP) либо повержен, либо потерял ≥ 27.
  if (after) {
    expect(r.hp - after.hp).toBeGreaterThanOrEqual(27);
    expect(after.st).not.toBe('stagger');
  }
});

test('отражённый парированием снаряд ранит врага', async ({ page }) => {
  await A(page, `${game} g.player.facing = 'right';`);
  await A(page, 'A.pauseLoop()');
  await page.keyboard.down('KeyF');
  await A(page, 'A.stepLogic(2)');
  expect(await A(page, `${game} return g.player.guardTime`)).not.toBeNull();
  // Сфера в 14 px летит ≈ 0,1 с — точно внутри окна парирования (190 мс) от поднятия защиты.
  await A(page, `${game} g.spawnProjectile(g.player.x + 14, g.player.feetY, Math.PI, 105, 10, 'orb');`);
  await A(page, 'A.stepLogic(8)');
  await page.keyboard.up('KeyF');
  const p = await A(page, `${game} const p = g.projectiles.getChildren()[0]; return p ? { friendly: !!p.getData('friendly'), vx: p.body.velocity.x } : null`) as { friendly: boolean; vx: number } | null;
  await A(page, 'A.resumeLoop()');
  expect((await state(page)).hp).toBe(60);
  expect(p?.friendly).toBe(true);
  expect(p!.vx).toBeGreaterThan(0);
});

test('серия из трёх ударов и тяжёлый удар', async ({ page }) => {
  await A(page, 'A.pauseLoop()');
  await page.keyboard.down('Space');
  const steps: number[] = [];
  for (let i = 0; i < 50; i++) {
    await A(page, 'A.stepLogic(1)');
    steps.push((await A(page, `${game} return g.player.combo`)) as number);
  }
  await page.keyboard.up('Space');
  await A(page, 'A.stepLogic(40)');
  expect(Math.max(...steps)).toBe(2);
  await page.keyboard.press('KeyR');
  await A(page, 'A.stepLogic(2)');
  expect(await A(page, `${game} return g.player.pstate`)).toBe('heavy');
  await A(page, 'A.stepLogic(40); A.resumeLoop()');
  expect(await A(page, `${game} return g.player.pstate`)).toBe('move');
});

test('гибель оставляет отголосок; его подбор возвращает монеты', async ({ page }) => {
  await A(page, 'A.session.data.inventory.coins = 42; A.cheats.setHp(1)');
  await teleport(page, 10, 20);
  await A(page, `${game} g.damagePlayer(50, g.player.x + 10, g.player.y, { blockable: false })`);
  await stepUntilScene(page, 'GameOver', 300);
  let s = await state(page);
  expect(s.inventory.coins).toBe(0);
  expect(s.echo?.coins).toBe(42);
  await page.waitForTimeout(250);
  await page.keyboard.press('Enter');
  await expect.poll(async () => (await state(page)).hp).toBe(60);
  s = await state(page);
  expect(s.inventory.potions).toBe(3);
  await A(page, `${game} const p = g.items.group.getChildren().find(c => c.getData('kind') === 'echo'); g.player.body.reset(p.x, p.y - 3)`);
  await frames(page, 5);
  s = await state(page);
  expect(s.inventory.coins).toBe(42);
  expect(s.echo).toBeNull();
  // Достижение «Пепел к пеплу» (проверка достижений идёт раз в секунду игрового времени).
  await frames(page, 70);
  expect(await A(page, 'return [A.session.profile.echoes, !!A.session.profile.unlocked.ash_to_ash]')).toEqual([1, true]);
});

test('отдых у святилища: здоровье, флакон, точка возрождения, враги возвращаются', async ({ page }) => {
  // Убиваем ближайшего врага и проверяем, что после отдыха он вернулся.
  const before = (await state(page)).enemies.length;
  await A(page, 'A.cheats.damageNearestEnemy(9999)');
  expect((await state(page)).enemies.length).toBe(before - 1);
  await A(page, 'A.session.data.player.hp = 10; A.session.data.inventory.potions = 0');
  // Журнал всех показанных уведомлений: на медленной машине CI уведомление (≈ 3 с) успевает исчезнуть до проверки.
  await page.evaluate(() => {
    const w = window as any;
    const proto = Object.getPrototypeOf(w.__ashen.game.scene.getScene('UI'));
    w.__toastLog = [];
    const orig = proto.toast;
    proto.toast = function (msg: string, ...rest: unknown[]) {
      w.__toastLog.push(msg);
      return orig.call(this, msg, ...rest);
    };
  });
  await teleport(page, 6, 14); // святилище на (6,13)
  await expect.poll(async () => (await state(page)).prompt).toBe('Отдохнуть у святилища');
  await page.keyboard.press('KeyE');
  // Меню святилища открывается после затемнения, перезапуска и 450 мс игрового времени — на CI это может быть долго.
  await expect.poll(() => A(page, 'return A.activeScenes()'), { timeout: 15_000 }).toContain('Shop');
  const s = await state(page);
  expect(s.hp).toBe(60);
  expect(s.inventory.potions).toBe(3);
  expect(s.enemies.length).toBe(before);
  expect(await A(page, 'return A.session.data.levels[0].checkpoint')).toEqual({ x: 104, y: 232 });
  expect(await page.evaluate(() => (window as any).__toastLog)).toContain('Вы отдохнули. Тьма вернула павших врагов');
});

test('осколок сосуда увеличивает Флакон Угля', async ({ page }) => {
  await teleport(page, 13, 25); // осколок сосуда на (13,25)
  await frames(page, 5);
  const s = await state(page);
  expect(s.flaskMax).toBe(4);
  expect(s.inventory.potions).toBe(4);
});

test('кувырок и защита — отдельные кадры героя', async ({ page }) => {
  const anim = () => A(page, `${game} return g.player.anims.currentAnim.key`);
  await A(page, `${game} A.pauseLoop(); const b = A.session.settings.bindings; g.inp.keyDown(b.roll, false, b); g.inp.keyUp(b.roll, b); A.stepLogic(3); A.resumeLoop();`);
  // Кувырок без поворота спрайта: вращение нарисовано кадрами.
  expect(await A(page, `${game} return [g.player.pstate, g.player.anims.currentAnim.key, g.player.angle]`)).toEqual(['roll', 'player-x:roll', 0]);
  await frames(page, 30);
  await page.keyboard.down('KeyF');
  await expect.poll(anim).toBe('player-x:guard:down');
  await page.keyboard.up('KeyF');
  await expect.poll(anim).toMatch(/^player:(idle|walk):/);
});
