/**
 * Носитель Фонаря — управляемый игроком персонаж.
 * Состояния: move (в т.ч. с поднятой защитой), attack (цепочка из трёх лёгких ударов), heavy, roll,
 * drink (флакон), hurt, stagger (пробитая защита), dead. Числа баланса — в systems/Combat.ts.
 */
import Phaser from 'phaser';
import { DEPTH } from '../config';
import { charAnim } from '../graphics/TextureFactory';
import { audio } from '../systems/Audio';
import { COMBAT } from '../systems/Combat';
import type { Derived } from '../systems/GameState';
import { dirToAngle, sheetDir, vecToDir, type Dir } from './common';

export interface PlayerInput {
  mx: number;
  my: number;
  sprint: boolean;
  /** Лёгкий удар (нажатие или удержание). */
  attack: boolean;
  /** Угол атаки при прицеливании мышью. */
  aim?: number;
  heavy?: boolean;
  /** Кувырок (разовое нажатие). */
  roll?: boolean;
  /** Защита (удержание). */
  guard?: boolean;
  /** Выпить флакон (разовое нажатие); разрешение даёт сцена. */
  drink?: boolean;
}

export type PlayerState = 'move' | 'attack' | 'heavy' | 'roll' | 'drink' | 'hurt' | 'stagger' | 'dead';

export interface StrikeInfo {
  angle: number;
  combo: number;
  heavy: boolean;
}

export class Player extends Phaser.Physics.Arcade.Sprite {
  facing: Dir = 'down';
  pstate: PlayerState = 'move';
  stamina = 100;
  maxStamina = 100;
  invuln = 0;
  /** Время с поднятия защиты (мс) или null, если защита опущена. */
  guardTime: number | null = null;
  /** Окно парирования с учётом фонаря, мс. */
  parryWindow = COMBAT.guard.parryWindow;
  /** Клинок: множители длительности ударов и их цены в выносливости. */
  blade = { speed: 1, stamina: 1 };
  /** Шаг текущей цепочки лёгких ударов (0..2). */
  combo = 0;
  private stateTime = 0;
  private attackCd = 0;
  private staminaDelay = 0;
  private stepTimer = 0;
  private struck = false;
  private attackAngle = 0;
  private bufferedAttack = false;
  private bufferedAim: number | undefined;
  private rollDir = new Phaser.Math.Vector2(0, 1);
  private healed = false;
  private shadow: Phaser.GameObjects.Image;
  onStrike?: (s: StrikeInfo) => void;
  /** Вызывается в момент глотка из флакона. */
  onDrink?: () => void;
  /** Сцена отвечает, можно ли пить (есть ли заряды). */
  canDrink?: () => boolean;
  /** Нехватка выносливости — для подсказки в HUD. */
  onExhausted?: () => void;

  constructor(scene: Phaser.Scene, x: number, y: number) {
    super(scene, x, y, 'player', 0);
    scene.add.existing(this);
    scene.physics.add.existing(this);
    const b = this.body as Phaser.Physics.Arcade.Body;
    b.setSize(8, 6).setOffset(4, 10);
    b.setCollideWorldBounds(true);
    this.shadow = scene.add.image(x, y + 7, 'shadow', 0).setDepth(DEPTH.entityBase - 1);
    this.play(charAnim('player', 'idle', 'down'));
  }

  get feetY(): number {
    return (this.body as Phaser.Physics.Arcade.Body).center.y;
  }

  get facingAngle(): number {
    return this.pstate === 'attack' || this.pstate === 'heavy' ? this.attackAngle : dirToAngle(this.facing);
  }

  /** Неуязвимость: кадры кувырка или короткое окно после урона. */
  get untouchable(): boolean {
    if (this.pstate === 'dead') return true;
    if (this.invuln > 0) return true;
    return this.pstate === 'roll' && this.stateTime >= COMBAT.roll.iFrom && this.stateTime <= COMBAT.roll.iTo;
  }

  setStaminaMax(max: number): void {
    this.maxStamina = max;
    this.stamina = Math.min(this.stamina, max);
  }

  private spend(n: number, delay = 600): void {
    this.stamina = Math.max(0, this.stamina - n);
    this.staminaDelay = Math.max(this.staminaDelay, delay);
  }

  private toState(s: PlayerState): void {
    this.pstate = s;
    this.stateTime = 0;
  }

