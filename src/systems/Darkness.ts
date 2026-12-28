/**
 * Тьма Фонарщика-отступника: его фонарь пьёт чужой свет. Чистые правила без движка — легко настраивать и тестировать.
 * - Аура: чем ближе отступник, тем меньше радиус фонаря героя и тем быстрее горит масло.
 * - «Гашение»: после замаха (его прерывает любой удар) свет героя почти гаснет на несколько секунд.
 */
export const DARKNESS = {
  /** Радиус ауры, пиксели. */
  auraRadius: 80,
  /** Вплотную (ближе этого) свет падает до minMult. */
  innerRadius: 24,
  minMult: 0.4,
  /** Расход масла внутри ауры (множитель). */
  oilDrainMult: 2,
  /** Гашение: свет героя × snuffMult на snuffMs. */
  snuffMult: 0.22,
  snuffMs: 3500,
  /** Замах гашения и перезарядка, мс; дальность — радиус ауры. */
  castMs: 800,
  castCooldown: 7000,
};

/** Множитель радиуса света героя от расстояния до одного отступника: 1 вне ауры, minMult вплотную. */
export function auraMult(dist: number): number {
  const { auraRadius, innerRadius, minMult } = DARKNESS;
  if (dist >= auraRadius) return 1;
  if (dist <= innerRadius) return minMult;
  const k = (dist - innerRadius) / (auraRadius - innerRadius);
  return minMult + (1 - minMult) * k;
}

/** Итоговый множитель света: сильнейшая из аур (не перемножаются, чтобы двое не гасили свет полностью) и гашение. */
export function playerLightMult(dists: number[], snuffLeft: number): number {
  let m = 1;
  for (const d of dists) m = Math.min(m, auraMult(d));
  if (snuffLeft > 0) m = Math.min(m, DARKNESS.snuffMult);
  return m;
}
