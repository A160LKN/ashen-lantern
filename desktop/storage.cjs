/**
 * Файловое хранилище настольной сборки: каждый ключ — отдельный JSON-файл в папке пользователя.
 * Запись атомарная (временный файл → rename), чтобы сбой питания не оставил полусохранение.
 * Без зависимостей от Electron — тестируется обычным `node --test`.
 */
'use strict';
const fs = require('node:fs');
const path = require('node:path');

/** Ключ → безопасное имя файла: [A-Za-z0-9.-] как есть, остальное (включая `_`) — `_XXXX`; без коллизий. */
function fileName(key) {
  return String(key).replace(/[^A-Za-z0-9.-]/g, (c) => `_${c.charCodeAt(0).toString(16).padStart(4, '0')}`) + '.json';
}

function createFileStorage(dir) {
  fs.mkdirSync(dir, { recursive: true });
  const cache = new Map();
  const file = (key) => path.join(dir, fileName(key));
  return {
    dir,
    getItem(key) {
      if (cache.has(key)) return cache.get(key);
      let v;
      try {
        v = fs.readFileSync(file(key), 'utf8');
      } catch {
        v = null;
      }
      cache.set(key, v);
      return v;
    },
    setItem(key, value) {
      const v = String(value);
      const f = file(key);
      const tmp = `${f}.${process.pid}.tmp`;
      fs.writeFileSync(tmp, v, 'utf8');
      fs.renameSync(tmp, f);
      cache.set(key, v);
    },
    removeItem(key) {
      try {
        fs.unlinkSync(file(key));
      } catch {
        /* файла не было */
      }
      cache.set(key, null);
    },
  };
}

module.exports = { createFileStorage, fileName };
