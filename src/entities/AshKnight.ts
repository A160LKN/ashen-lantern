/**
 * Пепельный рыцарь — враг главы III. Учит не бить в лоб:
 * - щит спереди держит лёгкие удары (видна тлеющая дуга щита); тяжёлый удар его выбивает;
 * - щит поворачивается к игроку медленно — кувырок мимо рыцаря выводит за спину, где удары сильнее;
 * - атакуя, рыцарь опускает щит — после его замаха открывается окно;
 * - тех, кто долго стоит в защите, он наказывает ударом щитом (не парируется, пробивает блок по выносливости).
 */
import Phaser from 'phaser';
import { audio } from '../systems/Audio';
import { COMBAT, resolveShield, turnToward, type ShieldResult } from '../systems/Combat';
import { vecToDir } from './common';
import { Enemy, type EnemyWorld } from './Enemy';

type Move = 'slash' | 'bash';

export class AshKnight extends Enemy {
  /** Куда смотрит щит, рад. */
  shieldAngle = Math.PI / 2;
  /** Сколько ещё щит опущен после выбивания, мс. */
  shieldDown = 0;
  move: Move = 'slash';
  private dashDir = new Phaser.Math.Vector2();

  constructor(scene: Phaser.Scene, world: EnemyWorld, x: number, y: number, mult: { hp: number; dmg: number }) {
    super(scene, world, 'ashknight', x, y, mult);
  }

  /** Щит поднят: рыцарь не атакует, не оглушён и щит не выбит. */
  get shieldRaised(): boolean {
    return this.shieldDown <= 0 && ['idle', 'patrol', 'chase', 'return'].includes(this.aiState);
  }

  meetStrike(fromX: number, fromY: number, heavy: boolean): ShieldResult {
    if (this.dead) return 'open';
    const res = resolveShield({
      shieldAngle: this.shieldAngle,
      attackAngle: Math.atan2(fromY - this.cy, fromX - this.cx),
      heavy,
      raised: this.shieldRaised,
    });
    if (res === 'block') {
      audio.play('block');
      // Ответ на удары в щит — быстрый: кто бьёт в лоб, тот получает удар.
      this.attackCd = Math.min(this.attackCd, 260);
      if (this.aiState !== 'chase') this.fsm.set('chase');
    } else if (res === 'break') {
      audio.play('guardBreak');
      this.shieldDown = COMBAT.shield.downMs;
    }
    return res;
  }

  protected beginAttack(): void {
    super.beginAttack();
    const p = this.world.player;
    // Против «черепахи» в защите — удар щитом, иначе обычно рубящий удар.
    this.move = p.guardTime !== null || Math.random() < 0.25 ? 'bash' : 'slash';
    const a = Math.atan2(p.feetY - this.cy, p.x - this.cx);
    this.dashDir.set(Math.cos(a), Math.sin(a));
    this.shieldAngle = a;
    if (this.move === 'bash') this.setTint(0xffd0a0);
  }

  protected updateAttack(): void {
    const t = this.fsm.elapsed;
    const w = this.def.windup;
    if (this.move === 'slash') {
      if (t >= w && !this.hitThisAttack) {
        this.hitThisAttack = true;
        this.clearTint();
        const p = this.world.player;
        const a = Math.atan2(p.feetY - this.cy, p.x - this.cx);
        this.facing = vecToDir(Math.cos(a), Math.sin(a), this.facing);
        const r = new Phaser.Geom.Rectangle(this.cx + Math.cos(a) * 11 - 10, this.cy + Math.sin(a) * 11 - 10, 20, 20);
        audio.play('swing');
        this.b.setVelocity(Math.cos(a) * 50, Math.sin(a) * 50);
        this.world.enemyMelee(this, r, this.damage);
      }
      if (t > w + 60) this.b.velocity.scale(0.8);
      // Долгое восстановление после замаха — окно для ответа.
      if (t >= w + 520) this.finishAttack();
      return;
    }
    // Удар щитом: короткий замах, рывок вперёд.
    const bw = 380;
    if (t < bw) return;
    if (t < bw + 200) {
      this.clearTint();
      this.b.setVelocity(this.dashDir.x * 170, this.dashDir.y * 170);
      if (!this.hitThisAttack && this.world.enemyContact(this, Math.round(this.damage * 0.8), { parryable: false })) {
        this.hitThisAttack = true;
        audio.play('block');
      }
      return;
    }
    this.b.velocity.scale(0.75);
    if (t >= bw + 560) this.finishAttack();
  }

  updateAI(dt: number): void {
    if (this.dead) return;
    if (this.shieldDown > 0) this.shieldDown -= dt;
    if (this.aiState !== 'attack' && this.aiState !== 'stagger') {
      const p = this.world.player;
      const target = this.aiState === 'chase' ? Math.atan2(p.feetY - this.cy, p.x - this.cx) : Math.atan2(this.b.velocity.y, this.b.velocity.x);
      if (this.aiState === 'chase' || this.b.speed > 4) this.shieldAngle = turnToward(this.shieldAngle, target, (COMBAT.shield.turnRate * dt) / 1000);
    }
    super.updateAI(dt);
  }

  protected updateVisuals(dt: number): void {
    // Спрайт смотрит туда же, куда щит: зайти за спину можно по картинке, а не наугад.
    if (this.aiState !== 'attack') this.facing = vecToDir(Math.cos(this.shieldAngle), Math.sin(this.shieldAngle), this.facing);
    super.updateVisuals(dt);
    if (this.shieldRaised) {
      const a = this.shieldAngle;
      const arc = COMBAT.shield.arc;
      this.hpBar.lineStyle(1, 0xc4471f, 0.75);
      this.hpBar.beginPath();
      this.hpBar.arc(this.cx, this.cy - 2, 10, a - arc, a + arc);
      this.hpBar.strokePath();
    }
  }
}
