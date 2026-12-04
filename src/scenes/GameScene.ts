/** Игровая сцена: мир, бой, предметы, взаимодействия, задания, переходы между уровнями. */
import Phaser from 'phaser';
import { tr } from '../i18n';
import { DEPTH, FONT, SAVE_SLOTS, TILE, WORLD_ZOOM } from '../config';
import { bus, listen } from '../core/EventBus';
import { randInt, randRange } from '../core/rng';
import { LEVELS, LEVEL_COUNT, type LevelDef } from '../data/levels';
import type { EnemyType } from '../data/enemies';
import { BLADES, GEAR_CHARS, GEAR_CHOIR, GEAR_PICKUPS, LANTERNS, type BladeId, type LanternId } from '../data/gear';
import { Boss } from '../entities/Boss';
import { AshKnight } from '../entities/AshKnight';
import { Broodmother } from '../entities/Broodmother';
import { Choir, Chronicler } from '../entities/Chronicler';
import { Lamplighter } from '../entities/Lamplighter';
import { Enemy, type EnemyWorld } from '../entities/Enemy';
import { Player, type StrikeInfo } from '../entities/Player';
import { charAnim } from '../graphics/TextureFactory';
import { hex, P } from '../graphics/palette';
import { audio } from '../systems/Audio';
import { COMBAT, resolveGuard, strikeDamage } from '../systems/Combat';
import { DARKNESS, playerLightMult } from '../systems/Darkness';
import { keyLabel } from '../systems/Bindings';
import { BTN, gamepad } from '../systems/Gamepad';
import {
  addCoins, addFlaskMax, addGear, addKill, addOil, addPotion, addXp, advanceLevel, createNewGame, currentLevel, dieAndDropEcho, getDerived,
  isRemoved, markRemoved, recoverEcho, rest, usePotion, type GameData,
} from '../systems/GameState';
import { applyQuestEvent, ensureLevelQuests, questById, startQuest, type QuestEvent } from '../systems/Quests';
import { saveGame } from '../systems/SaveSystem';
import { DIFFICULTY } from '../systems/Settings';
import { checkAchievements, persistProfile, Session } from '../systems/Session';
import { onSceneEvent, onSceneKeyDown, openOverlay } from '../ui/widgets';
import { setSolid, type Grid } from '../world/grid';
import { animateTiles, buildLevel, type BuiltLevel } from '../world/LevelBuilder';
import { findDropPosition, magnetVelocity, splitCoins } from '../world/loot';
import { buildGrid, ENEMY_CHARS, parseLevel, type ParsedEntity, type ParsedLevel } from '../world/levelParser';
import { TID } from '../graphics/tiles';
import { Lighting, type LightSource } from '../world/Lighting';

interface Interactable {
  x: number;
  y: number;
  range: number;
  label: () => string | null;
  act: () => void;
}

interface Breakable {
  id: string;
  sprite: Phaser.GameObjects.Image;
  zone: Phaser.GameObjects.Zone;
  tx: number;
  ty: number;
}

type PickupKind = 'coin' | 'potion' | 'oil' | 'key' | 'shard' | 'vessel' | 'echo' | 'gear';

/** Shift, отпущенный быстрее этого, — кувырок, а не бег. */
const ROLL_TAP_MS = 220;

const ITEM_FRAME: Record<Exclude<PickupKind, 'coin'>, number> = { potion: 0, oil: 1, key: 2, shard: 3, vessel: 0, echo: 6, gear: 7 };

/** Отметка в списке «убранного» уровня: концовка «Пепельный Покой» уже была (без смены формата сохранения). */
const ASH_ENDING_ID = 'ending-ash';

export class GameScene extends Phaser.Scene implements EnemyWorld {
  grid!: Grid;
  player!: Player;
  private data_!: GameData;
  private def!: LevelDef;
  private parsed!: ParsedLevel;
  private built!: BuiltLevel;
  private lighting!: Lighting;
  private playerLight!: LightSource;
  private enemyGroup!: Phaser.Physics.Arcade.Group;
  private enemies: Enemy[] = [];
  private projectiles!: Phaser.Physics.Arcade.Group;
  private pickups!: Phaser.Physics.Arcade.Group;
  private solids!: Phaser.Physics.Arcade.StaticGroup;
  private interactables: Interactable[] = [];
  private breakables: Breakable[] = [];
  /** Зажатые клавиши (коды; правые модификаторы приведены к левым). */
  private held = new Set<string>();
  private sparks!: Phaser.GameObjects.Particles.ParticleEmitter;
  private ambientZone = new Phaser.Geom.Rectangle(0, 0, 320, 180);
  private promptIcon!: Phaser.GameObjects.Image;
  /** Активный босс уровня (Пепельный Король или мини-босс) — для полосы здоровья. */
  private boss: (Enemy & { activated: boolean }) | null = null;
  /** Хор Летописцев: три врага с общей полосой здоровья. */
  private choir: Choir | null = null;
  /** Жаровни уровня — Король гасит ближние в третьей фазе. */
  private braziers: { sprite: Phaser.GameObjects.Sprite; light: LightSource }[] = [];
  private baseDarkness = 0;
  /** Арена погашена (3-я фаза Короля): отложенные гашения жаровен срабатывают только пока это так. */
  private arenaDark = false;
  /** Концовка «Пепельный Покой» запущена: фонарь гаснет, свет больше не пересчитывается. */
  private endingStarted = false;
  /** Решётки шорткатов уровня — их поднимает рычаг. */
  private gates: { e: ParsedEntity; sprite: Phaser.GameObjects.Image; zone: Phaser.GameObjects.Zone }[] = [];
  /** Стены-иллюзии: выглядят как обычная стена, рассыпаются от удара. */
  private fakeWalls: { e: ParsedEntity; zone: Phaser.GameObjects.Zone }[] = [];
  private dialogOpen = false;
  private transitioning = false;
  private dead = false;
  private inputLockUntil = 0;
  private queuedAim: number | undefined;
  private queuedAttack = false;
  private tileTimer = 0;
  private achTimer = 0;
  private oilWarned = false;
  /** Сколько ещё свет героя погашен Фонарщиком-отступником, мс (копится из длительности кадров). */
  snuffLeft = 0;
  private bagFullToastAt = 0;
  /**
   * Разовые нажатия, собранные из событий клавиатуры между кадрами.
   * Опрос JustDown терял нажатие, если клавишу нажали и отпустили внутри одного кадра (низкий FPS, BUG-010).
   */
  private pressed = new Set<string>();
  private hitstopUntil = 0;
  /**
   * Сколько игрового времени удерживаются Shift и кнопка B (мс; -1 — не нажата).
   * Считаем накоплением кадров, а не по часам сцены: часы могут прыгнуть (свёрнутая вкладка),
   * и долгое удержание засчитывалось как касание — лишний кувырок вместо бега.
   */
  private shiftHeld = -1;
  private padBHeld = -1;
  private rollQueued = false;
  private heavyQueued = false;
  private guardFx!: Phaser.GameObjects.Graphics;
  private beaconSprite: Phaser.GameObjects.Sprite | null = null;
  private beaconLight: LightSource | null = null;

  constructor() {
    super('Game');
  }

  create(): void {
    this.enemies = [];
    this.interactables = [];
    this.breakables = [];
    this.boss = null;
    this.choir = null;
    this.braziers = [];
    this.arenaDark = false;
    this.endingStarted = false;
    Session.runtime.choseAsh = false;
    this.gates = [];
    this.fakeWalls = [];
    this.dialogOpen = false;
    this.transitioning = false;
    this.dead = false;
    this.oilWarned = false;
    this.snuffLeft = 0;
    this.beaconSprite = null;
    this.beaconLight = null;
    this.inputLockUntil = this.time.now + 250;
    Session.runtime.boss = null;
    Session.runtime.prompt = '';

    if (!Session.data) Session.data = createNewGame();
    const data = (this.data_ = Session.data);
    if (data.player.hp <= 0) data.player.hp = getDerived(data).maxHp;
    this.def = LEVELS[data.levelIndex];
    this.parsed = parseLevel(this.def.map, this.def.fill);
    const lp = currentLevel(data);
    this.grid = buildGrid(this.parsed, (e) => !(['D', 'p', 'g', 'i'].includes(e.ch) && lp.removed.includes(e.id)));
    this.built = buildLevel(this, this.parsed, this.def.theme);
    const W = this.parsed.w * TILE;
    const H = this.parsed.h * TILE;
    this.physics.world.setBounds(0, 0, W, H);
    this.cameras.main.setBackgroundColor(this.def.darkColor);

    this.solids = this.physics.add.staticGroup();
    this.enemyGroup = this.physics.add.group();
    this.projectiles = this.physics.add.group();
    this.pickups = this.physics.add.group();
    this.lighting = new Lighting(this, W, H, this.def.darkness, this.def.darkColor);
    this.baseDarkness = this.def.darkness;

    // Игрок
    const cp = lp.checkpoint;
    const sx = cp ? cp.x : this.parsed.spawn.x * TILE + 8;
    const sy = cp ? cp.y : this.parsed.spawn.y * TILE + 8;
    this.player = new Player(this, sx, sy);
    this.player.onStrike = (a) => this.playerStrike(a);
    this.player.canDrink = () => this.data_.inventory.potions > 0 && this.data_.player.hp < getDerived(this.data_).maxHp;
    this.player.onDrink = () => this.drinkPotion();
    this.player.onExhausted = () => bus.emit('stamina:low');
    const derived = getDerived(data);
    this.player.setStaminaMax(derived.maxStamina);
    this.player.stamina = derived.maxStamina;
    this.playerLight = this.lighting.add({ radius: derived.lightRadius, follow: this.player, offsetY: 2, color: hex(P.fire3), intensity: 0.22, flicker: 0.04 });

    for (const e of this.parsed.entities) this.spawnEntity(e);
    if (lp.bossDefeated && !isRemoved(data, 'boss-shard')) {
      const b = this.parsed.entities.find((e) => e.ch === 'B');
      if (b) this.spawnPickup('shard', b.x * TILE + 8, b.y * TILE + 8, 1, 'boss-shard');
    }
    const echo = data.echo;
    if (echo && echo.levelIndex === data.levelIndex) this.spawnEcho(echo.x, echo.y, echo.coins);
    for (const c of this.built.lavaCells) {
      if ((c.x + c.y) % 2 === 0) this.lighting.add({ x: c.x * TILE + 8, y: c.y * TILE + 8, radius: 26, color: hex(P.lava2), intensity: 0.25, flicker: 0.1 });
    }

    // Столкновения
    this.physics.add.collider(this.player, this.built.solid);
    this.physics.add.collider(this.player, this.solids);
    this.physics.add.collider(this.enemyGroup, this.built.solid);
    this.physics.add.collider(this.enemyGroup, this.solids);
    this.physics.add.collider(this.enemyGroup, this.enemyGroup);
    this.physics.add.collider(this.projectiles, this.built.solid, (p) => this.destroyProjectile(p as Phaser.Physics.Arcade.Sprite));
    this.physics.add.collider(this.projectiles, this.solids, (p) => this.destroyProjectile(p as Phaser.Physics.Arcade.Sprite));
    this.physics.add.overlap(this.player, this.projectiles, (_pl, p) => this.onProjectileHit(p as Phaser.Physics.Arcade.Sprite));
    this.physics.add.overlap(this.enemyGroup, this.projectiles, (e, p) => this.onReflectedHit(e as Enemy, p as Phaser.Physics.Arcade.Sprite));
    this.physics.add.overlap(this.player, this.pickups, (_pl, it) => this.tryCollect(it as Phaser.Physics.Arcade.Sprite));

    // Камера
    const cam = this.cameras.main;
    cam.setZoom(WORLD_ZOOM).setBounds(0, 0, W, H).setRoundPixels(true);
    cam.startFollow(this.player, true, 0.14, 0.14);
    cam.fadeIn(500, 0, 0, 0);

    this.setupInput();
    this.setupParticles();
    this.promptIcon = this.add.image(0, 0, 'key-e', 0).setDepth(DEPTH.prompt).setVisible(false);
    this.guardFx = this.add.graphics().setDepth(DEPTH.airFx);
    this.hitstopUntil = 0;
    this.shiftHeld = -1;
    this.padBHeld = -1;
    this.rollQueued = false;
    this.heavyQueued = false;

    ensureLevelQuests(data);
    audio.playMusic(this.def.music);
    audio.setAmbient(this.def.theme);

    listen(this, 'dialog:closed', () => {
      this.dialogOpen = false;
      this.physics.world.resume();
      this.inputLockUntil = this.time.now + 200;
    });
    onSceneEvent(this, Phaser.Scenes.Events.RESUME, () => {
      this.input.keyboard?.resetKeys();
      this.pressed.clear();
      this.inputLockUntil = this.time.now + 150;
    });
    this.events.once(Phaser.Scenes.Events.SHUTDOWN, () => {
      this.lighting.destroy();
      Session.runtime.boss = null;
      Session.runtime.prompt = '';
    });

    this.scene.stop('UI');
    this.scene.launch('UI');
    saveGame(Session.storage, SAVE_SLOTS[0], data);
    const shrine = Session.runtime.openShrine;
    if (shrine) {
      Session.runtime.openShrine = null;
      this.time.delayedCall(450, () => {
        if (!this.dead && !this.transitioning) openOverlay(this, 'Shop', { checkpoint: shrine });
      });
    }
  }