  updatePlayer(dt: number, input: PlayerInput, stats: Derived): void {
    const s = dt / 1000;
    const body = this.body as Phaser.Physics.Arcade.Body;
    this.stateTime += dt;
    this.attackCd -= dt;
    this.invuln = Math.max(0, this.invuln - dt);
    if (this.pstate !== 'roll') this.setAlpha(this.invuln > 0 && this.pstate !== 'dead' ? (Math.floor(this.invuln / 80) % 2 ? 0.45 : 1) : 1);

    if (this.pstate === 'dead') {
      body.setVelocity(0, 0);
      this.syncShadow();
      return;
    }

    let mx = input.mx;
    let my = input.my;
    const len = Math.hypot(mx, my);
    if (len > 1) {
      mx /= len;
      my /= len;
    }
    const moving = len > 0.15;

    // Восстановление выносливости (в защите — медленнее).
    const regenBlocked = this.pstate === 'roll' || this.pstate === 'attack' || this.pstate === 'heavy';
    if (!regenBlocked) {
      this.staminaDelay -= dt;
      if (this.staminaDelay <= 0) this.stamina = Math.min(this.maxStamina, this.stamina + (this.guardTime !== null ? 12 : 26) * s);
    }

    switch (this.pstate) {
      case 'hurt':
        body.velocity.scale(0.86);
        if (this.stateTime > 180) this.toState('move');
        this.syncShadow();
        return;
      case 'stagger':
        body.velocity.scale(0.8);
        if (this.stateTime > COMBAT.guard.breakStun) {
          this.clearTint();
          this.toState('move');
        }
        this.syncShadow();
        return;
      case 'roll':
        this.updateRoll(body);
        return;
      case 'attack':
        this.updateAttack(body, input, mx, my, stats.speed);
        return;
      case 'heavy':
        this.updateHeavy(body);
        return;
      case 'drink':
        body.setVelocity(mx * stats.speed * COMBAT.drink.moveMult, my * stats.speed * COMBAT.drink.moveMult);
        if (!this.healed && this.stateTime >= COMBAT.drink.healAt) {
          this.healed = true;
          this.onDrink?.();
        }
        if (this.stateTime >= COMBAT.drink.duration) this.toState('move');
        this.playMove(moving, false);
        this.syncShadow();
        return;
      default:
        break;
    }

    // --- move: выбор действия
    if (input.roll) {
      if (this.stamina > 0) {
        this.startRoll(moving ? mx : Math.cos(dirToAngle(this.facing)), moving ? my : Math.sin(dirToAngle(this.facing)));
        return;
      }
      this.onExhausted?.();
    }
    if (input.heavy && this.attackCd <= 0) {
      if (this.stamina >= COMBAT.heavy.minStamina) return this.startHeavy(input.aim);
      this.onExhausted?.();
    }
    if (input.attack && this.attackCd <= 0) {
      if (this.stamina >= COMBAT.light.minStamina) return this.startAttack(0, input.aim);
      this.onExhausted?.();
    }
    if (input.drink && this.canDrink?.()) {
      this.guardTime = null;
      this.healed = false;
      this.toState('drink');
      body.setVelocity(0, 0);
      return;
    }

    // Защита
    if (input.guard) {
      if (this.guardTime === null) {
        this.guardTime = 0;
        audio.play('guard');
      } else this.guardTime += dt;
    } else this.guardTime = null;

    let speed = stats.speed;
    const guarding = this.guardTime !== null;
    if (guarding) speed *= COMBAT.guard.moveMult;
    else if (input.sprint && moving && this.stamina > 1) {
      speed = stats.sprintSpeed;
      this.stamina = Math.max(0, this.stamina - 32 * s);
      this.staminaDelay = 700;
    }

    body.setVelocity(mx * speed, my * speed);
    if (moving && !guarding) this.facing = vecToDir(mx, my, this.facing);
    if (moving) {
      this.stepTimer -= dt;
      if (this.stepTimer <= 0) {
        audio.play('step');
        this.stepTimer = speed > stats.speed ? 220 : 320;
      }
    }
    this.playMove(moving, speed > stats.speed, guarding);
    this.syncShadow();
  }

  private playMove(moving: boolean, fast: boolean, guarding = false): void {
    const dir = sheetDir(this.facing);
    this.setFlipX(this.facing === 'left');
    // В защите — свой кадр: клинок поперёк удара (шаг в защите медленный, ходьба не нужна).
    const animKey = guarding ? charAnim('player-x', 'guard', dir) : charAnim('player', moving ? 'walk' : 'idle', dir);
    this.anims.timeScale = moving && fast && !guarding ? 1.6 : 1;
    if (this.anims.currentAnim?.key !== animKey) this.play(animKey, true);
  }

