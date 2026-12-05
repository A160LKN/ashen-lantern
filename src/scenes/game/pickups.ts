/**
 * Предметы на земле: монеты, зелья, масло, ключи, осколки угля и сосуда, снаряжение, отголосок.
 * Появление (с разлётом из врага или сундука), притяжение монет к герою и подбор с правилами инвентаря.
 * Сцена даёт данные и обратную связь (PickupHost); группа физики принадлежит этому модулю.
 */
import Phaser from 'phaser';
import { tr } from '../../i18n';
import { DEPTH, SAVE_SLOTS } from '../../config';
import { randInt } from '../../core/rng';
import { BLADES, GEAR_PICKUPS, LANTERNS, type BladeId, type LanternId } from '../../data/gear';
import type { LevelDef } from '../../data/levels';
import { hex, P } from '../../graphics/palette';
import { audio } from '../../systems/Audio';
import { keyLabel } from '../../systems/Bindings';
import { addCoins, addFlaskMax, addGear, addOil, addPotion, markRemoved, recoverEcho, type GameData } from '../../systems/GameState';
import type { QuestEvent } from '../../systems/Quests';
import { saveGame } from '../../systems/SaveSystem';
import { Session } from '../../systems/Session';
import type { Grid } from '../../world/grid';
import type { Lighting } from '../../world/Lighting';
import { findDropPosition, magnetVelocity } from '../../world/loot';
import type { PickupKind } from './levelObjects';

const ITEM_FRAME: Record<Exclude<PickupKind, 'coin'>, number> = { potion: 0, oil: 1, key: 2, shard: 3, vessel: 0, echo: 6, gear: 7 };

/** Что подбору нужно от сцены: данные партии и уровня, свет, сетка проходимости и обратная связь игроку. */
export interface PickupHost {
  readonly data_: GameData;
  readonly def: LevelDef;
  readonly lighting: Lighting;
  readonly grid: Grid;
  /** Герой погиб: предметы не подбираются. */
  readonly dead: boolean;
  toast(msg: string, color: string): void;
  floatText(x: number, y: number, str: string, color: string): void;
  burst(x: number, y: number, color: number, n: number): void;
  questEvent(ev: QuestEvent): void;
}

export class Pickups {
  readonly group: Phaser.Physics.Arcade.Group;
  /** Подсказка «сумка полна» не чаще раза в 3 с. */
  private bagFullToastAt = 0;

  constructor(private scene: Phaser.Scene, private host: PickupHost) {
    this.group = scene.physics.add.group();
  }

  /** scatter — предмет разлетается из точки (лут врага, сундук) и подбирается не сразу. */
  spawn(kind: PickupKind, x: number, y: number, value: number, id?: string, scatter = false): void {
    const tex = kind === 'coin' ? (value >= 5 ? 'items' : 'coin') : 'items';
    const frameIdx = kind === 'coin' ? (value >= 5 ? 6 : 0) : kind === 'gear' ? (GEAR_PICKUPS[value].kind === 'blade' ? 7 : 8) : ITEM_FRAME[kind];
    const s = this.group.create(x, y, tex, frameIdx) as Phaser.Physics.Arcade.Sprite;
    const b = s.body as Phaser.Physics.Arcade.Body;
    b.setSize(10, 10);
    b.setCollideWorldBounds(true);
    s.setData({ kind, value, id, readyAt: this.scene.time.now + (scatter ? 350 : 0) });
    s.setDepth(DEPTH.entityBase + y);
    if (kind === 'coin' && value < 5) s.play({ key: 'coin:spin', startFrame: randInt(0, 3) });
    if (kind === 'shard') {
      s.play('shard:glow');
      const l = this.host.lighting.add({ radius: 26, follow: s, color: hex(P.fire2), intensity: 0.35, flicker: 0.1 });
      s.once(Phaser.GameObjects.Events.DESTROY, () => this.host.lighting.remove(l));
    }
    if (kind === 'vessel') {
      s.setTint(0xffd27a);
      const l = this.host.lighting.add({ radius: 22, follow: s, color: hex(P.gold2), intensity: 0.35, flicker: 0.06 });
      s.once(Phaser.GameObjects.Events.DESTROY, () => this.host.lighting.remove(l));
    }
    if (kind === 'gear') {
      const l = this.host.lighting.add({ radius: 24, follow: s, color: hex(P.steel2), intensity: 0.35, flicker: 0.05 });
      this.scene.tweens.add({ targets: s, y: y - 2, duration: 900, yoyo: true, repeat: -1, ease: 'Sine.inOut' });
      s.once(Phaser.GameObjects.Events.DESTROY, () => this.host.lighting.remove(l));
    }
    if (kind === 'echo') {
      s.setTint(0xb49cff).setAlpha(0.85);
      const l = this.host.lighting.add({ radius: 30, follow: s, color: hex(P.wisp2), intensity: 0.4, flicker: 0.12 });
      const fx = this.scene.add.particles(0, 0, 'ember', {
        follow: s, lifespan: 1200, speedY: { min: -22, max: -8 }, speedX: { min: -5, max: 5 },
        alpha: { start: 0.9, end: 0 }, tint: hex(P.wisp3), frequency: 140, blendMode: 'ADD',
      }).setDepth(DEPTH.airFx);
      s.once(Phaser.GameObjects.Events.DESTROY, () => {
        this.host.lighting.remove(l);
        fx.destroy();
      });
    }
    if (scatter) {
      const { x: tx, y: ty } = findDropPosition(this.host.grid, x, y);
      this.scene.tweens.add({ targets: s, x: tx, duration: 350, ease: 'Quad.easeOut' });
      this.scene.tweens.add({ targets: s, y: { from: y, to: ty }, duration: 350, ease: 'Bounce.easeOut' });
    } else {
      this.scene.tweens.add({ targets: s, y: y - 2, duration: 700 + Math.random() * 300, yoyo: true, repeat: -1, ease: 'Sine.easeInOut' });
    }
  }