  /** Отголосок героя: мерцающий силуэт с монетами на месте гибели. */
  private spawnEcho(x: number, y: number, coins: number): void {
    this.spawnPickup('echo', x, y, coins, 'echo');
  }

  /** Отдых у святилища: исцеление, флаконы, точка возрождения, сохранение — и мир оживает заново. */
  private restAtShrine(x: number, y: number): void {
    if (this.transitioning) return;
    const data = this.data_;
    rest(data);
    const cp = { x, y: y + 16 };
    currentLevel(data).checkpoint = cp;
    saveGame(Session.storage, SAVE_SLOTS[0], data);
    audio.play('save');
    this.transitioning = true;
    Session.runtime.openShrine = cp;
    Session.runtime.pendingToast = { msg: tr('Вы отдохнули. Тьма вернула павших врагов'), color: P.cloak3 };
    this.cameras.main.fadeOut(350, 30, 20, 40);
    this.cameras.main.once(Phaser.Cameras.Scene2D.Events.FADE_OUT_COMPLETE, () => this.scene.restart());
  }

  // ------------------------------------------------------------------ сущности
  private addSolidZone(x: number, y: number, w: number, h: number): Phaser.GameObjects.Zone {
    const z = this.add.zone(x, y, w, h);
    this.solids.add(z);
    return z;
  }

  private spawnEntity(e: ParsedEntity): void {
    const data = this.data_;
    const x = e.x * TILE + 8;
    const y = e.y * TILE + 8;
    const removed = isRemoved(data, e.id);
    switch (e.ch) {
      case 'N': {
        const npc = this.def.npc;
        const s = this.add.sprite(x, y, npc.look, 0).play(charAnim(npc.look, 'idle', 'down'));
        s.setDepth(DEPTH.entityBase + y + 6);
        if (npc.look === 'ghost') {
          s.setAlpha(0.8);
          this.lighting.add({ x, y, radius: 30, color: hex(P.wisp2), intensity: 0.3 });
        }
        this.add.image(x, y + 7, 'shadow', 0).setDepth(DEPTH.entityBase - 1);
        this.addSolidZone(x, y + 4, 10, 6);
        this.interactables.push({ x, y, range: 22, label: () => tr('Говорить: {name}', { name: tr(npc.name) }), act: () => this.talkToNpc() });
        break;
      }
      case 'S': {
        const s = this.add.sprite(x, y, 'shrine', 0).play('shrine:glow').setDepth(DEPTH.entityBase + y + 6);
        void s;
        this.addSolidZone(x, y + 3, 14, 8);
        this.lighting.add({ x, y, radius: 40, color: hex(P.cloak3), intensity: 0.3, flicker: 0.03 });
        this.interactables.push({
          x, y, range: 22, label: () => tr('Отдохнуть у святилища'),
          act: () => this.restAtShrine(x, y),
        });
        break;
      }
      case 't': {
        const sprite = this.add.sprite(x, y, 'brazier', 0).play({ key: 'brazier:burn', startFrame: randInt(0, 3) }).setDepth(DEPTH.entityBase + y + 6);
        this.addSolidZone(x, y + 3, 10, 8);
        const light = this.lighting.add({ x, y: y - 2, radius: 72, color: hex(P.fire2), intensity: 0.32, flicker: 0.07 });
        this.braziers.push({ sprite, light });
        this.add.particles(x, y - 7, 'ember', {
          lifespan: 900, speedY: { min: -26, max: -10 }, speedX: { min: -6, max: 6 },
          alpha: { start: 1, end: 0 }, frequency: 240, blendMode: 'ADD',
        }).setDepth(DEPTH.airFx);
        break;
      }
      case 'L': {
        const lit = currentLevel(data).beaconLit;
        const s = this.add.sprite(x, y - 8, 'beacon', lit ? 1 : 0).setDepth(DEPTH.entityBase + y + 6);
        this.beaconSprite = s;
        this.addSolidZone(x, y + 2, 14, 10);
        this.beaconLight = this.lighting.add({ x, y: y - 14, radius: lit ? 120 : 18, color: hex(P.fire3), intensity: lit ? 0.4 : 0.15, flicker: 0.05 });
        if (lit) this.igniteBeaconVisuals(false);
        this.interactables.push({ x, y, range: 24, label: () => this.beaconLabel(), act: () => this.useBeacon() });
        break;
      }
      case 'c': {
        const s = this.add.sprite(x, y, 'chest', removed ? 1 : 0).setDepth(DEPTH.entityBase + y + 6);
        this.addSolidZone(x, y + 3, 12, 8);
        this.interactables.push({
          x, y, range: 20,
          label: () => (isRemoved(this.data_, e.id) ? null : tr('Открыть сундук')),
          act: () => this.openChest(e, s),
        });
        break;
      }
      case 'p': {
        if (removed) break;
        const s = this.add.image(x, y, 'pot', 0).setDepth(DEPTH.entityBase + y + 6);
        const zone = this.addSolidZone(x, y + 3, 10, 8);
        this.breakables.push({ id: e.id, sprite: s, zone, tx: e.x, ty: e.y });
        break;
      }
      case 'D': {
        if (removed) break;
        const s = this.add.image(x, y, 'door', 0).setDepth(DEPTH.solid + 1);
        const zone = this.addSolidZone(x, y, 16, 16);
        const it: Interactable = {
          x, y, range: 22,
          label: () => (this.data_.inventory.keys > 0 ? tr('Отпереть дверь') : tr('Дверь заперта')),
          act: () => this.openDoor(e, s, zone, it),
        };
        this.interactables.push(it);
        break;
      }
      case 'g': {
        if (removed) break;
        const sprite = this.add.image(x, y, 'gate', 0).setDepth(DEPTH.solid + 1);
        const zone = this.addSolidZone(x, y, 16, 16);
        this.gates.push({ e, sprite, zone });
        this.interactables.push({
          x, y, range: 22,
          label: () => (this.gates.some((gt) => gt.e === e) ? tr('Решётка поднимается с другой стороны') : null),
          act: () => {
            audio.play('denied');
            this.toast(tr('Не поднять отсюда. Где-то должен быть рычаг'), P.gray3);
          },
        });
        break;
      }
      case 'v': {
        const s = this.add.image(x, y, 'lever', removed ? 1 : 0).setDepth(DEPTH.entityBase + y + 6);
        this.addSolidZone(x, y + 4, 10, 6);
        this.interactables.push({
          x, y, range: 20,
          label: () => (isRemoved(this.data_, e.id) ? null : tr('Потянуть рычаг')),
          act: () => this.pullLever(e, s),
        });
        break;
      }
      case 'i': {
        if (removed) break;
        // Стена-иллюзия рисуется тем же тайлом, что и настоящая, с едва заметным оттенком — для внимательных.
        const theme = this.def.theme;
        const below = this.parsed.terrain[e.y + 1]?.[e.x];
        const tileId = theme === 'forest' ? TID.TREE_BASE : below === '#' ? TID.WALL_TOP[theme] : TID.WALL_FACE[theme];
        const tile = this.built.solid.putTileAt(tileId, e.x, e.y);
        tile.tint = 0xe6ded6;
        if (theme === 'forest' && e.y > 0) this.built.above.putTileAt(TID.TREE_TOP, e.x, e.y - 1);
        this.fakeWalls.push({ e, zone: this.addSolidZone(x, y, 16, 16) });
        break;
      }
      case 'K':
        if (!removed) this.spawnPickup('key', x, y, 1, e.id);
        break;
      case '*':
        if (!removed) this.spawnPickup('shard', x, y, 1, e.id);
        break;
      case '$':
        if (!removed) this.spawnPickup('coin', x, y, 10, e.id);
        break;
      case 'h':
        // Осколок сосуда: навсегда добавляет заряд Флакона Угля. Спрятаны в укромных углах уровней.
        if (!removed) this.spawnPickup('vessel', x, y, 1, e.id);
        break;
      case 'o':
        if (!removed) this.spawnPickup('oil', x, y, 40, e.id);
        break;
      case '1':
      case '2':
      case '3':
        // Снаряжение: клинки и фонари, меняющие стиль боя (см. data/gear.ts).
        if (!removed) this.spawnPickup('gear', x, y, GEAR_CHARS[e.ch], e.id);
        break;
      default: {
        const type = ENEMY_CHARS[e.ch];
        if (!type) break;
        if (type === 'broodmother') {
          if (removed) {
            // Как и Хор: Матка не возрождается, а несобранный осколок сосуда ждёт на месте.
            if (!isRemoved(this.data_, `vessel-${e.id}`)) this.spawnPickup('vessel', x, y, 1, `vessel-${e.id}`);
            break;
          }
          const m = new Broodmother(this, this, x, y, this.enemyMult('broodmother'));
          m.spawnId = e.id;
          this.boss = m;
          this.registerEnemy(m);
        } else if (type === 'chronicler') {
          if (removed) {
            // Хор не возрождается, но несобранные награды ждут на месте его гибели.
            if (!isRemoved(this.data_, `vessel-${e.id}`)) this.spawnPickup('vessel', x, y, 1, `vessel-${e.id}`);
            if (!isRemoved(this.data_, `gear-${e.id}`)) this.spawnPickup('gear', x + 12, y, GEAR_CHOIR, `gear-${e.id}`);
            break;
          }
          const choir = new Choir();
          choir.spawnId = e.id;
          this.choir = choir;
          for (const [dx, dy] of [[-22, -6], [22, -6], [0, 16]]) this.registerEnemy(new Chronicler(this, this, x + dx, y + dy, this.enemyMult(type), choir));
        } else if (type === 'lamplighter') {
          this.registerEnemy(new Lamplighter(this, this, x, y, this.enemyMult(type)));
        } else if (type === 'ashknight') {
          this.registerEnemy(new AshKnight(this, this, x, y, this.enemyMult(type)));
        } else if (type === 'boss') {
          if (currentLevel(data).bossDefeated) {
            this.addThrone(x, y);
            break;
          }
          this.boss = new Boss(this, this, x, y, this.enemyMult('boss'));
          this.registerEnemy(this.boss);
        } else {
          this.registerEnemy(new Enemy(this, this, type, x, y, this.enemyMult(type)));
        }
      }
    }
  }

