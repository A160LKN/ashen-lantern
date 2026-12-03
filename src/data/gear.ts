/**
 * Снаряжение как билды: клинок меняет ритм боя, фонарь — отношения со светом.
 * Все значения — множители к базовым правилам из systems/Combat.ts и getDerived.
 */
export type BladeId = 'sword' | 'dagger' | 'hammer';
export type LanternId = 'old' | 'rusty' | 'choir';

export interface BladeDef {
  id: BladeId;
  name: string;
  desc: string;
  /** Урон лёгких ударов. */
  damage: number;
  /** Длительность ударов (меньше — быстрее). */
  speed: number;
  /** Стоимость ударов в выносливости. */
  stamina: number;
  /** Урон по стойке от лёгких ударов. */
  posture: number;
  heavyDamage: number;
  heavyPosture: number;
  /** Прибавка к шансу крита. */
  crit: number;
}

export interface LanternDef {
  id: LanternId;
  name: string;
  desc: string;
  radius: number;
  drain: number;
  /** Прибавка к окну парирования, мс. */
  parryBonus: number;
}

export const BLADES: Record<BladeId, BladeDef> = {
  sword: {
    id: 'sword', name: 'Меч Носителя', desc: 'Баланс скорости и силы.',
    damage: 1, speed: 1, stamina: 1, posture: 1, heavyDamage: 1, heavyPosture: 1, crit: 0,
  },
  dagger: {
    id: 'dagger', name: 'Кинжал отступника', desc: 'Быстрые дешёвые удары, чаще криты.',
    damage: 0.72, speed: 0.75, stamina: 0.65, posture: 0.8, heavyDamage: 0.8, heavyPosture: 0.8, crit: 0.1,
  },
  hammer: {
    id: 'hammer', name: 'Молот Цитадели', desc: 'Медленный; ломает стойку и щиты.',
    damage: 1.3, speed: 1.3, stamina: 1.4, posture: 1.5, heavyDamage: 1.25, heavyPosture: 1.6, crit: -0.04,
  },
};

export const LANTERNS: Record<LanternId, LanternDef> = {
  old: { id: 'old', name: 'Старый фонарь', desc: 'Надёжный свет без причуд.', radius: 1, drain: 1, parryBonus: 0 },
  rusty: { id: 'rusty', name: 'Ржавый фонарь', desc: 'Слабее свет, масла вдвое дольше.', radius: 0.82, drain: 0.5, parryBonus: 0 },
  choir: { id: 'choir', name: 'Фонарь Летописца', desc: 'Окно парирования шире, свет тусклее.', radius: 0.92, drain: 1.1, parryBonus: 60 },
};

/** Находки на картах: символ → предмет. */
export const GEAR_PICKUPS = [
  { kind: 'blade', id: 'dagger' },
  { kind: 'blade', id: 'hammer' },
  { kind: 'lantern', id: 'rusty' },
  { kind: 'lantern', id: 'choir' },
] as const;

export const GEAR_CHARS: Record<string, number> = { '1': 0, '2': 1, '3': 2 };

/** Индекс фонаря Хора в GEAR_PICKUPS: выпадает после победы над Хором Летописцев. */
export const GEAR_CHOIR = 3;
