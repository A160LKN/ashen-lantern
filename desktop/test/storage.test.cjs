'use strict';
const test = require('node:test');
const assert = require('node:assert');
const fs = require('node:fs');
const os = require('node:os');
const path = require('node:path');
const { createFileStorage, fileName } = require('../storage.cjs');

const tmp = () => fs.mkdtempSync(path.join(os.tmpdir(), 'ashen-store-'));

test('запись, чтение, удаление; данные переживают новый экземпляр', () => {
  const dir = tmp();
  const a = createFileStorage(dir);
  assert.strictEqual(a.getItem('ashen-lantern.save.1'), null);
  a.setItem('ashen-lantern.save.1', '{"v":4}');
  assert.strictEqual(a.getItem('ashen-lantern.save.1'), '{"v":4}');
  const b = createFileStorage(dir);
  assert.strictEqual(b.getItem('ashen-lantern.save.1'), '{"v":4}');
  b.removeItem('ashen-lantern.save.1');
  assert.strictEqual(b.getItem('ashen-lantern.save.1'), null);
  assert.strictEqual(createFileStorage(dir).getItem('ashen-lantern.save.1'), null);
  b.removeItem('нет-такого');
});

test('временные файлы не остаются после записи', () => {
  const dir = tmp();
  const s = createFileStorage(dir);
  s.setItem('k', 'x');
  s.setItem('k', 'y');
  assert.deepStrictEqual(fs.readdirSync(dir), ['k.json']);
});

test('имя файла безопасно и однозначно', () => {
  for (const k of ['../evil', 'a/b', 'a\\b', 'C:x', 'ключ', 'a_b', 'a b']) {
    assert.match(fileName(k), /^[A-Za-z0-9._-]+\.json$/);
    assert.ok(!fileName(k).includes('/') && !fileName(k).includes('\\'));
  }
  assert.notStrictEqual(fileName('a_b'), fileName('a b'));
  assert.notStrictEqual(fileName('a_0020b'), fileName('a b'));
  assert.strictEqual(fileName('ashen-lantern.settings'), 'ashen-lantern.settings.json');
});
