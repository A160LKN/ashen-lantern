/**
 * Локализация. Ключ перевода — исходная русская строка: код остаётся читаемым, данные (уровни, враги,
 * задания) не меняются, а переводятся при показе. Подстановки — {name}.
 * Полноту английского словаря проверяет тест tests/i18n.test.ts.
 */
import { EN } from './en';

export type Lang = 'ru' | 'en';
export const LANGS: { id: Lang; label: string }[] = [
  { id: 'ru', label: 'Русский' },
  { id: 'en', label: 'English' },
];

let lang: Lang = 'ru';
/** Строки без перевода, встреченные в игре (для отладки и тестов). */
export const missing = new Set<string>();

export function setLang(l: Lang): void {
  lang = l;
}

export function getLang(): Lang {
  return lang;
}

/** Язык по умолчанию: русский для русской системы, иначе английский. */
export function detectLang(navLang: string | undefined): Lang {
  return navLang?.toLowerCase().startsWith('ru') ? 'ru' : 'en';
}

export function tr(src: string, params?: Record<string, string | number>): string {
  let s = src;
  if (lang === 'en') {
    const t = EN[src];
    if (t === undefined) missing.add(src);
    else s = t;
  }
  return params ? s.replace(/\{(\w+)\}/g, (m, k: string) => (k in params ? String(params[k]) : m)) : s;
}
