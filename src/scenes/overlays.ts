/** Экраны поверх игры и меню. Каждый открывается через openOverlay и возвращается в вызвавшую сцену. */
import Phaser from 'phaser';
import { LANGS, setLang, tr } from '../i18n';
import { GAME_HEIGHT, GAME_WIDTH, SAVE_SLOTS } from '../config';
import { ACHIEVEMENTS } from '../data/achievements';
import { BLADES, LANTERNS } from '../data/gear';
import { ACTIONS, canBind, DEFAULT_BINDINGS, keyLabel, rebind, type Action } from '../systems/Bindings';
import { LEVELS } from '../data/levels';
import { UPGRADES, UPGRADE_MAX } from '../data/upgrades';
import { ICON } from '../graphics/objects';
import { isFullscreen, setFullscreen } from '../platform/desktop';
import { audio } from '../systems/Audio';
import { gamepad, setRumble } from '../systems/Gamepad';
import { buyUpgrade, createNewGame, currentLevel, cycleGear, getDerived, totalKills, upgradeCost, usePotion, xpToNext } from '../systems/GameState';
import { levelQuests } from '../systems/Quests';
import { deleteSave, formatTime, listSlots, loadGame, saveGame } from '../systems/SaveSystem';
import { DIFFICULTY, type Difficulty } from '../systems/Settings';
import { checkAchievements, goToMenu, launchGame, persistSettings, Session } from '../systems/Session';
import { closeOverlay, COLORS, dim, icon, MenuList, onSceneEvent, onSceneKeyDown, openOverlay, panel, text, UIButton } from '../ui/widgets';

type OverlayData = { from?: string; [k: string]: unknown };

abstract class Overlay extends Phaser.Scene {
  protected from?: string;
  protected list: MenuList | null = null;
  /** true после первой отрисовки — повторные перестройки не включают задержку ввода. */
  protected built = false;
  private resumeHooked = false;

  init(d: OverlayData): void {
    this.from = d.from;
    this.built = false;
  }

  protected frame(w: number, h: number, title: string): { cx: number; cy: number; top: number; left: number } {
    dim(this, 0.65);
    const cx = GAME_WIDTH / 2;
    const cy = GAME_HEIGHT / 2;
    panel(this, cx, cy, w, h, 'panel');
    text(this, cx, cy - h / 2 + 34, title, 30, COLORS.gold).setOrigin(0.5);
    // frame() вызывается и при перестройке экрана — подписываемся один раз за запуск сцены.
    if (!this.resumeHooked) {
      this.resumeHooked = true;
      onSceneEvent(this, Phaser.Scenes.Events.RESUME, () => {
        this.input.keyboard?.resetKeys();
        this.onResumed();
      });
      this.events.once(Phaser.Scenes.Events.SHUTDOWN, () => {
        this.resumeHooked = false;
      });
    }
    return { cx, cy, top: cy - h / 2, left: cx - w / 2 };
  }

  protected onResumed(): void {}

  protected close(): void {
    closeOverlay(this, this.from);
  }
}

// ------------------------------------------------------------------ Пауза
export class PauseScene extends Overlay {
  constructor() {
    super('Pause');
  }

  create(): void {
    const { cx, top } = this.frame(380, 420, tr('ПАУЗА'));
    const entries: [string, () => void][] = [
      [tr('Продолжить'), () => this.close()],
      [tr('Сохранить'), () => openOverlay(this, 'SaveLoad', { mode: 'save' })],
      [tr('Загрузить'), () => openOverlay(this, 'SaveLoad', { mode: 'load' })],
      [tr('Настройки'), () => openOverlay(this, 'Settings')],
      [tr('Как играть'), () => openOverlay(this, 'Help')],
      [tr('Главное меню'), () => goToMenu(this)],
    ];
    const btns = entries.map(([l, fn], i) => new UIButton(this, cx, top + 96 + i * 52, 280, 42, l, fn));
    this.list = new MenuList(this, btns.map((btn) => ({ btn })), { onCancel: () => this.close() });
    const d = Session.data;
    if (d) text(this, cx, top + 400, `${tr(LEVELS[d.levelIndex].name)} · ${formatTime(d.stats.playTimeMs)}`, 14, COLORS.dim).setOrigin(0.5);
  }
}

// ------------------------------------------------------------------ Настройки
export class SettingsScene extends Overlay {
  /** Язык сменили, пока экран был открыт: при закрытии перестроить экран под ним и HUD. */
  private langChanged = false;

  constructor() {
    super('Settings');
  }

