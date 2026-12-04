/**
 * Ввод игрового мира без Phaser: клавиатура (по привязкам), мышь и геймпад сводятся в команды героя за кадр.
 * Сцена только передаёт сюда события и время; правила (касание/удержание кувырка, правые модификаторы,
 * очереди ударов мышью, сброс при потере фокуса) живут здесь и проверяются юнит-тестами.
 */
import type { PlayerInput } from '../entities/Player';
import type { Bindings } from './Bindings';
import { BTN, type PadState } from './Gamepad';

/** Короткое нажатие кнопки кувырка (мс) — кувырок; дольше — бег. */
export const ROLL_TAP_MS = 220;

/** Правый Shift/Ctrl/Alt — то же, что левый: привязки хранятся для левого. */
export function normalizeCode(code: string): string {
  return code.replace(/^(Shift|Control|Alt)Right$/, '$1Left');
}

export interface FrameCommands extends PlayerInput {
  interact: boolean;
  pause: boolean;
  inventory: boolean;
}

export class InputState {
  private held = new Set<string>();
  private pressed = new Set<string>();
  /** Сколько держится клавиша кувырка (мс), -1 — не нажата. */
  private rollKeyHeld = -1;
  /** То же для кнопки B геймпада. */
  private padBHeld = -1;
  private rollQueued = false;
  private attackQueued = false;
  private heavyQueued = false;
  private aim: number | undefined;

  keyDown(rawCode: string, repeat: boolean, b: Bindings): void {
    const code = normalizeCode(rawCode);
    this.held.add(code);
    if (repeat) return;
    this.pressed.add(code);
    if (code === b.roll) this.rollKeyHeld = 0;
  }

  /** `active` — сцена мира работает (не на паузе): иначе отпускание не превращается в кувырок. */
  keyUp(rawCode: string, b: Bindings, active = true): void {
    const code = normalizeCode(rawCode);
    this.held.delete(code);
    if (!active) return;
    if (code === b.roll && this.rollKeyHeld >= 0) {
      if (this.rollKeyHeld <= ROLL_TAP_MS) this.rollQueued = true;
      this.rollKeyHeld = -1;
    }
  }

  /** Клик мышью: левая — удар, средняя — тяжёлый удар в сторону курсора. */
  pointer(button: 'left' | 'middle', aim: number): void {
    this.aim = aim;
    if (button === 'left') this.attackQueued = true;
    else this.heavyQueued = true;
  }

  /** Окно потеряло фокус: отпущенные вне окна клавиши не должны «залипать». */
  blur(): void {
    this.pressed.clear();
    this.held.clear();
    this.rollKeyHeld = -1;
  }

  /** Новый уровень или перезапуск сцены. */
  reset(): void {
    this.blur();
    this.padBHeld = -1;
    this.rollQueued = false;
    this.attackQueued = false;
    this.heavyQueued = false;
    this.aim = undefined;
  }

  /** Сбросить разовые нажатия (возврат из паузы и меню). */
  clearPressed(): void {
    this.pressed.clear();
  }

  isHeld(code: string): boolean {
    return this.held.has(code);
  }

  /** Начало кадра: копим время удержаний. */
  tick(dt: number, pad: PadState): void {
    if (this.rollKeyHeld >= 0) this.rollKeyHeld += dt;
    if (pad.pressed.has(BTN.B)) this.padBHeld = 0;
    else if (this.padBHeld >= 0 && pad.held.has(BTN.B)) this.padBHeld += dt;
  }

  /** Забрать нажатия кадра: что не использовано в этом кадре, в следующий не переходит. */
  takePressed(): Set<string> {
    const p = this.pressed;
    this.pressed = new Set();
    return p;
  }

  /**
   * Команды героя на кадр. Вызывать после takePressed(); очереди мыши и кувырка расходуются.
   * `locked` — короткая блокировка после диалога/паузы или гибель: движение и действия игнорируются.
   */
  commands(pressed: Set<string>, b: Bindings, pad: PadState, locked: boolean, rightMouse: boolean): FrameCommands {
    const down = (c: string) => this.held.has(c);
    // Геймпад: B — касание кувырок, удержание бег; RB/Y — удары, RT — тяжёлый, LB/LT — защита, X — флакон.
    const padRoll = pad.released.has(BTN.B) && this.padBHeld >= 0 && this.padBHeld <= ROLL_TAP_MS;
    if (!pad.held.has(BTN.B)) this.padBHeld = -1;
    const kmx = (down(b.right) || down('ArrowRight') ? 1 : 0) - (down(b.left) || down('ArrowLeft') ? 1 : 0);
    const kmy = (down(b.down) || down('ArrowDown') ? 1 : 0) - (down(b.up) || down('ArrowUp') ? 1 : 0);
    const keys = kmx !== 0 || kmy !== 0;
    const out: FrameCommands = {
      mx: locked ? 0 : keys ? kmx : pad.lx,
      my: locked ? 0 : keys ? kmy : pad.ly,
      attack: !locked && (down(b.attack) || pressed.has(b.attack) || this.attackQueued || pad.held.has(BTN.RB)),
      heavy: !locked && (pressed.has(b.heavy) || this.heavyQueued || pad.pressed.has(BTN.RT) || pad.pressed.has(BTN.Y)),
      guard: !locked && (down(b.guard) || rightMouse || pad.held.has(BTN.LB) || pad.held.has(BTN.LT)),
      roll: !locked && (this.rollQueued || padRoll),
      drink: !locked && (pressed.has(b.drink) || pad.pressed.has(BTN.X)),
      sprint: down(b.roll) || pad.held.has(BTN.B),
      aim: this.attackQueued || this.heavyQueued ? this.aim : undefined,
      interact: pressed.has(b.interact),
      pause: !locked && pressed.has('Escape'),
      inventory: !locked && (pressed.has(b.inventory) || pressed.has('Tab')),
    };
    this.attackQueued = false;
    this.heavyQueued = false;
    this.rollQueued = false;
    this.aim = undefined;
    return out;
  }
}
