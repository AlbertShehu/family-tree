import { defineConfig } from 'vitest/config';

export default defineConfig({
  test: {
    root: import.meta.dirname,
    include: ['**/*.test.ts'],
    // Të gjitha testet përdorin të njëjtën databazë, prandaj një skedar në një kohë
    fileParallelism: false,
    testTimeout: 30_000,
    hookTimeout: 30_000,
  },
});