  protected close(): void {
    const from = this.from;
    const changed = this.langChanged;
    this.langChanged = false;
    super.close();
    if (!changed) return;
    // Экран, с которого открыли настройки (меню или пауза), и HUD перестраиваются на новом языке.
    const mgr = this.scene.manager;
    if (from && from !== 'Game') mgr.getScene(from)?.scene.restart();
    if (mgr.isActive('UI') || mgr.isPaused('UI') || mgr.isSleeping('UI')) mgr.getScene('UI')?.scene.restart();
  }

  create(): void {
    const { cx, top } = this.frame(560, 530, tr('НАСТРОЙКИ'));
    const s = Session.settings;
    const diffs: Difficulty[] = ['easy', 'normal', 'hard'];
    const pct = (v: number) => `${Math.round(v * 100)}%`;
    const apply = () => {
      persistSettings();
      audio.setVolumes(s.musicVolume, s.sfxVolume);
      refresh();
    };
    const step = (key: 'musicVolume' | 'sfxVolume', d: number) => {
      s[key] = Math.round(Math.min(1, Math.max(0, s[key] + d)) * 10) / 10;
      apply();
      if (key === 'sfxVolume') audio.play('coin');
    };
    const toggleVib = () => {
      s.vibration = !s.vibration;
      setRumble(s.vibration);
      apply();
      if (s.vibration) gamepad.rumble(120, 0.6);
    };
    const toggleFull = () => {
      setFullscreen(!isFullscreen());
      // Браузер и окно переключаются асинхронно — подпись обновляется чуть позже.
      this.time.delayedCall(250, refresh);
    };
    const cycleLang = () => {
      s.lang = s.lang === 'ru' ? 'en' : 'ru';
      setLang(s.lang);
      persistSettings();
      this.langChanged = true;
      // Экран настроек перестраивается сразу; меню/пауза и HUD — при закрытии (см. close()).
      this.scene.restart();
    };
    const cycleDiff = (d: number) => {
      s.difficulty = diffs[(diffs.indexOf(s.difficulty) + d + diffs.length) % diffs.length];
      apply();
    };
    const rows: { label: string; value: () => string; left: () => void; right: () => void }[] = [
      { label: tr('Музыка'), value: () => pct(s.musicVolume), left: () => step('musicVolume', -0.1), right: () => step('musicVolume', 0.1) },
      { label: tr('Звуки'), value: () => pct(s.sfxVolume), left: () => step('sfxVolume', -0.1), right: () => step('sfxVolume', 0.1) },
      { label: tr('Тряска экрана'), value: () => (s.screenShake ? tr('Вкл') : tr('Выкл')), left: () => { s.screenShake = !s.screenShake; apply(); }, right: () => { s.screenShake = !s.screenShake; apply(); } },
      { label: tr('Показывать FPS'), value: () => (s.showFps ? tr('Вкл') : tr('Выкл')), left: () => { s.showFps = !s.showFps; apply(); }, right: () => { s.showFps = !s.showFps; apply(); } },
      { label: tr('Сложность'), value: () => tr(DIFFICULTY[s.difficulty].label), left: () => cycleDiff(-1), right: () => cycleDiff(1) },
      { label: tr('Вибрация геймпада'), value: () => (s.vibration ? tr('Вкл') : tr('Выкл')), left: () => toggleVib(), right: () => toggleVib() },
      { label: tr('Полный экран'), value: () => (isFullscreen() ? tr('Вкл') : tr('Выкл')), left: toggleFull, right: toggleFull },
      { label: 'Язык / Language', value: () => LANGS.find((l) => l.id === s.lang)!.label, left: cycleLang, right: cycleLang },
    ];
    const items: { btn: UIButton; onLeft?: () => void; onRight?: () => void }[] = [];
    const valueBtns: UIButton[] = [];
    rows.forEach((r, i) => {
      const y = top + 80 + i * 42;
      text(this, cx - 240, y, r.label, 20).setOrigin(0, 0.5);
      const minus = new UIButton(this, cx + 40, y, 36, 36, '◄', r.left);
      const val = new UIButton(this, cx + 140, y, 140, 36, r.value(), r.right);
      const plus = new UIButton(this, cx + 240, y, 36, 36, '►', r.right);
      valueBtns.push(val);
      items.push({ btn: val, onLeft: r.left, onRight: r.right });
      // Боковые кнопки управляются мышью; клавиатура — стрелками влево/вправо.
      minus.label.setFontSize(16);
      plus.label.setFontSize(16);
    });
    const refresh = () => rows.forEach((r, i) => valueBtns[i].setLabel(r.value()));
    text(this, cx, top + 464, tr('Сложность влияет на здоровье врагов и получаемый урон'), 14, COLORS.dim).setOrigin(0.5);
    const controls = new UIButton(this, cx, top + 424, 300, 40, tr('Управление…'), () => openOverlay(this, 'Controls'));
    items.push({ btn: controls });
    const back = new UIButton(this, cx, top + 500, 220, 40, tr('Назад'), () => this.close());
    items.push({ btn: back });
    this.list = new MenuList(this, items, { onCancel: () => this.close() });
  }
}

