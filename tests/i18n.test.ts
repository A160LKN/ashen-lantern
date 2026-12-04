/** Полнота перевода: каждая строка интерфейса и данных имеет английский вариант с теми же подстановками. */
import { afterEach, describe, expect, it } from 'vitest';
import { ACHIEVEMENTS } from '../src/data/achievements';
import { ENEMIES } from '../src/data/enemies';
import { BLADES, LANTERNS } from '../src/data/gear';
import { LEVELS } from '../src/data/levels';
import { QUESTS } from '../src/data/quests';
import { UPGRADES } from '../src/data/upgrades';
import { detectLang, missing, setLang, tr } from '../src/i18n';
import { EN } from '../src/i18n/en';
import { ACTIONS, keyLabel } from '../src/systems/Bindings';
import { DIFFICULTY } from '../src/systems/Settings';

const CYR = /[а-яА-ЯёЁ]/;

/** Исходники игры как текст (Vite подставляет их при сборке теста). */
const SOURCES = import.meta.glob('../src/**/*.ts', { query: '?raw', import: 'default', eager: true }) as Record<string, string>;

/** Ключи из вызовов tr('…') в исходниках. */
function codeKeys(): string[] {
  const keys = new Set<string>();
  for (const text of Object.values(SOURCES)) {
    for (const m of text.matchAll(/\btr\('((?:[^'\\]|\\.)*)'/g)) keys.add(m[1].replace(/\\n/g, '\n').replace(/\\'/g, "'"));
  }
  return [...keys];
}

/** Строки данных, которые переводятся при показе. */
function dataKeys(): string[] {
  const out: string[] = [];
  for (const l of LEVELS) out.push(l.name, l.subtitle, l.npc.name, ...l.npc.lines, ...l.npc.repeatLines, ...(l.npc.doneLines ?? []));
  for (const e of Object.values(ENEMIES)) out.push(e.name);
  for (const q of QUESTS) out.push(q.title);
  for (const u of UPGRADES) out.push(u.name, u.desc);
  for (const a of ACHIEVEMENTS) out.push(a.title, a.desc);
  for (const g of [...Object.values(BLADES), ...Object.values(LANTERNS)]) out.push(g.name, g.desc);
  for (const d of Object.values(DIFFICULTY)) out.push(d.label);
  for (const a of ACTIONS) out.push(a.label);
  out.push('Пробел');
  out.push('Файл сохранения повреждён', 'Неизвестный формат сохранения', 'Сохранение из более новой версии игры', 'Контрольная сумма не совпадает', 'Данные сохранения некорректны');
  out.push('Максимальный уровень', 'Недостаточно монет');
  return out;
}

const params = (s: string) => [...s.matchAll(/\{(\w+)\}/g)].map((m) => m[1]).sort();

afterEach(() => setLang('ru'));

describe('локализация', () => {
  it('в коде есть строки для перевода (проверка самого сканера)', () => {
    expect(codeKeys().length).toBeGreaterThan(150);
  });

  it('у каждой строки есть английский перевод без кириллицы и с теми же подстановками', () => {
    const keys = [...new Set([...codeKeys(), ...dataKeys()])].filter((k) => CYR.test(k));
    const absent = keys.filter((k) => EN[k] === undefined);
    expect(absent, `нет перевода:\n${absent.join('\n')}`).toEqual([]);
    for (const k of keys) {
      expect(CYR.test(EN[k]), `кириллица в переводе «${k}»`).toBe(false);
      expect(params(EN[k]), `подстановки в «${k}»`).toEqual(params(k));
    }
  });

  it('в словаре нет устаревших ключей', () => {
    const keys = new Set([...codeKeys(), ...dataKeys()]);
    const stale = Object.keys(EN).filter((k) => !keys.has(k));
    expect(stale, `лишние ключи:\n${stale.join('\n')}`).toEqual([]);
  });

  it('tr: язык, подстановки, запасной вариант', () => {
    expect(tr('Масло для фонаря +{n}', { n: 40 })).toBe('Масло для фонаря +40');
    setLang('en');
    expect(tr('Масло для фонаря +{n}', { n: 40 })).toBe(EN['Масло для фонаря +{n}'].replace('{n}', '40'));
    expect(tr('строка без перевода')).toBe('строка без перевода');
    expect(missing.has('строка без перевода')).toBe(true);
    expect(keyLabel('Space')).toBe(EN['Пробел']);
    expect(detectLang('ru-RU')).toBe('ru');
    expect(detectLang('en-US')).toBe('en');
    expect(detectLang(undefined)).toBe('en');
  });
});
