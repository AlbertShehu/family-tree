import { expect, test } from 'vitest';
import { call, visitor } from './helpers';

// Llogaritë e supabase/seed.sql, me të cilat provohet UI-ja lokalisht
test.each([
  ['agim@example.test', ['Familja Prove:OWNER']],
  ['besa@example.test', ['Familja Prove:OWNER', 'Familja e Besës:OWNER']],
  ['cena@example.test', ['Familja Prove:VIEWER']],
])('%s hyn dhe sheh vetëm trungjet e veta', async (email, expected) => {
  const client = visitor();
  const { error } = await client.auth.signInWithPassword({ email, password: 'vetem-lokalisht' });
  expect(error).toBeNull();

  const trees = (await call(client, 'my_trees')) as { name: string; role: string }[];
  expect(trees.map((tree) => `${tree.name}:${tree.role}`).sort()).toEqual(expected);
});