// ------------------------------------------------------------------ Управление (переназначение клавиш)
export class ControlsScene extends Overlay {
  /** Действие, ждущее новую клавишу. */
  private listening: Action | null = null;

  constructor() {
    super('Controls');
  }

  create(): void {
    this.listening = null;
    const { cx, top } = this.frame(640, 500, tr('УПРАВЛЕНИЕ'));
    const s = Session.settings;
    const status = text(this, cx, top + 412, '', 14, COLORS.dim).setOrigin(0.5);
    const idle = tr('Выберите действие и нажмите новую клавишу. Стрелки, мышь и Esc закреплены');
    status.setText(idle);
    const btns: UIButton[] = [];
    const refresh = () => ACTIONS.forEach((a, i) => btns[i].setLabel(this.listening === a.id ? '…' : keyLabel(s.bindings[a.id])));
    ACTIONS.forEach((a, i) => {
      const y = top + 82 + i * 29;
      text(this, cx - 270, y, tr(a.label), 16).setOrigin(0, 0.5);
      btns.push(new UIButton(this, cx + 190, y, 160, 26, '', () => {
        this.listening = a.id;
        status.setText(tr('«{action}»: нажмите клавишу (Esc — отмена)', { action: tr(a.label) })).setColor(COLORS.gold);
        refresh();
      }, 16));
    });
    const intercept = (e: KeyboardEvent): boolean => {
      const act = this.listening;
      if (!act) return false;
      e.preventDefault();
      if (e.code !== 'Escape') {
        if (!canBind(e.code)) {
          status.setText(tr('Клавишу «{key}» назначить нельзя', { key: keyLabel(e.code) })).setColor(COLORS.red);
          audio.play('denied');
          return true;
        }
        const res = rebind(s.bindings, act, e.code);
        s.bindings = res.bindings;
        persistSettings();
        audio.play('button');
        const swappedLabel = res.swapped ? ACTIONS.find((x) => x.id === res.swapped)!.label : '';
        status.setText(res.swapped ? tr('Клавиши обменялись: «{action}» теперь на {key}', { action: tr(swappedLabel), key: keyLabel(s.bindings[res.swapped!]) }) : idle)
          .setColor(res.swapped ? COLORS.gold : COLORS.dim);
      } else {
        status.setText(idle).setColor(COLORS.dim);
      }
      this.listening = null;
      refresh();
      return true;
    };
    const reset = new UIButton(this, cx - 120, top + 456, 220, 40, tr('По умолчанию'), () => {
      s.bindings = { ...DEFAULT_BINDINGS };
      persistSettings();
      status.setText(tr('Привязки сброшены')).setColor(COLORS.dim);
      refresh();
    });
    const back = new UIButton(this, cx + 120, top + 456, 220, 40, tr('Назад'), () => this.close());
    refresh();
    this.list = new MenuList(this, [...btns.map((btn) => ({ btn })), { btn: reset }, { btn: back }], { onCancel: () => this.close(), intercept });
  }
}

// ------------------------------------------------------------------ Сохранение / загрузка
export class SaveLoadScene extends Overlay {
  private mode: 'save' | 'load' = 'load';
  private status!: Phaser.GameObjects.Text;

  constructor() {
    super('SaveLoad');
  }

  init(d: OverlayData): void {
    super.init(d);
    this.mode = d.mode === 'save' ? 'save' : 'load';
  }

  create(): void {
    this.build();
  }

