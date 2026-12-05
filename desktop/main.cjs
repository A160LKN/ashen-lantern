/**
 * Настольная оболочка Ashen Lantern (Electron).
 * Загружает собранную игру (dist/), хранит сохранения в файлах, помнит полноэкранный режим, F11 — переключение,
 * при наличии клиента Steam открывает достижения (steam.cjs). Ничего не публикует и не меняет в Steamworks.
 */
'use strict';
const { app, BrowserWindow, ipcMain, Menu, shell } = require('electron');
const fs = require('node:fs');
const path = require('node:path');
const { createFileStorage } = require('./storage.cjs');
const { createSteam } = require('./steam.cjs');

/** Собранная игра: в упакованной программе — app/game, при разработке — ../dist. */
function gameDir() {
  const packed = path.join(__dirname, 'game');
  return fs.existsSync(path.join(packed, 'index.html')) ? packed : path.join(__dirname, '..', 'dist');
}

let win = null;
let storage = null;
let steam = { active: false, unlock: () => false };
const windowFile = () => path.join(app.getPath('userData'), 'window.json');

function loadWindowState() {
  try {
    const s = JSON.parse(fs.readFileSync(windowFile(), 'utf8'));
    return { fullscreen: s.fullscreen === true };
  } catch {
    return { fullscreen: false };
  }
}

function saveWindowState() {
  if (!win) return;
  try {
    fs.writeFileSync(windowFile(), JSON.stringify({ fullscreen: win.isFullScreen() }));
  } catch {
    /* не критично */
  }
}

function createWindow() {
  const state = loadWindowState();
  win = new BrowserWindow({
    width: 1280,
    height: 720,
    minWidth: 640,
    minHeight: 360,
    useContentSize: true,
    fullscreen: state.fullscreen,
    backgroundColor: '#07060f',
    icon: path.join(__dirname, 'build', 'icon.png'),
    title: 'Ashen Lantern',
    autoHideMenuBar: true,
    webPreferences: {
      preload: path.join(__dirname, 'preload.cjs'),
      contextIsolation: true,
      sandbox: true,
      nodeIntegration: false,
      // Звук без клика по окну: в браузере его будит первое нажатие, в программе это лишнее.
      autoplayPolicy: 'no-user-gesture-required',
    },
  });
  win.removeMenu();
  // Заголовок окна — название продукта, а не <title> веб-страницы.
  win.on('page-title-updated', (e) => e.preventDefault());
  win.on('enter-full-screen', saveWindowState);
  win.on('leave-full-screen', saveWindowState);
  win.webContents.on('before-input-event', (event, input) => {
    if (input.type !== 'keyDown') return;
    const altEnter = input.alt && input.key === 'Enter';
    if (input.key === 'F11' || altEnter) {
      win.setFullScreen(!win.isFullScreen());
      event.preventDefault();
    }
  });
  // Внешние ссылки — в браузере системы; переходов внутри окна нет.
  win.webContents.setWindowOpenHandler(({ url }) => {
    if (/^https:\/\//.test(url)) void shell.openExternal(url);
    return { action: 'deny' };
  });
  win.webContents.on('will-navigate', (e) => e.preventDefault());
  void win.loadFile(path.join(gameDir(), 'index.html'));
  win.on('closed', () => {
    win = null;
  });
}

function registerIpc() {
  ipcMain.on('storage:get', (e, key) => {
    e.returnValue = storage.getItem(key);
  });
  ipcMain.on('storage:set', (e, key, value) => {
    try {
      storage.setItem(key, value);
      e.returnValue = true;
    } catch {
      e.returnValue = false;
    }
  });
  ipcMain.on('storage:remove', (e, key) => {
    storage.removeItem(key);
    e.returnValue = true;
  });
  ipcMain.on('window:isFullscreen', (e) => {
    e.returnValue = !!win && win.isFullScreen();
  });
  ipcMain.on('window:setFullscreen', (_e, on) => win?.setFullScreen(!!on));
  ipcMain.on('steam:unlock', (_e, id) => steam.unlock(id));
  ipcMain.on('steam:active', (e) => {
    e.returnValue = steam.active;
  });
  ipcMain.on('app:quit', () => app.quit());
}

// Отдельная папка данных для автотестов оболочки (scripts/smoke.cjs), чтобы не трогать сохранения игрока.
if (process.env.ASHEN_USER_DATA) app.setPath('userData', process.env.ASHEN_USER_DATA);

Menu.setApplicationMenu(null);
if (!app.requestSingleInstanceLock()) app.quit();
app.on('second-instance', () => {
  if (win) {
    if (win.isMinimized()) win.restore();
    win.focus();
  }
});

// Steam подключается до готовности Electron: включение оверлея меняет ключи запуска Chromium.
steam = createSteam({
  baseDirs: [path.dirname(app.getPath('exe')), process.cwd(), __dirname],
  log: (m) => process.stdout.write(`${m}\n`),
});

app.whenReady().then(() => {
  storage = createFileStorage(path.join(app.getPath('userData'), 'saves'));
  registerIpc();
  createWindow();
});

app.on('window-all-closed', () => app.quit());
