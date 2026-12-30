import { expect, test } from 'vitest';
import { call, visitor } from './helpers';

type Item = Record<string, unknown>;
type Graph = { persons: Item[]; links: Item[]; unions: Item[] };

const treeId = '10000000-0000-0000-0000-0000000000aa';

/** Hyn me një llogari të supabase/seed.sql. Me to provohet UI-ja lokalisht. */
async function logIn(email: string) {
  const client = visitor();
  const { error } = await client.auth.signInWithPassword({ email, password: 'vetem-lokalisht' });
  expect(error).toBeNull();

  return client;
}

test.each([
  ['agim@example.test', ['Familja Prove:OWNER']],
  ['besa@example.test', ['Familja Prove:OWNER', 'Familja e Besës:OWNER']],
  ['cena@example.test', ['Familja Prove:VIEWER']],
])('%s hyn dhe sheh vetëm trungjet e veta', async (email, expected) => {
  const trees = (await call(await logIn(email), 'my_trees')) as { name: string; role: string }[];
  expect(trees.map((tree) => `${tree.name}:${tree.role}`).sort()).toEqual(expected);
});

const values = (items: Item[], field: string) => [...new Set(items.map((item) => item[field]))];

test('Familja Prove i ka të gjitha rastet që duhen provuar në faqe', async () => {
  const agim = await logIn('agim@example.test');
  const persons = (await call(agim, 'list_persons', { p_tree_id: treeId })) as Item[];
  const dion = persons.find((person) => person.first_name === 'Dion')!;
  const tree = (await call(agim, 'get_tree', {
    p_tree_id: treeId,
    p_person_id: dion.person_id,
    p_steps: 10,
  })) as Graph;

  expect(persons).toHaveLength(27);
  expect(values(persons, 'gender').sort()).toEqual(['FEMALE', 'MALE', 'OTHER', 'UNKNOWN']);
  expect(values(tree.links, 'type').sort()).toEqual(['ADOPTIVE', 'GENETIC', 'GESTATIONAL', 'STEP']);
  expect(values(tree.links, 'certainty').sort()).toEqual(['CONFIRMED', 'CONTESTED', 'POSSIBLE']);
  expect(values(tree.unions, 'type').sort()).toEqual(['MARRIAGE', 'PARTNERSHIP', 'UNKNOWN']);
  // Tomë nuk ka asnjë lidhje, prandaj gjendet vetëm te lista
  expect(tree.persons).toHaveLength(26);

  // Një person dhe lidhja e tij janë në kosh
  expect(await call(agim, 'trash', { p_tree_id: treeId })).toHaveLength(2);
});

test('Cena, si Viewer, sheh vetëm fushat e lejuara te Familja Prove', async () => {
  const cena = await logIn('cena@example.test');
  const persons = (await call(cena, 'list_persons', { p_tree_id: treeId })) as Item[];
  const find = (firstName: string) => persons.find((person) => person.first_name === firstName);

  expect(persons).toHaveLength(27);
  // I vdekur, i rritur i gjallë, i mitur, moshë e panjohur, dhe i kufizuar nga Owner-i ose operatori
  expect(find('Luan')).toMatchObject({ birth_year: 1928, death_year: 1995, is_masked: false });
  expect(find('Arben')).toMatchObject({ birth_year: 1976, father_name: null, llagap: null });
  for (const name of ['Dion', 'Teuta', 'Gent', 'Valbona']) {
    expect(find(name), name).toMatchObject({ gender: null, birth_year: null, is_masked: true });
  }

  expect(await call(cena, 'trash', { p_tree_id: treeId })).toEqual([]);
});