  private build(focus = 0): void {
    this.children.removeAll(true);
    this.list?.destroy();
    const { cx, top } = this.frame(700, 470, this.mode === 'save' ? tr('СОХРАНИТЬ ИГРУ') : tr('ЗАГРУЗИТЬ ИГРУ'));
    const slots = listSlots(Session.storage, SAVE_SLOTS);
    const items: { btn: UIButton; onRight?: () => void }[] = [];
    slots.forEach((info, i) => {
      const y = top + 100 + i * 74;
      const name = info.slot === 0 ? tr('Автосохранение') : tr('Слот {n}', { n: info.slot });
      let desc = tr('Пусто');
      if (info.status === 'ok' && info.summary) {
        const date = new Date(info.savedAt ?? 0).toLocaleString('ru-RU', { day: '2-digit', month: '2-digit', hour: '2-digit', minute: '2-digit' });
        desc = tr('{level} · ур. {n} · {time} · {date}', { level: tr(info.summary.levelName), n: info.summary.playerLevel, time: formatTime(info.summary.playTimeMs), date });
      } else if (info.status === 'corrupted') desc = tr('Повреждено: {reason}', { reason: tr(info.reason ?? '') });
      const canSave = this.mode === 'save' && info.slot !== 0;
      const canLoad = this.mode === 'load' && info.status === 'ok';
      const btn = new UIButton(this, cx - 50, y, 560, 60, '', () => this.useSlot(info.slot, info.status));
      btn.label.setText('');
      text(this, cx - 316, y - 12, name, 20, info.status === 'corrupted' ? COLORS.red : COLORS.gold).setOrigin(0, 0.5);
      text(this, cx - 316, y + 13, desc, 15, info.status === 'ok' ? COLORS.text : COLORS.dim).setOrigin(0, 0.5);
      btn.setEnabled(canSave || canLoad);
      const del = new UIButton(this, cx + 290, y, 60, 60, '✕', () => this.deleteSlot(info.slot, del));
      del.setEnabled(info.status !== 'empty');
      items.push({ btn, onRight: () => del.press() });
    });
    this.status = text(this, cx, top + 404, this.mode === 'save' ? tr('Выберите слот (позиция — у последнего святилища)') : tr('Выберите сохранение · ✕ — удалить'), 15, COLORS.dim).setOrigin(0.5);
    const back = new UIButton(this, cx, top + 438, 220, 40, tr('Назад'), () => this.close());
    items.push({ btn: back });
    this.list = new MenuList(this, items, { onCancel: () => this.close(), instant: this.built });
    this.built = true;
    if (items[focus]?.btn.enabled) this.list.focus(focus);
  }

  private useSlot(slot: number, status: string): void {
    if (this.mode === 'save') {
      if (!Session.data) return;
      const ok = saveGame(Session.storage, slot, Session.data);
      audio.play(ok ? 'save' : 'denied');
      this.build(slot);
      this.status.setText(ok ? tr('Игра сохранена в слот {n}', { n: slot }) : tr('Не удалось сохранить (хранилище недоступно)')).setColor(ok ? COLORS.green : COLORS.red);
      return;
    }
    if (status !== 'ok') return;
    const r = loadGame(Session.storage, slot);
    if (r.status !== 'ok') {
      audio.play('denied');
      this.status.setText(r.status === 'corrupted' ? tr('Ошибка: {reason}', { reason: tr(r.reason) }) : tr('Слот пуст')).setColor(COLORS.red);
      return;
    }
    launchGame(this, r.data);
  }

  private deleteSlot(slot: number, btn: UIButton): void {
    if (btn.label.text !== tr('Да?')) {
      btn.setLabel(tr('Да?'));
      this.status.setText(tr('Нажмите ещё раз, чтобы удалить сохранение')).setColor(COLORS.red);
      return;
    }
    deleteSave(Session.storage, slot);
    this.build(slot);
    this.status.setText(tr('Сохранение удалено')).setColor(COLORS.dim);
  }
}

// ------------------------------------------------------------------ Достижения
export class AchievementsScene extends Overlay {
  constructor() {
    super('Achievements');
  }

  create(): void {
    const { cx, top, left } = this.frame(840, 500, tr('ДОСТИЖЕНИЯ'));
    const un = Session.profile.unlocked;
    const got = ACHIEVEMENTS.filter((a) => un[a.id]).length;
    text(this, cx, top + 64, tr('Открыто {n} из {m} · Побед: {w} · Гибелей: {d}', { n: got, m: ACHIEVEMENTS.length, w: Session.profile.wins, d: Session.profile.deaths }), 15, COLORS.dim).setOrigin(0.5);
    ACHIEVEMENTS.forEach((a, i) => {
      const col = i % 2;
      const row = Math.floor(i / 2);
      const x = left + 30 + col * 400;
      const y = top + 98 + row * 36;
      const ok = !!un[a.id];
      panel(this, x + 190, y, 384, 33, ok ? 'slotActive' : 'slot');
      icon(this, x + 22, y, ok ? ICON.star : ICON.lock, 2);
      text(this, x + 42, y - 7, tr(a.title), 14, ok ? COLORS.gold : COLORS.dim).setOrigin(0, 0.5);
      text(this, x + 42, y + 8, tr(a.desc), 11, ok ? COLORS.text : '#6c6482').setOrigin(0, 0.5);
    });
    const back = new UIButton(this, cx, top + 466, 220, 40, tr('Назад'), () => this.close());
    this.list = new MenuList(this, [{ btn: back }], { onCancel: () => this.close() });
  }
}

