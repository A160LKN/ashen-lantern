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

const rooms = JSON.parse(fs.readFileSync(path.join(root, 'content/rooms/rooms.json'), 'utf8'));
/** "room.<room>.<thing>" is a world fact, not a text. */
const isRoomFact = (key) => rooms[key.split('.')[1]]?.things[key.split('.')[2]] !== undefined;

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
  for (const [, key] of text.matchAll(/"((?:menu|dlg|name|hint|save|room|prompt|toast|refuge|grave|status|death|combat|event)\.[a-z0-9_.]+)"/g)) if (!keys.has(key) && !/[._]$/.test(key) && !isRoomFact(key)) errors.push(`${file}: unknown text key ${key}`);

const enemies = JSON.parse(fs.readFileSync(path.join(root, 'content/enemies/enemies.json'), 'utf8'));
const HERO_PARTS = ['head', 'torso', 'left_arm', 'right_arm', 'left_leg', 'right_leg'];
for (const [id, enemy] of Object.entries(enemies)) {
  const fail = (text) => errors.push(`enemy ${id}: ${text}`);
  const parts = Object.entries(enemy.parts);
  if (parts.length < 3 || parts.length > 7) fail('needs 3 to 7 parts');
  if (!parts.some(([, part]) => part.vital)) fail('has no vital part and cannot be beaten');
  if (enemy.weak_part !== '' && !enemy.parts[enemy.weak_part]) fail(`unknown weak part ${enemy.weak_part}`);
  for (const mode of ['shuttered', 'low', 'open', 'flare']) if (!enemy.light[mode]) fail(`no reaction to light mode ${mode}`);
  if (enemy.light.flare && !('stun' in enemy.light.flare)) fail('flare must say whether it stuns');
  for (const [name, part] of parts) for (const action of part.disables ?? []) if (!enemy.actions[action]) fail(`${name} disables unknown action ${action}`);
  for (const action of enemy.pattern) if (!enemy.actions[action]) fail(`pattern uses unknown action ${action}`);
  if (enemy.actions[enemy.pattern[0]]?.maims) fail('the first blow cannot be warned about, so it must not maim');
  for (const [name, action] of Object.entries(enemy.actions)) {
    if (!action.targets?.length || action.targets.some((t) => !HERO_PARTS.includes(t))) fail(`${name} has bad targets`);
    if (action.maims && !parts.some(([, part]) => part.disables?.includes(name))) fail(`${name} maims, so losing some part must prevent it`);
  }
  const after = enemy.naming?.after_losing;
  if (after && !enemy.parts[after]) fail(`naming waits for unknown part ${after}`);
}

if (errors.length) {
  console.error(errors.join('\n'));
  process.exit(1);
}
console.log(`content ok: ${scripts.length} scripts, ${keys.size} text keys, ${Object.keys(enemies).length} enemies`);
