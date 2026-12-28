import { describe, expect, it } from 'vitest';
import { ACTIONS, actionOf, canBind, DEFAULT_BINDINGS, keyLabel, rebind, sanitizeBindings } from '../src/systems/Bindings';
import { loadSettings } from '../src/systems/Settings';
import { createMemoryStorage } from '../src/systems/Storage';

describe('привязки клавиш', () => {
  it('по умолчанию у каждого действия своя клавиша', () => {
    expect(new Set(Object.values(DEFAULT_BINDINGS)).size).toBe(ACTIONS.length);
  });

  it('назначение свободной клавиши', () => {
    const { bindings, swapped } = rebind(DEFAULT_BINDINGS, 'drink', 'KeyG');
    expect(bindings.drink).toBe('KeyG');
    expect(swapped).toBeNull();
    expect(DEFAULT_BINDINGS.drink).toBe('KeyQ'); // исходные привязки не меняются
  });

  it('конфликт: действия меняются клавишами', () => {
    const { bindings, swapped } = rebind(DEFAULT_BINDINGS, 'attack', 'KeyF');
    expect(swapped).toBe('guard');
    expect(bindings.attack).toBe('KeyF');
    expect(bindings.guard).toBe('Space');
    expect(new Set(Object.values(bindings)).size).toBe(ACTIONS.length);
  });

  it('системные клавиши не назначаются; правый модификатор = левый', () => {
    for (const c of ['Escape', 'Enter', 'ArrowUp', 'Tab', 'Unidentified', '']) {
      expect(canBind(c)).toBe(false);
      expect(rebind(DEFAULT_BINDINGS, 'drink', c).bindings).toBe(DEFAULT_BINDINGS);
    }
    expect(rebind(DEFAULT_BINDINGS, 'drink', 'ControlRight').bindings.drink).toBe('ControlLeft');
    expect(actionOf(DEFAULT_BINDINGS, 'ShiftRight')).toBe('roll');
    expect(actionOf(DEFAULT_BINDINGS, 'KeyZ')).toBeNull();
  });

  it('sanitize: мусор, повторы и недопустимые клавиши', () => {
    expect(sanitizeBindings(null)).toEqual(DEFAULT_BINDINGS);
    expect(sanitizeBindings({ drink: 'KeyG', attack: 42, guard: 'Escape' })).toEqual({ ...DEFAULT_BINDINGS, drink: 'KeyG' });
    const dup = sanitizeBindings({ drink: 'KeyE' }); // занято взаимодействием
    expect(new Set(Object.values(dup)).size).toBe(ACTIONS.length);
    expect(dup.interact).toBe('KeyE');
    const chaos = sanitizeBindings({ up: 'KeyQ', drink: 'KeyW' });
    expect(new Set(Object.values(chaos)).size).toBe(ACTIONS.length);
  });

  it('настройки без привязок (старый формат) получают значения по умолчанию', () => {
    const s = createMemoryStorage();
    s.setItem('ashen-lantern.settings', JSON.stringify({ musicVolume: 0.3 }));
    expect(loadSettings(s).bindings).toEqual(DEFAULT_BINDINGS);
    s.setItem('ashen-lantern.settings', JSON.stringify({ bindings: { heavy: 'Digit2' } }));
    expect(loadSettings(s).bindings.heavy).toBe('Digit2');
  });

  it('подписи клавиш', () => {
    expect(keyLabel('KeyE')).toBe('E');
    expect(keyLabel('Digit1')).toBe('1');
    expect(keyLabel('Space')).toBe('Пробел');
    expect(keyLabel('ShiftRight')).toBe('Shift');
    expect(keyLabel('Numpad5')).toBe('Num5');
    expect(keyLabel('F5')).toBe('F5');
  });
});