  /** Монеты притягиваются к герою (координаты — его ноги). */
  updateMagnet(px: number, py: number): void {
        for (const obj of this.group.getChildren()) {
      const s = obj as Phaser.Physics.Arcade.Sprite;
      if (s.getData('kind') !== 'coin' || this.scene.time.now < s.getData('readyAt')) continue;
      const v = magnetVelocity(px, py, s.x, s.y);
      if (v.vx !== 0 || v.vy !== 0) this.scene.tweens.killTweensOf(s);
      (s.body as Phaser.Physics.Arcade.Body).setVelocity(v.vx, v.vy);
    }
  }

  /** Подбор предмета героем: правила инвентаря, сообщения, задания; найденное на карте больше не появится. */
  collect(s: Phaser.Physics.Arcade.Sprite): void {
    if (!s.active || this.scene.time.now < (s.getData('readyAt') as number) || this.host.dead) return;
    const data = this.host.data_;
    const kind = s.getData('kind') as PickupKind;
    const value = s.getData('value') as number;
    const id = s.getData('id') as string | undefined;
    switch (kind) {
      case 'coin':
        addCoins(data, value);
        audio.play('coin');
        this.host.floatText(s.x, s.y - 6, `+${value}`, P.gold2);
        break;
      case 'potion':
        if (!addPotion(data)) {
          if (this.scene.time.now > this.bagFullToastAt) {
            this.bagFullToastAt = this.scene.time.now + 3000;
            this.host.toast(tr('Сумка полна: больше 9 зелий не унести'), P.gray3);
          }
          return;
        }
        audio.play('pickup');
        this.host.toast(tr('Зелье здоровья ({key} — выпить)', { key: keyLabel(Session.settings.bindings.drink) }), P.red3);
        break;
      case 'oil':
        addOil(data, value);
        audio.play('pickup');
        this.host.toast(tr('Масло для фонаря +{n}', { n: value }), P.gold2);
        break;
      case 'key':
        data.inventory.keys++;
        audio.play('pickup');
        this.host.toast(tr('Получен ключ'), P.gold2);
        break;
      case 'vessel':
        addFlaskMax(data);
        audio.play('levelup');
        this.host.toast(tr('Осколок сосуда: Флакон Угля вмещает {n} глотков', { n: data.player.flaskMax }), P.gold2);
        this.host.burst(s.x, s.y, hex(P.gold2), 16);
        break;
      case 'echo': {
        const n = recoverEcho(data);
        Session.profile.echoes++;
        audio.play('echo');
        this.host.toast(tr('Вы вернули свой пепел: +{n} монет', { n }), P.wisp3);
        this.host.burst(s.x, s.y, hex(P.wisp2), 18);
        saveGame(Session.storage, SAVE_SLOTS[0], data);
        break;
      }
      case 'gear': {
        const g = GEAR_PICKUPS[value];
        addGear(data, g.kind, g.id);
        const def = g.kind === 'blade' ? BLADES[g.id as BladeId] : LANTERNS[g.id as LanternId];
        audio.play('levelup');
        this.host.toast(tr('{name}: {desc} ({key} — снаряжение)', { name: tr(def.name), desc: tr(def.desc), key: keyLabel(Session.settings.bindings.inventory) }), P.gold2);
        this.host.burst(s.x, s.y, hex(P.steel2), 14);
        saveGame(Session.storage, SAVE_SLOTS[0], data);
        break;
      }
      case 'shard':
        data.inventory.shards++;
        audio.play('quest');
        this.host.toast(tr('Осколок угля ({n}/{m})', { n: data.inventory.shards, m: this.host.def.shardsRequired }), P.fire3);
        this.host.burst(s.x, s.y, hex(P.fire3), 14);
        this.host.questEvent({ type: 'shard', total: data.inventory.shards });
        break;
    }
    if (id && kind !== 'echo') markRemoved(data, id);
    s.destroy();
  }
}
