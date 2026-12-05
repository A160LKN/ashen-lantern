/** Мост настольной оболочки: файловое хранилище вместо localStorage, достижения уходят в Steam, в браузере — пусто. */
import { afterEach, describe, expect, it, vi } from 'vitest';
import { createMemoryStorage } from '../src/systems/Storage';

vi.mock('../src/core/EventBus', () => ({ bus: { emit: vi.fn() } }));

type G = { ashenDesktop?: unknown };

function fakeBridge() {
  const storage = createMemoryStorage();
  const unlocked: string[] = [];
  let full = false;
  return {
    unlocked,
    bridge: {
      storage,
      isFullscreen: () => full,
      setFullscreen: (on: boolean) => {
        full = on;
      },
      unlockAchievement: (id: string) => unlocked.push(id),
      steamActive: () => true,
      quit: () => undefined,
    },
  };
}

afterEach(() => {
  delete (globalThis as G).ashenDesktop;
  vi.resetModules();
});

describe('настольная оболочка', () => {
  it('в браузере моста нет — полноэкранные вызовы безопасны', async () => {
    const d = await import('../src/platform/desktop');
    expect(d.getDesktop()).toBeNull();
    expect(d.isFullscreen()).toBe(false);
    expect(() => d.setFullscreen(true)).not.toThrow();
  });

  it('неполный мост не принимается', async () => {
    (globalThis as G).ashenDesktop = { storage: {} };
    const d = await import('../src/platform/desktop');
    expect(d.getDesktop()).toBeNull();
  });

  it('Session хранит данные через мост; старые и новые достижения уходят в Steam', async () => {
    const f = fakeBridge();
    f.bridge.storage.setItem('ashen-lantern.profile', JSON.stringify({ unlocked: { slime_bane: 1 } }));
    (globalThis as G).ashenDesktop = f.bridge;
    const { Session, checkAchievements } = await import('../src/systems/Session');
    const { createNewGame } = await import('../src/systems/GameState');
    expect(Session.storage).toBe(f.bridge.storage);
    expect(f.unlocked).toEqual(['slime_bane']); // догоняем при запуске

    const data = createNewGame();
    data.stats.kills.slime = 1;
    checkAchievements({ event: 'tick', data });
    expect(f.unlocked).toContain('first_blood');
    expect(JSON.parse(f.bridge.storage.getItem('ashen-lantern.profile')!).unlocked.first_blood).toBeTypeOf('number');

    const d = await import('../src/platform/desktop');
    d.setFullscreen(true);
    expect(d.isFullscreen()).toBe(true);
  });
});