  private enemyMult(type: EnemyType): { hp: number; dmg: number } {
    const diff = DIFFICULTY[Session.settings.difficulty];
    const lvl = type === 'boss' ? { hp: 1, dmg: 1 } : { hp: this.def.hpMult, dmg: this.def.dmgMult };
    return { hp: lvl.hp * diff.enemyHp, dmg: lvl.dmg };
  }

  private registerEnemy(e: Enemy): void {
    this.enemies.push(e);
    this.enemyGroup.add(e);
    if (e.def.light) {
      const l = this.lighting.add({ radius: e.def.light.radius, color: e.def.light.color, follow: e, intensity: 0.3, flicker: 0.08 });
      e.once(Phaser.GameObjects.Events.DESTROY, () => this.lighting.remove(l));
    }
  }

  private spawnPickup(kind: PickupKind, x: number, y: number, value: number, id?: string, scatter = false): void {
    const tex = kind === 'coin' ? (value >= 5 ? 'items' : 'coin') : 'items';
    const frameIdx = kind === 'coin' ? (value >= 5 ? 6 : 0) : kind === 'gear' ? (GEAR_PICKUPS[value].kind === 'blade' ? 7 : 8) : ITEM_FRAME[kind];
    const s = this.pickups.create(x, y, tex, frameIdx) as Phaser.Physics.Arcade.Sprite;
    const b = s.body as Phaser.Physics.Arcade.Body;
    b.setSize(10, 10);
    b.setCollideWorldBounds(true);
    s.setData({ kind, value, id, readyAt: this.time.now + (scatter ? 350 : 0) });
    s.setDepth(DEPTH.entityBase + y);
    if (kind === 'coin' && value < 5) s.play({ key: 'coin:spin', startFrame: randInt(0, 3) });
    if (kind === 'shard') {
      s.play('shard:glow');
      const l = this.lighting.add({ radius: 26, follow: s, color: hex(P.fire2), intensity: 0.35, flicker: 0.1 });
      s.once(Phaser.GameObjects.Events.DESTROY, () => this.lighting.remove(l));
    }
    if (kind === 'vessel') {
      s.setTint(0xffd27a);
      const l = this.lighting.add({ radius: 22, follow: s, color: hex(P.gold2), intensity: 0.35, flicker: 0.06 });
      s.once(Phaser.GameObjects.Events.DESTROY, () => this.lighting.remove(l));
    }
    if (kind === 'gear') {
      const l = this.lighting.add({ radius: 24, follow: s, color: hex(P.steel2), intensity: 0.35, flicker: 0.05 });
      this.tweens.add({ targets: s, y: y - 2, duration: 900, yoyo: true, repeat: -1, ease: 'Sine.inOut' });
      s.once(Phaser.GameObjects.Events.DESTROY, () => this.lighting.remove(l));
    }
    if (kind === 'echo') {
      s.setTint(0xb49cff).setAlpha(0.85);
      const l = this.lighting.add({ radius: 30, follow: s, color: hex(P.wisp2), intensity: 0.4, flicker: 0.12 });
      const fx = this.add.particles(0, 0, 'ember', {
        follow: s, lifespan: 1200, speedY: { min: -22, max: -8 }, speedX: { min: -5, max: 5 },
        alpha: { start: 0.9, end: 0 }, tint: hex(P.wisp3), frequency: 140, blendMode: 'ADD',
      }).setDepth(DEPTH.airFx);
      s.once(Phaser.GameObjects.Events.DESTROY, () => {
        this.lighting.remove(l);
        fx.destroy();
      });
    }
    if (scatter) {
      const { x: tx, y: ty } = findDropPosition(this.grid, x, y);
      this.tweens.add({ targets: s, x: tx, duration: 350, ease: 'Quad.easeOut' });
      this.tweens.add({ targets: s, y: { from: y, to: ty }, duration: 350, ease: 'Bounce.easeOut' });
    } else {
      this.tweens.add({ targets: s, y: y - 2, duration: 700 + Math.random() * 300, yoyo: true, repeat: -1, ease: 'Sine.easeInOut' });
    }
  }

  // ------------------------------------------------------------------ ввод
  private setupInput(): void {
    // Пробел, Tab и стрелки не должны прокручивать страницу и уводить фокус из игры.
    this.input.keyboard?.addCapture('SPACE,TAB,UP,DOWN,LEFT,RIGHT');
    this.input.mouse?.disableContextMenu();
    this.pressed = new Set();
    this.held = new Set();
    // Привязки читаются из настроек при каждом нажатии: смена в меню паузы действует сразу.
    const code = (e: KeyboardEvent) => e.code.replace(/^(Shift|Control|Alt)Right$/, '$1Left');
    onSceneKeyDown(this, (e) => {
      this.held.add(code(e));
      if (e.repeat) return;
      this.pressed.add(code(e));
      if (code(e) === Session.settings.bindings.roll) this.shiftHeld = 0;
    });
    // Кувырок: короткое нажатие — кувырок, удержание — бег (как в классических soulslike).
    const onKeyUp = (e: KeyboardEvent) => {
      this.held.delete(code(e));
      if (!this.sys.isActive()) return;
      if (code(e) === Session.settings.bindings.roll && this.shiftHeld >= 0) {
        if (this.shiftHeld <= ROLL_TAP_MS) this.rollQueued = true;
        this.shiftHeld = -1;
      }
    };
    window.addEventListener('keyup', onKeyUp);
    this.events.once(Phaser.Scenes.Events.SHUTDOWN, () => window.removeEventListener('keyup', onKeyUp));
    this.input.on('pointerdown', (p: Phaser.Input.Pointer) => {
      if (this.dialogOpen || this.dead) return;
      const wp = this.cameras.main.getWorldPoint(p.x, p.y);
      const aim = Math.atan2(wp.y - (this.player.feetY - 3), wp.x - this.player.x);
      if (p.leftButtonDown()) {
        this.queuedAim = aim;
        this.queuedAttack = true;
      } else if (p.middleButtonDown()) {
        this.queuedAim = aim;
        this.heavyQueued = true;
      }
    });
    this.game.events.on(Phaser.Core.Events.BLUR, this.onBlur, this);
    this.events.once(Phaser.Scenes.Events.SHUTDOWN, () => this.game.events.off(Phaser.Core.Events.BLUR, this.onBlur, this));
  }

  private onBlur(): void {
    this.input.keyboard?.resetKeys();
    this.pressed.clear();
    this.held.clear();
    this.shiftHeld = -1;
  }