  // ------------------------------------------------------------ кувырок
  private startRoll(dx: number, dy: number): void {
    this.guardTime = null;
    this.rollDir.set(dx, dy).normalize();
    this.toState('roll');
    this.spend(COMBAT.roll.stamina, 650);
    this.facing = vecToDir(dx, dy, this.facing);
    this.setFlipX(this.facing === 'left');
    // Отдельные кадры кувырка: присед → клубок → подъём; длительность анимации равна длительности кувырка.
    this.anims.timeScale = 1;
    this.setAngle(0);
    this.play('player-x:roll', true);
    audio.play('roll');
  }

  private updateRoll(body: Phaser.Physics.Arcade.Body): void {
    const t = this.stateTime / COMBAT.roll.duration;
    const v = COMBAT.roll.speed * (1 - t * 0.65);
    body.setVelocity(this.rollDir.x * v, this.rollDir.y * v);
    this.setAlpha(this.untouchable ? 0.7 : 1);
    if (this.stateTime >= COMBAT.roll.duration) {
      this.setAngle(0);
      this.setAlpha(1);
      this.anims.timeScale = 1;
      this.attackCd = Math.min(this.attackCd, 0);
      this.toState('move');
    }
    this.syncShadow();
  }

  // ------------------------------------------------------------ лёгкие удары
  private startAttack(step: number, aim?: number): void {
    this.guardTime = null;
    this.toState('attack');
    this.combo = step;
    this.struck = false;
    this.bufferedAttack = false;
    this.bufferedAim = undefined;
    this.spend(Math.round(COMBAT.light.stamina * this.blade.stamina), 500);
    if (aim !== undefined) {
      this.facing = vecToDir(Math.cos(aim), Math.sin(aim), this.facing);
      this.attackAngle = aim;
    } else {
      this.attackAngle = dirToAngle(this.facing);
    }
    this.setFlipX(this.facing === 'left');
    this.anims.timeScale = (step === 2 ? 0.85 : 1) / this.blade.speed;
    this.play(charAnim('player', 'attack', sheetDir(this.facing)), true);
    audio.play('swing');
    // Шаг вперёд на каждом ударе цепочки — ощущение напора.
    const lunge = step === 2 ? 70 : 45;
    (this.body as Phaser.Physics.Arcade.Body).setVelocity(Math.cos(this.attackAngle) * lunge, Math.sin(this.attackAngle) * lunge);
  }

  private updateAttack(body: Phaser.Physics.Arcade.Body, input: PlayerInput, mx: number, my: number, speed: number): void {
    const L = COMBAT.light;
    const t = this.stateTime;
    const step = this.combo;
    const k = this.blade.speed;
    if (!this.struck && t >= L.strikeAt[step] * k) {
      this.struck = true;
      this.onStrike?.({ angle: this.attackAngle, combo: step, heavy: false });
    }
    if (t < 90 * k) body.velocity.scale(0.85);
    else body.setVelocity(mx * speed * 0.3, my * speed * 0.3);
    if (input.attack && t >= L.bufferFrom * k) {
      this.bufferedAttack = true;
      if (input.aim !== undefined) this.bufferedAim = input.aim;
    }
    if (input.roll && t >= L.strikeAt[step] * k && this.stamina > 0) {
      // Кувырок отменяет восстановление после удара.
      this.startRoll(mx || Math.cos(this.attackAngle), my || Math.sin(this.attackAngle));
      return;
    }
    if (t >= L.duration[step] * k) {
      if (this.bufferedAttack && step < 2 && this.stamina >= L.minStamina) {
        const aim = this.bufferedAim ?? (Math.hypot(mx, my) > 0.15 ? Math.atan2(my, mx) : this.attackAngle);
        this.startAttack(step + 1, aim);
      } else {
        this.attackCd = step === 2 ? L.recovery : 120;
        this.combo = 0;
        this.toState('move');
      }
    }
    this.syncShadow();
  }

