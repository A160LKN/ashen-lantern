/**
 * Правила боя без зависимостей от движка: стоимость действий, окна неуязвимости и парирования,
 * блок, стойка (posture) врагов. Все числа баланса — здесь, чтобы их было легко настраивать и тестировать.
 */

export const COMBAT = {
  /** Лёгкая атака: цепочка из трёх ударов. */
  light: {
    stamina: 10,
    /** Минимальный запас выносливости, чтобы начать удар. */
    minStamina: 5,
    /** Момент удара от начала анимации, мс. */
    strikeAt: [70, 70, 90],
    /** Длительность удара, мс. */
    duration: [260, 260, 330],
    /** Множитель урона по шагам цепочки. */
    damage: [1, 1.1, 1.4],
    /** Урон по стойке врага (доля от урона). */
    posture: [0.6, 0.6, 1],
    /** С какого момента удара принимается ввод следующего удара цепочки. */
    bufferFrom: 100,
    /** Передышка после третьего удара или обрыва цепочки. */
    recovery: 380,
  },
  heavy: {
    stamina: 24,
    minStamina: 8,
    strikeAt: 300,
    duration: 560,
    damage: 2.1,
    posture: 2.4,
    recovery: 300,
  },
  roll: {
    stamina: 18,
    duration: 340,
    speed: 200,
    /** Окно неуязвимости кувырка: с iFrom до iTo мс. */
    iFrom: 30,
    iTo: 260,
  },
  guard: {
    /** Окно идеального парирования после поднятия защиты, мс. */
    parryWindow: 190,
    /** Скорость движения в стойке защиты (доля от обычной). */
    moveMult: 0.45,
    /** Выносливость за каждую единицу заблокированного урона. */
    staminaPerDamage: 2.2,
    /** Доля урона, проходящая сквозь блок. */
    chip: 0.1,
    /** Доля урона при пробитии защиты. */
    breakDamage: 0.5,
    /** Оглушение при пробитой защите, мс. */
    breakStun: 700,
    /** Сектор защиты: удар засчитывается спереди, если угол к атакующему меньше этого (рад). */
    arc: Math.PI * 0.55,
  },
  drink: {
    duration: 700,
    healAt: 380,
    moveMult: 0.35,
  },
  /** Щит врага (Пепельный рыцарь): закрывает фронт, тяжёлый удар его выбивает, со спины — бонус. */
  shield: {
    /** Сектор щита: удар спереди в пределах этого угла от направления щита (рад). */
    arc: Math.PI * 0.36,
    /** Удар со спины: угол от направления щита больше этого (рад). */
    backArc: Math.PI * 0.64,
    /** Скорость поворота щита к игроку, рад/с — кувырок мимо рыцаря успевает зайти за спину. */
    turnRate: 2.4,
    /** Доля урона по стойке, которая проходит при блоке щитом. */
    blockPosture: 0.35,
    /** Доля урона, проходящая при выбивании щита тяжёлым ударом. */
    breakDamage: 0.5,
    /** Сколько щит опущен после выбивания, мс. */
    downMs: 2600,
    /** Удар со спины: множители урона и урона по стойке. */
    backDamage: 1.3,
    backPosture: 1.5,
  },
  /** Критический удар по оглушённому врагу (рипост). */
  riposteMult: 3,
  hitstop: { light: 45, heavy: 80, parry: 130, riposte: 110 },
};

export type GuardResult =
  | { kind: 'none' }
  | { kind: 'parry' }
  | { kind: 'block'; damage: number; staminaCost: number }
  | { kind: 'break'; damage: number };

export type ShieldResult = 'open' | 'block' | 'break' | 'back';

/**
 * Удар игрока по врагу со щитом.
 * shieldAngle — куда смотрит щит; attackAngle — направление от врага к игроку.
 * Поднятый щит спереди держит лёгкие удары и выбивается тяжёлым; со спины щит не спасает никогда.
 */
