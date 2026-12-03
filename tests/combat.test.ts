/** Правила боя и петли смерти: парирование, блок, стойка, урон ударов, отголосок. */
import { describe, expect, it } from 'vitest';
import { addPosture, angleDiff, COMBAT, POSTURE_REGEN_DELAY, resolveGuard, resolveShield, strikeDamage, tickPosture, turnToward } from '../src/systems/Combat';
import { auraMult, DARKNESS, playerLightMult } from '../src/systems/Darkness';
import { advanceLevel, createNewGame, dieAndDropEcho, getDerived, recoverEcho, rest } from '../src/systems/GameState';

const base = { damage: 10, stamina: 100, facingAngle: 0, attackAngle: 0, parryable: true, blockable: true };

describe('защита и парирование', () => {
  it('без защиты удар проходит', () => {
    expect(resolveGuard({ ...base, guardTime: null }).kind).toBe('none');
  });

  it('в окне парирования — парирование, после окна — блок с расходом выносливости', () => {
    expect(resolveGuard({ ...base, guardTime: 0 }).kind).toBe('parry');
    expect(resolveGuard({ ...base, guardTime: COMBAT.guard.parryWindow }).kind).toBe('parry');
    const r = resolveGuard({ ...base, guardTime: COMBAT.guard.parryWindow + 1 });
    expect(r).toEqual({ kind: 'block', damage: 1, staminaCost: 22 });
  });

  it('непарируемый удар в окне парирования блокируется', () => {
    expect(resolveGuard({ ...base, guardTime: 10, parryable: false }).kind).toBe('block');
  });

  it('неблокируемый удар проходит сквозь защиту', () => {
    expect(resolveGuard({ ...base, guardTime: 10, blockable: false }).kind).toBe('none');
  });

  it('удар со спины не блокируется', () => {
    expect(resolveGuard({ ...base, guardTime: 500, attackAngle: Math.PI }).kind).toBe('none');
    expect(resolveGuard({ ...base, guardTime: 500, attackAngle: Math.PI / 2 }).kind).toBe('block');
  });

  it('нехватка выносливости пробивает защиту', () => {
    const r = resolveGuard({ ...base, guardTime: 500, stamina: 5 });
    expect(r).toEqual({ kind: 'break', damage: 5 });
  });

  it('разница углов учитывает переход через ±π', () => {
    expect(angleDiff(Math.PI - 0.1, -Math.PI + 0.1)).toBeCloseTo(0.2);
    expect(angleDiff(0, Math.PI * 2)).toBeCloseTo(0);
  });
});

describe('стойка врага', () => {
  it('ломается при заполнении и восстанавливается после паузы', () => {
    const p = { value: 0, max: 40, idle: 0 };
    expect(addPosture(p, 25)).toBe(false);
    tickPosture(p, POSTURE_REGEN_DELAY - 10);
    expect(p.value).toBe(25); // ещё не восстанавливается
    tickPosture(p, 1000);
    expect(p.value).toBeLessThan(25);
    expect(addPosture(p, 100)).toBe(true);
    expect(p.value).toBe(40);
  });
});

describe('урон ударов', () => {
  it('третий удар цепочки, тяжёлый удар и рипост сильнее обычного', () => {
    const one = strikeDamage(10, { combo: 0 });
    expect(one).toBe(10);
    expect(strikeDamage(10, { combo: 2 })).toBe(14);
    expect(strikeDamage(10, { heavy: true })).toBe(21);
    expect(strikeDamage(10, { riposte: true })).toBe(30);
    expect(strikeDamage(10, { crit: true })).toBe(18);
    expect(strikeDamage(0.1, {})).toBe(1);
  });
});

