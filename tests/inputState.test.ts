/** Правила ввода мира: касание/удержание кувырка, правые модификаторы, очереди мыши, геймпад, блокировка. */
import { describe, expect, it } from 'vitest';
import { DEFAULT_BINDINGS } from '../src/systems/Bindings';
import { BTN, type PadState } from '../src/systems/Gamepad';
import { InputState, normalizeCode, ROLL_TAP_MS } from '../src/systems/InputState';

const b = { ...DEFAULT_BINDINGS };
const pad = (p: Partial<PadState> = {}): PadState => ({ connected: false, lx: 0, ly: 0, held: new Set(), pressed: new Set(), released: new Set(), ...p });

/** Один кадр: время, нажатия, команды. */
function frame(inp: InputState, dt = 16, opts: { pad?: PadState; locked?: boolean; rmb?: boolean } = {}) {
  const p = opts.pad ?? pad();
  inp.tick(dt, p);
  return inp.commands(inp.takePressed(), b, p, opts.locked ?? false, opts.rmb ?? false);
}

describe('InputState', () => {
  it('правые модификаторы приводятся к левым', () => {
    expect(normalizeCode('ShiftRight')).toBe('ShiftLeft');
    expect(normalizeCode('AltRight')).toBe('AltLeft');
    expect(normalizeCode('KeyE')).toBe('KeyE');
  });

  it('короткое нажатие Shift — кувырок один раз; удержание — бег без кувырка', () => {
    const inp = new InputState();
    inp.keyDown('ShiftRight', false, b);
    expect(frame(inp).sprint).toBe(true);
    inp.keyUp('ShiftRight', b);
    expect(frame(inp).roll).toBe(true);
    expect(frame(inp).roll).toBe(false);

    inp.keyDown('ShiftLeft', false, b);
    for (let t = 0; t <= ROLL_TAP_MS; t += 20) frame(inp, 20);
    inp.keyUp('ShiftLeft', b);
    const c = frame(inp);
    expect(c.roll).toBe(false);
    expect(c.sprint).toBe(false);
  });

  it('отпускание на паузе не превращается в кувырок; автоповтор не даёт новых нажатий', () => {
    const inp = new InputState();
    inp.keyDown('ShiftLeft', false, b);
    inp.keyUp('ShiftLeft', b, false);
    expect(frame(inp).roll).toBe(false);
    inp.keyDown('KeyQ', false, b);
    expect(frame(inp).drink).toBe(true);
    inp.keyDown('KeyQ', true, b);
    expect(frame(inp).drink).toBe(false);
  });

  it('нажатие внутри одного кадра не теряется; неиспользованное не переходит в следующий кадр', () => {
    const inp = new InputState();
    inp.keyDown('KeyE', false, b);
    inp.keyUp('KeyE', b);
    expect(frame(inp).interact).toBe(true);
    expect(frame(inp).interact).toBe(false);
  });

  it('движение: привязки и стрелки, клавиатура важнее стика; блокировка всё гасит', () => {
    const inp = new InputState();
    inp.keyDown('KeyD', false, b);
    inp.keyDown('ArrowUp', false, b);
    expect(frame(inp, 16, { pad: pad({ lx: -1, ly: 1 }) })).toMatchObject({ mx: 1, my: -1 });
    inp.blur();
    expect(frame(inp, 16, { pad: pad({ lx: -0.5, ly: 0.25 }) })).toMatchObject({ mx: -0.5, my: 0.25 });
    inp.keyDown('KeyD', false, b);
    inp.keyDown('Escape', false, b);
    const c = frame(inp, 16, { locked: true });
    expect(c).toMatchObject({ mx: 0, my: 0, pause: false, attack: false });
  });

  it('клик мышью: удар с прицелом расходуется за кадр; ПКМ — защита', () => {
    const inp = new InputState();
    inp.pointer('left', 1.5);
    const c = frame(inp);
    expect(c).toMatchObject({ attack: true, aim: 1.5 });
    expect(frame(inp)).toMatchObject({ attack: false, aim: undefined });
    inp.pointer('middle', -1);
    expect(frame(inp)).toMatchObject({ heavy: true, aim: -1 });
    expect(frame(inp, 16, { rmb: true }).guard).toBe(true);
  });

  it('геймпад: касание B — кувырок, удержание — бег; кнопки действий', () => {
    const inp = new InputState();
    frame(inp, 16, { pad: pad({ held: new Set([BTN.B]), pressed: new Set([BTN.B]) }) });
    expect(frame(inp, 16, { pad: pad({ released: new Set([BTN.B]) }) }).roll).toBe(true);

    frame(inp, 16, { pad: pad({ held: new Set([BTN.B]), pressed: new Set([BTN.B]) }) });
    for (let t = 0; t <= ROLL_TAP_MS; t += 20) expect(frame(inp, 20, { pad: pad({ held: new Set([BTN.B]) }) }).sprint).toBe(true);
    expect(frame(inp, 16, { pad: pad({ released: new Set([BTN.B]) }) }).roll).toBe(false);

    const c = frame(inp, 16, { pad: pad({ held: new Set([BTN.RB, BTN.LB]), pressed: new Set([BTN.X, BTN.RT]) }) });
    expect(c).toMatchObject({ attack: true, guard: true, drink: true, heavy: true });
  });

  it('инвентарь — по привязке и Tab; сброс очищает всё', () => {
    const inp = new InputState();
    inp.keyDown('Tab', false, b);
    expect(frame(inp).inventory).toBe(true);
    inp.keyDown('KeyF', false, b);
    inp.pointer('left', 0);
    inp.reset();
    expect(inp.isHeld('KeyF')).toBe(false);
    expect(frame(inp)).toMatchObject({ guard: false, attack: false });
  });
});
