/**
 * Матка Тлени — мини-босс главы I. Огромный слизень, который учит главным урокам боя:
 * - прыжок на позицию игрока с кругом-телеграфом — непарируемый удар по площади, от него уворачиваются;
 * - плевок веером кислотных сфер — их можно парировать и отразить обратно;
 * - когда стойка ломается, от неё отпочковываются слизни — оглушение даёт окно, но и новую угрозу.
 * С половины здоровья она быстрее и плюётся шире.
 */
import Phaser from 'phaser';
import { audio } from '../systems/Audio';
import { lineOfSight } from '../world/grid';
import { Enemy, type EnemyWorld } from './Enemy';

const SLAM_RADIUS = 30;

export class Broodmother extends Enemy {
  activated = false;
  phase = 1;
  private slamCd = 1800;
  private spitCd = 3200;
  private target = new Phaser.Math.Vector2();
  private from = new Phaser.Math.Vector2();

  constructor(scene: Phaser.Scene, world: EnemyWorld, x: number, y: number, mult: { hp: number; dmg: number }) {
    super(scene, world, 'broodmother', x, y, mult);
    this.setScale(2);
    this.setTint(0xc8a0b0);
  }

  get isBossLike(): boolean {
    return true;
  }

  protected setupStates(): void {
    this.fsm
      .add('idle', {
        enter: (e) => e.body && (e.body as Phaser.Physics.Arcade.Body).setVelocity(0, 0),
        update: () => {
          const p = this.world.player;
          if (p.pstate !== 'dead' && this.distToPlayer() < this.def.detect && lineOfSight(this.world.grid, this.cx, this.cy, p.x, p.feetY)) this.wake();
        },
      })
      .add('chase', { update: (_e, dt) => this.think(dt) })
      .add('slam', {
        enter: () => {
          this.b.setVelocity(0, 0);
          const p = this.world.player;
          this.from.set(this.cx, this.cy);
          // Прыгает туда, где игрок сейчас, — не туда, где он будет: уход в сторону спасает.
          this.target.set(p.x, p.feetY);
          this.world.telegraph(this.target.x, this.target.y, SLAM_RADIUS, 700);
          this.setTint(0xffb0a0);
          audio.play('charge');
        },
        update: () => {
          const t = this.fsm.elapsed;
          if (t < 300) {
            this.x += Math.sin(t * 0.09) * 0.4; // дрожь перед прыжком
            return;
          }
          if (t < 700) {
            const k = (t - 300) / 400;
            this.b.setVelocity(((this.target.x - this.from.x) / 400) * 1000, ((this.target.y - this.from.y) / 400) * 1000);
            this.setDisplayOrigin(this.width / 2, this.height / 2 + Math.sin(k * Math.PI) * 10);
            return;
          }
          if (!this.hitThisAttack) {
            this.hitThisAttack = true;
            this.b.setVelocity(0, 0);
            this.setDisplayOrigin(this.width / 2, this.height / 2);
            this.clearTint();
            audio.play('slam');
            this.world.shake(220, 0.008);
            this.world.shockwave(this.cx, this.cy, SLAM_RADIUS);
            const p = this.world.player;
            if (Phaser.Math.Distance.Between(this.cx, this.cy, p.x, p.feetY) < SLAM_RADIUS) {
              this.world.enemyContact(this, this.damage, { parryable: false });
            }
          }
          if (t >= 1250) this.fsm.set('chase');
        },
        exit: () => {
          this.setDisplayOrigin(this.width / 2, this.height / 2);
          this.setTint(0xc8a0b0);
        },
      })
      .add('spit', {
        enter: () => {
          this.b.setVelocity(0, 0);
          this.setTint(0xb0ffa0);
        },
        update: () => {
          const t = this.fsm.elapsed;
          if (t >= 520 && !this.hitThisAttack) {
            this.hitThisAttack = true;
            this.setTint(0xc8a0b0);
            const p = this.world.player;
            const base = Math.atan2(p.feetY - this.cy, p.x - this.cx);
            const n = this.phase === 2 ? 5 : 3;
            const spread = this.phase === 2 ? 0.32 : 0.36;
            for (let i = 0; i < n; i++) {
              const a = base + (i - (n - 1) / 2) * spread;
              this.world.spawnProjectile(this.cx, this.cy - 4, a, 90, Math.round(this.damage * 0.6), 'orb');
            }
            audio.play('shoot');
          }
          if (t >= 900) this.fsm.set('chase');
        },
      })
      .add('hurt', { update: () => this.fsm.set('chase') })
      .add('stagger', this.staggerState());
  }

  private wake(): void {
    if (this.activated) return;
    this.activated = true;
    audio.play('roar');
    this.world.shake(400, 0.005);
    this.world.onBossActivate(this);
    this.fsm.set('chase');
  }

  private think(dt: number): void {
    const p = this.world.player;
    if (p.pstate === 'dead') {
      this.b.setVelocity(0, 0);
      return;
    }
    this.slamCd -= dt;
    this.spitCd -= dt;
    const d = this.distToPlayer();
    const sees = lineOfSight(this.world.grid, this.cx, this.cy, p.x, p.feetY);
    if (sees && this.slamCd <= 0 && d < 110) {
      this.slamCd = this.phase === 2 ? 2200 : 3000;
      this.hitThisAttack = false;
      return this.fsm.set('slam');
    }
    if (sees && this.spitCd <= 0 && d > 40) {
      this.spitCd = this.phase === 2 ? 2600 : 3800;
      this.hitThisAttack = false;
      return this.fsm.set('spit');
    }
    const speed = this.def.chaseSpeed * (this.phase === 2 ? 1.3 : 1);
    if (d > 20) {
      if (sees) {
        this.path = [];
        this.moveToward(p.x, p.feetY, speed);
      } else {
        this.repathTimer -= dt;
        if (this.repathTimer <= 0 || this.path.length === 0) {
          this.repathTimer = 600;
          this.setPathTo(p.x, p.feetY);
        }
        this.followPath(speed);
      }
    } else this.b.setVelocity(0, 0);
  }

  breakPosture(): void {
    const wasStaggered = this.staggered;
    super.breakPosture();
    if (!wasStaggered && this.staggered && this.world.minionCount() < 4) {
      // Отпочковывание: два слизня по бокам.
      for (const dx of [-18, 18]) this.world.spawnMinion('slime', this.cx + dx, this.cy + 6);
    }
  }

  takeHit(dmg: number, fromX: number, fromY: number, _knock = 0, postureDmg = dmg * 0.6): boolean {
    this.wake();
    const killed = super.takeHit(dmg, fromX, fromY, 0, postureDmg);
    if (!killed && this.phase === 1 && this.hp <= this.maxHp / 2) {
      this.phase = 2;
      this.slamCd = Math.min(this.slamCd, 600);
      audio.play('roar');
      this.world.shake(300, 0.006);
      this.world.onBossPhase(this);
    }
    return killed;
  }

  protected updateVisuals(dt: number): void {
    const p = this.world.player;
    this.setFlipX(p.x < this.cx);
    let anim = 'idle';
    if (this.aiState === 'stagger') anim = 'hurt';
    else if (this.aiState === 'slam' && this.fsm.elapsed >= 300 && this.fsm.elapsed < 700) anim = 'attack';
    else if (this.b.speed > 4) anim = 'walk';
    const key = `slime:${anim}:side`;
    if (this.anims.currentAnim?.key !== key) this.play(key, true);
    this.syncDecor(dt, 12);
  }
}