describe('петля смерти', () => {
  it('гибель оставляет отголосок с монетами и восстанавливает героя', () => {
    const d = createNewGame();
    d.inventory.coins = 50;
    d.inventory.potions = 0;
    d.player.hp = 0;
    expect(dieAndDropEcho(d, 100, 200)).toBe(0);
    expect(d.echo).toEqual({ levelIndex: 0, x: 100, y: 200, coins: 50 });
    expect(d.inventory.coins).toBe(0);
    expect(d.player.hp).toBe(getDerived(d).maxHp);
    expect(d.inventory.potions).toBe(d.player.flaskMax);
  });

  it('повторная гибель до подбора — монеты отголоска потеряны', () => {
    const d = createNewGame();
    d.inventory.coins = 50;
    dieAndDropEcho(d, 1, 1);
    d.inventory.coins = 7;
    expect(dieAndDropEcho(d, 2, 2)).toBe(50);
    expect(d.echo?.coins).toBe(7);
  });

  it('гибель без монет не создаёт отголосок', () => {
    const d = createNewGame();
    dieAndDropEcho(d, 1, 1);
    expect(d.echo).toBeNull();
  });

  it('подбор возвращает монеты', () => {
    const d = createNewGame();
    d.inventory.coins = 30;
    dieAndDropEcho(d, 1, 1);
    d.inventory.coins = 5;
    expect(recoverEcho(d)).toBe(30);
    expect(d.inventory.coins).toBe(35);
    expect(d.echo).toBeNull();
    expect(recoverEcho(d)).toBe(0);
  });

  it('переход на следующий уровень стирает отголосок', () => {
    const d = createNewGame();
    d.inventory.coins = 30;
    dieAndDropEcho(d, 1, 1);
    advanceLevel(d);
    expect(d.echo).toBeNull();
  });

  it('отдых: здоровье, флаконы и минимум масла', () => {
    const d = createNewGame();
    d.player.hp = 1;
    d.inventory.potions = 0;
    d.player.oil = 10;
    rest(d);
    expect(d.player.hp).toBe(getDerived(d).maxHp);
    expect(d.inventory.potions).toBe(3);
    expect(d.player.oil).toBe(50);
  });
});

describe('мёртвая зона стика', () => {
  it('малые отклонения игнорируются, полное отклонение даёт 1', async () => {
    const { applyDeadzone } = await import('../src/systems/Gamepad');
    expect(applyDeadzone(0.1, 0.1)).toEqual({ x: 0, y: 0 });
    const full = applyDeadzone(1, 0);
    expect(full.x).toBeCloseTo(1);
    const mid = applyDeadzone(0, 0.6);
    expect(mid.y).toBeGreaterThan(0.4);
    expect(mid.y).toBeLessThan(0.6);
  });
});

describe('щит Пепельного рыцаря', () => {
  const front = { shieldAngle: 0, attackAngle: 0.2, raised: true };
  it('лёгкий удар спереди принимается на щит, тяжёлый — выбивает его', () => {
    expect(resolveShield({ ...front, heavy: false })).toBe('block');
    expect(resolveShield({ ...front, heavy: true })).toBe('break');
  });
  it('опущенный щит (атака, оглушение) не защищает', () => {
    expect(resolveShield({ ...front, raised: false, heavy: false })).toBe('open');
  });
  it('удар сбоку проходит, со спины — бонус даже при поднятом щите', () => {
    expect(resolveShield({ shieldAngle: 0, attackAngle: Math.PI / 2, raised: true, heavy: false })).toBe('open');
    expect(resolveShield({ shieldAngle: 0, attackAngle: Math.PI, raised: true, heavy: false })).toBe('back');
    expect(resolveShield({ shieldAngle: 3, attackAngle: -3, raised: true, heavy: true })).toBe('break'); // через ±π
  });
  it('щит поворачивается не быстрее заданной скорости и по кратчайшей дуге', () => {
    expect(turnToward(0, 1, 0.3)).toBeCloseTo(0.3);
    expect(turnToward(0, 0.1, 0.3)).toBe(0.1);
    expect(turnToward(3, -3, 0.1)).toBeCloseTo(3.1); // через ±π, а не назад через 0
    expect(turnToward(-3, 3, 0.1)).toBeCloseTo(-3.1);
  });
});

describe('тьма Фонарщика-отступника', () => {
  it('аура: вне радиуса свет полный, вплотную — минимальный, между — плавно', () => {
    expect(auraMult(DARKNESS.auraRadius + 1)).toBe(1);
    expect(auraMult(0)).toBe(DARKNESS.minMult);
    const mid = auraMult((DARKNESS.auraRadius + DARKNESS.innerRadius) / 2);
    expect(mid).toBeGreaterThan(DARKNESS.minMult);
    expect(mid).toBeLessThan(1);
    expect(auraMult(40)).toBeLessThan(auraMult(60));
  });
  it('несколько отступников не перемножают ауры, гашение сильнее любой ауры', () => {
    expect(playerLightMult([], 0)).toBe(1);
    expect(playerLightMult([0, 0], 0)).toBe(DARKNESS.minMult);
    expect(playerLightMult([200], 1)).toBe(DARKNESS.snuffMult);
    expect(playerLightMult([0], 1)).toBe(DARKNESS.snuffMult);
  });
});