  private setupParticles(): void {
    this.sparks = this.add.particles(0, 0, 'px', {
      emitting: false, lifespan: { min: 200, max: 380 }, speed: { min: 40, max: 120 },
      scale: { start: 1, end: 0 }, blendMode: 'ADD',
    }).setDepth(DEPTH.airFx);
    const zone = { type: 'random', source: this.ambientZone } as Phaser.Types.GameObjects.Particles.EmitZoneData;
    const theme = this.def.theme;
    if (theme === 'forest') {
      this.add.particles(0, 0, 'firefly', {
        lifespan: 5000, speedX: { min: -8, max: 8 }, speedY: { min: -8, max: 5 }, alpha: { start: 0.9, end: 0 },
        frequency: 380, blendMode: 'ADD', emitZone: zone,
      }).setDepth(DEPTH.airFx);
    } else if (theme === 'crypt') {
      this.add.particles(0, 0, 'px', {
        lifespan: 6000, speedX: { min: -3, max: 3 }, speedY: { min: 2, max: 7 }, alpha: { start: 0.35, end: 0 },
        scale: 0.5, tint: hex(P.gray3), frequency: 200, emitZone: zone,
      }).setDepth(DEPTH.above + 1);
    } else {
      this.add.particles(0, 0, 'ashfleck', {
        lifespan: 5000, speedX: { min: -10, max: 4 }, speedY: { min: 6, max: 14 }, alpha: { start: 0.7, end: 0 },
        frequency: 120, emitZone: zone,
      }).setDepth(DEPTH.above + 1);
      this.add.particles(0, 0, 'ember', {
        lifespan: 3500, speedX: { min: -6, max: 6 }, speedY: { min: -18, max: -6 }, alpha: { start: 1, end: 0 },
        frequency: 450, blendMode: 'ADD', emitZone: zone,
      }).setDepth(DEPTH.airFx);
    }
  }

  // ------------------------------------------------------------------ цикл
  update(time: number, delta: number): void {
    const dt = Math.min(delta, 50);
    if (this.shiftHeld >= 0) this.shiftHeld += dt;
    if (gamepad.state.pressed.has(BTN.B)) this.padBHeld = 0;
    else if (this.padBHeld >= 0 && gamepad.state.held.has(BTN.B)) this.padBHeld += dt;
    const data = this.data_;
    const derived = getDerived(data);
    const cam = this.cameras.main;
    this.ambientZone.setTo(cam.worldView.x - 20, cam.worldView.y - 20, cam.worldView.width + 40, cam.worldView.height + 40);

    this.tileTimer += dt;
    if (this.tileTimer > 380) {
      this.tileTimer = 0;
      animateTiles(this.built);
    }

    // Свет фонаря зависит от масла.
    if (Session.runtime.choseAsh && !this.endingStarted) this.extinguishLantern();
    const oilK = 0.45 + 0.55 * (data.player.oil / 100);
    // Фонарщики-отступники пьют свет: аура ближайшего и «гашение».
    const thieves = this.enemies.filter((e) => e.def.type === 'lamplighter' && !e.dead).map((e) => Phaser.Math.Distance.Between(e.cx, e.cy, this.player.x, this.player.feetY));
    if (!this.endingStarted) this.playerLight.radius = derived.lightRadius * oilK * playerLightMult(thieves, this.snuffLeft);
    this.lighting.update(time, cam);

    // Снаряжение можно сменить в инвентаре — параметры клинка и фонаря обновляются каждый кадр.
    this.player.blade = { speed: derived.blade.speed, stamina: derived.blade.stamina };
    this.player.parryWindow = derived.parryWindow;
    Session.runtime.stamina = this.player.stamina;
    Session.runtime.maxStamina = this.player.maxStamina;
    const choir = this.choir;
    if (choir?.activated && !choir.defeated) {
      const a = choir.alive;
      Session.runtime.boss = {
        name: 'Хор Летописцев', hp: choir.hp, max: choir.maxHp,
        posture: Math.max(...a.map((m) => m.posture.value)), postureMax: a[0].posture.max,
      };
    } else if (this.boss && !this.boss.dead && this.boss.activated) {
      Session.runtime.boss = {
        name: this.boss.def.name, hp: Math.max(0, this.boss.hp), max: this.boss.maxHp,
        posture: this.boss.posture.value, postureMax: this.boss.posture.max,
      };
    }

    // Забираем нажатия этого кадра; всё, что не использовано, не переходит в следующий кадр.
    const pressed = this.pressed;
    this.pressed = new Set();
    if (this.dialogOpen || this.transitioning) {
      this.player.setVelocity(0, 0);
      this.promptIcon.setVisible(false);
      Session.runtime.prompt = '';
      return;
    }

    data.stats.playTimeMs += dt;
    if (!this.dead) {
      const inAura = thieves.some((d) => d < DARKNESS.auraRadius);
      data.player.oil = Math.max(0, data.player.oil - derived.oilDrainPerSec * (inAura ? DARKNESS.oilDrainMult : 1) * (dt / 1000));
      if (this.snuffLeft > 0) this.snuffLeft = Math.max(0, this.snuffLeft - dt);
      if (data.player.oil < 15 && !this.oilWarned) {
        this.oilWarned = true;
        this.toast(tr('Масло на исходе — свет фонаря слабеет'), P.gold2);
      }
      if (data.player.oil > 30) this.oilWarned = false;
    }

    // Стоп-кадр при попадании: мир замирает на десятки миллисекунд — удар ощущается весомым.
    if (time < this.hitstopUntil) {
      this.drawGuardFx();
      return;
    }
    if (this.physics.world.isPaused && !this.dialogOpen) this.physics.world.resume();

    const b = Session.settings.bindings;
    const down = (c: string) => this.held.has(c);
    const pad = gamepad.state;
    const locked = time < this.inputLockUntil || this.dead;
    // Геймпад: B — касание кувырок, удержание бег; RB/Y — удары, RT — тяжёлый, LB/LT — защита, X — флакон.
    const padRoll = pad.released.has(BTN.B) && this.padBHeld >= 0 && this.padBHeld <= ROLL_TAP_MS;
    if (!pad.held.has(BTN.B)) this.padBHeld = -1;
    const kmx = (down(b.right) || down('ArrowRight') ? 1 : 0) - (down(b.left) || down('ArrowLeft') ? 1 : 0);
    const kmy = (down(b.down) || down('ArrowDown') ? 1 : 0) - (down(b.up) || down('ArrowUp') ? 1 : 0);
    const mx = locked ? 0 : kmx !== 0 || kmy !== 0 ? kmx : pad.lx;
    const my = locked ? 0 : kmx !== 0 || kmy !== 0 ? kmy : pad.ly;
    const attack = !locked && (down(b.attack) || pressed.has(b.attack) || this.queuedAttack || pad.held.has(BTN.RB));
    const heavy = !locked && (pressed.has(b.heavy) || this.heavyQueued || pad.pressed.has(BTN.RT) || pad.pressed.has(BTN.Y));
    const guard = !locked && (down(b.guard) || this.input.activePointer.rightButtonDown() || pad.held.has(BTN.LB) || pad.held.has(BTN.LT));
    const roll = !locked && (this.rollQueued || padRoll);
    const drink = !locked && (pressed.has(b.drink) || pad.pressed.has(BTN.X));
    const sprint = down(b.roll) || pad.held.has(BTN.B);
    const aim = this.queuedAttack || this.heavyQueued ? this.queuedAim : undefined;
    this.player.setStaminaMax(derived.maxStamina);
    this.player.updatePlayer(dt, { mx, my, sprint, attack, heavy, guard, roll, drink, aim }, derived);
    if (drink && this.player.pstate !== 'drink') this.drinkDenied();
    this.queuedAttack = false;
    this.heavyQueued = false;
    this.rollQueued = false;
    this.queuedAim = undefined;
    this.drawGuardFx();

    for (const e of this.enemies) e.updateAI(dt);
    this.updatePickups();
    this.updateInteraction(locked, pressed.has(b.interact));

    if (!locked) {
      if (pressed.has('Escape')) {
        openOverlay(this, 'Pause');
        return;
      }
      if (pressed.has(b.inventory) || pressed.has('Tab')) {
        openOverlay(this, 'Inventory');
        return;
      }
    }

    this.achTimer += dt;
    if (this.achTimer > 1000) {
      this.achTimer = 0;
      checkAchievements({ event: 'tick' });
    }
  }

  private updatePickups(): void {
    const px = this.player.x;
    const py = this.player.feetY;
    for (const obj of this.pickups.getChildren()) {
      const s = obj as Phaser.Physics.Arcade.Sprite;
      if (s.getData('kind') !== 'coin' || this.time.now < s.getData('readyAt')) continue;
      const v = magnetVelocity(px, py, s.x, s.y);
      if (v.vx !== 0 || v.vy !== 0) this.tweens.killTweensOf(s);
      (s.body as Phaser.Physics.Arcade.Body).setVelocity(v.vx, v.vy);
    }
  }

  private updateInteraction(locked: boolean, interactPressed: boolean): void {
    const px = this.player.x;
    const py = this.player.feetY;
    let best: Interactable | null = null;
    let bestLabel: string | null = null;
    let bestD = Infinity;
    for (const it of this.interactables) {
      const d = Phaser.Math.Distance.Between(px, py, it.x, it.y);
      if (d > it.range || d >= bestD) continue;
      const label = it.label();
      if (!label) continue;
      best = it;
      bestLabel = label;
      bestD = d;
    }
    if (best && !this.dead) {
      Session.runtime.prompt = bestLabel!;
      // Над предметом — колпачок «E»; при другой привязке или геймпаде — пустой (точная кнопка в подсказке HUD).
      const plainE = gamepad.lastDevice !== 'gamepad' && Session.settings.bindings.interact === 'KeyE';
      this.promptIcon.setTexture(plainE ? 'key-e' : 'key-blank');
      this.promptIcon.setVisible(true).setPosition(best.x, best.y - 16 + Math.sin(this.time.now / 200) * 1.5);
      if (!locked && interactPressed) best.act();
    } else {
      Session.runtime.prompt = '';
      this.promptIcon.setVisible(false);
    }
  }

