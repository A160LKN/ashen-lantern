/**
 * Хор Летописцев — мини-босс главы II. Три призрака-летописца, которые бьют строго по очереди:
 * - в каждый момент атакует только один («голос» хора) — остальные держат дистанцию;
 * - вдали голос бросает сферу (её можно отразить), вблизи — делает выпад посохом;
 * - парирование выпада любого из них оглушает весь хор: окно для рипостов;
 * - чем меньше голосов осталось, тем короче паузы между ударами.
 * Общая полоса здоровья внизу экрана; после победы — осколок сосуда, хор не возрождается.
 */
import Phaser from 'phaser';
import { audio } from '../systems/Audio';
import { lineOfSight } from '../world/grid';
import { Enemy, type EnemyWorld } from './Enemy';

/** Пауза между ударами хора при трёх голосах, мс. */
export const CHOIR_GAP = 900;

export class Choir {
  members: Chronicler[] = [];
  activated = false;
  spawnId?: string;
  turn = 0;
  gap = 1200;

  get alive(): Chronicler[] {
    return this.members.filter((m) => !m.dead && m.active);
  }

  get hp(): number {
    return this.alive.reduce((s, m) => s + Math.max(0, m.hp), 0);
  }

  get maxHp(): number {
    return this.members.reduce((s, m) => s + m.maxHp, 0);
  }

  get defeated(): boolean {
    return this.members.length > 0 && this.alive.length === 0;
  }

  /** Текущий голос хора; оглушённые и раненые пропускают ход. */
  voice(): Chronicler | null {
    const a = this.alive;
    if (a.length === 0) return null;
    for (let i = 0; i < a.length; i++) {
      const m = a[(this.turn + i) % a.length];
      if (!m.staggered) {
        this.turn = (this.turn + i) % a.length;
        return m;
      }
    }
    return null;
  }

  mayAttack(m: Chronicler): boolean {
    return this.gap <= 0 && this.voice() === m;
  }

  /** Ход переходит к следующему голосу. */
  advance(): void {
    const n = Math.max(1, this.alive.length);
    this.turn = (this.turn + 1) % n;
    this.gap = CHOIR_GAP * (n / 3);
  }

  /** Время хора идёт один раз за кадр, сколько бы голосов ни осталось. */
  tick(m: Chronicler, dt: number): void {
    if (this.alive[0] === m) this.gap -= dt;
  }

  staggerAll(): void {
    for (const m of this.alive) m.breakPosture();
  }
}

export class Chronicler extends Enemy {
  private lunge = false;
  private dir = new Phaser.Math.Vector2();

  constructor(scene: Phaser.Scene, world: EnemyWorld, x: number, y: number, mult: { hp: number; dmg: number }, readonly choir: Choir) {
    super(scene, world, 'chronicler', x, y, mult);
    this.setAlpha(0.88);
    choir.members.push(this);
  }

  /** Хор просыпается целиком: кто увидел героя — будит остальных. */
  wakeChoir(): void {
    if (this.choir.activated) return;
    this.choir.activated = true;
    audio.play('roar');
    this.world.onBossActivate(this);
    for (const m of this.choir.alive) m.fsm.set('chase');
  }

  protected alert(): void {
    this.wakeChoir();
  }

  protected setupStates(): void {
    super.setupStates();
    // Хор не возвращается домой и не теряет героя.
    this.fsm.add('return', { update: () => this.fsm.set('chase') });
  }

  protected updateChase(dt: number): void {
    if (!this.choir.mayAttack(this)) this.attackCd = Math.max(this.attackCd, 50);
    super.updateChase(dt);
  }

  protected beginAttack(): void {
    super.beginAttack();
    const p = this.world.player;
    this.lunge = this.distToPlayer() < 40 && lineOfSight(this.world.grid, this.cx, this.cy, p.x, p.feetY);
    const a = Math.atan2(p.feetY - this.cy, p.x - this.cx);
    this.dir.set(Math.cos(a), Math.sin(a));
  }

  protected updateAttack(): void {
    if (!this.lunge) {
      super.updateAttack();
      return;
    }
    // Выпад посохом: парируемый, и парирование оглушает весь хор.
    const t = this.fsm.elapsed;
    const w = this.def.windup - 60;
    if (t < w) return;
    if (t < w + 220) {
      this.clearTint();
      this.b.setVelocity(this.dir.x * 160, this.dir.y * 160);
      if (!this.hitThisAttack && this.world.enemyContact(this, this.damage)) this.hitThisAttack = true;
      return;
    }
    this.b.velocity.scale(0.7);
    if (t >= w + 480) this.finishAttack();
  }

  protected finishAttack(): void {
    super.finishAttack();
    this.choir.advance();
  }

  onParried(): void {
    if (this.dead) return;
    this.choir.staggerAll();
  }

  takeHit(dmg: number, fromX: number, fromY: number, knock = 130, postureDmg = dmg * 0.6): boolean {
    this.wakeChoir();
    return super.takeHit(dmg, fromX, fromY, knock, postureDmg);
  }

  updateAI(dt: number): void {
    if (this.dead) return;
    this.choir.tick(this, dt);
    super.updateAI(dt);
  }
}
