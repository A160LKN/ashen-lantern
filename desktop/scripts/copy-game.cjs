/** Копирует собранную игру (../dist) в desktop/game для упаковки. Сначала выполните `npm run build` в корне. */
'use strict';
const fs = require('node:fs');
const path = require('node:path');

const src = path.join(__dirname, '..', '..', 'dist');
const dst = path.join(__dirname, '..', 'game');
if (!fs.existsSync(path.join(src, 'index.html'))) {
  process.stderr.write('Нет ../dist/index.html — выполните `npm run build` в корне проекта.\n');
  process.exit(1);
}
fs.rmSync(dst, { recursive: true, force: true });
fs.cpSync(src, dst, { recursive: true });
process.stdout.write(`Игра скопирована в ${dst}\n`);