  // ------------------------------------------------------------------ бой
  private playerStrike(info: StrikeInfo): void {
    const { angle, heavy, combo } = info;
    const data = this.data_;
    const d = getDerived(data);
    const px = this.player.x;
    const py = this.player.feetY - 4;
    const reach = heavy ? 13 : combo === 2 ? 12 : 11;
    const size = heavy ? 28 : combo === 2 ? 24 : 22;
    const cx = px + Math.cos(angle) * reach;
    const cy = py + Math.sin(angle) * reach;
    const slash = this.add.sprite(cx, cy, 'slash', 0).setRotation(angle).setDepth(DEPTH.entityBase + 1000);
    if (Math.cos(angle) < -0.1 !== (combo === 1)) slash.setFlipY(true);
    if (heavy) slash.setScale(1.5).setTint(0xffd9a0);
    else if (combo === 2) slash.setScale(1.2);
    slash.play('slash:swing');
    slash.once(Phaser.Animations.Events.ANIMATION_COMPLETE, () => slash.destroy());
    const hit = new Phaser.Geom.Rectangle(cx - size / 2, cy - size / 2, size, size);
    let landed = false;
    let stop = 0;
    for (const e of this.enemies.slice()) {
      if (e.dead) continue;
      const b = e.body as Phaser.Physics.Arcade.Body;
      const er = new Phaser.Geom.Rectangle(b.x - 2, b.y - 4, b.width + 4, b.height + 6);
      if (!Phaser.Geom.Intersects.RectangleToRectangle(hit, er)) continue;
      landed = true;
      const riposte = e.staggered;
      const crit = !riposte && Math.random() < d.critChance;
      const bl = d.blade;
      let dmg = strikeDamage(d.damage * (heavy ? bl.heavyDamage : bl.damage), { combo, heavy, crit, riposte, roll: randRange(0.9, 1.1) });
      let postureDmg = dmg * (heavy ? COMBAT.heavy.posture * bl.heavyPosture / bl.heavyDamage : COMBAT.light.posture[combo] * bl.posture / bl.damage);
      const shield = riposte ? 'open' : e.meetStrike(px, py, heavy);
      if (shield === 'block') {
        // Удар в щит: искры, звон, здоровье цело — часть урона уходит в стойку.
        e.absorbOnShield(postureDmg * COMBAT.shield.blockPosture);
        this.floatText(e.cx, e.cy - 10, tr('Щит'), P.gray3);
        this.burst(e.cx + Math.cos(angle + Math.PI) * 4, e.cy - 3, hex(P.fire3), 6);
        stop = Math.max(stop, COMBAT.hitstop.light);
        continue;
      }
      if (shield === 'break') {
        dmg = Math.max(1, Math.round(dmg * COMBAT.shield.breakDamage));
        this.floatText(e.cx, e.cy - 18, tr('Щит выбит!'), P.gold2);
        this.burst(e.cx, e.cy - 3, hex(P.fire2), 12);
      } else if (shield === 'back') {
        dmg = Math.round(dmg * COMBAT.shield.backDamage);
        postureDmg *= COMBAT.shield.backPosture;
      }
      const knock = heavy ? 190 : combo === 2 ? 160 : 120;
      const killed = e.takeHit(dmg, px, py, knock, postureDmg);
      if (riposte && !killed) e.endStagger();
      const color = riposte ? P.gold3 : crit ? P.gold2 : shield === 'back' ? P.fire3 : P.white;
      this.floatText(e.cx, e.cy - 10, riposte ? `${dmg}!!` : crit ? `${dmg}!` : `${dmg}`, color);
      this.burst(e.cx, e.cy - 2, e.def.type === 'slime' ? hex(P.slime2) : e.def.type === 'wisp' ? hex(P.wisp2) : hex(P.bone2), riposte ? 16 : 7);
      if (riposte) {
        audio.play('riposte');
        gamepad.rumble(160, 0.9, 0.5);
        this.burst(e.cx, e.cy - 4, hex(P.gold2), 14);
        this.shake(160, 0.006);
        stop = Math.max(stop, COMBAT.hitstop.riposte);
      } else {
        audio.play(crit || heavy ? 'crit' : 'hit');
        if (crit || heavy) this.shake(90, 0.003);
        stop = Math.max(stop, heavy ? COMBAT.hitstop.heavy : COMBAT.hitstop.light);
      }
      if (killed) this.killEnemy(e);
    }
    for (const w of this.fakeWalls.slice()) {
      const r = new Phaser.Geom.Rectangle(w.e.x * TILE, w.e.y * TILE, TILE, TILE);
      if (Phaser.Geom.Intersects.RectangleToRectangle(hit, r)) {
        this.revealWall(w);
        landed = true;
      }
    }
    for (const br of this.breakables.slice()) {
      const r = new Phaser.Geom.Rectangle(br.sprite.x - 6, br.sprite.y - 6, 12, 12);
      if (Phaser.Geom.Intersects.RectangleToRectangle(hit, r)) this.breakPot(br);
    }
    if (landed) {
      this.cameras.main.shake(40, 0.0015);
      this.hitstop(stop);
    }
  }

  /** Короткая остановка мира. */
  private hitstop(ms: number): void {
    if (ms <= 0 || this.dead) return;
    this.hitstopUntil = Math.max(this.hitstopUntil, this.time.now + ms);
    this.physics.world.pause();
  }

  /** Дуга света перед героем, пока поднята защита; вспышка в окне парирования. */
  private drawGuardFx(): void {
    const g = this.guardFx;
    g.clear();
    const gt = this.player.guardTime;
    if (gt === null || this.dead) return;
    const a = this.player.facingAngle;
    const x = this.player.x;
    const y = this.player.feetY - 5;
    const parry = gt <= this.player.parryWindow;
    g.lineStyle(parry ? 2 : 1, parry ? 0xfff4c2 : 0xd49a22, parry ? 0.95 : 0.6);
    g.beginPath();
    g.arc(x, y, 10, a - 0.9, a + 0.9);
    g.strokePath();
  }

  private drinkDenied(): void {
    if (this.player.pstate === 'drink') return;
    if (['attack', 'heavy', 'roll', 'hurt', 'stagger'].includes(this.player.pstate)) return;
    audio.play('denied');
    this.toast(this.data_.inventory.potions <= 0 ? tr('Нет зелий') : tr('Здоровье и так полное'), P.gray3);
  }

  private killEnemy(e: Enemy): void {
    const data = this.data_;
    audio.play('enemyDie');
    const puff = this.add.sprite(e.cx, e.cy - 2, 'puff', 0).setDepth(DEPTH.entityBase + e.cy + 1).play('puff:pop');
    puff.once(Phaser.Animations.Events.ANIMATION_COMPLETE, () => puff.destroy());
    this.burst(e.cx, e.cy, hex(P.fire3), 12);
    const isBoss = e.def.type === 'boss';
    if (!e.minion) {
      for (const v of splitCoins(randInt(e.def.coins[0], e.def.coins[1]))) this.spawnPickup('coin', e.cx, e.cy, v, undefined, true);
      if (Math.random() < e.def.dropPotion) this.spawnPickup('potion', e.cx, e.cy, 1, undefined, true);
      if (Math.random() < e.def.dropOil) this.spawnPickup('oil', e.cx, e.cy, 30, undefined, true);
      const lv = addXp(data, e.def.xp);
      this.floatText(e.cx, e.cy - 18, tr('+{n} опыта', { n: e.def.xp }), P.wisp3);
      if (lv > 0) this.onLevelUp();
    }
    addKill(data, e.def.type);
    this.questEvent({ type: 'kill', enemy: e.def.type });
    this.enemies = this.enemies.filter((x) => x !== e);
    if (isBoss) this.onBossDefeated(e);
    else if (e.def.type === 'broodmother') this.onMiniBossDefeated(e);
    else if (e instanceof Chronicler && e.choir.defeated) this.onChoirDefeated(e);
    e.destroy();
    checkAchievements({ event: 'tick' });
  }

  private onLevelUp(): void {
    audio.play('levelup');
    this.toast(tr('Новый уровень: {n}! Здоровье восстановлено', { n: this.data_.player.level }), P.gold2);
    this.burst(this.player.x, this.player.y, hex(P.gold2), 20);
  }

  private onBossDefeated(e: Enemy): void {
    const data = this.data_;
    currentLevel(data).bossDefeated = true;
    Session.runtime.boss = null;
    this.shake(900, 0.012);
    this.cameras.main.flash(400, 255, 200, 120);
    // Координаты фиксируем заранее: к моменту отложенных вспышек босс уже уничтожен.
    const bx = e.cx;
    const by = e.cy;
    for (let i = 0; i < 6; i++) {
      this.time.delayedCall(i * 140, () => this.burst(bx + randRange(-14, 14), by + randRange(-16, 6), hex(P.fire2), 14));
    }
    this.spawnPickup('shard', bx, by, 1, 'boss-shard', true);
    this.questEvent({ type: 'boss' });
    this.toast(tr('Пепельный Король повержен! Подберите осколок его сердца'), P.gold2);
    this.relightArena();
    this.time.delayedCall(3400, () => this.toast(tr('Король, угасая: «Свет — это цепь, Носитель. Погаси свой — и мир наконец уснёт»'), P.gray3));
    this.addThrone(e.home.x, e.home.y);
    audio.playMusic(this.def.music);
    for (const m of this.enemies.slice()) {
      if (m.minion) {
        m.dead = true;
        this.burst(m.cx, m.cy, hex(P.bone2), 8);
        m.destroy();
      }
    }
    this.enemies = this.enemies.filter((m) => !m.minion);
    checkAchievements({ event: 'boss' });
    saveGame(Session.storage, SAVE_SLOTS[0], data);
  }

  /** Мини-босс повержен: не возрождается, оставляет осколок сосуда. */
  private onMiniBossDefeated(e: Enemy): void {
    const data = this.data_;
    if (e.spawnId) markRemoved(data, e.spawnId);
    Session.runtime.boss = null;
    this.boss = null;
    this.shake(500, 0.008);
    this.cameras.main.flash(300, 200, 255, 160);
    const vesselId = `vessel-${e.spawnId ?? e.def.type}`;
    this.spawnPickup('vessel', e.cx, e.cy, 1, vesselId, true);
    for (const m of this.enemies.slice()) {
      if (m.minion) {
        m.dead = true;
        this.burst(m.cx, m.cy, hex(P.slime2), 8);
        m.destroy();
      }
    }
    this.enemies = this.enemies.filter((m) => !m.minion);
    this.toast(tr('{name} повержена! Из её чрева выпал осколок сосуда', { name: tr(e.def.name) }), P.gold2);
    audio.playMusic(this.def.music);
    saveGame(Session.storage, SAVE_SLOTS[0], data);
  }

  /** Последний голос Хора Летописцев умолк: награда — осколок сосуда, хор больше не появится. */
  private onChoirDefeated(e: Chronicler): void {
    const data = this.data_;
    if (e.choir.spawnId) markRemoved(data, e.choir.spawnId);
    Session.runtime.boss = null;
    this.choir = null;
    this.shake(500, 0.008);
    this.cameras.main.flash(300, 190, 170, 255);
    this.spawnPickup('vessel', e.cx, e.cy, 1, `vessel-${e.choir.spawnId ?? 'choir'}`, true);
    this.spawnPickup('gear', e.cx + 12, e.cy, GEAR_CHOIR, `gear-${e.choir.spawnId ?? 'choir'}`, true);
    this.toast(tr('Хор Летописцев умолк. Среди праха — осколок сосуда и фонарь хора'), P.gold2);
    audio.playMusic(this.def.music);
    saveGame(Session.storage, SAVE_SLOTS[0], data);
  }

