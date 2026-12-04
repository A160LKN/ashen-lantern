/**
 * Смоук-тест настольной сборки: запускает Electron (Playwright `_electron`) с временной папкой данных и проверяет
 * мост, сохранения в файлах, полноэкранный режим и его запоминание между запусками, отсутствие Steam без App ID.
 * Запуск: `npm run build` в корне, затем `npm run smoke` здесь (на Linux без дисплея — через xvfb-run).
 * Упакованную сборку: `ASHEN_EXE=release/linux-unpacked/ashen-lantern-desktop npm run smoke`.
 */
'use strict';
const assert = require('node:assert');
const fs = require('node:fs');
const os = require('node:os');
const path = require('node:path');
const { _electron: electron } = require('playwright');

const userData = fs.mkdtempSync(path.join(os.tmpdir(), 'ashen-desktop-'));
// ASHEN_EXE — путь к упакованной программе (release/…); иначе запускается оболочка из исходников.
const exe = process.env.ASHEN_EXE || require('electron');
const args = process.env.ASHEN_EXE ? [] : [path.join(__dirname, '..')];
if (process.getuid && process.getuid() === 0) args.unshift('--no-sandbox');

async function launch() {
  const app = await electron.launch({ executablePath: exe, args, env: { ...process.env, ASHEN_USER_DATA: userData } });
  const page = await app.firstWindow();
  await page.waitForFunction(() => document.querySelector('canvas') !== null, null, { timeout: 30000 });
  return { app, page };
}

(async () => {
  let { app, page } = await launch();
  assert.strictEqual(await app.evaluate(({ BrowserWindow }) => BrowserWindow.getAllWindows()[0].getTitle()), 'Ashen Lantern', 'заголовок окна');
  const bridge = await page.evaluate(() => Object.keys(window.ashenDesktop).sort());
  assert.deepStrictEqual(bridge, ['isFullscreen', 'quit', 'setFullscreen', 'steamActive', 'storage', 'unlockAchievement']);
  assert.strictEqual(await page.evaluate(() => typeof require), 'undefined', 'Node недоступен странице');
  assert.strictEqual(await page.evaluate(() => window.ashenDesktop.steamActive()), false, 'без App ID Steam выключен');

  // Новая игра → автосохранение должно лечь файлом в папку пользователя.
  await page.mouse.click(640, 360);
  await page.waitForTimeout(400);
  await page.keyboard.press('Enter');
  const saves = path.join(userData, 'saves');
  for (let i = 0; i < 60 && !fs.readdirSync(saves).some((f) => f.includes('save')); i++) await page.waitForTimeout(250);
  const files = fs.readdirSync(saves);
  assert.ok(files.some((f) => f.includes('save')), `файл сохранения появился: ${files.join(', ')}`);

  await page.evaluate(() => window.ashenDesktop.setFullscreen(true));
  for (let i = 0; i < 40 && !(await page.evaluate(() => window.ashenDesktop.isFullscreen())); i++) await page.waitForTimeout(100);
  assert.strictEqual(await page.evaluate(() => window.ashenDesktop.isFullscreen()), true, 'полный экран');
  await page.waitForTimeout(300);
  await page.screenshot({ path: path.join(userData, 'desktop.png') });
  await app.close();

  ({ app, page } = await launch());
  assert.strictEqual(await page.evaluate(() => window.ashenDesktop.isFullscreen()), true, 'полный экран запомнился');
  const hasSave = await page.evaluate(() => {
    for (const k of ['ashen-lantern.save.0', 'ashen-lantern.save.auto']) if (window.ashenDesktop.storage.getItem(k)) return true;
    return false;
  });
  await app.close();
  process.stdout.write(`OK: мост, файлы (${files.join(', ')}), полный экран, перезапуск; сохранение читается после перезапуска: ${hasSave}\nДанные: ${userData}\n`);
})().catch((e) => {
  process.stderr.write(`${e.stack || e}\n`);
  process.exit(1);
});
