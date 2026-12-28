/**
 * Мост между игрой и оболочкой. Игра видит только `window.ashenDesktop` (src/platform/desktop.ts),
 * а не Node или Electron целиком.
 */
'use strict';
const { contextBridge, ipcRenderer } = require('electron');

contextBridge.exposeInMainWorld('ashenDesktop', {
  storage: {
    getItem: (key) => ipcRenderer.sendSync('storage:get', String(key)),
    setItem: (key, value) => {
      const r = ipcRenderer.sendSync('storage:set', String(key), String(value));
      if (r !== true) throw new Error('storage write failed');
    },
    removeItem: (key) => {
      ipcRenderer.sendSync('storage:remove', String(key));
    },
  },
  isFullscreen: () => ipcRenderer.sendSync('window:isFullscreen'),
  setFullscreen: (on) => ipcRenderer.send('window:setFullscreen', !!on),
  unlockAchievement: (id) => ipcRenderer.send('steam:unlock', String(id)),
  steamActive: () => ipcRenderer.sendSync('steam:active'),
  quit: () => ipcRenderer.send('app:quit'),
});