  /** Игрок получает урон. */
  private damagePlayer(
    amount: number, fromX: number, fromY: number,
    opts: { parryable?: boolean; blockable?: boolean; source?: Enemy; projectile?: Phaser.Physics.Arcade.Sprite } = {},
  ): boolean {
    if (this.dead || this.dialogOpen || this.transitioning) return false;
    if (this.player.untouchable) return false;
    const data = this.data_;
    let scaled = Math.max(1, Math.round(amount * DIFFICULTY[Session.settings.difficulty].damageTaken * randRange(0.9, 1.1)));
    const guard = resolveGuard({
      damage: scaled,
      stamina: this.player.stamina,
      facingAngle: this.player.facingAngle,
      attackAngle: Math.atan2(fromY - this.player.feetY, fromX - this.player.x),
      guardTime: this.player.guardTime,
      parryWindow: this.player.parryWindow,
      parryable: opts.parryable !== false,
      blockable: opts.blockable !== false,
    });
    if (guard.kind === 'parry') {
      this.onParry(fromX, fromY, opts);
      return true;
    }
    if (guard.kind === 'block') {
      this.player.blocked(fromX, fromY, guard.staminaCost);
      audio.play('block');
      this.burst((this.player.x + fromX) / 2, (this.player.feetY + fromY) / 2 - 4, hex(P.gold2), 5);
      this.hitstop(35);
      if (guard.damage <= 0) return true;
      data.player.hp = Math.max(0, data.player.hp - guard.damage);
      currentLevel(data).damageTaken += guard.damage;
      this.floatText(this.player.x, this.player.y - 12, `-${guard.damage}`, P.gray3);
      if (data.player.hp <= 0) this.onPlayerDeath();
      return true;
    }
    if (guard.kind === 'break') {
      this.player.guardBroken(fromX, fromY);
      audio.play('guardBreak');
      this.toast(tr('Защита пробита!'), P.red3);
      scaled = guard.damage;
      data.player.hp = Math.max(0, data.player.hp - scaled);
      currentLevel(data).damageTaken += scaled;
      this.shake(160, 0.006);
      this.floatText(this.player.x, this.player.y - 12, `-${scaled}`, P.red2);
      if (data.player.hp <= 0) this.onPlayerDeath();
      return true;
    }
    if (!this.player.hurt(fromX, fromY)) return false;
    gamepad.rumble(140, 0.7, 0.4);
    const dmg = scaled;
    data.player.hp = Math.max(0, data.player.hp - dmg);
    currentLevel(data).damageTaken += dmg;
    audio.play('hurt');
    this.shake(140, 0.005);
    this.floatText(this.player.x, this.player.y - 12, `-${dmg}`, P.red2);
    this.burst(this.player.x, this.player.y, hex(P.red2), 6);
    if (data.player.hp <= 0) this.onPlayerDeath();
    return true;
  }

  private onPlayerDeath(): void {
    this.dead = true;
    this.player.die();
    Session.profile.deaths++;
    persistProfile();
    // Монеты остаются отголоском на месте гибели; прежний отголосок пропадает. Прогресс сохраняется сразу,
    // чтобы выход из игры не отменял смерть.
    const data = this.data_;
    const coins = data.inventory.coins;
    const lost = dieAndDropEcho(data, this.player.x, this.player.feetY);
    saveGame(Session.storage, SAVE_SLOTS[0], data);
    data.player.hp = 0; // для экрана поражения; при возрождении — полное здоровье
    Session.runtime.pendingToast = lost > 0
      ? { msg: tr('Прежний отголосок развеялся: {n} монет потеряно', { n: lost }), color: P.red3 }
      : coins > 0 ? { msg: tr('Ваши {n} монет остались на месте гибели', { n: coins }), color: P.wisp3 } : null;
    audio.stopMusic();
    this.cameras.main.flash(300, 120, 0, 0);
    this.time.delayedCall(1300, () => openOverlay(this, 'GameOver'));
  }

  /** Идеальное парирование: удар отбит, враг теряет стойку, снаряд летит обратно. */
  private onParry(fromX: number, fromY: number, opts: { source?: Enemy; projectile?: Phaser.Physics.Arcade.Sprite }): void {
    this.player.parried();
    audio.play('parry');
    const x = (this.player.x + fromX) / 2;
    const y = (this.player.feetY + fromY) / 2 - 4;
    this.burst(x, y, hex(P.gold3), 16);
    const ring = this.add.graphics().setDepth(DEPTH.airFx);
    const o = { r: 3, a: 1 };
    this.tweens.add({
      targets: o, r: 18, a: 0, duration: 260, ease: 'Quad.easeOut',
      onUpdate: () => ring.clear().lineStyle(2, 0xfff4c2, o.a).strokeCircle(x, y, o.r),
      onComplete: () => ring.destroy(),
    });
    this.hitstop(COMBAT.hitstop.parry);
    this.shake(80, 0.003);
    gamepad.rumble(90, 0.3, 0.8);
    opts.source?.onParried();
    const p = opts.projectile;
    if (p?.active) {
      // Отражённый снаряд летит туда, откуда пришёл, и ранит врагов.
      const body = p.body as Phaser.Physics.Arcade.Body;
      body.velocity.scale(-1.35);
      p.setData('friendly', true);
      p.setData('damage', Math.round((p.getData('damage') as number) * 1.5 + getDerived(this.data_).damage));
      p.setTint(0xfff4c2);
    }
    Session.profile.parries++;
    checkAchievements({ event: 'tick' });
  }

  // EnemyWorld ------------------------------------------------------
  enemyMelee(enemy: Enemy, rect: Phaser.Geom.Rectangle, damage: number): void {
    const b = this.player.body as Phaser.Physics.Arcade.Body;
    const pr = new Phaser.Geom.Rectangle(b.x, b.y - 6, b.width, b.height + 6);
    if (Phaser.Geom.Intersects.RectangleToRectangle(rect, pr)) this.damagePlayer(damage, enemy.cx, enemy.cy, { source: enemy });
  }

  enemyContact(enemy: Enemy, damage: number, opts: { parryable?: boolean; blockable?: boolean } = {}): boolean {
    const eb = enemy.body as Phaser.Physics.Arcade.Body;
    const pb = this.player.body as Phaser.Physics.Arcade.Body;
    const er = new Phaser.Geom.Rectangle(eb.x - 2, eb.y - 4, eb.width + 4, eb.height + 6);
    const pr = new Phaser.Geom.Rectangle(pb.x, pb.y - 6, pb.width, pb.height + 6);
    const near = enemy.def.type === 'boss' && enemy.aiState === 'slam';
    if (near || Phaser.Geom.Intersects.RectangleToRectangle(er, pr)) return this.damagePlayer(damage, enemy.cx, enemy.cy, { ...opts, source: enemy });
    return false;
  }

  spawnProjectile(x: number, y: number, angle: number, speed: number, damage: number, kind: 'orb' | 'fireball'): void {
    const s = this.projectiles.create(x, y, kind, 0) as Phaser.Physics.Arcade.Sprite;
    s.play(kind === 'orb' ? 'orb:fly' : 'fireball:fly');
    const b = s.body as Phaser.Physics.Arcade.Body;
    b.setCircle(3, kind === 'orb' ? 1 : 2, kind === 'orb' ? 1 : 2);
    b.setVelocity(Math.cos(angle) * speed, Math.sin(angle) * speed);
    s.setDepth(DEPTH.entityBase + 1000);
    s.setData('damage', damage);
    const l = this.lighting.add({ radius: 18, follow: s, color: kind === 'orb' ? hex(P.wisp2) : hex(P.fire2), intensity: 0.4, flicker: 0.1 });
    s.once(Phaser.GameObjects.Events.DESTROY, () => this.lighting.remove(l));
    this.time.delayedCall(4000, () => {
      if (s.active) s.destroy();
    });
  }

  private destroyProjectile(p: Phaser.Physics.Arcade.Sprite): void {
    if (!p.active) return;
    this.burst(p.x, p.y, p.texture.key === 'orb' ? hex(P.wisp2) : hex(P.fire2), 5);
    p.destroy();
  }

  private onProjectileHit(p: Phaser.Physics.Arcade.Sprite): void {
    if (!p.active || p.getData('friendly')) return;
    if (this.player.untouchable) return; // снаряд пролетает сквозь кувырок
    this.damagePlayer(p.getData('damage') as number, p.x, p.y, { projectile: p });
    if (!p.getData('friendly')) this.destroyProjectile(p);
  }

  /** Отражённый парированием снаряд попадает во врага. */
  private onReflectedHit(e: Enemy, p: Phaser.Physics.Arcade.Sprite): void {
    if (!p.active || !p.getData('friendly') || e.dead) return;
    const dmg = p.getData('damage') as number;
    const killed = e.takeHit(dmg, p.x, p.y, 120, dmg * 1.2);
    this.floatText(e.cx, e.cy - 10, `${dmg}`, P.gold2);
    audio.play('crit');
    this.destroyProjectile(p);
    if (killed) this.killEnemy(e);
  }

  spawnMinion(type: EnemyType, x: number, y: number): void {
    const tx = Math.floor(x / TILE);
    const ty = Math.floor(y / TILE);
    let sx = x;
    let sy = y;
    if (this.grid.solid[ty * this.grid.w + tx]) {
      sx = this.boss ? this.boss.cx : x;
      sy = this.boss ? this.boss.cy + 14 : y;
    }
    const e = new Enemy(this, this, type, sx, sy, this.enemyMult(type));
    e.minion = true;
    this.registerEnemy(e);
    const puff = this.add.sprite(sx, sy, 'puff', 0).setDepth(DEPTH.airFx).play('puff:pop');
    puff.once(Phaser.Animations.Events.ANIMATION_COMPLETE, () => puff.destroy());
  }

  minionCount(): number {
    return this.enemies.filter((e) => e.minion && !e.dead).length;
  }

  shake(duration: number, intensity: number): void {
    if (Session.settings.screenShake) this.cameras.main.shake(duration, intensity);
  }

