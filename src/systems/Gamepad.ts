/**
 * Геймпад (стандартная раскладка Gamepad API: Xbox, PlayStation, Steam Deck через Steam Input).
 * В игре сцена читает состояние напрямую (аналоговое движение, удержания).
 * В меню и диалогах кнопки превращаются в события клавиатуры, которые уже понимает весь интерфейс:
 * крестовина/стик → стрелки, A → E (выбор), B → Esc (назад), Start → Esc, Back → I.
 */

export const BTN = {
  A: 0, B: 1, X: 2, Y: 3, LB: 4, RB: 5, LT: 6, RT: 7, BACK: 8, START: 9, LS: 10, RS: 11,
  UP: 12, DOWN: 13, LEFT: 14, RIGHT: 15,
} as const;

export const DEADZONE = 0.25;

export interface PadState {
  connected: boolean;
  lx: number;
  ly: number;
  held: Set<number>;
  pressed: Set<number>;
  released: Set<number>;
  /** Когда кнопка была нажата (performance.now), для различения касания и удержания. */
  downAt: Map<number, number>;
}

/** Мёртвая зона стика с плавным выходом: малые отклонения игнорируются, дальше — линейно до 1. */
export function applyDeadzone(x: number, y: number, dz = DEADZONE): { x: number; y: number } {
  const len = Math.hypot(x, y);
  if (len < dz) return { x: 0, y: 0 };
  const k = Math.min(1, (len - dz) / (1 - dz)) / len;
  return { x: x * k, y: y * k };
}

type PadSource = () => (Gamepad | null)[];

class GamepadInput {
  state: PadState = { connected: false, lx: 0, ly: 0, held: new Set(), pressed: new Set(), released: new Set(), downAt: new Map() };
  /** Последнее устройство ввода — для подсказок в интерфейсе. */
  lastDevice: 'keyboard' | 'gamepad' = 'keyboard';
  /** true, когда игровой процесс читает геймпад сам (сцена игры активна и не на паузе). */
  gameplayActive = false;
  private source: PadSource = () => (typeof navigator !== 'undefined' && navigator.getGamepads ? Array.from(navigator.getGamepads()) : []);
  private navRepeatAt = 0;
  private navDir: string | null = null;
  private pad: Gamepad | null = null;
  private listening = false;

  setSource(src: PadSource): void {
    this.source = src;
  }

  /** Вызывается раз в кадр. */
  poll(now = performance.now()): void {
    if (!this.listening && typeof window !== 'undefined') {
      this.listening = true;
      window.addEventListener('keydown', (e) => {
        if (e.isTrusted) this.lastDevice = 'keyboard';
      });
      window.addEventListener('pointerdown', () => {
        this.lastDevice = 'keyboard';
      });
    }
    const st = this.state;
    st.pressed = new Set();
    st.released = new Set();
    let pad: Gamepad | null;
    try {
      pad = this.source().find((p) => p && p.connected) ?? null;
    } catch {
      pad = null;
    }
    this.pad = pad;
    st.connected = !!pad;
    if (!pad) {
      for (const b of st.held) st.released.add(b);
      st.held.clear();
      st.lx = st.ly = 0;
      return;
    }
    const held = new Set<number>();
    pad.buttons.forEach((b, i) => {
      if (b && (b.pressed || b.value > 0.5)) held.add(i);
    });
    for (const b of held) {
      if (!st.held.has(b)) {
        st.pressed.add(b);
        st.downAt.set(b, now);
      }
    }
    for (const b of st.held) if (!held.has(b)) st.released.add(b);
    st.held = held;
    const stick = applyDeadzone(pad.axes[0] ?? 0, pad.axes[1] ?? 0);
    const dx = (held.has(BTN.RIGHT) ? 1 : 0) - (held.has(BTN.LEFT) ? 1 : 0);
    const dy = (held.has(BTN.DOWN) ? 1 : 0) - (held.has(BTN.UP) ? 1 : 0);
    st.lx = dx !== 0 ? dx : stick.x;
    st.ly = dy !== 0 ? dy : stick.y;
    if (held.size > 0 || st.lx !== 0 || st.ly !== 0) this.lastDevice = 'gamepad';
    this.emitKeys(now);
  }

  /** Сколько мс кнопка удерживалась до отпускания (или удерживается). */
  heldFor(b: number, now = performance.now()): number {
    const t = this.state.downAt.get(b);
    return t === undefined ? 0 : now - t;
  }

  private key(code: string): void {
    window.dispatchEvent(new KeyboardEvent('keydown', { code, key: code, bubbles: true }));
  }

  private emitKeys(now: number): void {
    const st = this.state;
    const p = st.pressed;
    // Всегда: Start — пауза/назад, Back — инвентарь, A — взаимодействие и выбор в меню.
    if (p.has(BTN.START)) this.key('Escape');
    if (p.has(BTN.BACK)) this.key('KeyI');
    if (p.has(BTN.A)) this.key('KeyE');
    if (this.gameplayActive) {
      this.navDir = null;
      return;
    }
    if (p.has(BTN.B)) this.key('Escape');
    // Навигация по меню с автоповтором при удержании.
    let dir: string | null = null;
    if (st.ly < -0.5) dir = 'ArrowUp';
    else if (st.ly > 0.5) dir = 'ArrowDown';
    else if (st.lx < -0.5) dir = 'ArrowLeft';
    else if (st.lx > 0.5) dir = 'ArrowRight';
    if (dir !== this.navDir) {
      this.navDir = dir;
      if (dir) {
        this.key(dir);
        this.navRepeatAt = now + 380;
      }
    } else if (dir && now >= this.navRepeatAt) {
      this.key(dir);
      this.navRepeatAt = now + 120;
    }
  }

  /** Вибрация (если контроллер поддерживает). */
  rumble(ms: number, strong: number, weak = strong): void {
    const act = (this.pad as (Gamepad & { vibrationActuator?: { playEffect?: (t: string, p: object) => Promise<unknown> } }) | null)?.vibrationActuator;
    if (!act?.playEffect || !rumbleEnabled()) return;
    void act.playEffect('dual-rumble', { duration: ms, strongMagnitude: strong, weakMagnitude: weak }).catch(() => undefined);
  }
}

let rumbleOn = true;
export function setRumble(on: boolean): void {
  rumbleOn = on;
}
function rumbleEnabled(): boolean {
  return rumbleOn;
}

export const gamepad = new GamepadInput();
