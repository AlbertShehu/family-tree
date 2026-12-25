import { defineConfig } from '@playwright/test';
import { APP_URL } from './global-setup';

export default defineConfig({
  testDir: '.',
  globalSetup: './global-setup.ts',
  // Chromium vetëm pa dritare, siç instalohet me: npx playwright install --only-shell chromium
  use: {
    browserName: 'chromium',
    baseURL: APP_URL,
    // Kur një test dështon, regjistrimi i tij mbetet te test-results/
    trace: 'retain-on-failure',
  },
  // Një test që kalon vetëm herën e dytë fsheh një problem
  retries: 0,
  workers: 1,
  forbidOnly: Boolean(process.env.CI),
  reporter: 'list',
});