  telegraph(x: number, y: number, radius: number, duration: number): void {
    const g = this.add.graphics().setDepth(DEPTH.solid + 1);
    const start = this.time.now;
    const ev = this.time.addEvent({
      delay: 16, loop: true,
      callback: () => {
        const t = Math.min(1, (this.time.now - start) / duration);
        g.clear();
        g.fillStyle(0xd1394c, 0.15 + 0.25 * t).fillCircle(x, y, radius * t);
        g.lineStyle(1, 0xf27a7a, 0.8).strokeCircle(x, y, radius);
        if (t >= 1) {
          ev.remove();
          g.destroy();
        }
      },
    });
  }

  shockwave(x: number, y: number, radius: number): void {
    const g = this.add.graphics().setDepth(DEPTH.airFx);
    const obj = { r: 4, a: 1 };
    this.tweens.add({
      targets: obj, r: radius, a: 0, duration: 350, ease: 'Quad.easeOut',
      onUpdate: () => {
        g.clear();
        g.lineStyle(2, 0xffc861, obj.a).strokeCircle(x, y, obj.r);
      },
      onComplete: () => g.destroy(),
    });
    this.burst(x, y, hex(P.fire2), 18);
  }

  onBossActivate(enemy: Enemy): void {
    audio.playMusic('boss');
    const msg = enemy.def.type === 'boss' ? tr('Пепельный Король пробудился!')
      : enemy.def.type === 'chronicler' ? tr('Хор Летописцев запевает во тьме!')
      : tr('{name} выползает из тьмы!', { name: tr(enemy.def.name) });
    this.toast(msg, P.red3);
  }

  snuffLight(ms: number): void {
    if (this.dead) return;
    const first = this.snuffLeft <= 0;
    this.snuffLeft = Math.max(this.snuffLeft, ms);
    if (!first) return;
    audio.play('echoLost');
    this.shake(160, 0.003);
    this.floatText(this.player.x, this.player.y - 14, tr('Свет гаснет!'), P.wisp3);
  }

  onBossPhase(enemy: Enemy): void {
    if (enemy instanceof Boss && enemy.phase === 3) {
      this.darkenArena(enemy);
      return;
    }
    this.toast(enemy.def.type === 'boss' ? tr('Король в ярости! Он призывает мёртвых') : tr('{name} в ярости!', { name: tr(enemy.def.name) }), P.red3);
    this.cameras.main.flash(250, 255, 90, 40);
  }

  /** Третья фаза Короля: жаровни арены гаснут одна за другой, тьма гуще, остаётся свет фонаря героя. */
  private darkenArena(boss: Enemy): void {
    this.toast(tr('Король гасит пламя! Остался лишь свет вашего фонаря'), P.red3);
    this.cameras.main.flash(300, 40, 10, 10);
    audio.playMusic('bossFinal');
    this.arenaDark = true;
    const near = this.braziers.filter((b) => Phaser.Math.Distance.Between(b.sprite.x, b.sprite.y, boss.cx, boss.cy) < 220);
    near.forEach((b, i) => {
      this.time.delayedCall(i * 120, () => {
        // Короля могли добить раньше, чем погасла последняя жаровня, — тогда пламя уже вернулось.
        if (!b.sprite.active || !this.arenaDark) return;
        b.light.enabled = false;
        b.sprite.stop().setFrame(0).setTint(0x3a3438);
        this.burst(b.sprite.x, b.sprite.y - 4, hex(P.gray2), 6);
        audio.play('echoLost');
      });
    });
    this.tweens.add({ targets: this.lighting, darkness: Math.min(0.97, this.baseDarkness + 0.14), duration: 900 });
  }

  /** Победа над Королём: пламя возвращается. */
  private relightArena(): void {
    this.arenaDark = false;
    for (const b of this.braziers) {
      if (!b.sprite.active || b.light.enabled) continue;
      b.light.enabled = true;
      b.sprite.clearTint().play({ key: 'brazier:burn', startFrame: randInt(0, 3) });
    }
    this.tweens.add({ targets: this.lighting, darkness: this.baseDarkness, duration: 1200 });
  }

  // ------------------------------------------------------------------ взаимодействия
  private talkToNpc(): void {
    const npc = this.def.npc;
    const data = this.data_;
    const q = npc.questId ? data.quests[npc.questId] : undefined;
    let lines = npc.lines;
    let onClose: (() => void) | undefined;
    if (npc.questId && !q) {
      onClose = () => {
        if (startQuest(data, npc.questId!)) {
          audio.play('quest');
          this.toast(tr('Новое задание: {q}', { q: tr(questById(npc.questId!)?.title ?? '') }), P.gold2);
          bus.emit('quests:changed');
        }
      };
    } else if (q && !q.done) lines = npc.repeatLines;
    else if (q?.done) lines = npc.doneLines ?? npc.repeatLines;
    this.dialogOpen = true;
    this.physics.world.pause();
    this.player.setVelocity(0, 0);
    bus.emit('dialog:open', { name: npc.name, lines, onClose });
  }

  private openChest(e: ParsedEntity, s: Phaser.GameObjects.Sprite): void {
    const data = this.data_;
    if (isRemoved(data, e.id)) return;
    markRemoved(data, e.id);
    s.setFrame(1);
    audio.play('chest');
    data.stats.chestsOpened++;
    const x = s.x;
    const y = s.y + 10;
    // Раньше кучка в 10 монет создавалась всегда, и при выпадении 8–9 монет игрок получал 10 (BUG-013).
    for (const v of splitCoins(randInt(8, 18))) this.spawnPickup('coin', x, y, v, undefined, true);
    if (Math.random() < 0.55) this.spawnPickup('potion', x, y, 1, undefined, true);
    if (Math.random() < 0.4) this.spawnPickup('oil', x, y, 40, undefined, true);
    this.burst(x, s.y, hex(P.gold2), 12);
    checkAchievements({ event: 'tick' });
  }

  private openDoor(e: ParsedEntity, s: Phaser.GameObjects.Image, zone: Phaser.GameObjects.Zone, it: Interactable): void {
    const data = this.data_;
    if (data.inventory.keys <= 0) {
      audio.play('denied');
      this.toast(tr('Заперто. Нужен ключ'), P.red3);
      return;
    }
    data.inventory.keys--;
    markRemoved(data, e.id);
    audio.play('door');
    zone.destroy();
    setSolid(this.grid, e.x, e.y, false);
    this.interactables = this.interactables.filter((i) => i !== it);
    this.tweens.add({ targets: s, alpha: 0, y: s.y - 4, duration: 400, onComplete: () => s.destroy() });
    this.toast(tr('Дверь отперта'), P.cloak3);
  }

  /** Рычаг шортката: поднимает все решётки уровня навсегда. */
  private pullLever(e: ParsedEntity, s: Phaser.GameObjects.Image): void {
    const data = this.data_;
    if (isRemoved(data, e.id)) return;
    markRemoved(data, e.id);
    s.setFrame(1);
    audio.play('door');
    this.shake(200, 0.003);
    for (const gt of this.gates) {
      markRemoved(data, gt.e.id);
      gt.zone.destroy();
      setSolid(this.grid, gt.e.x, gt.e.y, false);
      this.tweens.add({ targets: gt.sprite, y: gt.sprite.y - 14, alpha: 0, duration: 900, ease: 'Quad.easeIn', onComplete: () => gt.sprite.destroy() });
    }
    this.gates = [];
    this.toast(tr('Где-то поднялась решётка — путь срезан'), P.cloak3);
    saveGame(Session.storage, SAVE_SLOTS[0], data);
  }

  /** Удар по стене-иллюзии: она рассыпается и открывает тайник. */
  private revealWall(w: { e: ParsedEntity; zone: Phaser.GameObjects.Zone }): void {
    const data = this.data_;
    markRemoved(data, w.e.id);
    this.fakeWalls = this.fakeWalls.filter((f) => f !== w);
    w.zone.destroy();
    setSolid(this.grid, w.e.x, w.e.y, false);
    this.built.solid.removeTileAt(w.e.x, w.e.y);
    if (this.def.theme === 'forest' && w.e.y > 0) this.built.above.removeTileAt(w.e.x, w.e.y - 1);
    const x = w.e.x * TILE + 8;
    const y = w.e.y * TILE + 8;
    audio.play('break');
    this.burst(x, y, hex(P.stone3), 18);
    this.shake(120, 0.003);
    this.toast(tr('Стена оказалась иллюзией!'), P.wisp3);
  }

  private breakPot(br: Breakable): void {
    markRemoved(this.data_, br.id);
    audio.play('break');
    this.burst(br.sprite.x, br.sprite.y, hex(P.dirt3), 10);
    br.sprite.destroy();
    br.zone.destroy();
    setSolid(this.grid, br.tx, br.ty, false);
    this.breakables = this.breakables.filter((b) => b !== br);
    const r = Math.random();
    if (r < 0.55) this.spawnPickup('coin', br.sprite.x, br.sprite.y, 1, undefined, true);
    if (r < 0.25) this.spawnPickup('coin', br.sprite.x, br.sprite.y, 1, undefined, true);
    else if (r > 0.9) this.spawnPickup('oil', br.sprite.x, br.sprite.y, 25, undefined, true);
  }

  private beaconLabel(): string {
    const data = this.data_;
    if (currentLevel(data).beaconLit) return data.levelIndex >= LEVEL_COUNT - 1 ? tr('Последний маяк горит — посмотреть финал') : tr('Войти в портал');
    return tr('Зажечь маяк ({n}/{m})', { n: data.inventory.shards, m: this.def.shardsRequired });
  }

  private useBeacon(): void {
    const data = this.data_;
    const lp = currentLevel(data);
    const last = data.levelIndex >= LEVEL_COUNT - 1;
    if (lp.beaconLit) {
      // На последнем уровне повторно показываем финал (например, после «Продолжить» с автосохранения).
      if (last) this.onVictory(false);
      else this.goToNextLevel();
      return;
    }
    const need = this.def.shardsRequired - data.inventory.shards;
    if (need > 0) {
      audio.play('denied');
      this.toast(tr('Маяк холоден. Нужно ещё осколков: {n}', { n: need }), P.red3);
      return;
    }
    lp.beaconLit = true;
    audio.play('beacon');
    this.shake(500, 0.006);
    this.cameras.main.flash(500, 255, 210, 140);
    this.igniteBeaconVisuals(true);
    this.questEvent({ type: 'beacon' });
    checkAchievements({ event: 'tick' });
    if (last) {
      this.toast(tr('Последний маяк зажжён! Тьма отступает...'), P.gold2);
      this.transitioning = true;
      this.time.delayedCall(2600, () => this.onVictory(true));
    } else {
      this.toast(tr('Маяк зажжён! Портал открыт — войдите в него'), P.gold2);
      saveGame(Session.storage, SAVE_SLOTS[0], data);
    }
  }