// ------------------------------------------------------------------ Помощь
export class HelpScene extends Overlay {
  constructor() {
    super('Help');
  }

  create(): void {
    const { cx, top, left } = this.frame(820, 500, tr('КАК ИГРАТЬ'));
    // Клавиши берутся из текущих привязок: после переназначения справка не врёт.
    const b = Session.settings.bindings;
    const k = (a: Action) => keyLabel(b[a]);
    const controls = [
      [`${k('up')}${k('left')}${k('down')}${k('right')} / ${tr('стрелки')}`, tr('движение')],
      [k('roll'), tr('удержать — бег, коснуться — кувырок')],
      [`${k('attack')} / ${tr('ЛКМ')}`, tr('удар; повторяйте для серии из трёх')],
      [`${k('heavy')} / ${tr('СКМ')}`, tr('тяжёлый удар — ломает стойку')],
      [`${k('guard')} / ${tr('ПКМ')}`, tr('защита; вовремя — парирование')],
      [`${k('interact')} · ${k('drink')}`, tr('взаимодействие · Флакон Угля')],
      [`${k('inventory')} / Tab · Esc`, tr('инвентарь · пауза')],
    ];
    controls.forEach(([k, v], i) => {
      text(this, left + 40, top + 84 + i * 30, k, 17, COLORS.gold).setOrigin(0, 0.5);
      text(this, left + 250, top + 84 + i * 30, v, 17).setOrigin(0, 0.5);
    });
    const goal = [
      tr('Защита в миг удара — парирование: враг теряет стойку, снаряд летит обратно.'),
      tr('Ромб над врагом — добейте рипостом. Щит рыцаря: тяжёлый удар или заход за спину.'),
      tr('Кувырок неуязвим в середине движения. Погибнув, вернитесь за монетами к месту смерти.'),
      tr('Отдых у святилища лечит, наполняет флакон и сохраняет путь, но возвращает врагов.'),
      tr('Зажгите маяк осколками угля — он откроет путь дальше. Масло фонаря не вечно.'),
      tr('Геймпад: A действие, B кувырок/бег, RB/RT удары, LB защита, X флакон, Start пауза.'),
    ];
    text(this, left + 40, top + 290, goal.join('\n'), 15, COLORS.text, { wordWrap: { width: 740 }, lineSpacing: 5 });
    const back = new UIButton(this, cx, top + 466, 220, 40, tr('Назад'), () => this.close());
    this.list = new MenuList(this, [{ btn: back }], { onCancel: () => this.close() });
  }
}

// ------------------------------------------------------------------ Инвентарь
export class InventoryScene extends Overlay {
  constructor() {
    super('Inventory');
  }

  create(): void {
    this.build();
    const opened = performance.now();
    const onKey = (e: KeyboardEvent) => {
      if ((e.code === 'KeyI' || e.code === 'Tab') && performance.now() - opened > 150) this.close();
    };
    onSceneKeyDown(this, onKey);
  }