  // ------------------------------------------------------------ тяжёлый удар
  private startHeavy(aim?: number): void {
    this.guardTime = null;
    this.toState('heavy');
    this.struck = false;
    this.spend(Math.round(COMBAT.heavy.stamina * this.blade.stamina), 700);
    this.attackAngle = aim ?? dirToAngle(this.facing);
    this.facing = vecToDir(Math.cos(this.attackAngle), Math.sin(this.attackAngle), this.facing);
    this.setFlipX(this.facing === 'left');
    this.anims.timeScale = 0.5 / this.blade.speed;
    this.play(charAnim('player', 'attack', sheetDir(this.facing)), true);
    this.setTint(0xffd9a0);
    audio.play('charge');
    (this.body as Phaser.Physics.Arcade.Body).setVelocity(0, 0);
  }

  private updateHeavy(body: Phaser.Physics.Arcade.Body): void {
    const H = COMBAT.heavy;
    const t = this.stateTime;
    const k = this.blade.speed;
    if (!this.struck && t >= H.strikeAt * k) {
      this.struck = true;
      this.clearTint();
      body.setVelocity(Math.cos(this.attackAngle) * 110, Math.sin(this.attackAngle) * 110);
      audio.play('swing');
      this.onStrike?.({ angle: this.attackAngle, combo: 2, heavy: true });
    } else if (t < H.strikeAt * k) {
      body.velocity.scale(0.8);
      // Замах: персонаж слегка отклоняется назад.
      this.x -= Math.cos(this.attackAngle) * 0.05;
    } else body.velocity.scale(0.82);
    if (t >= H.duration * k) {
      this.anims.timeScale = 1;
      this.attackCd = H.recovery;
      this.toState('move');
    }
    this.syncShadow();
  }

  /** Отменяет текущее действие (например, при оглушении). */
  private interrupt(): void {
    this.guardTime = null;
    this.combo = 0;
    this.bufferedAttack = false;
    this.setAngle(0);
    this.anims.timeScale = 1;
    this.clearTint();
  }

  /** Получение урона с отбрасыванием. Возвращает true, если урон прошёл. */
  hurt(fromX: number, fromY: number, force = 170): boolean {
    if (this.untouchable) return false;
    this.interrupt();
    this.invuln = 850;
    this.toState('hurt');
    const a = Math.atan2(this.y - fromY, this.x - fromX);
    (this.body as Phaser.Physics.Arcade.Body).setVelocity(Math.cos(a) * force, Math.sin(a) * force);
    this.play(charAnim('player', 'hurt', sheetDir(this.facing)), true);
    this.setTintFill(0xffffff);
    this.scene.time.delayedCall(90, () => this.clearTint());
    return true;
  }

  /** Удар принят на защиту: лёгкий откат назад. */
  blocked(fromX: number, fromY: number, staminaCost: number): void {
    this.spend(staminaCost, 800);
    const a = Math.atan2(this.y - fromY, this.x - fromX);
    (this.body as Phaser.Physics.Arcade.Body).setVelocity(Math.cos(a) * 70, Math.sin(a) * 70);
  }

  /** Защита пробита: игрок оглушён. */
  guardBroken(fromX: number, fromY: number): void {
    this.interrupt();
    this.stamina = 0;
    this.staminaDelay = 900;
    this.invuln = 300;
    this.toState('stagger');
    const a = Math.atan2(this.y - fromY, this.x - fromX);
    (this.body as Phaser.Physics.Arcade.Body).setVelocity(Math.cos(a) * 130, Math.sin(a) * 130);
    this.play(charAnim('player', 'hurt', sheetDir(this.facing)), true);
    this.setTint(0x9a90b0);
  }

  /** После успешного парирования — короткая неуязвимость и сброс защиты для повторного окна. */
  parried(): void {
    this.invuln = Math.max(this.invuln, 120);
    this.guardTime = this.parryWindow + 1;
    this.stamina = Math.min(this.maxStamina, this.stamina + 10);
  }

  die(): void {
    this.interrupt();
    this.pstate = 'dead';
    this.play(charAnim('player', 'hurt', sheetDir(this.facing)), true);
    this.setTint(0x886666);
    this.setAlpha(1);
    this.scene.tweens.add({ targets: this, angle: 90, duration: 500, ease: 'Quad.easeIn' });
  }

  private syncShadow(): void {
    this.setDepth(DEPTH.entityBase + this.feetY);
    this.shadow.setPosition(Math.round(this.x), Math.round(this.y + 7));
  }

  destroy(fromScene?: boolean): void {
    this.shadow?.destroy();
    super.destroy(fromScene);
  }
}
