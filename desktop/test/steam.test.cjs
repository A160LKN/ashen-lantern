'use strict';
const test = require('node:test');
const assert = require('node:assert');
const fs = require('node:fs');
const os = require('node:os');
const path = require('node:path');
const { createSteam, readAppId } = require('../steam.cjs');

const dirWith = (content) => {
  const d = fs.mkdtempSync(path.join(os.tmpdir(), 'ashen-steam-'));
  if (content !== undefined) fs.writeFileSync(path.join(d, 'steam_appid.txt'), content);
  return d;
};

function fakeSteamworks(log) {
  const unlocked = new Set();
  return {
    init(id) {
      log.push(`init ${id}`);
      return {
        achievement: {
          isActivated: (n) => unlocked.has(n),
          activate: (n) => {
            unlocked.add(n);
            log.push(`activate ${n}`);
            return true;
          },
        },
      };
    },
  };
}

test.afterEach(() => delete process.env.STEAM_APP_ID);

test('без App ID — пустая заглушка, steamworks не загружается', () => {
  let loaded = false;
  const s = createSteam({ baseDirs: [dirWith()], load: () => { loaded = true; return {}; } });
  assert.strictEqual(s.active, false);
  assert.strictEqual(s.unlock('steel'), false);
  assert.strictEqual(loaded, false);
});

test('App ID из файла или переменной; мусор игнорируется', () => {
  assert.strictEqual(readAppId([dirWith('480\n')]), 480);
  assert.strictEqual(readAppId([dirWith('abc')]), null);
  process.env.STEAM_APP_ID = '12345';
  assert.strictEqual(readAppId([dirWith('480')]), 12345);
});

test('пакет не установлен или клиент не запущен — игра работает без Steam', () => {
  const d = dirWith('480');
  assert.strictEqual(createSteam({ baseDirs: [d], load: () => { throw new Error('MODULE_NOT_FOUND'); } }).active, false);
  const down = { init: () => { throw new Error('Steam is not running'); } };
  assert.strictEqual(createSteam({ baseDirs: [d], load: () => down }).active, false);
});

test('достижение открывается один раз; недопустимые имена отклоняются', () => {
  const log = [];
  const s = createSteam({ baseDirs: [dirWith('480')], load: () => fakeSteamworks(log) });
  assert.strictEqual(s.active, true);
  assert.strictEqual(s.unlock('steel'), true);
  assert.strictEqual(s.unlock('steel'), false);
  assert.strictEqual(s.unlock('../x'), false);
  assert.strictEqual(s.unlock(42), false);
  assert.deepStrictEqual(log, ['init 480', 'activate steel']);
});

test('оверлей Steam включается, если steamworks.js это умеет', () => {
  const log = [];
  const sw = fakeSteamworks(log);
  sw.electronEnableSteamOverlay = () => log.push('overlay');
  assert.strictEqual(createSteam({ baseDirs: [dirWith('480')], load: () => sw }).active, true);
  assert.deepStrictEqual(log, ['init 480', 'overlay']);
});