  private build(): void {
    this.children.removeAll(true);
    this.list?.destroy();
    const d = Session.data!;
    const der = getDerived(d);
    const { cx, top, left } = this.frame(900, 500, tr('СНАРЯЖЕНИЕ И ЖУРНАЛ'));
    // Предметы
    text(this, left + 40, top + 76, tr('Предметы'), 20, COLORS.gold).setOrigin(0, 0.5);
    const items: [number, string, string, string][] = [
      [ICON.potion, tr('Флакон Угля'), `${d.inventory.potions}/${d.player.flaskMax}`, tr('Лечит 45% здоровья ({key})', { key: keyLabel(Session.settings.bindings.drink) })],
      [ICON.coin, tr('Монеты'), `${d.inventory.coins}`, tr('Тратятся в святилищах на улучшения')],
      [ICON.key, tr('Ключи'), `×${d.inventory.keys}`, tr('Открывают запертые двери уровня')],
      [ICON.shard, tr('Осколки угля'), `${d.inventory.shards}/${LEVELS[d.levelIndex].shardsRequired}`, tr('Нужны, чтобы зажечь маяк')],
      [ICON.oil, tr('Масло фонаря'), `${Math.round(d.player.oil)}%`, tr('Чем больше масла, тем дальше свет')],
    ];
    items.forEach(([ic, name, count, desc], i) => {
      const y = top + 116 + i * 54;
      panel(this, left + 180, y, 300, 48, 'slot');
      icon(this, left + 54, y, ic);
      text(this, left + 78, y - 10, name, 16).setOrigin(0, 0.5);
      text(this, left + 78, y + 11, desc, 12, COLORS.dim).setOrigin(0, 0.5);
      text(this, left + 318, y - 10, count, 16, COLORS.gold).setOrigin(1, 0.5);
    });
    const use = new UIButton(this, left + 180, top + 400, 300, 40, tr('Выпить из флакона'), () => {
      const healed = usePotion(d);
      audio.play(healed > 0 ? 'potion' : 'denied');
      this.build();
    });
    use.setEnabled(d.inventory.potions > 0 && d.player.hp < der.maxHp);

    // Характеристики
    const sx = left + 370;
    text(this, sx, top + 76, tr('Носитель Фонаря'), 20, COLORS.gold).setOrigin(0, 0.5);
    const stats: [string, string][] = [
      [tr('Уровень'), tr('{n}  ({xp}/{next} опыта)', { n: d.player.level, xp: d.player.xp, next: xpToNext(d.player.level) })],
      [tr('Здоровье'), `${Math.ceil(d.player.hp)} / ${der.maxHp}`],
      [tr('Урон'), tr('{n}  (крит {c}%)', { n: Math.round(der.damage * der.blade.damage), c: Math.round(der.critChance * 100) })],
      [tr('Скорость'), tr('{n}  (бег {s})', { n: der.speed, s: der.sprintSpeed })],
      [tr('Выносливость'), `${der.maxStamina}`],
      [tr('Радиус света'), `${Math.round(der.lightRadius)}`],
      [tr('Улучшения'), UPGRADES.map((u) => d.upgrades[u.key]).join(' · ')],
      [tr('Убито врагов'), `${totalKills(d)}`],
      [tr('Сундуков'), `${d.stats.chestsOpened}`],
      [tr('Время в игре'), formatTime(d.stats.playTimeMs)],
    ];
    stats.forEach(([k, v], i) => {
      text(this, sx, top + 104 + i * 22, k, 14, COLORS.dim).setOrigin(0, 0.5);
      text(this, sx + 130, top + 104 + i * 22, v, 14).setOrigin(0, 0.5);
    });

    // Журнал заданий
    const qx = left + 640;
    text(this, qx, top + 76, tr('Задания'), 20, COLORS.gold).setOrigin(0, 0.5);
    let y = top + 108;
    for (const q of levelQuests(d.levelIndex)) {
      const st = d.quests[q.id];
      if (!st?.started) continue;
      const prog = q.count > 1 ? ` (${Math.min(st.progress, q.count)}/${q.count})` : '';
      text(this, qx, y, `${st.done ? '✓' : '•'} ${tr(q.title)}${prog}`, 14, st.done ? COLORS.green : q.optional ? COLORS.blue : COLORS.text, { wordWrap: { width: 220 } }).setOrigin(0, 0);
      y += 44;
    }
    const lp = currentLevel(d);
    text(this, qx, top + 370, lp.beaconLit ? tr('Маяк уровня зажжён') : tr('Маяк ещё не зажжён'), 13, lp.beaconLit ? COLORS.gold : COLORS.dim).setOrigin(0, 0.5);

    // Снаряжение: клинок и фонарь переключаются по кругу среди найденных.
    const gearRow = (kind: 'blade' | 'lantern', y: number): UIButton => {
      const def = kind === 'blade' ? BLADES[d.gear.blade] : LANTERNS[d.gear.lantern];
      const owned = kind === 'blade' ? d.gear.blades.length : d.gear.lanterns.length;
      const label = `${tr(def.name)}${owned > 1 ? '  ⟳' : ''}`;
      const b = new UIButton(this, sx + 125, y, 250, 36, label, () => {
        cycleGear(d, kind);
        audio.play('pickup');
        this.build();
        this.list?.focus(kind === 'blade' ? 1 : 2);
      });
      b.setEnabled(owned > 1);
      text(this, sx, y + 28, `${kind === 'blade' ? tr('Клинок') : tr('Фонарь')}: ${tr(def.desc)}`, 12, COLORS.dim).setOrigin(0, 0);
      return b;
    };
    const bladeBtn = gearRow('blade', top + 336);
    const lanternBtn = gearRow('lantern', top + 398);

    const back = new UIButton(this, cx + 200, top + 466, 220, 40, tr('Закрыть'), () => this.close());
    this.list = new MenuList(this, [{ btn: use }, { btn: bladeBtn }, { btn: lanternBtn }, { btn: back }], { onCancel: () => this.close(), instant: this.built });
    this.built = true;
  }
}

