import { defineConfig } from 'vitest/config';

// Testet pa databazë. Testet e integrimit kanë konfigurimin e tyre te tests/integration.
export default defineConfig({
  test: {
    include: ['apps/**/*.test.{ts,tsx}', 'packages/**/*.test.ts'],
  },
});
