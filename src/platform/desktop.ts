/**
 * Мост к настольной оболочке (desktop/, Electron). В браузере его нет — все функции безопасно ничего не делают.
 * Оболочка подставляет `window.ashenDesktop` через preload: файловое хранилище, полноэкранный режим и Steam.
 */
import type { StorageLike } from '../systems/Storage';

export interface DesktopBridge {
  /** Синхронное файловое хранилище (сохранения, настройки, профиль) в папке пользователя. */
  storage: StorageLike;
  isFullscreen(): boolean;
  setFullscreen(on: boolean): void;
  /** Открыть достижение в Steam (API-имя = id, STEAM.md §4); без клиента Steam или App ID — ничего. */
  unlockAchievement(id: string): void;
  /** Запущен ли Steam (для отображения в настройках и отладки). */
  steamActive(): boolean;
  quit(): void;
}

export function getDesktop(): DesktopBridge | null {
  const d = (globalThis as { ashenDesktop?: DesktopBridge }).ashenDesktop;
  return d && typeof d.storage?.getItem === 'function' ? d : null;
}

/** Полноэкранный режим: в оболочке — окно Electron, в браузере — Fullscreen API. */
export function isFullscreen(): boolean {
  const d = getDesktop();
  if (d) return d.isFullscreen();
  return typeof document !== 'undefined' && !!document.fullscreenElement;
}

export function setFullscreen(on: boolean): void {
  const d = getDesktop();
  if (d) {
    d.setFullscreen(on);
    return;
  }
  if (typeof document === 'undefined') return;
  try {
    if (on && !document.fullscreenElement) void document.documentElement.requestFullscreen?.().catch(() => undefined);
    else if (!on && document.fullscreenElement) void document.exitFullscreen?.().catch(() => undefined);
  } catch {
    /* браузер запретил — ничего страшного */
  }
}
