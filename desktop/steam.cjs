/**
 * Необязательная интеграция со Steam через steamworks.js.
 * Включается, только если пакет установлен, задан App ID (переменная STEAM_APP_ID или файл steam_appid.txt
 * рядом с программой) и клиент Steam запущен. Иначе все вызовы — пустые: игра работает как обычно.
 * Настройки Steamworks этот код не меняет — только открывает уже заведённые там достижения.
 */
'use strict';
const fs = require('node:fs');
const path = require('node:path');

function readAppId(baseDirs) {
  const env = Number(process.env.STEAM_APP_ID);
  if (Number.isInteger(env) && env > 0) return env;
  for (const dir of baseDirs) {
    try {
      const n = Number(fs.readFileSync(path.join(dir, 'steam_appid.txt'), 'utf8').trim());
      if (Number.isInteger(n) && n > 0) return n;
    } catch {
      /* нет файла */
    }
  }
  return null;
}

/** @param {{ baseDirs: string[], load?: () => any, log?: (msg: string) => void }} opts */
function createSteam(opts) {
  const log = opts.log ?? (() => undefined);
  const noop = { active: false, unlock: () => false, appId: null };
  const appId = readAppId(opts.baseDirs);
  if (!appId) {
    log('Steam: App ID не задан — интеграция выключена');
    return noop;
  }
  let sw;
  try {
    sw = (opts.load ?? (() => require('steamworks.js')))();
  } catch {
    log('Steam: steamworks.js не установлен — интеграция выключена');
    return noop;
  }
  let client;
  try {
    client = sw.init(appId);
  } catch (e) {
    log(`Steam: клиент недоступен (${e && e.message ? e.message : e}) — интеграция выключена`);
    return noop;
  }
  // Оверлей Steam в Electron: steamworks.js сам включает нужные ключи Chromium (вызывать до готовности приложения).
  if (typeof sw.electronEnableSteamOverlay === 'function') {
    try {
      sw.electronEnableSteamOverlay();
    } catch {
      /* оверлей не обязателен */
    }
  }
  const done = new Set();
  return {
    active: true,
    appId,
    /** Открывает достижение по API-имени; повторные вызовы не идут в Steam. */
    unlock(id) {
      if (typeof id !== 'string' || !/^[a-z0-9_]{1,64}$/.test(id) || done.has(id)) return false;
      try {
        if (!client.achievement.isActivated(id)) client.achievement.activate(id);
        done.add(id);
        return true;
      } catch (e) {
        log(`Steam: не удалось открыть «${id}»: ${e && e.message ? e.message : e}`);
        return false;
      }
    },
  };
}

module.exports = { createSteam, readAppId };