export function resolveShield(o: { shieldAngle: number; attackAngle: number; heavy: boolean; raised: boolean }): ShieldResult {
  const d = angleDiff(o.shieldAngle, o.attackAngle);
  if (d > COMBAT.shield.backArc) return 'back';
  if (!o.raised || d > COMBAT.shield.arc) return 'open';
  return o.heavy ? 'break' : 'block';
}

/** Поворот угла `from` к `to` не быстрее чем на `maxStep` рад. */
export function turnToward(from: number, to: number, maxStep: number): number {
  let d = (to - from) % (Math.PI * 2);
  if (d > Math.PI) d -= Math.PI * 2;
  if (d < -Math.PI) d += Math.PI * 2;
  if (Math.abs(d) <= maxStep) return to;
  return from + Math.sign(d) * maxStep;
}

/** Разница углов в диапазоне [0, π]. */
export function angleDiff(a: number, b: number): number {
  let d = Math.abs(a - b) % (Math.PI * 2);
  if (d > Math.PI) d = Math.PI * 2 - d;
  return d;
}

/**
 * Разрешение удара по игроку в стойке защиты.
 * @param facingAngle куда смотрит игрок
 * @param attackAngle направление от игрока к источнику удара
 * @param guardTime сколько мс поднята защита (null — защиты нет)
 */
export function resolveGuard(opts: {
  damage: number;
  stamina: number;
  facingAngle: number;
  attackAngle: number;
  guardTime: number | null;
  parryable: boolean;
  blockable: boolean;
  /** Окно парирования, мс (по умолчанию — базовое; фонарь может его расширить). */
  parryWindow?: number;
}): GuardResult {
  const g = COMBAT.guard;
  if (opts.guardTime === null || !opts.blockable) return { kind: 'none' };
  if (angleDiff(opts.facingAngle, opts.attackAngle) > g.arc) return { kind: 'none' };
  if (opts.parryable && opts.guardTime <= (opts.parryWindow ?? g.parryWindow)) return { kind: 'parry' };
  const staminaCost = Math.ceil(opts.damage * g.staminaPerDamage);
  if (staminaCost > opts.stamina) return { kind: 'break', damage: Math.max(1, Math.round(opts.damage * g.breakDamage)) };
  return { kind: 'block', damage: Math.round(opts.damage * g.chip), staminaCost };
}

/** Стойка врага: накапливается от ударов, при заполнении враг оглушён и открыт для рипоста. */
export interface Posture {
  value: number;
  max: number;
  /** Время с последнего удара по стойке, мс. */
  idle: number;
}

/** Через сколько мс без ударов стойка начинает восстанавливаться и с какой скоростью (доля max в секунду). */
export const POSTURE_REGEN_DELAY = 1600;
export const POSTURE_REGEN_RATE = 0.18;

/** Добавляет урон по стойке. Возвращает true, если стойка сломана. */
export function addPosture(p: Posture, amount: number): boolean {
  p.idle = 0;
  p.value = Math.min(p.max, p.value + Math.max(0, amount));
  return p.value >= p.max;
}

export function tickPosture(p: Posture, dt: number): void {
  p.idle += dt;
  if (p.idle > POSTURE_REGEN_DELAY && p.value > 0) p.value = Math.max(0, p.value - p.max * POSTURE_REGEN_RATE * (dt / 1000));
}

/** Урон удара игрока с учётом шага цепочки, тяжёлого удара, крита и рипоста. */
export function strikeDamage(base: number, opts: { combo?: number; heavy?: boolean; crit?: boolean; riposte?: boolean; roll?: number }): number {
  const step = Math.min(2, Math.max(0, opts.combo ?? 0));
  let m = opts.heavy ? COMBAT.heavy.damage : COMBAT.light.damage[step];
  if (opts.crit) m *= 1.8;
  if (opts.riposte) m *= COMBAT.riposteMult;
  return Math.max(1, Math.round(base * m * (opts.roll ?? 1)));
}
