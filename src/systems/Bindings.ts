/**
 * Переназначение клавиш: действие → код клавиши (KeyboardEvent.code).
 * Чистая логика без Phaser: значения по умолчанию, проверка, обмен при конфликте, подписи клавиш.
 * Стрелки всегда двигают героя, Esc — всегда пауза/назад, мышь не переназначается.
 */
import { tr } from '../i18n';

export type Action = 'up' | 'down' | 'left' | 'right' | 'attack' | 'heavy' | 'guard' | 'roll' | 'interact' | 'drink' | 'inventory';

export type Bindings = Record<Action, string>;

export const ACTIONS: { id: Action; label: string }[] = [
  { id: 'up', label: 'Вверх' },
  { id: 'down', label: 'Вниз' },
  { id: 'left', label: 'Влево' },
  { id: 'right', label: 'Вправо' },
  { id: 'attack', label: 'Удар' },
  { id: 'heavy', label: 'Тяжёлый удар' },
  { id: 'guard', label: 'Защита / парирование' },
  { id: 'roll', label: 'Кувырок (касание) / бег' },
  { id: 'interact', label: 'Взаимодействие' },
  { id: 'drink', label: 'Флакон Угля' },
  { id: 'inventory', label: 'Инвентарь' },
];

export const DEFAULT_BINDINGS: Bindings = {
  up: 'KeyW', down: 'KeyS', left: 'KeyA', right: 'KeyD',
  attack: 'Space', heavy: 'KeyR', guard: 'KeyF', roll: 'ShiftLeft',
  interact: 'KeyE', drink: 'KeyQ', inventory: 'KeyI',
};

/** Клавиши, которые нельзя назначить: системные и закреплённые за меню. */
export const RESERVED = new Set(['Escape', 'Enter', 'NumpadEnter', 'ArrowUp', 'ArrowDown', 'ArrowLeft', 'ArrowRight', 'Tab', 'MetaLeft', 'MetaRight', 'ContextMenu', 'F11', 'F12']);

const VALID_CODE = /^(Key[A-Z]|Digit[0-9]|Numpad[0-9]|F([1-9]|10)|Space|Backquote|Minus|Equal|BracketLeft|BracketRight|Backslash|Semicolon|Quote|Comma|Period|Slash|CapsLock|ShiftLeft|ShiftRight|ControlLeft|ControlRight|AltLeft|AltRight|Backspace|Insert|Delete|Home|End|PageUp|PageDown|NumpadAdd|NumpadSubtract|NumpadMultiply|NumpadDivide|NumpadDecimal)$/;

/** Левый и правый модификатор считаются одной клавишей: игрок не помнит, какой Shift нажал. */
function normalizeModifier(code: string): string {
  return /^(Shift|Control|Alt)Right$/.test(code) ? code.replace('Right', 'Left') : code;
}

export function canBind(code: string): boolean {
  return !RESERVED.has(code) && VALID_CODE.test(code);
}

/**
 * Назначает клавишу действию. Если клавиша уже занята другим действием — действия меняются клавишами,
 * чтобы ни одно не осталось без управления. Возвращает новые привязки и действие, с которым произошёл обмен.
 */
export function rebind(b: Bindings, action: Action, rawCode: string): { bindings: Bindings; swapped: Action | null } {
  const code = normalizeModifier(rawCode);
  if (!canBind(code)) return { bindings: b, swapped: null };
  const next = { ...b };
  const other = (Object.keys(b) as Action[]).find((a) => a !== action && b[a] === code) ?? null;
  if (other) next[other] = b[action];
  next[action] = code;
  return { bindings: next, swapped: other };
}

export function sanitizeBindings(raw: unknown): Bindings {
  const out = { ...DEFAULT_BINDINGS };
  if (!raw || typeof raw !== 'object') return out;
  const r = raw as Record<string, unknown>;
  for (const { id } of ACTIONS) {
    const v = r[id];
    if (typeof v === 'string' && canBind(normalizeModifier(v))) out[id] = normalizeModifier(v);
  }
  // Повторы недопустимы: при совпадении конфликтующее действие возвращается к значению по умолчанию,
  // а если и оно занято — сбрасываются все привязки.
  const seen = new Map<string, Action>();
  for (const { id } of ACTIONS) {
    if (seen.has(out[id])) out[id] = DEFAULT_BINDINGS[id];
    seen.set(out[id], id);
  }
  return new Set(Object.values(out)).size === ACTIONS.length ? out : { ...DEFAULT_BINDINGS };
}

/** Действие, привязанное к коду клавиши (с учётом правых модификаторов). */
export function actionOf(b: Bindings, code: string): Action | null {
  const c = normalizeModifier(code);
  return (Object.keys(b) as Action[]).find((a) => b[a] === c) ?? null;
}

const NAMES: Record<string, string> = {
  Space: 'Пробел', ShiftLeft: 'Shift', ControlLeft: 'Ctrl', AltLeft: 'Alt', CapsLock: 'Caps',
  Backspace: '⌫', Backquote: '`', Minus: '-', Equal: '=', BracketLeft: '[', BracketRight: ']', Backslash: '\\',
  Semicolon: ';', Quote: "'", Comma: ',', Period: '.', Slash: '/', Insert: 'Ins', Delete: 'Del', Home: 'Home',
  End: 'End', PageUp: 'PgUp', PageDown: 'PgDn', NumpadAdd: 'Num+', NumpadSubtract: 'Num-', NumpadMultiply: 'Num*',
  NumpadDivide: 'Num/', NumpadDecimal: 'Num.', Escape: 'Esc', Tab: 'Tab', Enter: 'Enter',
  ArrowUp: '↑', ArrowDown: '↓', ArrowLeft: '←', ArrowRight: '→',
};

/** Короткая подпись клавиши для подсказок: KeyE → E, Digit1 → 1, Space → Пробел. */
export function keyLabel(code: string): string {
  const c = normalizeModifier(code);
  if (NAMES[c]) return tr(NAMES[c]);
  const m = /^(?:Key|Digit)(.)$/.exec(c) ?? /^Numpad([0-9])$/.exec(c);
  if (m) return c.startsWith('Numpad') ? `Num${m[1]}` : m[1];
  return c;
}