// ------------------------------------------------------------------ Святилище
export class ShopScene extends Overlay {
  private info!: Phaser.GameObjects.Text;
  private focusIdx = 0;

  constructor() {
    super('Shop');
  }

  init(d: OverlayData): void {
    super.init(d);
    this.focusIdx = 0;
  }

  create(): void {
    this.build();
  }

  private build(msg?: { text: string; color: string }): void {
    this.children.removeAll(true);
    this.list?.destroy();
    const d = Session.data!;
    const { cx, top, left } = this.frame(760, 500, tr('СВЯТИЛИЩЕ ПЕПЛА'));
    icon(this, cx - 50, top + 70, ICON.coin);
    text(this, cx - 32, top + 70, tr('{n} монет', { n: d.inventory.coins }), 20, COLORS.gold).setOrigin(0, 0.5);
    const items: { btn: UIButton }[] = [];
    UPGRADES.forEach((u, i) => {
      const y = top + 120 + i * 56;
      const lvl = d.upgrades[u.key];
      const max = lvl >= UPGRADE_MAX;
      const cost = upgradeCost(u.key, lvl);
      panel(this, left + 270, y, 500, 50, 'slot');
      icon(this, left + 48, y, u.icon);
      text(this, left + 72, y - 10, tr(u.name), 17).setOrigin(0, 0.5);
      text(this, left + 72, y + 11, tr(u.desc), 12, COLORS.dim).setOrigin(0, 0.5);
      text(this, left + 500, y, '■'.repeat(lvl) + '□'.repeat(UPGRADE_MAX - lvl), 16, COLORS.gold).setOrigin(1, 0.5);
      const btn = new UIButton(this, left + 620, y, 190, 46, max ? tr('Максимум') : tr('Купить · {n}', { n: cost }), () => {
        const r = buyUpgrade(d, u.key);
        this.focusIdx = i;
        if (r.ok) {
          audio.play('levelup');
          checkAchievements({ event: 'tick' });
          this.build({ text: tr('{name}: уровень {n}', { name: tr(u.name), n: d.upgrades[u.key] }), color: COLORS.green });
        } else {
          audio.play('denied');
          this.info.setText(tr(r.reason ?? '')).setColor(COLORS.red);
        }
      }, 16);
      btn.setEnabled(!max && d.inventory.coins >= cost);
      items.push({ btn });
    });
    const close = new UIButton(this, cx, top + 440, 260, 42, tr('Продолжить путь'), () => this.close());
    items.push({ btn: close });
    this.info = text(this, cx, top + 400, msg?.text ?? tr('Здоровье и Флакон Угля ({n}) восполнены, путь сохранён.', { n: d.player.flaskMax }), 15, msg?.color ?? COLORS.dim).setOrigin(0.5);
    this.list = new MenuList(this, items, { onCancel: () => this.close(), instant: this.built });
    this.built = true;
    const f = items[this.focusIdx]?.btn.enabled ? this.focusIdx : UPGRADES.length;
    this.list.focus(f);
  }
}

// ------------------------------------------------------------------ Поражение
export class GameOverScene extends Overlay {
  constructor() {
    super('GameOver');
  }

  create(): void {
    const { cx, top } = this.frame(520, 400, tr('ФОНАРЬ ПОГАС'));
    const d = Session.data;
    if (d) {
      text(this, cx, top + 90, tr('{level} · уровень {n} · врагов повержено: {k}', { level: tr(LEVELS[d.levelIndex].name), n: d.player.level, k: totalKills(d) }), 16, COLORS.dim).setOrigin(0.5);
    }
    text(this, cx, top + 124, tr('Тьма поглотила вас... но пепел помнит путь.'), 18).setOrigin(0.5);
    if (d?.echo) text(this, cx, top + 150, tr('Монеты ({n}) ждут на месте гибели. Погибнете снова — потеряете их.', { n: d.echo.coins }), 14, COLORS.purple).setOrigin(0.5);
    const respawn = new UIButton(this, cx, top + 190, 340, 46, tr('Возродиться у святилища'), () => {
      // Прогресс (подобранное, открытое) сохраняется; враги возвращаются, монеты ждут на месте гибели.
      const nd = Session.data ?? createNewGame();
      nd.player.hp = getDerived(nd).maxHp;
      launchGame(this, nd);
    });
    const load = new UIButton(this, cx, top + 248, 340, 46, tr('Загрузить сохранение'), () => openOverlay(this, 'SaveLoad', { mode: 'load' }));
    const menu = new UIButton(this, cx, top + 306, 340, 46, tr('Главное меню'), () => goToMenu(this));
    this.list = new MenuList(this, [{ btn: respawn }, { btn: load }, { btn: menu }]);
  }
}

