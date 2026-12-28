/* eslint-disable no-console -- command line tool */
/* global process */
// Fast static checks for the desktop game: layer rules, localization and file size.
import fs from 'node:fs';
import path from 'node:path';

const root = path.resolve(import.meta.dirname, '../game');
const errors = [];

function walk(dir, ext) {
  return fs.readdirSync(dir, { withFileTypes: true }).flatMap((e) => {
    const full = path.join(dir, e.name);
    if (e.isDirectory()) return walk(full, ext);
    return e.name.endsWith(ext) ? [full] : [];
  });
}

/** Minimal CSV reader: quoted fields with doubled quotes, no line breaks inside a field. */
export function parseCsvLine(line) {
  return [...line.matchAll(/(?:^|,)(?:"((?:[^"]|"")*)"|([^,]*))/g)].map((m) => (m[1] === undefined ? m[2] : m[1].replaceAll('""', '"')));
}

const scripts = walk(path.join(root, 'src'), '.gd');
const allCode = scripts.map((file) => ({ file: path.relative(root, file).replaceAll('\\', '/'), text: fs.readFileSync(file, 'utf8') }));

for (const { file, text } of allCode) {
  const lines = text.split('\n').length;
  if (lines > 700) errors.push(`${file}: ${lines} lines, the limit is 700`);
  if (/[А-Яа-яЁё]/.test(text)) errors.push(`${file}: Cyrillic in code, move player text to localization`);
  if (!file.startsWith('src/domain/')) continue;
  if (!/^extends (RefCounted|Object)\b/m.test(text)) errors.push(`${file}: domain classes extend RefCounted`);
  const banned = text.match(/\b(get_tree|get_node|add_child|SceneTree|Input\.|RenderingServer|res:\/\/scenes|src\/(ui|world|app))\b/);
  if (banned) errors.push(`${file}: domain layer must not use ${banned[0]}`);
}

const keys = new Set();
for (const file of walk(path.join(root, 'content/localization'), '.csv')) {
  const [header, ...rows] = fs.readFileSync(file, 'utf8').trim().split(/\r?\n/).map(parseCsvLine);
  if (header.join() !== 'keys,ru,en') errors.push(`${path.basename(file)}: header must be keys,ru,en`);
  for (const [key, ru, en, extra] of rows) {
    if (keys.has(key)) errors.push(`${key}: duplicate key`);
    keys.add(key);
    if (!ru || !en) errors.push(`${key}: missing translation`);
    if (extra !== undefined) errors.push(`${key}: unquoted comma in the text`);
    if (/[А-Яа-яЁё]/.test(en ?? '')) errors.push(`${key}: Cyrillic in English text`);
    const holes = (s) => (s?.match(/\{\w+\}|%[sd]/g) ?? []).sort().join();
    if (holes(ru) !== holes(en)) errors.push(`${key}: placeholders differ`);
  }
}
for (const { file, text } of allCode)
  for (const [, key] of text.matchAll(/"((?:menu|dlg|name|hint)\.[a-z0-9_.]+)"/g)) if (!keys.has(key)) errors.push(`${file}: unknown text key ${key}`);

if (errors.length) {
  console.error(errors.join('\n'));
  process.exit(1);
}
console.log(`content ok: ${scripts.length} scripts, ${keys.size} text keys`);
