/**
 * Фонарщик-отступник — враг главы II. Его фонарь пьёт чужой свет:
 * - рядом с ним фонарь героя тускнеет и масло горит вдвое быстрее (аура, см. systems/Darkness.ts);
 * - «гашение»: поднимает фонарь (круг-телеграф ауры), и если герой в круге, его свет почти гаснет на 3,5 с.
 *   Любой удар во время замаха сбивает гашение — к нему выгодно идти, а не убегать;
 * - вблизи бьёт фонарём на цепи (дальше обычного удара);
 * - погибнув, всегда роняет масло — свет возвращается к тому, кто его отнял.
 */
import Phaser from 'phaser';
import { audio } from '../systems/Audio';
import { DARKNESS } from '../systems/Darkness';
import { vecToDir } from './common';
import { Enemy, type EnemyWorld } from './Enemy';

export class Lamplighter extends Enemy {
  /** До следующего гашения, мс. */
  castCd = 2500;

  constructor(scene: Phaser.Scene, world: EnemyWorld, x: number, y: number, mult: { hp: number; dmg: number }) {
    super(scene, world, 'lamplighter', x, y, mult);
  }

  protected setupStates(): void {
    super.setupStates();
    this.fsm.add('cast', {
      enter: () => {
        this.b.setVelocity(0, 0);
        this.setTint(0x9a7cf0);
        this.world.telegraph(this.cx, this.cy, DARKNESS.auraRadius, DARKNESS.castMs);
        audio.play('charge');
      },
      update: () => {
        const t = this.fsm.elapsed;
        if (t < DARKNESS.castMs) {
          this.y += Math.sin(t * 0.07) * 0.2; // фонарь дрожит в поднятой руке
          return;
        }
        this.castCd = DARKNESS.castCooldown;
        this.clearTint();
        if (this.distToPlayer() < DARKNESS.auraRadius && this.world.player.pstate !== 'dead') this.world.snuffLight(DARKNESS.snuffMs);
        this.fsm.set('chase');
      },
      exit: () => this.clearTint(),
    });
  }

  protected updateChase(dt: number): void {
    this.castCd -= dt;
    if (this.castCd <= 0 && this.canSeePlayer(DARKNESS.auraRadius - 10)) {
      this.fsm.set('cast');
      return;
    }
    super.updateChase(dt);
  }

  protected updateAttack(): void {
    const t = this.fsm.elapsed;
    const w = this.def.windup;
    if (t >= w && !this.hitThisAttack) {
      this.hitThisAttack = true;
      this.clearTint();
      const p = this.world.player;
      const a = Math.atan2(p.feetY - this.cy, p.x - this.cx);
      this.facing = vecToDir(Math.cos(a), Math.sin(a), this.facing);
      // Фонарь на цепи: зона удара вынесена дальше, чем у меча скелета.
      const r = new Phaser.Geom.Rectangle(this.cx + Math.cos(a) * 15 - 9, this.cy + Math.sin(a) * 15 - 9, 18, 18);
      audio.play('swing');
      this.world.enemyMelee(this, r, this.damage);
    }
    if (t >= w + 420) this.finishAttack();
  }
}
