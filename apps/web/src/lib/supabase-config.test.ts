import { expect, test } from 'vitest';
import { readSupabaseConfig } from './supabase-config.ts';

const url = 'http://127.0.0.1:54321';
const key = 'sb_publishable_prove';

test('lexon të dyja variablat', () => {
  expect(
    readSupabaseConfig({ VITE_SUPABASE_URL: url, VITE_SUPABASE_PUBLISHABLE_KEY: ` ${key} ` }),
  ).toEqual({ url, publishableKey: key });
});

test.each([
  ['asnjëra nuk është vendosur', {}],
  ['mungon çelësi', { VITE_SUPABASE_URL: url }],
  ['mungon adresa', { VITE_SUPABASE_PUBLISHABLE_KEY: key }],
  ['janë bosh, si te .env.example', { VITE_SUPABASE_URL: '', VITE_SUPABASE_PUBLISHABLE_KEY: '' }],
])('kthen null kur %s', (_, env) => {
  expect(readSupabaseConfig(env)).toBeNull();
});