// ------------------------------------------------------------------ Пустой трон (выбор концовки)
export class ThroneScene extends Overlay {
  constructor() {
    super('Throne');
  }

  create(): void {
    const { cx, top } = this.frame(640, 330, tr('ПУСТОЙ ТРОН'));
    text(this, cx, top + 82, tr('Король говорил: свет — это цепь. Маяки держат мир — и того, кто их зажигает.'), 15, COLORS.dim, { wordWrap: { width: 560 }, align: 'center' }).setOrigin(0.5);
    text(this, cx, top + 128, tr('Погасить свой фонарь здесь — значит отпустить мир в пепел. Пути назад не будет.'), 15, COLORS.text, { wordWrap: { width: 560 }, align: 'center' }).setOrigin(0.5);
    // Безопасный выбор — первым и в фокусе: случайное нажатие не закончит игру.
    const back = new UIButton(this, cx, top + 196, 380, 44, tr('Отойти от трона'), () => this.close());
    const ash = new UIButton(this, cx, top + 256, 380, 44, tr('Погасить свой фонарь'), () => {
      Session.runtime.choseAsh = true;
      this.close();
    });
    this.list = new MenuList(this, [{ btn: back }, { btn: ash }], { onCancel: () => this.close() });
  }
}

// ------------------------------------------------------------------ Победа
export class VictoryScene extends Overlay {
  constructor() {
    super('Victory');
  }

  create(): void {
    const ash = Session.runtime.ending === 'ash';
    const { cx, top } = this.frame(640, 470, ash ? tr('ПЕПЕЛЬНЫЙ ПОКОЙ') : tr('МАЯКИ ЗАЖЖЕНЫ'));
    const d = Session.data!;
    text(this, cx, top + 76, ash ? tr('Вы погасили фонарь у пустого трона.') : tr('Пепельный Король пал, и свет вернулся в мир.'), 20).setOrigin(0.5);
    text(
      this, cx, top + 104,
      ash ? tr('Маяки остыли. Мир уснул в пепле — без боли и без света.') : tr('Хранитель греет руки у маяка. Надолго ли хватит этого света?'),
      15, COLORS.dim,
    ).setOrigin(0.5);
    const got = ACHIEVEMENTS.filter((a) => Session.profile.unlocked[a.id]).length;
    const lines = [
      [tr('Время'), formatTime(d.stats.playTimeMs)],
      [tr('Уровень героя'), `${d.player.level}`],
      [tr('Врагов повержено'), `${totalKills(d)}`],
      [tr('Монет собрано'), `${d.stats.coinsEarned}`],
      [tr('Сундуков открыто'), `${d.stats.chestsOpened}`],
      [tr('Достижения'), `${got} / ${ACHIEVEMENTS.length}`],
    ];
    lines.forEach(([k, v], i) => {
      text(this, cx - 200, top + 140 + i * 34, k, 18, COLORS.dim).setOrigin(0, 0.5);
      text(this, cx + 200, top + 140 + i * 34, v, 18, COLORS.gold).setOrigin(1, 0.5);
    });
    // Свет — тёплые искры вверх; пепел — серые хлопья, медленно падающие вниз.
    this.add.particles(0, 0, 'ember', ash
      ? { x: { min: 0, max: GAME_WIDTH }, y: -10, lifespan: 9000, speedY: { min: 15, max: 40 }, speedX: { min: -10, max: 10 },
        scale: { start: 2, end: 1 }, alpha: { start: 0.7, end: 0 }, tint: 0x8a8590, frequency: 90 }
      : { x: { min: 0, max: GAME_WIDTH }, y: GAME_HEIGHT + 10, lifespan: 6000, speedY: { min: -90, max: -40 },
        scale: { start: 3, end: 1 }, alpha: { start: 1, end: 0 }, frequency: 60, blendMode: 'ADD' });
    const menu = new UIButton(this, cx, top + 420, 300, 46, tr('Главное меню'), () => goToMenu(this));
    this.list = new MenuList(this, [{ btn: menu }]);
  }
}
