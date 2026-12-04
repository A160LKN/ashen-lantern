import { defineConfig, devices } from '@playwright/test';
import base from './playwright.config';

/**
 * Скриншоты для страницы магазина: `npm run store:screenshots` → docs/release/screenshots/{ru,en}/*.png (1920×1080).
 * Не входит в обычный прогон тестов. PW_CHROMIUM — путь к своему Chromium, если нужно.
 */
export default defineConfig({
  ...base,
  testDir: 'store',
  workers: 2,
  retries: 0,
  reporter: [['list']],
  projects: [
    {
      name: 'store',
      use: {
        ...devices['Desktop Chrome'],
        viewport: { width: 1920, height: 1080 },
        deviceScaleFactor: 1,
        locale: 'ru-RU',
        trace: 'off',
        video: 'off',
        screenshot: 'off',
        launchOptions: process.env.PW_CHROMIUM ? { executablePath: process.env.PW_CHROMIUM } : {},
      },
    },
  ],
});
