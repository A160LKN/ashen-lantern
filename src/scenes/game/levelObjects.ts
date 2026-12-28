/**
 * Создание объектов уровня по символам ASCII-карты: NPC, святилища, жаровни, маяк, сундуки, двери, решётки,
 * рычаги, стены-иллюзии, предметы и враги. Что объект делает при взаимодействии, решает сцена (LevelHost):
 * здесь только сборка и регистрация. Учитывается «убранное» на уровне — открытые сундуки, побеждённые мини-боссы.
 */
import type Phaser from 'phaser';
import { tr } from '../../i18n';
import { DEPTH, TILE } from '../../config';
import { randInt } from '../../core/rng';
import type { EnemyType } from '../../data/enemies';
import { GEAR_CHARS, GEAR_CHOIR } from '../../data/gear';
import type { LevelDef } from '../../data/levels';
import { AshKnight } from '../../entities/AshKnight';
import { Boss } from '../../entities/Boss';
import { Broodmother } from '../../entities/Broodmother';
import { Choir, Chronicler } from '../../entities/Chronicler';
import { Enemy, type EnemyWorld } from '../../entities/Enemy';
import { Lamplighter } from '../../entities/Lamplighter';
import { charAnim } from '../../graphics/TextureFactory';
import { hex, P } from '../../graphics/palette';
import { TID } from '../../graphics/tiles';
import { audio } from '../../systems/Audio';
import { currentLevel, isRemoved, type GameData } from '../../systems/GameState';
import type { BuiltLevel } from '../../world/LevelBuilder';
import type { LightSource, Lighting } from '../../world/Lighting';
import { ENEMY_CHARS, type ParsedEntity, type ParsedLevel } from '../../world/levelParser';

export interface Interactable {
  x: number;
  y: number;
  range: number;
  label: () => string | null;
  act: () => void;
}

export interface Breakable {
  id: string;
  sprite: Phaser.GameObjects.Image;
  zone: Phaser.GameObjects.Zone;
  tx: number;
  ty: number;
}

export type PickupKind = 'coin' | 'potion' | 'oil' | 'key' | 'shard' | 'vessel' | 'echo' | 'gear';

export interface Gate {
  e: ParsedEntity;
  sprite: Phaser.GameObjects.Image;
  zone: Phaser.GameObjects.Zone;
}

/** Что сцена даёт сборщику уровня: данные, списки для регистрации объектов и действия при взаимодействии. */
export interface LevelHost extends EnemyWorld {
  readonly data_: GameData;
  readonly def: LevelDef;
  readonly parsed: ParsedLevel;
  readonly built: BuiltLevel;
  readonly lighting: Lighting;
  readonly interactables: Interactable[];
  readonly braziers: { sprite: Phaser.GameObjects.Sprite; light: LightSource }[];
  readonly breakables: Breakable[];
  readonly gates: Gate[];
  readonly fakeWalls: { e: ParsedEntity; zone: Phaser.GameObjects.Zone }[];
  beaconSprite: Phaser.GameObjects.Sprite | null;
  beaconLight: LightSource | null;
  boss: (Enemy & { activated: boolean }) | null;
  choir: Choir | null;

  addSolidZone(x: number, y: number, w: number, h: number): Phaser.GameObjects.Zone;
  spawnPickup(kind: PickupKind, x: number, y: number, value: number, id?: string, scatter?: boolean): void;
  registerEnemy(e: Enemy): void;
  enemyMult(type: EnemyType): { hp: number; dmg: number };
  toast(msg: string, color: string): void;
  talkToNpc(): void;
  restAtShrine(x: number, y: number): void;
  beaconLabel(): string;
  useBeacon(): void;
  igniteBeaconVisuals(animate: boolean): void;
  openChest(e: ParsedEntity, s: Phaser.GameObjects.Sprite): void;
  openDoor(e: ParsedEntity, s: Phaser.GameObjects.Image, zone: Phaser.GameObjects.Zone, it: Interactable): void;
  pullLever(e: ParsedEntity, s: Phaser.GameObjects.Image): void;
  addThrone(x: number, y: number): void;
}