  private igniteBeaconVisuals(animate: boolean): void {
    if (!this.beaconSprite) return;
    const s = this.beaconSprite;
    s.play('beacon:burn');
    if (this.beaconLight) {
      this.beaconLight.intensity = 0.4;
      this.beaconLight.glow?.setAlpha(0.4);
      if (animate) this.tweens.add({ targets: this.beaconLight, radius: 120, duration: 1200, ease: 'Quad.easeOut' });
      else this.beaconLight.radius = 120;
    }
    this.add.particles(s.x, s.y - 6, 'ember', {
      lifespan: 1400, speed: { min: 8, max: 30 }, angle: { min: 200, max: 340 }, alpha: { start: 1, end: 0 },
      scale: { start: 1.5, end: 0.5 }, frequency: 60, blendMode: 'ADD',
    }).setDepth(DEPTH.airFx);
  }

  private goToNextLevel(): void {
    if (this.transitioning) return;
    const data = this.data_;
    this.transitioning = true;
    audio.play('portal');
    checkAchievements({ event: 'level_complete', levelDamageTaken: currentLevel(data).damageTaken });
    this.cameras.main.fadeOut(700, 255, 220, 160);
    this.cameras.main.once(Phaser.Cameras.Scene2D.Events.FADE_OUT_COMPLETE, () => {
      advanceLevel(data);
      this.scene.restart();
    });
  }

  /** Пустой трон после победы над Королём: выбор концовки «Пепельный Покой». */
  private addThrone(x: number, y: number): void {
    this.interactables.push({
      x, y, range: 26,
      label: () => {
        const lp = currentLevel(this.data_);
        if (lp.beaconLit) return null; // свет уже выбран
        return isRemoved(this.data_, ASH_ENDING_ID) ? tr('Пустой трон — вспомнить Пепельный Покой') : tr('Пустой трон');
      },
      act: () => {
        if (isRemoved(this.data_, ASH_ENDING_ID)) this.onVictory(false, 'ash');
        else openOverlay(this, 'Throne');
      },
    });
  }

  /** Концовка «Пепельный Покой»: герой гасит свой фонарь, мир погружается во тьму. */
  private extinguishLantern(): void {
    const data = this.data_;
    this.endingStarted = true;
    Session.runtime.choseAsh = false;
    this.transitioning = true;
    this.player.setVelocity(0, 0);
    data.player.oil = 0;
    audio.play('echoLost');
    audio.playMusic(null);
    this.toast(tr('Вы гасите свой фонарь...'), P.gray3);
    this.tweens.add({ targets: this.playerLight, radius: 0, duration: 2400, ease: 'Quad.easeIn' });
    this.tweens.add({ targets: this.lighting, darkness: 1, duration: 2600 });
    this.time.delayedCall(3000, () => {
      markRemoved(data, ASH_ENDING_ID);
      this.onVictory(true, 'ash');
    });
  }

  /** firstTime=false — повторный просмотр финала: статистика побед не увеличивается. */
  private onVictory(firstTime = true, ending: 'light' | 'ash' = 'light'): void {
    const data = this.data_;
    Session.runtime.ending = ending;
    const music = ending === 'ash' ? 'menu' : 'victory';
    if (!firstTime) {
      audio.playMusic(music);
      openOverlay(this, 'Victory');
      return;
    }
    checkAchievements({ event: 'level_complete', levelDamageTaken: currentLevel(data).damageTaken });
    checkAchievements({ event: 'victory', ending });
    Session.profile.wins++;
    const t = data.stats.playTimeMs;
    if (Session.profile.bestTimeMs === null || t < Session.profile.bestTimeMs) Session.profile.bestTimeMs = t;
    persistProfile();
    saveGame(Session.storage, SAVE_SLOTS[0], data);
    audio.playMusic(music);
    openOverlay(this, 'Victory');
  }

  private drinkPotion(): void {
    const healed = usePotion(this.data_);
    if (healed > 0) {
      audio.play('flask');
      this.floatText(this.player.x, this.player.y - 12, `+${healed}`, P.slime3);
      this.burst(this.player.x, this.player.y, hex(P.slime3), 10);
    } else {
      audio.play('denied');
      this.toast(this.data_.inventory.potions <= 0 ? tr('Нет зелий') : tr('Здоровье и так полное'), P.gray3);
    }
  }

  private tryCollect(s: Phaser.Physics.Arcade.Sprite): void {
    if (!s.active || this.time.now < (s.getData('readyAt') as number) || this.dead) return;
    const data = this.data_;
    const kind = s.getData('kind') as PickupKind;
    const value = s.getData('value') as number;
    const id = s.getData('id') as string | undefined;
    switch (kind) {
      case 'coin':
        addCoins(data, value);
        audio.play('coin');
        this.floatText(s.x, s.y - 6, `+${value}`, P.gold2);
        break;
      case 'potion':
        if (!addPotion(data)) {
          if (this.time.now > this.bagFullToastAt) {
            this.bagFullToastAt = this.time.now + 3000;
            this.toast(tr('Сумка полна: больше 9 зелий не унести'), P.gray3);
          }
          return;
        }
        audio.play('pickup');
        this.toast(tr('Зелье здоровья ({key} — выпить)', { key: keyLabel(Session.settings.bindings.drink) }), P.red3);
        break;
      case 'oil':
        addOil(data, value);
        audio.play('pickup');
        this.toast(tr('Масло для фонаря +{n}', { n: value }), P.gold2);
        break;
      case 'key':
        data.inventory.keys++;
        audio.play('pickup');
        this.toast(tr('Получен ключ'), P.gold2);
        break;
      case 'vessel':
        addFlaskMax(data);
        audio.play('levelup');
        this.toast(tr('Осколок сосуда: Флакон Угля вмещает {n} глотков', { n: data.player.flaskMax }), P.gold2);
        this.burst(s.x, s.y, hex(P.gold2), 16);
        break;
      case 'echo': {
        const n = recoverEcho(data);
        Session.profile.echoes++;
        audio.play('echo');
        this.toast(tr('Вы вернули свой пепел: +{n} монет', { n }), P.wisp3);
        this.burst(s.x, s.y, hex(P.wisp2), 18);
        saveGame(Session.storage, SAVE_SLOTS[0], data);
        break;
      }
      case 'gear': {
        const g = GEAR_PICKUPS[value];
        addGear(data, g.kind, g.id);
        const def = g.kind === 'blade' ? BLADES[g.id as BladeId] : LANTERNS[g.id as LanternId];
        audio.play('levelup');
        this.toast(tr('{name}: {desc} ({key} — снаряжение)', { name: tr(def.name), desc: tr(def.desc), key: keyLabel(Session.settings.bindings.inventory) }), P.gold2);
        this.burst(s.x, s.y, hex(P.steel2), 14);
        saveGame(Session.storage, SAVE_SLOTS[0], data);
        break;
      }
      case 'shard':
        data.inventory.shards++;
        audio.play('quest');
        this.toast(tr('Осколок угля ({n}/{m})', { n: data.inventory.shards, m: this.def.shardsRequired }), P.fire3);
        this.burst(s.x, s.y, hex(P.fire3), 14);
        this.questEvent({ type: 'shard', total: data.inventory.shards });
        break;
    }
    if (id && kind !== 'echo') markRemoved(data, id);
    s.destroy();
  }

  private questEvent(ev: QuestEvent): void {
    const res = applyQuestEvent(this.data_, ev);
    for (const q of res.completed) {
      audio.play('quest');
      const parts = q.reward ? [q.reward.coins ? tr('{n} монет', { n: q.reward.coins }) : '', q.reward.potions ? tr('зелья ×{n}', { n: q.reward.potions }) : '', q.reward.xp ? tr('{n} опыта', { n: q.reward.xp }) : ''].filter(Boolean) : [];
      const reward = parts.length ? tr(' Награда: {list}', { list: parts.join(', ') }) : '';
      this.toast(tr('Задание выполнено: {q}.', { q: tr(q.title) }) + reward, P.slime3);
    }
    if (res.levelsGained > 0) this.onLevelUp();
    bus.emit('quests:changed');
  }

  // ------------------------------------------------------------------ для тестового API
  debugEnemies(): { type: string; x: number; y: number; hp: number; state: string }[] {
    return this.enemies.map((e) => ({ type: e.def.type, x: Math.round(e.cx), y: Math.round(e.cy), hp: e.hp, state: e.aiState }));
  }

  /** Наносит урон ближайшему врагу так же, как удар игрока (с лутом и опытом). */
  debugDamageNearest(amount: number): string | null {
    let best: Enemy | null = null;
    let bd = Infinity;
    for (const e of this.enemies) {
      const d = Phaser.Math.Distance.Between(e.cx, e.cy, this.player.x, this.player.y);
      if (!e.dead && d < bd) {
        bd = d;
        best = e;
      }
    }
    if (!best) return null;
    if (best.takeHit(amount, this.player.x, this.player.y)) this.killEnemy(best);
    return best.def.type;
  }

  // ------------------------------------------------------------------ эффекты
  private burst(x: number, y: number, color: number, n: number): void {
    this.sparks.setParticleTint(color);
    this.sparks.explode(n, x, y);
  }

  private floatText(x: number, y: number, str: string, color: string): void {
    const t = this.add.text(x, y, str, {
      fontFamily: FONT, fontSize: '8px', color, stroke: '#0b0910', strokeThickness: 2, resolution: WORLD_ZOOM,
    }).setOrigin(0.5).setDepth(DEPTH.text);
    this.tweens.add({ targets: t, y: y - 12, alpha: 0, duration: 800, ease: 'Quad.easeOut', onComplete: () => t.destroy() });
  }

  private toast(msg: string, color: string): void {
    bus.emit('toast', { msg, color });
  }
}