/** Создаёт объект уровня для одной клетки карты с сущностью. */
export function spawnEntity(scene: Phaser.Scene, host: LevelHost, e: ParsedEntity): void {
  const data = host.data_;
  const x = e.x * TILE + 8;
  const y = e.y * TILE + 8;
  const removed = isRemoved(data, e.id);
  switch (e.ch) {
    case 'N': {
      const npc = host.def.npc;
      const s = scene.add.sprite(x, y, npc.look, 0).play(charAnim(npc.look, 'idle', 'down'));
      s.setDepth(DEPTH.entityBase + y + 6);
      if (npc.look === 'ghost') {
        s.setAlpha(0.8);
        host.lighting.add({ x, y, radius: 30, color: hex(P.wisp2), intensity: 0.3 });
      }
      scene.add.image(x, y + 7, 'shadow', 0).setDepth(DEPTH.entityBase - 1);
      host.addSolidZone(x, y + 4, 10, 6);
      host.interactables.push({ x, y, range: 22, label: () => tr('Говорить: {name}', { name: tr(npc.name) }), act: () => host.talkToNpc() });
      break;
    }
    case 'S': {
      const s = scene.add.sprite(x, y, 'shrine', 0).play('shrine:glow').setDepth(DEPTH.entityBase + y + 6);
      void s;
      host.addSolidZone(x, y + 3, 14, 8);
      host.lighting.add({ x, y, radius: 40, color: hex(P.cloak3), intensity: 0.3, flicker: 0.03 });
      host.interactables.push({
        x, y, range: 22, label: () => tr('Отдохнуть у святилища'),
        act: () => host.restAtShrine(x, y),
      });
      break;
    }
    case 't': {
      const sprite = scene.add.sprite(x, y, 'brazier', 0).play({ key: 'brazier:burn', startFrame: randInt(0, 3) }).setDepth(DEPTH.entityBase + y + 6);
      host.addSolidZone(x, y + 3, 10, 8);
      const light = host.lighting.add({ x, y: y - 2, radius: 72, color: hex(P.fire2), intensity: 0.32, flicker: 0.07 });
      host.braziers.push({ sprite, light });
      scene.add.particles(x, y - 7, 'ember', {
        lifespan: 900, speedY: { min: -26, max: -10 }, speedX: { min: -6, max: 6 },
        alpha: { start: 1, end: 0 }, frequency: 240, blendMode: 'ADD',
      }).setDepth(DEPTH.airFx);
      break;
    }
    case 'L': {
      const lit = currentLevel(data).beaconLit;
      const s = scene.add.sprite(x, y - 8, 'beacon', lit ? 1 : 0).setDepth(DEPTH.entityBase + y + 6);
      host.beaconSprite = s;
      host.addSolidZone(x, y + 2, 14, 10);
      host.beaconLight = host.lighting.add({ x, y: y - 14, radius: lit ? 120 : 18, color: hex(P.fire3), intensity: lit ? 0.4 : 0.15, flicker: 0.05 });
      if (lit) host.igniteBeaconVisuals(false);
      host.interactables.push({ x, y, range: 24, label: () => host.beaconLabel(), act: () => host.useBeacon() });
      break;
    }
    case 'c': {
      const s = scene.add.sprite(x, y, 'chest', removed ? 1 : 0).setDepth(DEPTH.entityBase + y + 6);
      host.addSolidZone(x, y + 3, 12, 8);
      host.interactables.push({
        x, y, range: 20,
        label: () => (isRemoved(host.data_, e.id) ? null : tr('Открыть сундук')),
        act: () => host.openChest(e, s),
      });
      break;
    }
    case 'p': {
      if (removed) break;
      const s = scene.add.image(x, y, 'pot', 0).setDepth(DEPTH.entityBase + y + 6);
      const zone = host.addSolidZone(x, y + 3, 10, 8);
      host.breakables.push({ id: e.id, sprite: s, zone, tx: e.x, ty: e.y });
      break;
    }
    case 'D': {
      if (removed) break;
      const s = scene.add.image(x, y, 'door', 0).setDepth(DEPTH.solid + 1);
      const zone = host.addSolidZone(x, y, 16, 16);
      const it: Interactable = {
        x, y, range: 22,
        label: () => (host.data_.inventory.keys > 0 ? tr('Отпереть дверь') : tr('Дверь заперта')),
        act: () => host.openDoor(e, s, zone, it),
      };
      host.interactables.push(it);
      break;
    }
    case 'g': {
      if (removed) break;
      const sprite = scene.add.image(x, y, 'gate', 0).setDepth(DEPTH.solid + 1);
      const zone = host.addSolidZone(x, y, 16, 16);
      host.gates.push({ e, sprite, zone });
      host.interactables.push({
        x, y, range: 22,
        label: () => (host.gates.some((gt) => gt.e === e) ? tr('Решётка поднимается с другой стороны') : null),
        act: () => {
          audio.play('denied');
          host.toast(tr('Не поднять отсюда. Где-то должен быть рычаг'), P.gray3);
        },
      });
      break;
    }
    case 'v': {
      const s = scene.add.image(x, y, 'lever', removed ? 1 : 0).setDepth(DEPTH.entityBase + y + 6);
      host.addSolidZone(x, y + 4, 10, 6);
      host.interactables.push({
        x, y, range: 20,
        label: () => (isRemoved(host.data_, e.id) ? null : tr('Потянуть рычаг')),
        act: () => host.pullLever(e, s),
      });
      break;
    }
    case 'i': {
      if (removed) break;
      // Стена-иллюзия рисуется тем же тайлом, что и настоящая, с едва заметным оттенком — для внимательных.
      const theme = host.def.theme;
      const below = host.parsed.terrain[e.y + 1]?.[e.x];
      const tileId = theme === 'forest' ? TID.TREE_BASE : below === '#' ? TID.WALL_TOP[theme] : TID.WALL_FACE[theme];
      const tile = host.built.solid.putTileAt(tileId, e.x, e.y);
      tile.tint = 0xe6ded6;
      if (theme === 'forest' && e.y > 0) host.built.above.putTileAt(TID.TREE_TOP, e.x, e.y - 1);
      host.fakeWalls.push({ e, zone: host.addSolidZone(x, y, 16, 16) });
      break;
    }
    case 'K':
      if (!removed) host.spawnPickup('key', x, y, 1, e.id);
      break;
    case '*':
      if (!removed) host.spawnPickup('shard', x, y, 1, e.id);
      break;
    case '$':
      if (!removed) host.spawnPickup('coin', x, y, 10, e.id);
      break;
    case 'h':
      // Осколок сосуда: навсегда добавляет заряд Флакона Угля. Спрятаны в укромных углах уровней.
      if (!removed) host.spawnPickup('vessel', x, y, 1, e.id);
      break;
    case 'o':
      if (!removed) host.spawnPickup('oil', x, y, 40, e.id);
      break;
    case '1':
    case '2':
    case '3':
      // Снаряжение: клинки и фонари, меняющие стиль боя (см. data/gear.ts).
      if (!removed) host.spawnPickup('gear', x, y, GEAR_CHARS[e.ch], e.id);
      break;
    default: {
      const type = ENEMY_CHARS[e.ch];
      if (!type) break;
      if (type === 'broodmother') {
        if (removed) {
          // Как и Хор: Матка не возрождается, а несобранный осколок сосуда ждёт на месте.
          if (!isRemoved(host.data_, `vessel-${e.id}`)) host.spawnPickup('vessel', x, y, 1, `vessel-${e.id}`);
          break;
        }
        const m = new Broodmother(scene, host, x, y, host.enemyMult('broodmother'));
        m.spawnId = e.id;
        host.boss = m;
        host.registerEnemy(m);
      } else if (type === 'chronicler') {
        if (removed) {
          // Хор не возрождается, но несобранные награды ждут на месте его гибели.
          if (!isRemoved(host.data_, `vessel-${e.id}`)) host.spawnPickup('vessel', x, y, 1, `vessel-${e.id}`);
          if (!isRemoved(host.data_, `gear-${e.id}`)) host.spawnPickup('gear', x + 12, y, GEAR_CHOIR, `gear-${e.id}`);
          break;
        }
        const choir = new Choir();
        choir.spawnId = e.id;
        host.choir = choir;
        for (const [dx, dy] of [[-22, -6], [22, -6], [0, 16]]) host.registerEnemy(new Chronicler(scene, host, x + dx, y + dy, host.enemyMult(type), choir));
      } else if (type === 'lamplighter') {
        host.registerEnemy(new Lamplighter(scene, host, x, y, host.enemyMult(type)));
      } else if (type === 'ashknight') {
        host.registerEnemy(new AshKnight(scene, host, x, y, host.enemyMult(type)));
      } else if (type === 'boss') {
        if (currentLevel(data).bossDefeated) {
          host.addThrone(x, y);
          break;
        }
        host.boss = new Boss(scene, host, x, y, host.enemyMult('boss'));
        host.registerEnemy(host.boss);
      } else {
        host.registerEnemy(new Enemy(scene, host, type, x, y, host.enemyMult(type)));
      }
    }
  }
}
